import AppKit
import AVFoundation
import Foundation

/// In-memory artwork cache keyed by album+artist to avoid re-reading audio files.
/// Publishes updates so views observing ArtworkCache re-render automatically when art is ready.
@MainActor
public final class ArtworkCache: ObservableObject {
    @Published public private(set) var images: [String: NSImage] = [:]
    @Published public private(set) var playlistImages: [UInt32: NSImage] = [:]
    private var artworkIDImages: [UInt32: NSImage] = [:]
    private var inflight = Set<String>()
    private var noArtwork = Set<String>()
    private var dbParser: ArtworkDBParser?
    private var currentMountURL: URL?

    public init() {}

    /// Returns custom playlist artwork if cached or available on iPod disk.
    public func playlistArtwork(for playlistID: UInt32, mountPath: URL?) -> NSImage? {
        if let cached = playlistImages[playlistID] {
            return cached
        }
        guard let mountPath else { return nil }
        let fileURL = mountPath.appendingPathComponent("iPod_Control/MonoPod/Playlists/\(playlistID).jpg")
        if FileManager.default.fileExists(atPath: fileURL.path),
           let img = NSImage(contentsOf: fileURL) {
            playlistImages[playlistID] = img
            return img
        }
        return nil
    }

    /// Sets or removes custom playlist artwork on disk and updates cache.
    public func setPlaylistArtwork(_ image: NSImage?, for playlistID: UInt32, mountPath: URL?) {
        guard let mountPath else { return }
        let dirURL = mountPath.appendingPathComponent("iPod_Control/MonoPod/Playlists", isDirectory: true)
        let fileURL = dirURL.appendingPathComponent("\(playlistID).jpg")
        let fm = FileManager.default

        if let image {
            try? fm.createDirectory(at: dirURL, withIntermediateDirectories: true)
            let resized = Self.resizeImage(image, to: NSSize(width: 500, height: 500))
            if let tiff = resized.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff),
               let jpegData = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.85]) {
                try? jpegData.write(to: fileURL, options: .atomic)
            }
            playlistImages[playlistID] = resized
        } else {
            try? fm.removeItem(at: fileURL)
            playlistImages.removeValue(forKey: playlistID)
        }
    }

    /// Returns cached artwork or nil if not loaded / none available.
    public func artwork(for track: iPodTrack) -> NSImage? {
        if track.artworkID > 0, let img = artworkIDImages[track.artworkID] {
            return img
        }
        let key = cacheKey(for: track)
        return images[key]
    }

    /// Loads artwork from iPod ArtworkDB/.ithmb or audio file, stores it in `images`, and returns it.
    @discardableResult
    public func loadArtwork(for track: iPodTrack, mountPath: URL) async -> NSImage? {
        let key = cacheKey(for: track)

        if let cached = images[key] {
            return cached
        }

        if track.artworkID > 0, let cached = artworkIDImages[track.artworkID] {
            images[key] = cached
            return cached
        }

        if noArtwork.contains(key) {
            return nil
        }

        guard !inflight.contains(key) else { return nil }
        inflight.insert(key)
        defer { inflight.remove(key) }

        if dbParser == nil || currentMountURL != mountPath {
            currentMountURL = mountPath
            dbParser = ArtworkDBParser(mountPath: mountPath)
        }

        // Hardware ArtworkDB lookup for any item with artworkID > 0
        if track.artworkID > 0, let parser = dbParser {
            let artID = track.artworkID
            let decoded: NSImage? = await Task.detached(priority: .userInitiated) {
                return parser.decodeArtwork(for: artID)
            }.value

            if let decoded {
                images[key] = decoded
                artworkIDImages[artID] = decoded
                return decoded
            }
        }

        // Check podcast show artwork in iPod_Control/MonoPod/Podcasts/Artwork/
        if track.isPodcast {
            let showKey = track.podcastShow.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "podcast"
            let artDir = mountPath.appendingPathComponent("iPod_Control/MonoPod/Podcasts/Artwork", isDirectory: true)
            let showCoverURL = artDir.appendingPathComponent("\(showKey).jpg")
            let altCoverURL = artDir.appendingPathComponent("\(track.podcastShow).jpg")

            if FileManager.default.fileExists(atPath: showCoverURL.path),
               let data = try? Data(contentsOf: showCoverURL),
               let img = NSImage(data: data) {
                let fitted = Self.fitMaxDimension(img, maxDimension: 1200)
                images[key] = fitted
                return fitted
            } else if FileManager.default.fileExists(atPath: altCoverURL.path),
                      let data = try? Data(contentsOf: altCoverURL),
                      let img = NSImage(data: data) {
                let fitted = Self.fitMaxDimension(img, maxDimension: 1200)
                images[key] = fitted
                return fitted
            }
        }

        if let diskImage = loadFromDiskCache(key: key) {
            images[key] = diskImage
            return diskImage
        }

        if let filePath = AudioPlayerService.resolveFilePath(ipodPath: track.ipodPath, mountPath: mountPath) {
            let isVideoTrack = track.isVideo || track.movieFlag > 0
            let image: NSImage? = await Task.detached(priority: .utility) {
                let asset = AVURLAsset(url: filePath)
                if let metadata = try? await asset.load(.metadata) {
                    for item in metadata {
                        let isArtwork = item.identifier == .commonIdentifierArtwork ||
                                        item.commonKey == .commonKeyArtwork ||
                                        (item.commonKey?.rawValue.lowercased() == "artwork") ||
                                        ((item.key as? String)?.lowercased() == "artwork") ||
                                        ((item.key as? String)?.lowercased() == "covr") ||
                                        ((item.key as? String)?.lowercased() == "apic")

                        if isArtwork {
                            if let data = try? await item.load(.dataValue), let img = NSImage(data: data) {
                                return Self.fitMaxDimension(img, maxDimension: 1200)
                            }
                            if let value = try? await item.load(.value) {
                                if let data = value as? Data, let img = NSImage(data: data) {
                                    return Self.fitMaxDimension(img, maxDimension: 1200)
                                } else if let dict = value as? [String: Any], let data = dict["data"] as? Data, let img = NSImage(data: data) {
                                    return Self.fitMaxDimension(img, maxDimension: 1200)
                                }
                            }
                        }
                    }
                }

                // Check cover.jpg next to the file (only for desktop files, never inside shared iPod Fxx buckets)
                if !filePath.path.contains("iPod_Control") {
                    let coverURL = filePath.deletingLastPathComponent().appendingPathComponent("cover.jpg")
                    if FileManager.default.fileExists(atPath: coverURL.path),
                       let data = try? Data(contentsOf: coverURL),
                       let img = NSImage(data: data) {
                        return Self.fitMaxDimension(img, maxDimension: 1200)
                    }
                }

                // Fallback for videos: capture frame from file
                if isVideoTrack {
                    if let frame = try? await VideoMetadataService.captureFrame(from: filePath) {
                        return Self.fitMaxDimension(frame, maxDimension: 1200)
                    }
                }

                return nil as NSImage?
            }.value

            if let image {
                images[key] = image
                saveToDiskCache(image: image, key: key)
                if !track.isPodcast && !track.isVideo && track.movieFlag == 0 && track.artworkID > 0 {
                    artworkIDImages[track.artworkID] = image
                }
                return image
            }

            if isVideoTrack {
                noArtwork.insert(key)
                return nil
            }
        }

        let title = track.title
        let artist = track.artist
        let album = track.isPodcast ? track.podcastShow : track.album
        let isAudiobook = track.isAudiobook
        let isPodcast = track.isPodcast
        let isVideo = track.isVideo
        let videoKind = track.videoKind

        let onlineResult: ArtworkSearchResult? = await Task.detached(priority: .utility) {
            return await ArtworkSearchService.shared.searchArtwork(
                album: album,
                artist: artist,
                title: title,
                isAudiobook: isAudiobook,
                isPodcast: isPodcast,
                isVideo: isVideo,
                videoKind: videoKind
            )
        }.value

        if let onlineResult {
            let processed = Self.fitMaxDimension(onlineResult.image, maxDimension: 1200)
            images[key] = processed
            saveToDiskCache(image: processed, key: key)

            if isPodcast {
                let showKey = track.podcastShow.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "podcast"
                let artDir = mountPath.appendingPathComponent("iPod_Control/MonoPod/Podcasts/Artwork", isDirectory: true)
                try? FileManager.default.createDirectory(at: artDir, withIntermediateDirectories: true)
                let showCoverURL = artDir.appendingPathComponent("\(showKey).jpg")
                try? onlineResult.data.write(to: showCoverURL, options: .atomic)
            }

            if !track.isPodcast && !track.isVideo && track.movieFlag == 0 && track.artworkID > 0 {
                artworkIDImages[track.artworkID] = processed
            }
            return processed
        }

        noArtwork.insert(key)
        return nil
    }

    /// Convenience lookup for album cards
    public func artwork(forAlbum album: String, artist: String) -> NSImage? {
        let key = "\(album)|\(artist)"
        if let cached = images[key] {
            return cached
        }
        if let diskImage = loadFromDiskCache(key: key) {
            images[key] = diskImage
            return diskImage
        }
        return nil
    }

    /// Stores user-selected artwork for a track both in memory and disk cache.
    public func saveImage(_ image: NSImage, for track: iPodTrack) {
        let key = cacheKey(for: track)
        let processed = Self.fitMaxDimension(image, maxDimension: 1200)
        images[key] = processed
        saveToDiskCache(image: processed, key: key)
        if !track.isPodcast && !track.isVideo && track.movieFlag == 0 && track.artworkID > 0 {
            artworkIDImages[track.artworkID] = processed
        }
        noArtwork.remove(key)
    }

    /// Clears artwork for a track.
    public func removeImage(for track: iPodTrack) {
        let key = cacheKey(for: track)
        images.removeValue(forKey: key)
        if !track.isPodcast && !track.isVideo && track.movieFlag == 0 && track.artworkID > 0 {
            artworkIDImages.removeValue(forKey: track.artworkID)
        }
        let fileURL = diskCacheURL(for: key)
        try? FileManager.default.removeItem(at: fileURL)
        noArtwork.insert(key)
    }

    public func clearCache() {
        images.removeAll()
        playlistImages.removeAll()
        artworkIDImages.removeAll()
        inflight.removeAll()
        noArtwork.removeAll()
        try? FileManager.default.removeItem(at: Self.diskCacheDir)
        try? FileManager.default.createDirectory(at: Self.diskCacheDir, withIntermediateDirectories: true)
    }

    private static let diskCacheDir: URL = {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("com.antigravity.monopod/Artwork")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private func diskCacheURL(for key: String) -> URL {
        let safeName = key.replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .replacingOccurrences(of: "|", with: "_")
        return Self.diskCacheDir.appendingPathComponent("\(safeName).jpg")
    }

    private func loadFromDiskCache(key: String) -> NSImage? {
        let fileURL = diskCacheURL(for: key)
        guard FileManager.default.fileExists(atPath: fileURL.path),
              let img = NSImage(contentsOf: fileURL) else {
            return nil
        }
        return img
    }

    private func saveToDiskCache(image: NSImage, key: String) {
        let fileURL = diskCacheURL(for: key)
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let jpeg = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.90]) else {
            return
        }
        try? jpeg.write(to: fileURL, options: .atomic)
    }

    public func clearPodcastArtwork() {
        images = images.filter { !$0.key.hasPrefix("podcast_") }
        noArtwork = noArtwork.filter { !$0.hasPrefix("podcast_") }
        inflight = inflight.filter { !$0.hasPrefix("podcast_") }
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
        let newImage = NSImage(size: targetSize)
        newImage.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(
            in: NSRect(origin: .zero, size: targetSize),
            from: NSRect(origin: .zero, size: image.size),
            operation: .copy,
            fraction: 1.0
        )
        newImage.unlockFocus()
        return newImage
    }
}
