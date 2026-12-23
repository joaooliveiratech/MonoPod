import AppKit
import Foundation

public enum ArtworkSource: String, Sendable, CaseIterable {
    case appleMusic = "Apple Music"
    case deezer = "Deezer"
    case musicBrainz = "MusicBrainz"

    public var iconName: String {
        switch self {
        case .appleMusic: return "apple.logo"
        case .deezer: return "waveform.circle.fill"
        case .musicBrainz: return "globe.americas.fill"
        }
    }
}

public struct ArtworkSearchResult: Sendable {
    public let image: NSImage
    public let source: ArtworkSource
    public let resolution: CGSize
    public let data: Data

    public init(image: NSImage, source: ArtworkSource, resolution: CGSize, data: Data) {
        self.image = image
        self.source = source
        self.resolution = resolution
        self.data = data
    }
}

private actor MusicBrainzRateLimiter {
    private var lastRequest: ContinuousClock.Instant?

    func acquire() async {
        let clock = ContinuousClock()
        if let last = lastRequest {
            let elapsed = last.duration(to: clock.now)
            let minInterval = Duration.milliseconds(1050)
            if elapsed < minInterval {
                try? await Task.sleep(for: minInterval - elapsed)
            }
        }
        lastRequest = clock.now
    }
}

private actor ArtworkResultMemoryCache {
    private var entries: [String: ArtworkSearchResult?] = [:]
    private var order: [String] = []
    private let maxEntries = 200

    func get(_ key: String) -> (hit: Bool, value: ArtworkSearchResult?) {
        guard let value = entries[key] else { return (false, nil) }
        return (true, value)
    }

    func set(_ key: String, value: ArtworkSearchResult?) {
        if entries[key] == nil {
            order.append(key)
            if order.count > maxEntries, let evicted = order.first {
                order.removeFirst()
                entries.removeValue(forKey: evicted)
            }
        }
        entries[key] = value
    }
}

public final class ArtworkSearchService: Sendable {
    public static let shared = ArtworkSearchService()

    private let client: NetworkClient
    private let mbLimiter = MusicBrainzRateLimiter()
    private let cache = ArtworkResultMemoryCache()

    public init(client: NetworkClient = .shared) {
        self.client = client
    }

    // MARK: - Single Search

    public func searchArtwork(
        album: String,
        artist: String,
        title: String? = nil,
        isAudiobook: Bool = false,
        isPodcast: Bool = false,
        isVideo: Bool = false,
        videoKind: VideoKind? = nil
    ) async -> ArtworkSearchResult? {
        let cleanAlbum = album.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        guard !cleanAlbum.isEmpty || !cleanArtist.isEmpty || !cleanTitle.isEmpty else {
            return nil
        }

        let cacheKey = "\(isAudiobook)|\(isPodcast)|\(isVideo)|\(videoKind.map { String($0.rawValue) } ?? "")|\(cleanArtist.lowercased())|\(cleanAlbum.lowercased())|\(cleanTitle.lowercased())"
        let cached = await cache.get(cacheKey)
        if cached.hit {
            return cached.value
        }

        let result: ArtworkSearchResult?
        if isAudiobook || isPodcast || isVideo {
            result = await searchAppleMusic(
                album: cleanAlbum,
                artist: cleanArtist,
                title: cleanTitle,
                isAudiobook: isAudiobook,
                isPodcast: isPodcast,
                isVideo: isVideo,
                videoKind: videoKind
            )
        } else {
            async let appleResult = searchAppleMusic(
                album: cleanAlbum,
                artist: cleanArtist,
                title: cleanTitle
            )
            async let deezerResult = searchDeezer(
                album: cleanAlbum,
                artist: cleanArtist,
                title: cleanTitle
            )

            let (apple, deezer) = await (appleResult, deezerResult)
            if let apple, let deezer {
                let appleArea = apple.resolution.width * apple.resolution.height
                let deezerArea = deezer.resolution.width * deezer.resolution.height
                result = appleArea >= deezerArea ? apple : deezer
            } else if let best = apple ?? deezer {
                result = best
            } else {
                result = await searchMusicBrainz(album: cleanAlbum, artist: cleanArtist, title: cleanTitle)
            }
        }

        await cache.set(cacheKey, value: result)
        return result
    }

