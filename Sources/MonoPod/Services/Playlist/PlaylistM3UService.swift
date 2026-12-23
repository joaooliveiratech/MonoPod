import Foundation

public struct M3UEntry: Sendable, Equatable {
    public let title: String
    public let artist: String
    public let durationSeconds: Int
    public let rawPath: String

    public init(title: String, artist: String, durationSeconds: Int, rawPath: String) {
        self.title = title
        self.artist = artist
        self.durationSeconds = durationSeconds
        self.rawPath = rawPath
    }
}

public enum PlaylistM3UService {

    /// Exports an iPod playlist to a standard UTF-8 `.m3u8` file.
    public static func exportM3U8(
        playlist: iPodPlaylist,
        tracks: [iPodTrack],
        to destinationURL: URL
    ) throws {
        let trackByID = Dictionary(uniqueKeysWithValues: tracks.map { ($0.id, $0) })
        var lines: [String] = ["#EXTM3U", "#PLAYLIST:\(playlist.name)"]

        for id in playlist.trackIDs {
            guard let track = trackByID[id] else { continue }
            let durationSec = max(0, track.durationMs / 1000)
            let artist = track.artist.isEmpty ? "Unknown Artist" : track.artist
            let title = track.title.isEmpty ? "Unknown Title" : track.title
            lines.append("#EXTINF:\(durationSec),\(artist) - \(title)")
            let cleanPath = track.ipodPath
                .trimmingCharacters(in: CharacterSet(charactersIn: ":"))
                .replacingOccurrences(of: ":", with: "/")
            lines.append(cleanPath.isEmpty ? "\(artist) - \(title).\(track.fileFormat)" : cleanPath)
        }

        let content = lines.joined(separator: "\n") + "\n"
        try content.write(to: destinationURL, atomically: true, encoding: .utf8)
    }

    /// Parses `.m3u` or `.m3u8` playlist files into structured entries.
    public static func parseM3U(from url: URL) throws -> (name: String, entries: [M3UEntry]) {
        let data = try Data(contentsOf: url)
        let text = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1)
            ?? ""

        var playlistName = url.deletingPathExtension().lastPathComponent
        var entries: [M3UEntry] = []

        var pendingArtist = ""
        var pendingTitle = ""
        var pendingDuration = -1

        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }

            if line.hasPrefix("#PLAYLIST:") {
                let parsedName = String(line.dropFirst("#PLAYLIST:".count)).trimmingCharacters(in: .whitespaces)
                if !parsedName.isEmpty { playlistName = parsedName }
                continue
            }

            if line.hasPrefix("#EXTINF:") {
                let payload = String(line.dropFirst("#EXTINF:".count))
                if let commaIdx = payload.firstIndex(of: ",") {
                    pendingDuration = Int(payload[..<commaIdx].trimmingCharacters(in: .whitespaces)) ?? -1
                    let display = String(payload[payload.index(after: commaIdx)...]).trimmingCharacters(in: .whitespaces)
                    if let dashRange = display.range(of: " - ") {
                        pendingArtist = String(display[..<dashRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                        pendingTitle = String(display[dashRange.upperBound...]).trimmingCharacters(in: .whitespaces)
                    } else {
                        pendingArtist = ""
                        pendingTitle = display
                    }
                }
                continue
            }

            if line.hasPrefix("#") { continue }

            let fileStem = URL(fileURLWithPath: line).deletingPathExtension().lastPathComponent
            let title = pendingTitle.isEmpty ? fileStem : pendingTitle
            entries.append(M3UEntry(
                title: title,
                artist: pendingArtist,
                durationSeconds: pendingDuration,
                rawPath: line
            ))
            pendingArtist = ""
            pendingTitle = ""
            pendingDuration = -1
        }

        return (playlistName, entries)
    }

    /// Matches parsed M3U entries against tracks currently on the iPod.
    public static func matchEntries(
        _ entries: [M3UEntry],
        against tracks: [iPodTrack]
    ) -> (matchedIDs: [UInt32], unmatchedCount: Int) {
        var byTitleArtist: [String: UInt32] = [:]
        var byTitle: [String: UInt32] = [:]
        var byIpodPath: [String: UInt32] = [:]

        for track in tracks {
            let t = normalize(track.title)
            let a = normalize(track.artist)
            if !t.isEmpty {
                byTitle[t] = byTitle[t] ?? track.id
                byTitleArtist["\(t)|\(a)"] = byTitleArtist["\(t)|\(a)"] ?? track.id
            }
            let normalizedPath = track.ipodPath
                .trimmingCharacters(in: CharacterSet(charactersIn: ":"))
                .replacingOccurrences(of: ":", with: "/")
                .lowercased()
            if !normalizedPath.isEmpty {
                byIpodPath[normalizedPath] = track.id
            }
        }

        var matchedIDs: [UInt32] = []
        var seen = Set<UInt32>()
        var unmatchedCount = 0

        for entry in entries {
            let cleanRaw = entry.rawPath.replacingOccurrences(of: "\\", with: "/").lowercased()
            let t = normalize(entry.title)
            let a = normalize(entry.artist)
            let stem = normalize(URL(fileURLWithPath: entry.rawPath).deletingPathExtension().lastPathComponent)

            let foundID = byIpodPath[cleanRaw]
                ?? byTitleArtist["\(t)|\(a)"]
                ?? byTitle[t]
                ?? byTitle[stem]

            if let id = foundID {
                if seen.insert(id).inserted {
                    matchedIDs.append(id)
                }
            } else {
                unmatchedCount += 1
            }
        }

        return (matchedIDs, unmatchedCount)
    }

    private static func normalize(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
    }
}
