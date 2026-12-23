import Foundation

public enum PodcastFeedError: LocalizedError, Sendable {
    case invalidURL
    case appleLookupFailed(String)
    case networkError(String)
    case xmlParsingError(String)
    case noEpisodesFound

    public var errorDescription: String? {
        let isPT = UserDefaults.standard.string(forKey: "monopod_language_preference") == "pt"
        switch self {
        case .invalidURL:
            return isPT ? "URL do feed ou do Apple Podcasts inválida." : "Invalid feed URL or Apple Podcasts link."
        case .appleLookupFailed(let msg):
            return isPT ? "Falha ao resolver Apple Podcasts: \(msg)" : "Failed to resolve Apple Podcasts: \(msg)"
        case .networkError(let msg):
            return isPT ? "Erro de rede ao baixar feed: \(msg)" : "Network error downloading feed: \(msg)"
        case .xmlParsingError(let msg):
            return isPT ? "Erro ao processar o XML do feed: \(msg)" : "Error parsing feed XML: \(msg)"
        case .noEpisodesFound:
            return isPT ? "Nenhum episódio encontrado no feed RSS." : "No episodes found in RSS feed."
        }
    }
}

private actor PodcastFeedCache {
    struct Entry: Sendable {
        let feed: PodcastFeed
        let etag: String?
        let lastModified: String?
    }

    private var entries: [URL: Entry] = [:]

    func get(_ url: URL) -> Entry? { entries[url] }
    func set(_ url: URL, entry: Entry) { entries[url] = entry }
}

public final class PodcastFeedService: Sendable {
    public static let shared = PodcastFeedService()

    private let client: NetworkClient
    private let feedCache = PodcastFeedCache()

    public init(client: NetworkClient = .shared) {
        self.client = client
    }

    public func resolveFeedURL(from rawURLString: String) async throws -> URL {
        let trimmed = rawURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed) else {
            throw PodcastFeedError.invalidURL
        }

        if url.host?.contains("podcasts.apple.com") == true || url.host?.contains("itunes.apple.com") == true {
            guard let podcastID = extractApplePodcastID(from: trimmed) else {
                throw PodcastFeedError.appleLookupFailed("Apple Podcasts ID not found in URL.")
            }

            guard let lookupURL = NetworkClient.buildURL(
                base: "https://itunes.apple.com/lookup",
                queryItems: [
                    URLQueryItem(name: "id", value: podcastID),
                    URLQueryItem(name: "entity", value: "podcast")
                ]
            ) else {
                throw PodcastFeedError.invalidURL
            }

            let (data, _) = try await client.fetchData(from: lookupURL, accept: "application/json", timeout: 15)
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let results = json["results"] as? [[String: Any]],
                  let first = results.first,
                  let feedURLStr = first["feedUrl"] as? String,
                  let directFeedURL = URL(string: feedURLStr) else {
                throw PodcastFeedError.appleLookupFailed("RSS feed not found in Apple Podcasts directory.")
            }

            return directFeedURL
        }

