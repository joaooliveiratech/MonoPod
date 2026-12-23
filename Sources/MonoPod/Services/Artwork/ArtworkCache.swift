import AppKit
import AVFoundation
import Foundation

/// Bounded, thread-safe artwork cache with background disk I/O and in-flight request coalescing.
@MainActor
public final class ArtworkCache: ObservableObject {
    @Published public private(set) var images: [String: NSImage] = [:]
    @Published public private(set) var playlistImages: [UInt32: NSImage] = [:]

    private var artworkIDImages: [UInt32: NSImage] = [:]
    private var artworkIDOrder: [UInt32] = []
    private var lruOrder: [String] = []
    private let maxInMemoryEntries = 250

    private var inflightTasks: [String: Task<NSImage?, Never>] = [:]
    private var playlistInflight = Set<UInt32>()
    private var playlistNoArtwork = Set<UInt32>()
    private var noArtwork = Set<String>()
    private var dbParser: ArtworkDBParser?
    private var dbParserTask: Task<ArtworkDBParser, Never>?
    private var currentMountURL: URL?

    public init() {}

    // MARK: - Playlist Artwork

    public func playlistArtwork(for playlistID: UInt32, mountPath: URL?) -> NSImage? {
        if let cached = playlistImages[playlistID] {
            return cached
        }
        guard let mountPath, !playlistInflight.contains(playlistID), !playlistNoArtwork.contains(playlistID) else { return nil }
        playlistInflight.insert(playlistID)
        let fileURL = mountPath.appendingPathComponent("iPod_Control/MonoPod/Playlists/\(playlistID).jpg")

        Task.detached(priority: .utility) { [weak self] in
            let loaded = ImageProcessing.nsImage(from: fileURL, maxPixelSize: 600)
            await MainActor.run {
                guard let self else { return }
                self.playlistInflight.remove(playlistID)
                if let loaded {
                    self.playlistImages[playlistID] = loaded
                    self.playlistNoArtwork.remove(playlistID)
                } else {
                    self.playlistNoArtwork.insert(playlistID)
                }
            }
        }
        return nil
    }

    public func setPlaylistArtwork(_ image: NSImage?, for playlistID: UInt32, mountPath: URL?) {
        guard let mountPath else { return }
        let dirURL = mountPath.appendingPathComponent("iPod_Control/MonoPod/Playlists", isDirectory: true)
        let fileURL = dirURL.appendingPathComponent("\(playlistID).jpg")

        if let image {
            let resized = Self.fitMaxDimension(image, maxDimension: 500)
            playlistImages[playlistID] = resized
            playlistNoArtwork.remove(playlistID)
            Task.detached(priority: .utility) {
                try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
                if let jpegData = ImageProcessing.encodeJPEG(nsImage: resized, maxPixelSize: 500, quality: 0.85) {
                    try? jpegData.write(to: fileURL, options: .atomic)
                }
            }
        } else {
            playlistImages.removeValue(forKey: playlistID)
            Task.detached(priority: .utility) {
                try? FileManager.default.removeItem(at: fileURL)
            }
        }
    }

    // MARK: - Track Artwork Lookup & Loading

    public func artwork(for track: iPodTrack) -> NSImage? {
        if track.artworkID > 0, let img = artworkIDImages[track.artworkID] {
            return img
        }
        return images[cacheKey(for: track)]
    }

    @discardableResult
    public func loadArtwork(for track: iPodTrack, mountPath: URL) async -> NSImage? {
        let key = cacheKey(for: track)

        if let cached = images[key] {
            touchLRU(key)
            return cached
        }

        if track.artworkID > 0, let cached = artworkIDImages[track.artworkID] {
            storeInMemory(cached, key: key)
            return cached
        }

        if noArtwork.contains(key) {
            return nil
        }

        if let existingTask = inflightTasks[key] {
            return await existingTask.value
        }

        let task = Task<NSImage?, Never> { [weak self] in
            guard let self else { return nil }
            return await self.performArtworkLoad(for: track, key: key, mountPath: mountPath)
        }
        inflightTasks[key] = task
        let result = await task.value
        inflightTasks.removeValue(forKey: key)
        return result
    }

    private func getOrLoadParser(mountPath: URL) async -> ArtworkDBParser {
        if let parser = dbParser, currentMountURL == mountPath {
            return parser
        }
        if let existing = dbParserTask, currentMountURL == mountPath {
            return await existing.value
        }
        currentMountURL = mountPath
        let task = Task.detached(priority: .userInitiated) {
            ArtworkDBParser(mountPath: mountPath)
        }
        dbParserTask = task
        let parser = await task.value
        dbParser = parser
        dbParserTask = nil
        return parser
    }