    public func searchPodcastArtworkURL(showName: String, artist: String = "") async -> String? {
        let primary = cleanQuery(showName)
        guard !primary.isEmpty else { return nil }
        let cleanArtist = cleanQuery(artist)
        let term = !cleanArtist.isEmpty && cleanArtist.caseInsensitiveCompare(primary) != .orderedSame
            ? "\(primary) \(cleanArtist)"
            : primary

        guard let url = NetworkClient.buildURL(
            base: "https://itunes.apple.com/search",
            queryItems: [
                URLQueryItem(name: "term", value: term),
                URLQueryItem(name: "media", value: "podcast"),
                URLQueryItem(name: "entity", value: "podcast"),
                URLQueryItem(name: "limit", value: "5")
            ]
        ) else {
            return nil
        }

        guard let (data, _) = try? await client.fetchData(from: url, accept: "application/json", timeout: 10),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = json["results"] as? [[String: Any]] else {
            return nil
        }

        let ranked = rankITunesResults(results, album: primary, artist: cleanArtist, title: primary)
        for item in ranked {
            if let art600 = item["artworkUrl600"] as? String, !art600.isEmpty {
                return art600
            }
            if let art100 = item["artworkUrl100"] as? String, !art100.isEmpty {
                return upgradeAppleArtworkURL(art100, to: "1200x1200bb.jpg")
            }
        }
        return nil
    }

    // MARK: - Apple Music / iTunes Search API

    public func searchAppleMusic(
        album: String,
        artist: String,
        title: String,
        isAudiobook: Bool = false,
        isPodcast: Bool = false,
        isVideo: Bool = false,
        videoKind: VideoKind? = nil
    ) async -> ArtworkSearchResult? {
        let normAlbum = normalizeTitle(cleanQuery(album))
        let normArtist = cleanQuery(artist)
        let normTitle = normalizeTitle(cleanQuery(title))

        if isPodcast {
            let primaryName = !normAlbum.isEmpty ? normAlbum : (!normTitle.isEmpty ? normTitle : normArtist)
            let query = !normArtist.isEmpty && normArtist != primaryName ? "\(primaryName) \(normArtist)" : primaryName
            if let result = await fetchAppleMusicArtwork(term: query, entity: "podcast", album: normAlbum, artist: normArtist, title: normTitle) {
                return result
            }
            if !primaryName.isEmpty && query != primaryName {
                return await fetchAppleMusicArtwork(term: primaryName, entity: "podcast", album: normAlbum, artist: normArtist, title: normTitle)
            }
            return nil
        }

        if isAudiobook {
            let primaryName = !normTitle.isEmpty ? normTitle : normAlbum
            let query = !normArtist.isEmpty ? "\(primaryName) \(normArtist)" : primaryName
            if let result = await fetchAppleMusicArtwork(term: query, entity: "audiobook", album: normAlbum, artist: normArtist, title: normTitle) {
                return result
            }
            if !primaryName.isEmpty && query != primaryName {
                if let result = await fetchAppleMusicArtwork(term: primaryName, entity: "audiobook", album: normAlbum, artist: normArtist, title: normTitle) {
                    return result
                }
            }
            if !normAlbum.isEmpty && normAlbum != primaryName {
                return await fetchAppleMusicArtwork(term: normAlbum, entity: "audiobook", album: normAlbum, artist: normArtist, title: normTitle)
            }
            return nil
        }

        if isVideo {
            let entity: String
            switch videoKind {
            case .movie: entity = "movie"
            case .tvShow: entity = "tvSeason"
            case .musicVideo: entity = "musicVideo"
            default: entity = "movie"
            }

            let primaryName = !normTitle.isEmpty ? normTitle : normAlbum
            let query = !normArtist.isEmpty ? "\(primaryName) \(normArtist)" : primaryName
            if let result = await fetchAppleMusicArtwork(term: query, entity: entity, album: normAlbum, artist: normArtist, title: normTitle) {
                return result
            }
            if !primaryName.isEmpty && query != primaryName {
                return await fetchAppleMusicArtwork(term: primaryName, entity: entity, album: normAlbum, artist: normArtist, title: normTitle)
            }
            return nil
        }

        if !normAlbum.isEmpty {
            let query = !normArtist.isEmpty ? "\(normArtist) \(normAlbum)" : normAlbum
            if let result = await fetchAppleMusicArtwork(term: query, entity: "album", album: normAlbum, artist: normArtist, title: normTitle) {
                return result
            }
        }

        if !normTitle.isEmpty {
            let query = !normArtist.isEmpty ? "\(normArtist) \(normTitle)" : normTitle
            if let result = await fetchAppleMusicArtwork(term: query, entity: "song", album: normAlbum, artist: normArtist, title: normTitle) {
                return result
            }
        }

        return nil
    }

