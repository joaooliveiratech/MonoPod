import Foundation

public struct MetadataSuggestion: Sendable, Equatable {
    public let title: String
    public let artist: String
    public let album: String
    public let genre: String
    public let year: Int
    public let trackNumber: Int
    public let totalTracks: Int
    public let discNumber: Int
    public let totalDiscs: Int

    public init(
        title: String,
        artist: String,
        album: String,
        genre: String,
        year: Int,
        trackNumber: Int,
        totalTracks: Int,
        discNumber: Int,
        totalDiscs: Int
    ) {
        self.title = title
        self.artist = artist
        self.album = album
        self.genre = genre
        self.year = year
        self.trackNumber = trackNumber
        self.totalTracks = totalTracks
        self.discNumber = discNumber
        self.totalDiscs = totalDiscs
    }
}

/// On-demand metadata auto-tagging powered by the Apple iTunes Search API.
public enum MetadataLookupService {

    private struct SearchResponse: Decodable {
        let results: [Item]
    }

    private struct Item: Decodable {
        let trackName: String?
        let artistName: String?
        let collectionName: String?
        let primaryGenreName: String?
        let releaseDate: String?
        let trackNumber: Int?
        let trackCount: Int?
        let discNumber: Int?
        let discCount: Int?
    }

    public static func lookupTrack(title: String, artist: String, album: String = "") async -> MetadataSuggestion? {
        let terms = [artist, title]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        guard !terms.isEmpty else { return nil }

        var components = URLComponents(string: "https://itunes.apple.com/search")
        components?.queryItems = [
            URLQueryItem(name: "term", value: terms),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "5")
        ]
        guard let url = components?.url else { return nil }

        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("MonoPod/\(MonoPodVersion.appVersion)", forHTTPHeaderField: "User-Agent")

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              let decoded = try? JSONDecoder().decode(SearchResponse.self, from: data),
              !decoded.results.isEmpty else {
            return nil
        }

        let normAlbum = album.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let best = decoded.results.first { item in
            !normAlbum.isEmpty && (item.collectionName?.lowercased().contains(normAlbum) == true)
        } ?? decoded.results[0]

        let year: Int = {
            guard let releaseDate = best.releaseDate, releaseDate.count >= 4 else { return 0 }
            return Int(releaseDate.prefix(4)) ?? 0
        }()

        return MetadataSuggestion(
            title: best.trackName ?? title,
            artist: best.artistName ?? artist,
            album: best.collectionName ?? album,
            genre: best.primaryGenreName ?? "",
            year: year,
            trackNumber: best.trackNumber ?? 0,
            totalTracks: best.trackCount ?? 0,
            discNumber: best.discNumber ?? 1,
            totalDiscs: best.discCount ?? 1
        )
    }
}
