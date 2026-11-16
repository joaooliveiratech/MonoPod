import Foundation

public final class SmartPlaylistService: @unchecked Sendable {
    private let fileName = "MonoPod_SmartPlaylists.json"

    public struct StoragePayload: Codable, Sendable {
        public var version: Int
        public var definitions: [SmartPlaylistDefinition]

        public init(version: Int = 1, definitions: [SmartPlaylistDefinition]) {
            self.version = version
            self.definitions = definitions
        }
    }

    public init() {}

    private func fileURL(mountPath: URL) -> URL {
        mountPath.appendingPathComponent("iPod_Control/iTunes/\(fileName)")
    }

    public func loadDefinitions(from mountPath: URL?) -> [UInt32: SmartPlaylistDefinition] {
        guard let mountPath else { return [:] }
        let url = fileURL(mountPath: mountPath)
        guard let data = try? Data(contentsOf: url) else { return [:] }
        guard let payload = try? JSONDecoder().decode(StoragePayload.self, from: data) else { return [:] }
        return Dictionary(uniqueKeysWithValues: payload.definitions.map { ($0.id, $0) })
    }

    public func saveDefinitions(_ definitions: [SmartPlaylistDefinition], to mountPath: URL?) {
        guard let mountPath else { return }
        let url = fileURL(mountPath: mountPath)
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let payload = StoragePayload(definitions: definitions)
        guard let data = try? JSONEncoder().encode(payload) else { return }
        try? data.write(to: url, options: .atomic)
    }

    /// Evaluates all smart playlists in the library and updates their trackIDs.
    public func updateAllSmartPlaylists(in library: inout iPodLibrary, definitions: inout [UInt32: SmartPlaylistDefinition]) {
        for idx in 0..<library.playlists.count {
            let playlist = library.playlists[idx]
            guard playlist.isSmart || definitions[playlist.id] != nil else { continue }
            var def = definitions[playlist.id]
            if def == nil {
                def = inferDefinition(for: playlist)
                if let def {
                    definitions[playlist.id] = def
                }
            }
            if let def {
                let matchingIDs = def.evaluate(against: library.tracks)
                library.playlists[idx].trackIDs = matchingIDs
                library.playlists[idx].isSmart = true
                library.playlists[idx].smartDefinition = def
            }
        }
    }

    /// Infer preset or definition from existing playlist if not found in JSON.
    public func inferDefinition(for playlist: iPodPlaylist) -> SmartPlaylistDefinition? {
        let nameLower = playlist.name.lowercased()
        if nameLower.contains("recent") || nameLower.contains("adicionad") {
            return .recentlyAdded(id: playlist.id)
        } else if nameLower.contains("top") || nameLower.contains("mais tocad") || nameLower.contains("most played") {
            return .mostPlayed(id: playlist.id)
        } else if nameLower.contains("star") || nameLower.contains("estrela") || nameLower.contains("favorit") {
            return .fiveStars(id: playlist.id)
        } else if nameLower.contains("80") || nameLower.contains("90") || nameLower.contains("flashback") {
            return .eightiesNineties(id: playlist.id)
        }
        return nil
    }
}
