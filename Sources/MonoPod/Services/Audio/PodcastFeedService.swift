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

public final class PodcastFeedService: Sendable {
    public static let shared = PodcastFeedService()

    public init() {}

    /// Resolves Apple Podcasts URLs (e.g. https://podcasts.apple.com/.../id123456) to direct RSS URL
    public func resolveFeedURL(from rawURLString: String) async throws -> URL {
        let trimmed = rawURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed) else {
            throw PodcastFeedError.invalidURL
        }

        // Check if it's an Apple Podcasts URL
        if url.host?.contains("podcasts.apple.com") == true || url.host?.contains("itunes.apple.com") == true {
            guard let podcastID = extractApplePodcastID(from: trimmed) else {
                throw PodcastFeedError.appleLookupFailed("ID do Apple Podcasts não encontrado na URL.")
            }

            let lookupURLString = "https://itunes.apple.com/lookup?id=\(podcastID)&entity=podcast"
            guard let lookupURL = URL(string: lookupURLString) else {
                throw PodcastFeedError.invalidURL
            }

            let (data, response) = try await URLSession.shared.data(from: lookupURL)
            guard let httpRes = response as? HTTPURLResponse, httpRes.statusCode == 200 else {
                throw PodcastFeedError.appleLookupFailed("Resposta inválida da iTunes Lookup API.")
            }

            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let results = json["results"] as? [[String: Any]],
                  let first = results.first,
                  let feedURLStr = first["feedUrl"] as? String,
                  let directFeedURL = URL(string: feedURLStr) else {
                throw PodcastFeedError.appleLookupFailed("Feed RSS não encontrado para este podcast no catálogo da Apple.")
            }

            return directFeedURL
        }

        return url
    }

    /// Fetches and parses a podcast feed from an RSS feed URL or Apple Podcasts link
    public func fetchFeed(from rawURLString: String) async throws -> PodcastFeed {
        let feedURL = try await resolveFeedURL(from: rawURLString)

        var request = URLRequest(url: feedURL)
        request.setValue("MonoPod/1.0 (Macintosh; Apple Silicon) iPod Manager", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpRes = response as? HTTPURLResponse, (200...299).contains(httpRes.statusCode) else {
            throw PodcastFeedError.networkError("Código HTTP: \((response as? HTTPURLResponse)?.statusCode ?? 0)")
        }

        var feed = try Self.parseFeed(from: data, feedURL: feedURL)
        if feed.artworkURL == nil {
            if let foundURL = await searchPodcastArtwork(title: feed.title, author: feed.author) {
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
        }
        return feed
    }

    /// Searches Apple Podcasts directory for artwork for a given podcast title / author
    public func searchPodcastArtwork(title: String, author: String = "") async -> URL? {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return nil }

        func executeQuery(_ query: String) async -> URL? {
            guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                  let url = URL(string: "https://itunes.apple.com/search?term=\(encoded)&entity=podcast&limit=1") else {
                return nil
            }
            var request = URLRequest(url: url)
            request.timeoutInterval = 8
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  let httpRes = response as? HTTPURLResponse, httpRes.statusCode == 200,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let results = json["results"] as? [[String: Any]],
                  let first = results.first else {
                return nil
            }
            if let art600 = first["artworkUrl600"] as? String, let artURL = URL(string: art600) {
                return artURL
            }
            if let art100 = first["artworkUrl100"] as? String, let artURL = URL(string: art100) {
                return artURL
            }
            return nil
        }

        if !author.isEmpty && author != cleanTitle {
            if let art = await executeQuery("\(cleanTitle) \(author)") {
                return art
            }
        }

        if let art = await executeQuery(cleanTitle) {
            return art
        }

        let simplified = cleanTitle
            .replacingOccurrences(of: "@", with: " ")
            .replacingOccurrences(of: "|", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if simplified != cleanTitle, !simplified.isEmpty {
            if let art = await executeQuery(simplified) {
                return art
            }
        }

        return nil
    }

    /// Parses RSS XML data into a PodcastFeed model
    public static func parseFeed(from data: Data, feedURL: URL) throws -> PodcastFeed {
        let parser = XMLParser(data: data)
        let delegate = PodcastRSSParserDelegate(feedURL: feedURL)
        parser.delegate = delegate

        guard parser.parse() else {
            let err = parser.parserError?.localizedDescription ?? "Erro desconhecido de XML"
            throw PodcastFeedError.xmlParsingError(err)
        }

        let feed = delegate.buildFeed()
        return feed
    }

    private func extractApplePodcastID(from urlString: String) -> String? {
        // Regex: /id(\d+) or ?id=(\d+)
        let pattern = #"(?:id[=/]?|id)(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return nil
        }
        let nsString = urlString as NSString
        guard let match = regex.firstMatch(in: urlString, options: [], range: NSRange(location: 0, length: nsString.length)),
              match.numberOfRanges > 1 else {
            return nil
        }
        return nsString.substring(with: match.range(at: 1))
    }
}

// MARK: - XML Parser Delegate

private final class PodcastRSSParserDelegate: NSObject, XMLParserDelegate {
    private let feedURL: URL
    private var channelTitle: String = ""
    private var channelAuthor: String = ""
    private var channelDescription: String = ""
    private var channelArtworkURL: URL?
    private var channelLinkURL: URL?

    private var episodes: [PodcastEpisode] = []

    // Current item parsing state
    private var isInsideItem: Bool = false
    private var currentElement: String = ""
    private var currentText: String = ""