    private func fetchAppleMusicArtwork(
        term: String,
        entity: String,
        album: String,
        artist: String,
        title: String
    ) async -> ArtworkSearchResult? {
        guard let url = NetworkClient.buildURL(
            base: "https://itunes.apple.com/search",
            queryItems: [
                URLQueryItem(name: "term", value: term),
                URLQueryItem(name: "entity", value: entity),
                URLQueryItem(name: "limit", value: "8")
            ]
        ) else {
            return nil
        }

        guard let (data, _) = try? await client.fetchData(from: url, accept: "application/json", timeout: 10),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = json["results"] as? [[String: Any]],
              !results.isEmpty else {
            return nil
        }

        let ranked = rankITunesResults(results, album: album, artist: artist, title: title)
        for item in ranked.prefix(3) {
            let preferredUrl = (item["artworkUrl600"] as? String) ?? (item["artworkUrl100"] as? String)
            if let rawArtUrl = preferredUrl,
               let result = await downloadHighResAppleMusicArtwork(rawUrl: rawArtUrl) {
                return result
            }
        }

        return nil
    }

    private func rankITunesResults(
        _ results: [[String: Any]],
        album: String,
        artist: String,
        title: String
    ) -> [[String: Any]] {
        let targetAlbum = album.lowercased()
        let targetArtist = artist.lowercased()
        let targetTitle = title.lowercased()

        return results.sorted { lhs, rhs in
            scoreITunesItem(lhs, album: targetAlbum, artist: targetArtist, title: targetTitle)
                > scoreITunesItem(rhs, album: targetAlbum, artist: targetArtist, title: targetTitle)
        }
    }

    private func scoreITunesItem(
        _ item: [String: Any],
        album: String,
        artist: String,
        title: String
    ) -> Int {
        var score = 0
        let itemArtist = (item["artistName"] as? String ?? "").lowercased()
        let itemAlbum = (item["collectionName"] as? String ?? "").lowercased()
        let itemTrack = (item["trackName"] as? String ?? "").lowercased()

        if !artist.isEmpty {
            if itemArtist == artist { score += 50 }
            else if itemArtist.contains(artist) || artist.contains(itemArtist) { score += 25 }
        }
        if !album.isEmpty {
            if itemAlbum == album { score += 50 }
            else if itemAlbum.contains(album) || album.contains(itemAlbum) { score += 25 }
        }
        if !title.isEmpty {
            if itemTrack == title { score += 40 }
            else if itemTrack.contains(title) || title.contains(itemTrack) { score += 20 }
        }
        if item["artworkUrl600"] != nil { score += 5 }
        return score
    }

    private func upgradeAppleArtworkURL(_ rawUrl: String, to resolution: String) -> String {
        rawUrl.replacingOccurrences(
            of: #"\d+x\d+bb\.(jpg|png)"#,
            with: resolution,
            options: .regularExpression
        )
    }

    private func downloadHighResAppleMusicArtwork(rawUrl: String) async -> ArtworkSearchResult? {
        let candidates = [
            upgradeAppleArtworkURL(rawUrl, to: "1400x1400bb.jpg"),
            upgradeAppleArtworkURL(rawUrl, to: "1200x1200bb.jpg"),
            upgradeAppleArtworkURL(rawUrl, to: "600x600bb.jpg"),
            rawUrl
        ]

        var tried = Set<String>()
        for candidate in candidates {
            guard tried.insert(candidate).inserted,
                  let downloadURL = URL(string: candidate) else { continue }

            if let (imgData, _) = try? await client.fetchData(from: downloadURL, timeout: 12),
               let result = makeResult(from: imgData, source: .appleMusic) {
                return result
            }
        }

        return nil
    }

