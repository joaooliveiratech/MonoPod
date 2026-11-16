import AppKit
import Foundation

public enum ArtworkSource: String, Sendable, CaseIterable {
    case appleMusic = "Apple Music"
    case musicBrainz = "MusicBrainz"

    public var iconName: String {
        switch self {
        case .appleMusic: return "apple.logo"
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

public final class ArtworkSearchService: @unchecked Sendable {
    public static let shared = ArtworkSearchService()

    private let session: URLSession
    private let queue = DispatchQueue(label: "org.monopod.artworksearch", qos: .userInitiated)
    private var lastMusicBrainzTime: Date = .distantPast

    public init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 10.0
        config.timeoutIntervalForResource = 15.0
        self.session = URLSession(configuration: config)
    }

    private var userAgent: String {
        "MonoPod/\(MonoPodVersion.current) ( https://github.com/joaooliveiratech/MonoPod; contact@monopod.app )"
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

        // 1. Apple Music / iTunes Store (domain-isolated search)
        if let result = await searchAppleMusic(
            album: cleanAlbum,
            artist: cleanArtist,
            title: cleanTitle,
            isAudiobook: isAudiobook,
            isPodcast: isPodcast,
            isVideo: isVideo,
            videoKind: videoKind
        ) {
            return result
        }

        // 2. MusicBrainz + Cover Art Archive (STRICTLY for Music - never audiobooks or videos)
        if !isAudiobook && !isPodcast && !isVideo {
            if let result = await searchMusicBrainz(album: cleanAlbum, artist: cleanArtist, title: cleanTitle) {
                return result
            }
        }

        return nil
    }

    // MARK: - Apple Music (iTunes Search API)

    public func searchAppleMusic(
        album: String,
        artist: String,
        title: String,
        isAudiobook: Bool = false,
        isPodcast: Bool = false,
        isVideo: Bool = false,
        videoKind: VideoKind? = nil
    ) async -> ArtworkSearchResult? {
        // For podcasts: search Apple Podcasts database exclusively
        if isPodcast {
            let primaryName = !cleanQuery(album).isEmpty ? album : (!cleanQuery(title).isEmpty ? title : artist)
            let query = !cleanQuery(artist).isEmpty && artist != primaryName ? "\(primaryName) \(artist)" : primaryName
            if let result = await fetchAppleMusicArtwork(term: query, entity: "podcast") {
                return result
            }
            if !cleanQuery(primaryName).isEmpty {
                if let result = await fetchAppleMusicArtwork(term: primaryName, entity: "podcast") {
                    return result
                }
            }
            return nil
        }

        // For audiobooks: search Apple Audiobook database exclusively
        if isAudiobook {
            let primaryName = !cleanQuery(title).isEmpty ? title : album
            let query = !cleanQuery(artist).isEmpty ? "\(primaryName) \(artist)" : primaryName
            if let result = await fetchAppleMusicArtwork(term: query, entity: "audiobook") {
                return result
            }
            if !cleanQuery(primaryName).isEmpty {
                if let result = await fetchAppleMusicArtwork(term: primaryName, entity: "audiobook") {
                    return result
                }
            }
            if !cleanQuery(album).isEmpty && album != primaryName {
                if let result = await fetchAppleMusicArtwork(term: album, entity: "audiobook") {
                    return result
                }
            }
            return nil // STRICT: do not fall back to music tracks/albums for audiobooks
        }

        // For videos: search Apple Video database exclusively
        if isVideo {
            let entity: String
            switch videoKind {
            case .movie: entity = "movie"
            case .tvShow: entity = "tvSeason"
            case .musicVideo: entity = "musicVideo"
            default: entity = "movie"
            }

            let primaryName = !cleanQuery(title).isEmpty ? title : album
            let query = !cleanQuery(artist).isEmpty ? "\(primaryName) \(artist)" : primaryName
            if let result = await fetchAppleMusicArtwork(term: query, entity: entity) {
                return result
            }
            if !cleanQuery(primaryName).isEmpty {
                if let result = await fetchAppleMusicArtwork(term: primaryName, entity: entity) {
                    return result
                }
            }
            return nil // STRICT: do not fall back to music tracks/albums for videos
        }

        // For music: search Apple Music albums and songs
        if !cleanQuery(album).isEmpty {
            let query = !cleanQuery(artist).isEmpty ? "\(artist) \(album)" : album
            if let result = await fetchAppleMusicArtwork(term: query, entity: "album") {
                return result
            }
        }

        if !cleanQuery(title).isEmpty {
            let query = !cleanQuery(artist).isEmpty ? "\(artist) \(title)" : title
            if let result = await fetchAppleMusicArtwork(term: query, entity: "song") {
                return result
            }
        }

        return nil
    }

    private func fetchAppleMusicArtwork(term: String, entity: String) async -> ArtworkSearchResult? {
        guard let encoded = term.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://itunes.apple.com/search?term=\(encoded)&entity=\(entity)&limit=5") else {
            return nil
        }

        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = json["results"] as? [[String: Any]] else {
            return nil
        }

        for item in results {
            if let rawArtUrl = item["artworkUrl100"] as? String {
                if let result = await downloadHighResAppleMusicArtwork(rawUrl: rawArtUrl) {
                    return result
                }
            }
        }

        return nil
    }

    private func downloadHighResAppleMusicArtwork(rawUrl: String) async -> ArtworkSearchResult? {
        // High-res variants to attempt: 1400x1400, 1200x1200, 600x600, raw
        let resolutions = ["1400x1400bb.jpg", "1200x1200bb.jpg", "600x600bb.jpg"]

        for res in resolutions {
            let highResUrlString = rawUrl.replacingOccurrences(of: "100x100bb.jpg", with: res)
            guard let downloadURL = URL(string: highResUrlString) else { continue }

            var imgRequest = URLRequest(url: downloadURL)
            imgRequest.setValue(userAgent, forHTTPHeaderField: "User-Agent")

            if let (imgData, imgResponse) = try? await session.data(for: imgRequest),
               let httpImg = imgResponse as? HTTPURLResponse, httpImg.statusCode == 200,
               let img = NSImage(data: imgData) {
                let size = img.size
                return ArtworkSearchResult(
                    image: img,
                    source: .appleMusic,
                    resolution: size,
                    data: imgData
                )
            }
        }

        // Fallback to original url
        guard let origURL = URL(string: rawUrl) else { return nil }
        var origRequest = URLRequest(url: origURL)
        origRequest.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        if let (imgData, imgResponse) = try? await session.data(for: origRequest),
           let httpImg = imgResponse as? HTTPURLResponse, httpImg.statusCode == 200,
           let img = NSImage(data: imgData) {
            return ArtworkSearchResult(
                image: img,
                source: .appleMusic,
                resolution: img.size,
                data: imgData
            )
        }

        return nil
    }

    // MARK: - MusicBrainz & Cover Art Archive

    public func searchMusicBrainz(
        album: String,
        artist: String,
        title: String
    ) async -> ArtworkSearchResult? {
        // Rate limiting: wait at least 1.0s between MusicBrainz requests
        await waitForMusicBrainzRateLimit()

        // 1. Release search (album + artist)
        if !cleanQuery(album).isEmpty {
            var luceneQuery = "release:\"\(sanitizeLucene(album))\""
            if !cleanQuery(artist).isEmpty {
                luceneQuery += " AND artist:\"\(sanitizeLucene(artist))\""
            }

            if let mbid = await queryMusicBrainzReleaseMBID(query: luceneQuery) {
                if let result = await fetchCoverArtArchiveImage(mbid: mbid) {
                    return result
                }
            }
        }

        // 2. Recording fallback (track + artist)
        if !cleanQuery(title).isEmpty {
            await waitForMusicBrainzRateLimit()
            var luceneQuery = "recording:\"\(sanitizeLucene(title))\""
            if !cleanQuery(artist).isEmpty {
                luceneQuery += " AND artist:\"\(sanitizeLucene(artist))\""
            }

            if let mbid = await queryMusicBrainzRecordingMBID(query: luceneQuery) {
                if let result = await fetchCoverArtArchiveImage(mbid: mbid) {
                    return result
                }
            }
        }

        return nil
    }

    private func waitForMusicBrainzRateLimit() async {
        let elapsed = Date().timeIntervalSince(lastMusicBrainzTime)
        if elapsed < 1.0 {
            let waitTime = UInt64((1.0 - elapsed) * 1_000_000_000)
            try? await Task.sleep(nanoseconds: waitTime)
        }
        lastMusicBrainzTime = Date()
    }

    private func queryMusicBrainzReleaseMBID(query: String) async -> String? {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://musicbrainz.org/ws/2/release/?query=\(encoded)&fmt=json&limit=5") else {
            return nil
        }

        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let releases = json["releases"] as? [[String: Any]] else {
            return nil
        }

        // Prioritize releases that report front artwork
        for rel in releases {
            if let caa = rel["cover-art-archive"] as? [String: Any],
               let hasFront = caa["front"] as? Bool, hasFront,
               let mbid = rel["id"] as? String {
                return mbid
            }
        }

        // Fallback to first release id
        return releases.first?["id"] as? String
    }

