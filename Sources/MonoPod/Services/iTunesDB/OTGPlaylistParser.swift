import Foundation

public struct OTGPlaylistFile: Sendable, Equatable {
    public let fileURL: URL
    public let trackIndices: [Int]

    public init(fileURL: URL, trackIndices: [Int]) {
        self.fileURL = fileURL
        self.trackIndices = trackIndices
    }
}

public enum OTGPlaylistParser {
    private static let minimumEntryLength = 4

    /// Parses raw `mhpo` On-The-Go playlist binary data into 0-based track indices.
    public static func parse(data: Data) -> [Int] {
        let reader = BinaryReader(data: data)

        guard let magic = try? reader.readFourCC(), magic == "mhpo",
              let headerLength = try? reader.readUInt32(),
              let entryLength = try? reader.readUInt32(),
              let entryCount = try? reader.readUInt32(),
              Int(headerLength) >= 16,
              Int(entryLength) >= minimumEntryLength,
              Int(headerLength) <= data.count else {
            return []
        }

        reader.seek(to: Int(headerLength))
        let stride = Int(entryLength)
        let readableCount = min(Int(entryCount), reader.remainingBytes / stride)

        var indices: [Int] = []
        indices.reserveCapacity(readableCount)
        for _ in 0..<readableCount {
            let entryStart = reader.offset
            guard let rawIndex = try? reader.readUInt32() else { break }
            indices.append(Int(rawIndex))
            reader.seek(to: entryStart + stride)
        }
        return indices
    }

    public static func parseFile(at url: URL) -> [Int] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return parse(data: data)
    }

    /// Scans `iPod_Control/iTunes/` for `OTGPlaylistInfo*` files and parses any non-empty On-The-Go playlists.
    public static func discoverOTGPlaylists(mountPath: URL) -> [OTGPlaylistFile] {
        let itunesDir = mountPath
            .appendingPathComponent("iPod_Control", isDirectory: true)
            .appendingPathComponent("iTunes", isDirectory: true)

        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: itunesDir,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        let candidates = urls
            .filter { $0.lastPathComponent.hasPrefix("OTGPlaylistInfo") }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }

        var results: [OTGPlaylistFile] = []
        for url in candidates {
            let indices = parseFile(at: url)
            if !indices.isEmpty {
                results.append(OTGPlaylistFile(fileURL: url, trackIndices: indices))
            }
        }
        return results
    }
}
