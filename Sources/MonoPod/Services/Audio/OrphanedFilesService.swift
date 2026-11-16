import Foundation

public struct OrphanedFileItem: Identifiable, Sendable, Hashable {
    public let id: UUID
    public let fileURL: URL
    public let ipodPath: String
    public let title: String
    public let artist: String
    public let album: String
    public let fileFormat: String
    public let durationMs: Int
    public let fileSize: UInt32
    public var isSelected: Bool

    public init(
        id: UUID = UUID(),
        fileURL: URL,
        ipodPath: String,
        title: String,
        artist: String,
        album: String,
        fileFormat: String,
        durationMs: Int,
        fileSize: UInt32,
        isSelected: Bool = true
    ) {
        self.id = id
        self.fileURL = fileURL
        self.ipodPath = ipodPath
        self.title = title
        self.artist = artist
        self.album = album
        self.fileFormat = fileFormat
        self.durationMs = durationMs
        self.fileSize = fileSize
        self.isSelected = isSelected
    }

    public var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(fileSize), countStyle: .file)
    }

    public var formattedDuration: String {
        iPodTrack.formatClock(milliseconds: durationMs)
    }
}

public enum OrphanedFilesService {
    private static let mediaExtensions: Set<String> = [
        "mp3", "m4a", "m4b", "aac", "wav", "aiff", "aif", "alac", "m4v", "mp4", "mov"
    ]