        return url
    }

    public func fetchFeed(from rawURLString: String) async throws -> PodcastFeed {
        let feedURL = try await resolveFeedURL(from: rawURLString)
        let cached = await feedCache.get(feedURL)

        let fetchResult: ConditionalFetchResult
        do {
            fetchResult = try await client.fetchConditional(
                from: feedURL,
                etag: cached?.etag,
                lastModified: cached?.lastModified,
                accept: "application/rss+xml, application/xml, text/xml;q=0.9, */*;q=0.8",
                timeout: 20
            )
        } catch let error as NetworkError {
            throw PodcastFeedError.networkError(error.localizedDescription)
        } catch {
            throw PodcastFeedError.networkError(error.localizedDescription)
        }

        switch fetchResult {
        case .notModified:
            if let cached { return cached.feed }
            throw PodcastFeedError.networkError("304 Not Modified without cached feed")

        case .modified(let data, let etag, let lastModified):
            var feed = try Self.parseFeed(from: data, feedURL: feedURL)
            if feed.artworkURL == nil,
               let foundURL = await searchPodcastArtwork(title: feed.title, author: feed.author) {
                let updatedEpisodes = feed.episodes.map { ep in
                    if ep.artworkURL == nil {
                        return PodcastEpisode(
                            id: ep.id,
                            title: ep.title,
                            episodeDescription: ep.episodeDescription,
                            pubDate: ep.pubDate,
                            durationMs: ep.durationMs,
                            enclosureURL: ep.enclosureURL,
                            enclosureLength: ep.enclosureLength,
                            enclosureMimeType: ep.enclosureMimeType,
                            artworkURL: foundURL,
                            seasonNumber: ep.seasonNumber,
                            episodeNumber: ep.episodeNumber,
                            isVideo: ep.isVideo
                        )
                    }
                    return ep
                }
                feed = PodcastFeed(
                    title: feed.title,
                    author: feed.author,
                    feedDescription: feed.feedDescription,
                    feedURL: feed.feedURL,
                    artworkURL: foundURL,
                    linkURL: feed.linkURL,
                    episodes: updatedEpisodes
                )
            }
            await feedCache.set(feedURL, entry: .init(feed: feed, etag: etag, lastModified: lastModified))
            return feed
        }
    }

    public func searchPodcastArtwork(title: String, author: String = "") async -> URL? {
        if let urlStr = await ArtworkSearchService.shared.searchPodcastArtworkURL(showName: title, artist: author),
           let url = URL(string: urlStr) {
            return url
        }
        return nil
    }

    public static func parseFeed(from data: Data, feedURL: URL) throws -> PodcastFeed {
        let parser = XMLParser(data: data)
        let delegate = PodcastRSSParserDelegate(feedURL: feedURL)
        parser.delegate = delegate

        guard parser.parse() else {
            let err = parser.parserError?.localizedDescription ?? "Unknown XML parsing error"
            throw PodcastFeedError.xmlParsingError(err)
        }

        return delegate.buildFeed()
    }

    public func extractApplePodcastID(from urlString: String) -> String? {
        let pattern = #"(?:[/?&]id[=/]?|^id)(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return nil
        }
        let nsString = urlString as NSString
        guard let match = regex.firstMatch(in: urlString, range: NSRange(location: 0, length: nsString.length)),
              match.numberOfRanges > 1 else {
            return nil
        }
        return nsString.substring(with: match.range(at: 1))
    }
}

// MARK: - XML Parser Delegate

private final class PodcastRSSParserDelegate: NSObject, XMLParserDelegate {
    private let feedURL: URL
    private var channelTitle = ""
    private var channelAuthor = ""
    private var channelDescription = ""
    private var channelArtworkURL: URL?
    private var channelArtworkPriority = 0
    private var channelLinkURL: URL?

    private var episodes: [PodcastEpisode] = []

    private var isInsideItem = false
    private var currentElement = ""
    private var currentText = ""

    private var itemTitle = ""
    private var itemDescription = ""
    private var itemSummary = ""
    private var itemContentEncoded = ""
    private var itemSubtitle = ""
    private var itemPubDate: Date?
    private var itemDurationMs = 0
    private var itemEnclosureURL: URL?
    private var itemEnclosureLength: Int64 = 0
    private var itemEnclosureType = "audio/mpeg"
    private var itemArtworkURL: URL?
    private var itemArtworkPriority = 0
    private var itemSeason = 0
    private var itemEpisodeNumber = 0
    private var itemGUID = ""

    private static let rfc2822Formatters: [DateFormatter] = {
        let formats = [
            "EEE, dd MMM yyyy HH:mm:ss Z",
            "EEE, dd MMM yyyy HH:mm:ss zzz",
            "dd MMM yyyy HH:mm:ss Z",
            "yyyy-MM-dd'T'HH:mm:ssZ",
            "yyyy-MM-dd'T'HH:mm:ss.SSSZ",
            "yyyy-MM-dd HH:mm:ss"
        ]
        return formats.map { fmt in
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = fmt
            return f
        }
    }()

    init(feedURL: URL) {
        self.feedURL = feedURL
    }

