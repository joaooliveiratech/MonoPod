import Foundation

/// On-demand lyrics lookup powered by LRCLIB (free, open, zero-telemetry API).
public enum OnlineLyricsService {

    private struct LRCLibRecord: Decodable {
        let plainLyrics: String?
        let syncedLyrics: String?
    }

    public static func fetchLyrics(
        title: String,
        artist: String,
        album: String = "",
        durationSeconds: Int = 0
    ) async -> String? {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return nil }

        // 1. Exact lookup via /api/get when artist is present
        if !cleanArtist.isEmpty, let exact = await fetchExact(
            title: cleanTitle,
            artist: cleanArtist,
            album: album.trimmingCharacters(in: .whitespacesAndNewlines),
            durationSeconds: durationSeconds
        ) {
            return exact
        }

        // 2. Fallback search via /api/search
        return await fetchSearch(title: cleanTitle, artist: cleanArtist)
    }

    private static func fetchExact(
        title: String,
        artist: String,
        album: String,
        durationSeconds: Int
    ) async -> String? {
        var components = URLComponents(string: "https://lrclib.net/api/get")
        var items = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        if !album.isEmpty {
            items.append(URLQueryItem(name: "album_name", value: album))
        }
        if durationSeconds > 0 {
            items.append(URLQueryItem(name: "duration", value: "\(durationSeconds)"))
        }
        components?.queryItems = items
        guard let url = components?.url else { return nil }

        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("MonoPod/\(MonoPodVersion.appVersion) (https://github.com/joaooliveiratech/MonoPod)", forHTTPHeaderField: "User-Agent")

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              let record = try? JSONDecoder().decode(LRCLibRecord.self, from: data) else {
            return nil
        }

        return extractCleanLyrics(from: record)
    }

    private static func fetchSearch(title: String, artist: String) async -> String? {
        var components = URLComponents(string: "https://lrclib.net/api/search")
        var items = [URLQueryItem(name: "track_name", value: title)]
        if !artist.isEmpty {
            items.append(URLQueryItem(name: "artist_name", value: artist))
        }
        components?.queryItems = items
        guard let url = components?.url else { return nil }

        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("MonoPod/\(MonoPodVersion.appVersion) (https://github.com/joaooliveiratech/MonoPod)", forHTTPHeaderField: "User-Agent")

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              let records = try? JSONDecoder().decode([LRCLibRecord].self, from: data) else {
            return nil
        }

        for record in records {
            if let text = extractCleanLyrics(from: record) {
                return text
            }
        }
        return nil
    }

    public static func stripSyncedTimestamps(from synced: String) -> String {
        let pattern = #"^\s*\[\d{1,2}:\d{2}(?:\.\d{1,3})?\]\s*"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .anchorsMatchLines) else {
            return synced
        }
        let range = NSRange(synced.startIndex..., in: synced)
        return regex.stringByReplacingMatches(in: synced, options: [], range: range, withTemplate: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractCleanLyrics(from record: LRCLibRecord) -> String? {
        if let plain = record.plainLyrics?.trimmingCharacters(in: .whitespacesAndNewlines), !plain.isEmpty {
            return plain
        }
        if let synced = record.syncedLyrics?.trimmingCharacters(in: .whitespacesAndNewlines), !synced.isEmpty {
            let cleaned = stripSyncedTimestamps(from: synced)
            return cleaned.isEmpty ? nil : cleaned
        }
        return nil
    }
}