    private func performArtworkLoad(for track: iPodTrack, key: String, mountPath: URL) async -> NSImage? {
        // 1. Hardware ArtworkDB lookup
        if track.artworkID > 0 {
            let parser = await getOrLoadParser(mountPath: mountPath)
            let artID = track.artworkID
            let decoded: NSImage? = await Task.detached(priority: .userInitiated) {
                parser.decodeArtwork(for: artID)
            }.value

            if let decoded {
                storeInMemory(decoded, key: key)
                storeArtworkID(decoded, for: artID)
                return decoded
            }
        }

        // 2. Podcast show artwork on iPod disk
        if track.isPodcast {
            let showName = track.podcastShow
            let showImg: NSImage? = await Task.detached(priority: .utility) {
                let showKey = showName.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "podcast"
                let artDir = mountPath.appendingPathComponent("iPod_Control/MonoPod/Podcasts/Artwork", isDirectory: true)
                for candidate in [
                    artDir.appendingPathComponent("\(showKey).jpg"),
                    artDir.appendingPathComponent("\(showName).jpg")
                ] where FileManager.default.fileExists(atPath: candidate.path) {
                    if let img = ImageProcessing.nsImage(from: candidate, maxPixelSize: 1200) {
                        return img
                    }
                }
                return nil
            }.value

            if let showImg {
                storeInMemory(showImg, key: key)
                return showImg
            }
        }

        // 3. Local disk cache (background)
        let primaryURL = Self.diskCacheURL(for: key)
        let legacyURL = Self.legacyDiskCacheURL(for: key)
        let diskImage: NSImage? = await Task.detached(priority: .utility) {
            if FileManager.default.fileExists(atPath: primaryURL.path),
               let img = ImageProcessing.nsImage(from: primaryURL, maxPixelSize: 1200) {
                return img
            }
            if FileManager.default.fileExists(atPath: legacyURL.path),
               let img = ImageProcessing.nsImage(from: legacyURL, maxPixelSize: 1200) {
                return img
            }
            return nil
        }.value

        if let diskImage {
            storeInMemory(diskImage, key: key)
            return diskImage
        }

        // 4. Embedded file metadata or video frame (resolve file path off MainActor to avoid USB I/O stalls)
        let ipodPath = track.ipodPath
        let isVideoTrack = track.isVideo || track.movieFlag > 0
        let (fileResolved, image): (Bool, NSImage?) = await Task.detached(priority: .utility) {
            guard let filePath = AudioPlayerService.resolveFilePath(ipodPath: ipodPath, mountPath: mountPath) else {
                return (false, nil)
            }
            if let embedded = AudioTagUtils.embeddedArtwork(in: filePath),
               let img = ImageProcessing.nsImage(from: embedded, maxPixelSize: 1200) {
                return (true, img)
            }

            let asset = AVURLAsset(url: filePath)
            if let metadata = try? await asset.load(.metadata) {
                for item in metadata {
                    let isArtwork = item.identifier == .commonIdentifierArtwork ||
                        item.commonKey == .commonKeyArtwork ||
                        item.commonKey?.rawValue.lowercased() == "artwork" ||
                        (item.key as? String)?.lowercased() == "artwork" ||
                        (item.key as? String)?.lowercased() == "covr" ||
                        (item.key as? String)?.lowercased() == "apic"

                    if isArtwork {
                        if let data = try? await item.load(.dataValue),
                           let img = ImageProcessing.nsImage(from: data, maxPixelSize: 1200) {
                            return (true, img)
                        }
                        if let value = try? await item.load(.value) {
                            if let data = value as? Data,
                               let img = ImageProcessing.nsImage(from: data, maxPixelSize: 1200) {
                                return (true, img)
                            }
                            if let dict = value as? [String: Any],
                               let data = dict["data"] as? Data,
                               let img = ImageProcessing.nsImage(from: data, maxPixelSize: 1200) {
                                return (true, img)
                            }
                        }
                    }
                }
            }

            if !filePath.path.contains("iPod_Control") {
                let coverURL = filePath.deletingLastPathComponent().appendingPathComponent("cover.jpg")
                if FileManager.default.fileExists(atPath: coverURL.path),
                   let img = ImageProcessing.nsImage(from: coverURL, maxPixelSize: 1200) {
                    return (true, img)
                }
            }

            if isVideoTrack,
               let frame = try? await VideoMetadataService.captureFrame(from: filePath) {
                return (true, Self.fitMaxDimension(frame, maxDimension: 1200))
            }

            return (true, nil)
        }.value

        if fileResolved {
            if let image {
                storeInMemory(image, key: key)
                saveToDiskCacheAsync(image: image, key: key)
                if !track.isPodcast && !track.isVideo && track.movieFlag == 0 && track.artworkID > 0 {
                    storeArtworkID(image, for: track.artworkID)
                }
                return image
            }

            if isVideoTrack {
                noArtwork.insert(key)
                return nil
            }
        }

        // 5. Online high-res search
        let title = track.title
        let artist = track.artist
        let album = track.isPodcast ? track.podcastShow : track.album
        let isAudiobook = track.isAudiobook
        let isPodcast = track.isPodcast
        let isVideo = track.isVideo
        let videoKind = track.videoKind

        let onlineResult = await ArtworkSearchService.shared.searchArtwork(
            album: album,
            artist: artist,
            title: title,
            isAudiobook: isAudiobook,
            isPodcast: isPodcast,
            isVideo: isVideo,
            videoKind: videoKind
        )

        if let onlineResult {
            let processed = Self.fitMaxDimension(onlineResult.image, maxDimension: 1200)
            storeInMemory(processed, key: key)
            saveToDiskCacheAsync(image: processed, key: key)

            if isPodcast {
                let showName = track.podcastShow
                Task.detached(priority: .utility) {
                    let showKey = showName.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "podcast"
                    let artDir = mountPath.appendingPathComponent("iPod_Control/MonoPod/Podcasts/Artwork", isDirectory: true)
                    try? FileManager.default.createDirectory(at: artDir, withIntermediateDirectories: true)
                    let showCoverURL = artDir.appendingPathComponent("\(showKey).jpg")
                    if let jpeg = ImageProcessing.encodeJPEG(nsImage: processed, maxPixelSize: 1200, quality: 0.90) {
                        try? jpeg.write(to: showCoverURL, options: .atomic)
                    }
                }
            }

            if !track.isPodcast && !track.isVideo && track.movieFlag == 0 && track.artworkID > 0 {
                storeArtworkID(processed, for: track.artworkID)
            }
            return processed
        }

        noArtwork.insert(key)
        return nil
    }

