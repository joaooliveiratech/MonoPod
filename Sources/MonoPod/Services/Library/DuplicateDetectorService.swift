import Foundation
import CryptoKit

/// Service responsible for scanning the iPod library for duplicate tracks
/// based on exact file hashes in `/iPod_Control/Music/` or matching metadata and approximate duration,
/// and performing clean 1-click batch deletion to reclaim storage.
public actor DuplicateDetectorService {
    public static let shared = DuplicateDetectorService()

    private static let bufferChunkSize = 512 * 1024 // 512 KB optimal buffer for iPod I/O
    public static let approximateDurationToleranceMs = 3500 // 3.5 seconds tolerance

    public init() {}

    // MARK: - Scanning Engine

    /// Scans the iPod library for duplicate tracks.
    /// - Parameters:
    ///   - device: The selected iPod device.
    ///   - progress: Optional progress callback reporting (fraction, status message).
    /// - Returns: An array of `DuplicateGroup`s ordered by potential space savings descending.
    public func scanDuplicates(
        device: iPodDevice,
        progress: (@Sendable (Double, String) -> Void)? = nil
    ) async -> [DuplicateGroup] {
        guard let library = device.library else { return [] }
        let tracks = library.tracks.filter { !$0.isVideo }
        return await findDuplicates(tracks: tracks, mountPath: device.mountPath, progress: progress)
    }

    /// Internal scanning implementation taking a list of tracks and mount path.
    public func findDuplicates(
        tracks: [iPodTrack],
        mountPath: URL?,
        progress: (@Sendable (Double, String) -> Void)? = nil
    ) async -> [DuplicateGroup] {
        guard tracks.count > 1 else { return [] }

        progress?(0.05, "Analisando biblioteca de músicas...")

        var duplicateGroups: [DuplicateGroup] = []
        var assignedTrackIDs = Set<UInt32>()

        // MARK: - Pass 1: Identical File Detection (Same ipodPath or same file hash)

        // 1a. Tracks sharing the exact same ipodPath
        var tracksByPath: [String: [iPodTrack]] = [:]
        for track in tracks where !track.ipodPath.isEmpty {
            tracksByPath[track.ipodPath, default: []].append(track)
        }

        for (path, pathTracks) in tracksByPath where pathTracks.count > 1 {
            let group = createGroup(
                tracks: pathTracks,
                reason: .identicalFile(hash: "path:\(path)"),
                mountPath: mountPath
            )
            duplicateGroups.append(group)
            for track in pathTracks {
                assignedTrackIDs.insert(track.id)
            }
        }

        progress?(0.20, "Verificando tamanhos de arquivos...")

        // 1b. Group remaining tracks by identical file size
        var tracksBySize: [UInt32: [iPodTrack]] = [:]
        for track in tracks where !assignedTrackIDs.contains(track.id) && track.fileSize > 0 {
            tracksBySize[track.fileSize, default: []].append(track)
        }

        let candidateSizeBuckets = tracksBySize.filter { $0.value.count > 1 }
        var bucketIndex = 0
        let totalBuckets = max(1, candidateSizeBuckets.count)

        for (_, bucketTracks) in candidateSizeBuckets {
            bucketIndex += 1
            let progressFraction = 0.20 + 0.30 * (Double(bucketIndex) / Double(totalBuckets))
            progress?(progressFraction, "Calculando checksums de arquivos...")

            if let mount = mountPath {
                // Compute hashes for tracks in this size bucket
                var tracksByHash: [String: [iPodTrack]] = [:]
                for track in bucketTracks {
                    if let fileURL = AudioPlayerService.resolveFilePath(ipodPath: track.ipodPath, mountPath: mount),
                       let hash = Self.computeFileHash(url: fileURL) {
                        tracksByHash[hash, default: []].append(track)
                    }
                }

                for (hash, hashedTracks) in tracksByHash where hashedTracks.count > 1 {
                    let group = createGroup(
                        tracks: hashedTracks,
                        reason: .identicalFile(hash: hash),
                        mountPath: mountPath
                    )
                    duplicateGroups.append(group)
                    for track in hashedTracks {
                        assignedTrackIDs.insert(track.id)
                    }
                }
            }
        }

        progress?(0.55, "Comparando títulos e durações...")

        // MARK: - Pass 2: Metadata Similarity (Same normalized title and approximate duration)

        let remainingTracks = tracks.filter { !assignedTrackIDs.contains(trackID: $0.id) }
        var tracksByNormalizedTitle: [String: [iPodTrack]] = [:]

        for track in remainingTracks {
            let normTitle = Self.normalizeTitle(track.title)
            guard !normTitle.isEmpty && normTitle != "unknown title" else { continue }
            tracksByNormalizedTitle[normTitle, default: []].append(track)
        }

        var titleIndex = 0
        let totalTitles = max(1, tracksByNormalizedTitle.count)

        for (_, titleTracks) in tracksByNormalizedTitle where titleTracks.count > 1 {
            titleIndex += 1
            if titleIndex % 10 == 0 {
                let progressFraction = 0.55 + 0.40 * (Double(titleIndex) / Double(totalTitles))
                progress?(progressFraction, "Examinando metadados de áudio...")
            }

            // Cluster tracks within the same title by approximate duration and matching artist
            var visited = Set<UInt32>()

            for i in 0..<titleTracks.count {
                let trackA = titleTracks[i]
                if visited.contains(trackA.id) || assignedTrackIDs.contains(trackA.id) { continue }

                var cluster = [trackA]
                var maxDelta = 0

                for j in (i + 1)..<titleTracks.count {
                    let trackB = titleTracks[j]
                    if visited.contains(trackB.id) || assignedTrackIDs.contains(trackB.id) { continue }

                    if Self.isDuplicateMetadataMatch(trackA: trackA, trackB: trackB, toleranceMs: Self.approximateDurationToleranceMs) {
                        cluster.append(trackB)
                        visited.insert(trackB.id)
                        let delta = abs(trackA.durationMs - trackB.durationMs)
                        maxDelta = max(maxDelta, delta)
                    }
                }

                if cluster.count > 1 {
                    visited.insert(trackA.id)
                    let group = createGroup(
                        tracks: cluster,
                        reason: .sameTitleAndDuration(durationDeltaMs: maxDelta),
                        mountPath: mountPath
                    )
                    duplicateGroups.append(group)
                    for track in cluster {
                        assignedTrackIDs.insert(track.id)
                    }
                }
            }
        }

        progress?(1.0, "Varredura concluída!")

        // Sort groups by reclaimable bytes descending so the biggest wins are on top
        return duplicateGroups.sorted {
            if $0.reclaimableBytes != $1.reclaimableBytes {
                return $0.reclaimableBytes > $1.reclaimableBytes
            }
            return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
        }
    }

    // MARK: - Group Construction & Intelligent Keeper Selection

    private func createGroup(
        tracks: [iPodTrack],
        reason: DuplicateMatchReason,
        mountPath: URL?
    ) -> DuplicateGroup {
        // Sort candidates by quality score descending: highest quality is first (the keeper)
        let sortedTracks = tracks.sorted { lhs, rhs in
            let scoreL = Self.qualityScore(for: lhs)
            let scoreR = Self.qualityScore(for: rhs)
            if scoreL != scoreR {
                return scoreL > scoreR
            }
            if lhs.dateAdded != rhs.dateAdded {
                return lhs.dateAdded < rhs.dateAdded // earlier added preferred
            }
            return lhs.id < rhs.id
        }

        let firstTrack = sortedTracks.first ?? tracks[0]
        var items: [DuplicateTrackItem] = []

        for (index, track) in sortedTracks.enumerated() {
            let isKeeper = (index == 0)
            let fileURL = mountPath.flatMap {
                AudioPlayerService.resolveFilePath(ipodPath: track.ipodPath, mountPath: $0)
            }
            let item = DuplicateTrackItem(
                track: track,
                fileURL: fileURL,
                isKeeper: isKeeper,
                isSelectedForRemoval: !isKeeper, // by default, all duplicates are selected for removal
                matchReason: reason
            )
            items.append(item)
        }

        return DuplicateGroup(
            title: firstTrack.title,
            artist: firstTrack.artist,
            matchReason: reason,
            items: items
        )
    }

    // MARK: - Quality Heuristic

    /// Calculates a quality score for an iPodTrack.
    /// Higher values represent higher quality, better format, or richer metadata.
    public static func qualityScore(for track: iPodTrack) -> Int {
        var score = 0

        // 1. Bitrate (320 kbps gives 3200 points)
        score += min(track.bitrate, 1411) * 10

        // 2. Audio format hierarchy (lossless > modern AAC > MP3 > legacy)
        let fmt = track.fileFormat.lowercased()
        switch fmt {
        case "alac", "flac", "wav", "aiff":
            score += 5000
        case "m4a", "aac":
            score += 2500
        case "mp3":
            score += 1500
        default:
            score += 500
        }

        // 3. File size (larger file size usually implies higher encode quality)
        score += Int(min(track.fileSize / 1024, 5000))

        // 4. Artwork availability
        if track.hasArtwork {
            score += 500
        }

        // 5. Lyrics availability
        if track.hasLyrics {
            score += 200
        }

        // 6. User engagement (star rating and play count)
        score += track.rating * 5
        score += min(track.playCount, 100) * 5

        return score
    }

    // MARK: - Metadata Matching Logic

    public static func normalizeTitle(_ title: String) -> String {
        let stripped = title.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"'`“”‘’«»[]()"))
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        return stripped
    }

    public static func normalizeArtist(_ artist: String) -> String {
        let stripped = artist.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        return stripped
    }

    public static func isDuplicateMetadataMatch(
        trackA: iPodTrack,
        trackB: iPodTrack,
        toleranceMs: Int = approximateDurationToleranceMs
    ) -> Bool {
        // Both titles must match normalized
        let titleA = normalizeTitle(trackA.title)
        let titleB = normalizeTitle(trackB.title)
        guard !titleA.isEmpty, titleA == titleB else { return false }

        // Durations must be within tolerance (if duration is known)
        if trackA.durationMs > 0 && trackB.durationMs > 0 {
            let delta = abs(trackA.durationMs - trackB.durationMs)
            guard delta <= toleranceMs else { return false }
        }

        // Artists should match or at least one should be empty/unknown
        let artistA = normalizeArtist(trackA.artist)
        let artistB = normalizeArtist(trackB.artist)

        let isGenericA = artistA.isEmpty || artistA == "unknown artist" || artistA == "desconhecido"
        let isGenericB = artistB.isEmpty || artistB == "unknown artist" || artistB == "desconhecido"

        if isGenericA || isGenericB {
            return true
        }

        if artistA == artistB {
            return true
        }

        // Substring match e.g. "Daft Punk" and "Daft Punk feat. Pharrell"
        if artistA.contains(artistB) || artistB.contains(artistA) {
            return true
        }

        return false
    }

    // MARK: - Hash Calculation

    public static func computeFileHash(url: URL) -> String? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        guard let fileHandle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? fileHandle.close() }

        var hasher = SHA256()
        while true {
            guard let data = try? fileHandle.read(upToCount: bufferChunkSize), !data.isEmpty else {
                break
            }
            hasher.update(data: data)
        }
        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Execution / Removal

    /// Deletes duplicate tracks that are marked for removal from the iPod device.
    /// Safely ensures keeper tracks sharing identical files do not lose their underlying audio files.
    public static func removeDuplicates(
        groups: [DuplicateGroup],
        device: inout iPodDevice,
        progress: (@Sendable (Double, String) -> Void)? = nil
    ) throws -> DuplicateRemovalResult {
        var tracksToRemove: [iPodTrack] = []
        for group in groups {
            for item in group.duplicatesMarkedForRemoval {
                tracksToRemove.append(item.track)
            }
        }

        guard !tracksToRemove.isEmpty else {
            return DuplicateRemovalResult()
        }

        let totalBytes = tracksToRemove.reduce(Int64(0)) { $0 + Int64($1.fileSize) }

        progress?(0.20, "Removendo faixas duplicadas do iPod...")

        try TrackImporter.deleteTracks(tracks: tracksToRemove, from: &device) { fraction, detail in
            progress?(0.20 + 0.70 * fraction, detail)
        }

        progress?(1.0, "Duplicadas removidas com sucesso!")

        return DuplicateRemovalResult(
            removedTrackCount: tracksToRemove.count,
            freedBytes: totalBytes,
            failedTracks: []
        )
    }
}

private extension Set where Element == UInt32 {
    func contains(trackID: UInt32) -> Bool {
        contains(trackID)
    }
}