    private var itemTitle: String = ""
    private var itemDescription: String = ""
    private var itemPubDate: Date?
    private var itemDurationMs: Int = 0
    private var itemEnclosureURL: URL?
    private var itemEnclosureLength: Int64 = 0
    private var itemEnclosureType: String = "audio/mpeg"
    private var itemArtworkURL: URL?
    private var itemSeason: Int = 0
    private var itemEpisodeNumber: Int = 0
    private var itemGUID: String = ""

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

    // MARK: - XMLParserDelegate methods

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String : String] = [:]
    ) {
        let tag = elementName.lowercased()
        currentElement = tag
        currentText = ""

        if tag == "item" {
            isInsideItem = true
            itemTitle = ""
            itemDescription = ""
            itemPubDate = nil
            itemDurationMs = 0
            itemEnclosureURL = nil
            itemEnclosureLength = 0
            itemEnclosureType = "audio/mpeg"
            itemArtworkURL = nil
            itemSeason = 0
            itemEpisodeNumber = 0
            itemGUID = ""
        } else if tag == "enclosure" && isInsideItem {
            if let urlStr = attributeDict["url"], let url = URL(string: urlStr.trimmingCharacters(in: .whitespacesAndNewlines)) {
                itemEnclosureURL = url
            }
            if let lenStr = attributeDict["length"], let len = Int64(lenStr) {
                itemEnclosureLength = len
            }
            if let typeStr = attributeDict["type"] {
                itemEnclosureType = typeStr.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            }
        } else if tag == "itunes:image" || tag == "image" || tag == "media:thumbnail" || tag == "media:content" || tag == "googleplay:image" || tag == "podcast:image" {
            let possibleURLStr = attributeDict["href"] ?? attributeDict["url"] ?? attributeDict["src"]
            if let possibleURLStr, let url = URL(string: possibleURLStr.trimmingCharacters(in: .whitespacesAndNewlines)) {
                let type = attributeDict["type"]?.lowercased() ?? ""
                let medium = attributeDict["medium"]?.lowercased() ?? ""
                let ext = url.pathExtension.lowercased()
                let isImage = type.starts(with: "image") || medium == "image" || ["jpg", "jpeg", "png", "webp"].contains(ext) || tag != "media:content"

                if isImage {
                    if isInsideItem {
                        if itemArtworkURL == nil {
                            itemArtworkURL = url
                        }
                    } else if channelArtworkURL == nil {
                        channelArtworkURL = url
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
                if itemTitle.isEmpty { itemTitle = trimmed }
            case "description", "itunes:summary":
                if itemDescription.isEmpty || tag == "itunes:summary" {
                    itemDescription = stripHTML(trimmed)
                }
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
            case "url", "itunes:image", "image": // <image><url> or <itunes:image>https://...</itunes:image>
                if itemArtworkURL == nil, let url = URL(string: trimmed), url.scheme?.hasPrefix("http") == true {
                    itemArtworkURL = url
                }
            case "item":
                // Finish item
                if let encURL = itemEnclosureURL {
                    let isVid = isVideoEnclosure(mimeType: itemEnclosureType, url: encURL)
                    let epID = !itemGUID.isEmpty ? itemGUID : encURL.absoluteString
                    let ep = PodcastEpisode(
                        id: epID,
                        title: itemTitle.isEmpty ? "Episode" : itemTitle,
                        episodeDescription: itemDescription,
                        pubDate: itemPubDate,
                        durationMs: itemDurationMs,
                        enclosureURL: encURL,
                        enclosureLength: itemEnclosureLength,
                        enclosureMimeType: itemEnclosureType,
                        artworkURL: itemArtworkURL ?? channelArtworkURL,
                        seasonNumber: itemSeason,
                        episodeNumber: itemEpisodeNumber,
                        isVideo: isVid
                    )
                    episodes.append(ep)
                }
                isInsideItem = false
            default:
                break
            }
        } else {
            // Channel level
            switch tag {
            case "title":
                if channelTitle.isEmpty { channelTitle = trimmed }
            case "itunes:author", "managingeditor":
                if channelAuthor.isEmpty { channelAuthor = trimmed }
            case "description", "itunes:summary":
                if channelDescription.isEmpty { channelDescription = stripHTML(trimmed) }
            case "link":
                if channelLinkURL == nil, let url = URL(string: trimmed) {
                    channelLinkURL = url
                }
            case "url", "itunes:image", "image": // <image><url>...</url></image> or text url
                if channelArtworkURL == nil, let url = URL(string: trimmed), url.scheme?.hasPrefix("http") == true {
                    channelArtworkURL = url
                }
            default:
                break
            }
        }
    }

    private func isVideoEnclosure(mimeType: String, url: URL) -> Bool {
        if mimeType.starts(with: "video/") { return true }
        let ext = url.pathExtension.lowercased()
        return ext == "mp4" || ext == "m4v" || ext == "mov"
    }

    private func stripHTML(_ html: String) -> String {
        guard html.contains("<") && html.contains(">") else { return html }
        return html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func parseDate(_ dateString: String) -> Date? {
        let formats = [
            "EEE, dd MMM yyyy HH:mm:ss Z",
            "EEE, dd MMM yyyy HH:mm:ss zzz",
            "dd MMM yyyy HH:mm:ss Z",
            "yyyy-MM-dd'T'HH:mm:ssZ",
            "yyyy-MM-dd HH:mm:ss"
        ]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for fmt in formats {
            formatter.dateFormat = fmt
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