    public func artwork(forAlbum album: String, artist: String) -> NSImage? {
        let key = "\(album)|\(artist)"
        if let cached = images[key] {
            touchLRU(key)
            return cached
        }
        guard inflightTasks[key] == nil, !noArtwork.contains(key) else { return nil }
        let primaryURL = Self.diskCacheURL(for: key)
        let legacyURL = Self.legacyDiskCacheURL(for: key)

        let task = Task<NSImage?, Never> { [weak self] in
            let loaded: NSImage? = await Task.detached(priority: .utility) {
                if FileManager.default.fileExists(atPath: primaryURL.path) {
                    return ImageProcessing.nsImage(from: primaryURL, maxPixelSize: 600)
                }
                if FileManager.default.fileExists(atPath: legacyURL.path) {
                    return ImageProcessing.nsImage(from: legacyURL, maxPixelSize: 600)
                }
                return nil
            }.value

            guard let self else { return nil }
            if let loaded {
                self.storeInMemory(loaded, key: key)
            } else {
                self.noArtwork.insert(key)
            }
            self.inflightTasks.removeValue(forKey: key)
            return loaded
        }
        inflightTasks[key] = task
        return nil
    }

    public func saveImage(_ image: NSImage, for track: iPodTrack) {
        let key = cacheKey(for: track)
        let processed = Self.fitMaxDimension(image, maxDimension: 1200)
        storeInMemory(processed, key: key)
        saveToDiskCacheAsync(image: processed, key: key)
        if !track.isPodcast && !track.isVideo && track.movieFlag == 0 && track.artworkID > 0 {
            storeArtworkID(processed, for: track.artworkID)
        }
        noArtwork.remove(key)
    }

    public func removeImage(for track: iPodTrack) {
        let key = cacheKey(for: track)
        images.removeValue(forKey: key)
        lruOrder.removeAll { $0 == key }
        if !track.isPodcast && !track.isVideo && track.movieFlag == 0 && track.artworkID > 0 {
            artworkIDImages.removeValue(forKey: track.artworkID)
            artworkIDOrder.removeAll { $0 == track.artworkID }
        }
        let primary = Self.diskCacheURL(for: key)
        let legacy = Self.legacyDiskCacheURL(for: key)
        Task.detached(priority: .utility) {
            try? FileManager.default.removeItem(at: primary)
            try? FileManager.default.removeItem(at: legacy)
        }
        noArtwork.insert(key)
    }

    public func clearCache() {
        images.removeAll()
        playlistImages.removeAll()
        artworkIDImages.removeAll()
        artworkIDOrder.removeAll()
        lruOrder.removeAll()
        for task in inflightTasks.values { task.cancel() }
        inflightTasks.removeAll()
        playlistInflight.removeAll()
        playlistNoArtwork.removeAll()
        noArtwork.removeAll()
        let cacheDir = Self.diskCacheDir
        Task.detached(priority: .utility) {
            try? FileManager.default.removeItem(at: cacheDir)
            try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        }
    }