    private func queryMusicBrainzRecordingMBID(query: String) async -> String? {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://musicbrainz.org/ws/2/recording/?query=\(encoded)&fmt=json&limit=3") else {
            return nil
        }

        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let recordings = json["recordings"] as? [[String: Any]] else {
            return nil
        }

        for rec in recordings {
            if let releases = rec["releases"] as? [[String: Any]] {
                for rel in releases {
                    if let mbid = rel["id"] as? String {
                        return mbid
                    }
                }
            }
        }

        return nil
    }

    private func fetchCoverArtArchiveImage(mbid: String) async -> ArtworkSearchResult? {
        // Try front-1200, front-500, front
        let variants = ["front-1200", "front-500", "front"]

        for v in variants {
            guard let url = URL(string: "https://coverartarchive.org/release/\(mbid)/\(v)") else { continue }
            var request = URLRequest(url: url)
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")

            if let (imgData, imgResponse) = try? await session.data(for: request),
               let http = imgResponse as? HTTPURLResponse, http.statusCode == 200,
               let img = NSImage(data: imgData) {
                return ArtworkSearchResult(
                    image: img,
                    source: .musicBrainz,
                    resolution: img.size,
                    data: imgData
                )
            }
        }

        return nil
    }

    // MARK: - Utilities

    private func cleanQuery(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        if lower == "unknown artist" || lower == "unknown album" ||
           lower == "artista desconhecido" || lower == "álbum desconhecido" ||
           lower == "vários artistas" || lower == "various artists" {
            return ""
        }
        return trimmed
    }

    private func sanitizeLucene(_ str: String) -> String {
        let forbidden: Set<Character> = ["\\", "+", "-", "!", "(", ")", ":", "^", "[", "]", "\"", "{", "}", "~", "*", "?", "|", "&", ";", "/"]
        return String(str.map { forbidden.contains($0) ? " " : $0 })
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