    // MARK: - Deezer API (High-Res 1000x1000 Music Artwork)

    public func searchDeezer(
        album: String,
        artist: String,
        title: String
    ) async -> ArtworkSearchResult? {
        let normAlbum = normalizeTitle(cleanQuery(album))
        let normArtist = cleanQuery(artist)
        let normTitle = normalizeTitle(cleanQuery(title))

        var queries: [(endpoint: String, q: String)] = []
        if !normAlbum.isEmpty {
            let q = !normArtist.isEmpty ? "artist:\"\(normArtist)\" album:\"\(normAlbum)\"" : normAlbum
            queries.append(("https://api.deezer.com/search/album", q))
        }
        if !normTitle.isEmpty {
            let q = !normArtist.isEmpty ? "artist:\"\(normArtist)\" track:\"\(normTitle)\"" : normTitle
            queries.append(("https://api.deezer.com/search/track", q))
        }

        for query in queries {
            guard let url = NetworkClient.buildURL(
                base: query.endpoint,
                queryItems: [
                    URLQueryItem(name: "q", value: query.q),
                    URLQueryItem(name: "limit", value: "5")
                ]
            ) else { continue }

            guard let (data, _) = try? await client.fetchData(from: url, accept: "application/json", timeout: 8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let items = json["data"] as? [[String: Any]] else {
                continue
            }

            for item in items.prefix(3) {
                let coverURLString: String?
                if let direct = item["cover_xl"] as? String ?? item["cover_big"] as? String {
                    coverURLString = direct
                } else if let albumObj = item["album"] as? [String: Any] {
                    coverURLString = albumObj["cover_xl"] as? String ?? albumObj["cover_big"] as? String
                } else {
                    coverURLString = nil
                }

                if let coverURLString,
                   let coverURL = URL(string: coverURLString),
                   let (imgData, _) = try? await client.fetchData(from: coverURL, timeout: 10),
                   let result = makeResult(from: imgData, source: .deezer) {
                    return result
                }
            }
        }

        return nil
    }

    // MARK: - MusicBrainz & Cover Art Archive

    public func searchMusicBrainz(
        album: String,
        artist: String,
        title: String
    ) async -> ArtworkSearchResult? {
        let normAlbum = normalizeTitle(cleanQuery(album))
        let normArtist = cleanQuery(artist)
        let normTitle = normalizeTitle(cleanQuery(title))

        if !normAlbum.isEmpty {
            await mbLimiter.acquire()
            var luceneQuery = "release:\"\(sanitizeLucene(normAlbum))\""
            if !normArtist.isEmpty {
                luceneQuery += " AND artist:\"\(sanitizeLucene(normArtist))\""
            }

            let candidates = await queryMusicBrainzReleaseCandidates(query: luceneQuery)
            for candidate in candidates.prefix(2) {
                if let result = await fetchCoverArtArchiveImage(path: "release/\(candidate.releaseID)") {
                    return result
                }
                if let rgID = candidate.releaseGroupID,
                   let result = await fetchCoverArtArchiveImage(path: "release-group/\(rgID)") {
                    return result
                }
            }
        }

        if !normTitle.isEmpty {
            await mbLimiter.acquire()
            var luceneQuery = "recording:\"\(sanitizeLucene(normTitle))\""
            if !normArtist.isEmpty {
                luceneQuery += " AND artist:\"\(sanitizeLucene(normArtist))\""
            }

            if let mbid = await queryMusicBrainzRecordingMBID(query: luceneQuery) {
                if let result = await fetchCoverArtArchiveImage(path: "release/\(mbid)") {
                    return result
                }
            }
        }

        return nil
    }

    private func queryMusicBrainzReleaseCandidates(query: String) async -> [(releaseID: String, releaseGroupID: String?)] {
        guard let url = NetworkClient.buildURL(
            base: "https://musicbrainz.org/ws/2/release/",
            queryItems: [
                URLQueryItem(name: "query", value: query),
                URLQueryItem(name: "fmt", value: "json"),
                URLQueryItem(name: "limit", value: "5")
            ]
        ) else {
            return []
        }

        guard let (data, _) = try? await client.fetchData(from: url, accept: "application/json", timeout: 10),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let releases = json["releases"] as? [[String: Any]] else {
            return []
        }

        let filtered = releases.filter { ($0["score"] as? Int ?? 100) >= 70 }
        let sorted = filtered.sorted { lhs, rhs in
            let lFront = (lhs["cover-art-archive"] as? [String: Any])?["front"] as? Bool ?? false
            let rFront = (rhs["cover-art-archive"] as? [String: Any])?["front"] as? Bool ?? false
            if lFront != rFront { return lFront }
            return (lhs["score"] as? Int ?? 0) > (rhs["score"] as? Int ?? 0)
        }

        return sorted.compactMap { rel in
            guard let id = rel["id"] as? String else { return nil }
            let rgID = (rel["release-group"] as? [String: Any])?["id"] as? String
            return (id, rgID)
        }
    }

    private func queryMusicBrainzRecordingMBID(query: String) async -> String? {
        guard let url = NetworkClient.buildURL(
            base: "https://musicbrainz.org/ws/2/recording/",
            queryItems: [
                URLQueryItem(name: "query", value: query),
                URLQueryItem(name: "fmt", value: "json"),
                URLQueryItem(name: "limit", value: "3")
            ]
        ) else {
            return nil
        }

        guard let (data, _) = try? await client.fetchData(from: url, accept: "application/json", timeout: 10),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let recordings = json["recordings"] as? [[String: Any]] else {
            return nil
        }

        for rec in recordings where (rec["score"] as? Int ?? 100) >= 70 {
            if let releases = rec["releases"] as? [[String: Any]],
               let mbid = releases.first?["id"] as? String {
                return mbid
            }
        }

        return nil
    }

    private func fetchCoverArtArchiveImage(path: String) async -> ArtworkSearchResult? {
        for variant in ["front-1200", "front-500", "front"] {
            guard let url = URL(string: "https://coverartarchive.org/\(path)/\(variant)") else { continue }
            if let (imgData, _) = try? await client.fetchData(from: url, timeout: 12),
               let result = makeResult(from: imgData, source: .musicBrainz) {
                return result
            }
        }
        return nil
    }

    // MARK: - Utilities

    private func makeResult(from data: Data, source: ArtworkSource) -> ArtworkSearchResult? {
        guard let image = ImageProcessing.nsImage(from: data) else { return nil }
        let pixels = ImageProcessing.pixelDimensions(of: data)
        let resolution = pixels.map { CGSize(width: $0.width, height: $0.height) } ?? image.size
        return ArtworkSearchResult(
            image: image,
            source: source,
            resolution: resolution,
            data: data
        )
    }

    private func cleanQuery(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let placeholders: Set<String> = [
            "unknown artist", "unknown album", "artista desconhecido",
            "álbum desconhecido", "vários artistas", "various artists"
        ]
        return placeholders.contains(lower) ? "" : trimmed
    }

    public func normalizeTitle(_ text: String) -> String {
        var result = text
        let patterns = [
            #"\s*[\(\[](?:remaster(?:ed)?|deluxe(?:\s+edition)?|expanded(?:\s+edition)?|bonus\s+track(?:s)?|explicit|clean|single|ep|version|edition|anniversary|mono|stereo|\d{4}\s+remaster)[^\)\]]*[\)\]]"#,
            #"\s*[\(\[](?:feat\.?|ft\.?|featuring)\s+[^\)\]]+[\)\]]"#
        ]
        for pattern in patterns {
            result = result.replacingOccurrences(
                of: pattern,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func sanitizeLucene(_ str: String) -> String {
        let forbidden: Set<Character> = ["\\", "+", "-", "!", "(", ")", ":", "^", "[", "]", "\"", "{", "}", "~", "*", "?", "|", "&", ";", "/"]
        return String(str.map { forbidden.contains($0) ? " " : $0 })
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