    /// Normalizes an iPod path or file path relative to `mountPath` into lowercase `:ipod_control:music:fxx:filename.ext`.
    public static func canonicalRelativeKey(ipodPath: String) -> String {
        let trimmed = ipodPath
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: ":")
        let prefixed = trimmed.hasPrefix(":") ? trimmed : ":\(trimmed)"
        return prefixed.lowercased()
    }

    public static func canonicalRelativeKey(fileURL: URL, mountPath: URL) -> String? {
        let mountComponents = mountPath.standardizedFileURL.pathComponents
        let fileComponents = fileURL.standardizedFileURL.pathComponents
        guard fileComponents.count > mountComponents.count,
              Array(fileComponents.prefix(mountComponents.count)) == mountComponents else {
            return nil
        }
        let relative = fileComponents.dropFirst(mountComponents.count).joined(separator: ":")
        return ":\(relative)".lowercased()
    }

    public static func ipodPathString(fileURL: URL, mountPath: URL) -> String {
        let mountComponents = mountPath.standardizedFileURL.pathComponents
        let fileComponents = fileURL.standardizedFileURL.pathComponents
        guard fileComponents.count > mountComponents.count else {
            return ":iPod_Control:Music:F00:\(fileURL.lastPathComponent)"
        }
        let relative = fileComponents.dropFirst(mountComponents.count).joined(separator: ":")
        return ":\(relative)"
    }

    private static func collectUnindexedMediaURLs(
        musicDir: URL,
        mountPath: URL,
        indexedKeys: Set<String>
    ) -> [URL] {
        var candidateURLs: [URL] = []
        guard let enumerator = FileManager.default.enumerator(
            at: musicDir,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return []
        }

        while let fileURL = enumerator.nextObject() as? URL {
            let ext = fileURL.pathExtension.lowercased()
            guard mediaExtensions.contains(ext),
                  let key = canonicalRelativeKey(fileURL: fileURL, mountPath: mountPath),
                  !indexedKeys.contains(key) else {
                continue
            }
            candidateURLs.append(fileURL)
        }
        return candidateURLs
    }

    /// Scans `iPod_Control/Music` for media files on disk that are not referenced in `device.library`.
    public static func scanOrphanedFiles(
        device: iPodDevice,
        onProgress: (@Sendable (Double, String) -> Void)? = nil
    ) async -> [OrphanedFileItem] {
        let mountPath = device.mountPath
        let musicDir = mountPath
            .appendingPathComponent("iPod_Control", isDirectory: true)
            .appendingPathComponent("Music", isDirectory: true)
        guard FileManager.default.fileExists(atPath: musicDir.path) else { return [] }

        let indexedKeys = Set((device.library?.tracks ?? []).map { canonicalRelativeKey(ipodPath: $0.ipodPath) })
        let candidateURLs = collectUnindexedMediaURLs(musicDir: musicDir, mountPath: mountPath, indexedKeys: indexedKeys)

        guard !candidateURLs.isEmpty else {
            onProgress?(1.0, "")
            return []
        }

        var items: [OrphanedFileItem] = []
        items.reserveCapacity(candidateURLs.count)

        for (index, url) in candidateURLs.enumerated() {
            if Task.isCancelled { break }
            let fraction = Double(index + 1) / Double(candidateURLs.count)
            onProgress?(fraction, url.lastPathComponent)

            let meta = try? await MetadataExtractor.extract(from: url)
            let size = meta?.fileSize ?? BufferedFileCopier.fileSize(at: url) ?? 0
            let title = (meta?.title.isEmpty == false) ? meta!.title : url.deletingPathExtension().lastPathComponent
            let artist = (meta?.artist.isEmpty == false) ? meta!.artist : "Unknown Artist"
            let album = (meta?.album.isEmpty == false) ? meta!.album : "Unknown Album"
            let format = (meta?.fileFormat.isEmpty == false) ? meta!.fileFormat : url.pathExtension.lowercased()

            items.append(OrphanedFileItem(
                fileURL: url,
                ipodPath: ipodPathString(fileURL: url, mountPath: mountPath),
                title: title,
                artist: artist,
                album: album,
                fileFormat: format,
                durationMs: meta?.durationMs ?? 0,
                fileSize: size
            ))
        }

        return items.sorted {
            $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
        }
    }

    /// Re-indexes orphaned files back into the iPod's `iTunesDB` without copying or duplicating the files on disk.
    public static func recoverOrphanedFiles(
        _ items: [OrphanedFileItem],
        in device: inout iPodDevice,
        onProgress: (@Sendable (Double, String) -> Void)? = nil
    ) async throws -> Int {
        guard !items.isEmpty else { return 0 }
        var library = device.library ?? iPodLibrary()
        var nextID: UInt32 = library.tracks.map(\.id).max() ?? 0
        let artworkDBWriter = ArtworkDBWriter(mountPath: device.mountPath)
        var recoveredTracks: [iPodTrack] = []
        let videoExts: Set<String> = ["m4v", "mp4", "mov"]

        for (index, item) in items.enumerated() {
            try Task.checkCancellation()
            let progress = Double(index) / Double(items.count) * 0.85
            onProgress?(progress, item.title)

            guard FileManager.default.fileExists(atPath: item.fileURL.path) else { continue }
            let meta = (try? await MetadataExtractor.extract(from: item.fileURL)) ?? ExtractedMetadata(
                title: item.title,
                artist: item.artist,
                album: item.album,
                durationMs: item.durationMs,
                fileSize: item.fileSize,
                fileFormat: item.fileFormat
            )

            let ext = item.fileURL.pathExtension.lowercased()
            let isVideo = videoExts.contains(ext)
            let isAudiobook = ext == "m4b" || meta.genre.lowercased().contains("audiobook")

            let volumeCalibration = isVideo ? nil : LoudnessAnalyzer.analyzeTrackVolume(forFileAt: item.fileURL)
            let soundCheck = volumeCalibration?.soundCheck ?? (isVideo ? 0 : 1000)
            let volumeAdjustment = volumeCalibration?.volumeAdjustment ?? (isVideo ? 0 : LoudnessAnalyzer.hardwareZeroMuteFloorAdjustment)

            nextID += 1
            var artworkID: UInt32 = 0
            if let artData = meta.artworkData,
               let newArtID = try? artworkDBWriter.addArtwork(imageData: artData, trackDBID: UInt64(nextID)) {
                artworkID = newArtID
            }

            let track = iPodTrack(
                id: nextID,
                title: meta.title.isEmpty ? item.title : meta.title,
                artist: meta.artist.isEmpty ? item.artist : meta.artist,
                album: meta.album.isEmpty ? item.album : meta.album,
                albumArtist: meta.albumArtist,
                genre: meta.genre,
                composer: meta.composer,
                year: meta.year,
                trackNumber: meta.trackNumber,
                totalTracks: meta.totalTracks,
                discNumber: meta.discNumber,
                totalDiscs: meta.totalDiscs,
                bitrate: meta.bitrate,
                sampleRate: meta.sampleRate,
                durationMs: meta.durationMs > 0 ? meta.durationMs : item.durationMs,
                fileSize: meta.fileSize > 0 ? meta.fileSize : item.fileSize,
                ipodPath: item.ipodPath,
                fileFormat: meta.fileFormat,
                dateAdded: Date(),
                artworkID: artworkID,
                artworkCount: artworkID > 0 ? 1 : 0,
                artworkSize: artworkID > 0 ? 204_800 : 0,
                hasLyrics: meta.hasLyrics,
                movieFlag: isVideo ? 1 : 0,
                mediaType: isVideo ? 0x02 : (isAudiobook ? 0x08 : 0x01),
                soundCheck: soundCheck,
                volumeAdjustment: volumeAdjustment,
                pregap: meta.pregap,
                sampleCount: meta.sampleCount,
                postgap: meta.postgap,
                gaplessData: meta.gaplessData,
                gaplessTrackFlag: meta.gaplessTrackFlag
            )
            recoveredTracks.append(track)
        }

        guard !recoveredTracks.isEmpty else { return 0 }
        TrackImporter.appendTracks(recoveredTracks, to: &library)
        device.library = library
        try TrackImporter.syncLibrary(device: &device, onProgress: onProgress)
        return recoveredTracks.count
    }

    /// Deletes the specified orphaned files from disk and refreshes free space on `device`.
    public static func deleteOrphanedFiles(
        _ items: [OrphanedFileItem],
        from device: inout iPodDevice
    ) -> (deletedCount: Int, freedBytes: Int64) {
        let fileManager = FileManager.default
        var deletedCount = 0
        var freedBytes: Int64 = 0

        for item in items {
            if (try? fileManager.removeItem(at: item.fileURL)) != nil {
                deletedCount += 1
                freedBytes += Int64(item.fileSize)
            }
        }

        if let fsAttrs = try? fileManager.attributesOfFileSystem(forPath: device.mountPath.path) {
            if let total = (fsAttrs[.systemSize] as? NSNumber)?.int64Value, total > 0 {
                device.totalSpaceBytes = total
            }
            if let free = (fsAttrs[.systemFreeSize] as? NSNumber)?.int64Value {
                device.freeSpaceBytes = free
            }
        }

        return (deletedCount, freedBytes)
    }
}