    public func clearPodcastArtwork() {
        images = images.filter { !$0.key.hasPrefix("podcast_") }
        lruOrder.removeAll { $0.hasPrefix("podcast_") }
        noArtwork = noArtwork.filter { !$0.hasPrefix("podcast_") }
        for (key, task) in inflightTasks where key.hasPrefix("podcast_") {
            task.cancel()
            inflightTasks.removeValue(forKey: key)
        }
    }

    // MARK: - Memory & Disk Cache Helpers

    private func storeInMemory(_ image: NSImage, key: String) {
        images[key] = image
        touchLRU(key)
        while lruOrder.count > maxInMemoryEntries, let evicted = lruOrder.first {
            lruOrder.removeFirst()
            images.removeValue(forKey: evicted)
        }
    }

    private func storeArtworkID(_ image: NSImage, for artworkID: UInt32) {
        artworkIDImages[artworkID] = image
        if let idx = artworkIDOrder.firstIndex(of: artworkID) {
            artworkIDOrder.remove(at: idx)
        }
        artworkIDOrder.append(artworkID)
        while artworkIDOrder.count > maxInMemoryEntries, let evicted = artworkIDOrder.first {
            artworkIDOrder.removeFirst()
            artworkIDImages.removeValue(forKey: evicted)
        }
    }

    private func touchLRU(_ key: String) {
        if let idx = lruOrder.firstIndex(of: key) {
            lruOrder.remove(at: idx)
        }
        lruOrder.append(key)
    }

    private nonisolated static let diskCacheDir: URL = {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("com.antigravity.monopod/Artwork")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    nonisolated private static func diskCacheURL(for key: String) -> URL {
        let hash = ImageProcessing.sha256Hex(key)
        return diskCacheDir.appendingPathComponent("\(hash).jpg")
    }

    nonisolated private static func legacyDiskCacheURL(for key: String) -> URL {
        let safeName = key.replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .replacingOccurrences(of: "|", with: "_")
        return diskCacheDir.appendingPathComponent("\(safeName).jpg")
    }

    private func saveToDiskCacheAsync(image: NSImage, key: String) {
        let fileURL = Self.diskCacheURL(for: key)
        Task.detached(priority: .utility) {
            if let jpeg = ImageProcessing.encodeJPEG(nsImage: image, maxPixelSize: 1200, quality: 0.90) {
                try? jpeg.write(to: fileURL, options: .atomic)
            }
        }
    }

    private func cacheKey(for track: iPodTrack) -> String {
        if track.isPodcast {
            return "podcast_\(track.podcastShow)"
        }
        if track.isVideo || track.movieFlag > 0 {
            return "video_\(track.id)"
        }
        if track.isAudiobook {
            return "audiobook_\(track.id)"
        }
        return "\(track.album)|\(track.artist)"
    }

    nonisolated public static func fitMaxDimension(_ image: NSImage, maxDimension: CGFloat) -> NSImage {
        let origSize = image.size
        guard origSize.width > 0 && origSize.height > 0 else { return image }
        if origSize.width <= maxDimension && origSize.height <= maxDimension {
            return image
        }
        let ratio = min(maxDimension / origSize.width, maxDimension / origSize.height)
        let newSize = NSSize(width: round(origSize.width * ratio), height: round(origSize.height * ratio))
        return resizeImage(image, to: newSize)
    }

    nonisolated public static func resizeImage(_ image: NSImage, to targetSize: NSSize) -> NSImage {
        let targetW = max(1, Int(targetSize.width.rounded()))
        let targetH = max(1, Int(targetSize.height.rounded()))
        var rect = NSRect(origin: .zero, size: image.size)
        if let cgImage = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) {
            let colorSpace = cgImage.colorSpace ?? CGColorSpaceCreateDeviceRGB()
            if let context = CGContext(
                data: nil,
                width: targetW,
                height: targetH,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) {
                context.interpolationQuality = .high
                context.draw(cgImage, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
                if let scaled = context.makeImage() {
                    return NSImage(cgImage: scaled, size: targetSize)
                }
            }
        }
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: targetW,
            pixelsHigh: targetH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return NSImage(size: targetSize)
        }
        rep.size = targetSize
        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            ctx.imageInterpolation = .high
            image.draw(
                in: NSRect(origin: .zero, size: targetSize),
                from: NSRect(origin: .zero, size: image.size),
                operation: .copy,
                fraction: 1.0
            )
        }
        NSGraphicsContext.restoreGraphicsState()
        let result = NSImage(size: targetSize)
        result.addRepresentation(rep)
        return result
    }
}