    func buildFeed() -> PodcastFeed {
        let finalChannelArt = channelArtworkURL
        let resolvedEpisodes = episodes.map { ep -> PodcastEpisode in
            if ep.artworkURL == nil {
                return PodcastEpisode(
                    id: ep.id,
                    title: ep.title,
                    episodeDescription: ep.episodeDescription,
                    pubDate: ep.pubDate,
                    durationMs: ep.durationMs,
                    enclosureURL: ep.enclosureURL,
                    enclosureLength: ep.enclosureLength,
                    enclosureMimeType: ep.enclosureMimeType,
                    artworkURL: finalChannelArt,
                    seasonNumber: ep.seasonNumber,
                    episodeNumber: ep.episodeNumber,
                    isVideo: ep.isVideo
                )
            }
            return ep
        }
        return PodcastFeed(
            title: channelTitle.trimmingCharacters(in: .whitespacesAndNewlines),
            author: channelAuthor.trimmingCharacters(in: .whitespacesAndNewlines),
            feedDescription: channelDescription.trimmingCharacters(in: .whitespacesAndNewlines),
            feedURL: feedURL,
            artworkURL: channelArtworkURL,
            linkURL: channelLinkURL,
            episodes: resolvedEpisodes
        )
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let tag = elementName.lowercased()
        currentElement = tag
        currentText = ""

        if tag == "item" {
            isInsideItem = true
            itemTitle = ""
            itemDescription = ""
            itemSummary = ""
            itemContentEncoded = ""
            itemSubtitle = ""
            itemPubDate = nil
            itemDurationMs = 0
            itemEnclosureURL = nil
            itemEnclosureLength = 0
            itemEnclosureType = "audio/mpeg"
            itemArtworkURL = nil
            itemArtworkPriority = 0
            itemSeason = 0
            itemEpisodeNumber = 0
            itemGUID = ""
        } else if tag == "enclosure" && isInsideItem {
            if let urlStr = attributeDict["url"],
               let url = URL(string: urlStr.trimmingCharacters(in: .whitespacesAndNewlines)) {
                itemEnclosureURL = url
            }
            if let lenStr = attributeDict["length"], let len = Int64(lenStr) {
                itemEnclosureLength = len
            }
            if let typeStr = attributeDict["type"] {
                itemEnclosureType = typeStr.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            }
        } else if let priority = artworkTagPriority(tag) {
            let possibleURLStr = attributeDict["href"] ?? attributeDict["url"] ?? attributeDict["src"]
            if let possibleURLStr,
               let url = URL(string: possibleURLStr.trimmingCharacters(in: .whitespacesAndNewlines)) {
                let type = attributeDict["type"]?.lowercased() ?? ""
                let medium = attributeDict["medium"]?.lowercased() ?? ""
                let ext = url.pathExtension.lowercased()
                let isImage = type.starts(with: "image") || medium == "image" ||
                    ["jpg", "jpeg", "png", "webp"].contains(ext) || tag != "media:content"

                if isImage {
                    if isInsideItem {
                        if priority > itemArtworkPriority {
                            itemArtworkURL = url
                            itemArtworkPriority = priority
                        }
                    } else if priority > channelArtworkPriority {
                        channelArtworkURL = url
                        channelArtworkPriority = priority
                    }
                }
            }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentText += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        if let str = String(data: CDATABlock, encoding: .utf8) {
            currentText += str
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let tag = elementName.lowercased()
        let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)

        if isInsideItem {
            switch tag {
            case "title":
                if itemTitle.isEmpty { itemTitle = HTMLTextCleaner.decodeEntities(in: trimmed) }
            case "content:encoded":
                if !trimmed.isEmpty { itemContentEncoded = HTMLTextCleaner.clean(trimmed) }
            case "itunes:summary":
                if !trimmed.isEmpty { itemSummary = HTMLTextCleaner.clean(trimmed) }
            case "description":
                if !trimmed.isEmpty { itemDescription = HTMLTextCleaner.clean(trimmed) }
            case "itunes:subtitle":
                if !trimmed.isEmpty { itemSubtitle = HTMLTextCleaner.clean(trimmed) }
            case "pubdate":
                itemPubDate = parseDate(trimmed)
            case "itunes:duration":
                itemDurationMs = parseDuration(trimmed)
            case "itunes:episode":
                itemEpisodeNumber = Int(trimmed) ?? 0
            case "itunes:season":
                itemSeason = Int(trimmed) ?? 0
            case "guid":
                if itemGUID.isEmpty { itemGUID = trimmed }
            case "url", "itunes:image", "image":
                if itemArtworkPriority < 1,
                   let url = URL(string: trimmed),
                   url.scheme?.hasPrefix("http") == true {
                    itemArtworkURL = url
                    itemArtworkPriority = 1
                }
            case "item":
                if let encURL = itemEnclosureURL {
                    let bestDescription = [itemSummary, itemContentEncoded, itemDescription, itemSubtitle]
                        .first { !$0.isEmpty } ?? ""
                    let isVid = isVideoEnclosure(mimeType: itemEnclosureType, url: encURL)
                    let epID = !itemGUID.isEmpty ? itemGUID : encURL.absoluteString
                    episodes.append(PodcastEpisode(
                        id: epID,
                        title: itemTitle.isEmpty ? "Episode" : itemTitle,
                        episodeDescription: bestDescription,
                        pubDate: itemPubDate,
                        durationMs: itemDurationMs,
                        enclosureURL: encURL,
                        enclosureLength: itemEnclosureLength,
                        enclosureMimeType: itemEnclosureType,
                        artworkURL: itemArtworkURL ?? channelArtworkURL,
                        seasonNumber: itemSeason,
                        episodeNumber: itemEpisodeNumber,
                        isVideo: isVid
                    ))
                }
                isInsideItem = false
            default:
                break
            }
        } else {
            switch tag {
            case "title":
                if channelTitle.isEmpty { channelTitle = HTMLTextCleaner.decodeEntities(in: trimmed) }
            case "itunes:author", "managingeditor":
                if channelAuthor.isEmpty { channelAuthor = HTMLTextCleaner.decodeEntities(in: trimmed) }
            case "description", "itunes:summary":
                if channelDescription.isEmpty || tag == "itunes:summary" {
                    channelDescription = HTMLTextCleaner.clean(trimmed)
                }
            case "link":
                if channelLinkURL == nil, let url = URL(string: trimmed) {
                    channelLinkURL = url
                }
            case "url", "itunes:image", "image":
                if channelArtworkPriority < 1,
                   let url = URL(string: trimmed),
                   url.scheme?.hasPrefix("http") == true {
                    channelArtworkURL = url
                    channelArtworkPriority = 1
                }
            default:
                break
            }
        }
    }

    private func artworkTagPriority(_ tag: String) -> Int? {
        switch tag {
        case "itunes:image": return 5
        case "podcast:image": return 4
        case "googleplay:image": return 3
        case "media:content", "image": return 2
        case "media:thumbnail": return 1
        default: return nil
        }
    }

    private func isVideoEnclosure(mimeType: String, url: URL) -> Bool {
        if mimeType.starts(with: "video/") { return true }
        let ext = url.pathExtension.lowercased()
        return ext == "mp4" || ext == "m4v" || ext == "mov"
    }

    private func parseDate(_ dateString: String) -> Date? {
        for formatter in Self.rfc2822Formatters {
            if let date = formatter.date(from: dateString) {
                return date
            }
        }
        return nil
    }

    private func parseDuration(_ durStr: String) -> Int {
        let parts = durStr.components(separatedBy: ":").map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count == 3, let h = Int(parts[0]), let m = Int(parts[1]), let s = Int(parts[2]) {
            return (h * 3600 + m * 60 + s) * 1000
        } else if parts.count == 2, let m = Int(parts[0]), let s = Int(parts[1]) {
            return (m * 60 + s) * 1000
        } else if let sec = Int(durStr) {
            return sec * 1000
        } else if let dbl = Double(durStr) {
            return Int(dbl * 1000)
        }
        return 0
    }
}
