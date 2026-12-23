import Foundation

public struct FolderSyncPlan: Sendable {
    public let folderURL: URL
    public let totalLocalFiles: Int
    public let filesToAdd: [URL]
    public let alreadySyncedCount: Int
    public let extraTracksOnDevice: [iPodTrack]

    public init(
        folderURL: URL,
        totalLocalFiles: Int,
        filesToAdd: [URL],
        alreadySyncedCount: Int,
        extraTracksOnDevice: [iPodTrack]
    ) {
        self.folderURL = folderURL
        self.totalLocalFiles = totalLocalFiles
        self.filesToAdd = filesToAdd
        self.alreadySyncedCount = alreadySyncedCount
        self.extraTracksOnDevice = extraTracksOnDevice
    }
}

public enum FolderSyncService {

    /// Recursively scans a local Mac folder and computes a non-destructive diff against the iPod's audio library.
    public static func computeSyncPlan(
        folderURL: URL,
        existingTracks: [iPodTrack]
    ) async -> FolderSyncPlan {
        let audioTracks = existingTracks.filter { !$0.isVideo && !$0.isPodcast }
        let localFiles = collectAudioFiles(in: folderURL)

        var matchedTrackIDs = Set<UInt32>()
        var filesToAdd: [URL] = []
        var alreadySyncedCount = 0

        // Build fast lookup indices from existing iPod tracks
        var trackIDsByTitleArtist: [String: [UInt32]] = [:]
        var trackIDsByTitle: [String: [UInt32]] = [:]
        for track in audioTracks {
            let normTitle = normalize(track.title)
            let normArtist = normalize(track.artist)
            if !normTitle.isEmpty {
                trackIDsByTitle[normTitle, default: []].append(track.id)
                trackIDsByTitleArtist["\(normTitle)|\(normArtist)", default: []].append(track.id)
            }
        }

        for fileURL in localFiles {
            if Task.isCancelled { break }
            let stem = normalize(fileURL.deletingPathExtension().lastPathComponent)

            if let meta = try? await MetadataExtractor.extract(from: fileURL) {
                let normTitle = normalize(meta.title)
                let normArtist = normalize(meta.artist)
                if let ids = trackIDsByTitleArtist["\(normTitle)|\(normArtist)"], !ids.isEmpty {
                    matchedTrackIDs.formUnion(ids)
                    alreadySyncedCount += 1
                    continue
                }
                if !normTitle.isEmpty, normArtist.isEmpty, let ids = trackIDsByTitle[normTitle], !ids.isEmpty {
                    matchedTrackIDs.formUnion(ids)
                    alreadySyncedCount += 1
                    continue
                }
                if TrackImporter.isDuplicate(meta: meta, fileURL: fileURL, existingTracks: audioTracks) {
                    if let ids = trackIDsByTitle[normTitle] ?? trackIDsByTitle[stem] {
                        matchedTrackIDs.formUnion(ids)
                    }
                    alreadySyncedCount += 1
                    continue
                }
            } else if let ids = trackIDsByTitle[stem], !ids.isEmpty {
                matchedTrackIDs.formUnion(ids)
                alreadySyncedCount += 1
                continue
            }

            filesToAdd.append(fileURL)
        }

        let extraTracks = audioTracks.filter { !matchedTrackIDs.contains($0.id) }

        return FolderSyncPlan(
            folderURL: folderURL,
            totalLocalFiles: localFiles.count,
            filesToAdd: filesToAdd,
            alreadySyncedCount: alreadySyncedCount,
            extraTracksOnDevice: extraTracks
        )
    }

    public static func collectAudioFiles(in folderURL: URL) -> [URL] {
        let fm = FileManager.default
        let supported = TrackImporter.supportedAudioExtensions.subtracting(["cue"])
        guard let enumerator = fm.enumerator(
            at: folderURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isHiddenKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return []
        }

        var results: [URL] = []
        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey]),
                  values.isRegularFile == true else { continue }
            let ext = url.pathExtension.lowercased()
            if supported.contains(ext) {
                results.append(url)
            }
        }
        return results.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    private static func normalize(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
    }
}
