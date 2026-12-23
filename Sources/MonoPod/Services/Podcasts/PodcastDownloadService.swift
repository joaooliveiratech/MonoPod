import Foundation
import AVFoundation
import AppKit

public enum PodcastDownloadError: LocalizedError, Sendable {
    case deviceNotConnected
    case downloadFailed(String)
    case invalidMediaFile
    case fileSystemError(String)
    case cancelled

    public var errorDescription: String? {
        let isPT = UserDefaults.standard.string(forKey: "monopod_language_preference") == "pt"
        switch self {
        case .deviceNotConnected:
            return isPT ? "Nenhum iPod conectado." : "No iPod connected."
        case .downloadFailed(let msg):
            return isPT ? "Falha no download do episódio: \(msg)" : "Failed to download episode: \(msg)"
        case .invalidMediaFile:
            return isPT ? "Arquivo de mídia do podcast inválido ou corrompido." : "Invalid or corrupted podcast media file."
        case .fileSystemError(let msg):
            return isPT ? "Erro ao gravar no iPod: \(msg)" : "Error writing to iPod: \(msg)"
        case .cancelled:
            return isPT ? "Download cancelado." : "Download cancelled."
        }
    }
}

public final class PodcastDownloadService: Sendable {
    public static let shared = PodcastDownloadService()

    public init() {}

    /// Checks if a podcast episode is already present in the iPod's library
    public func isEpisodeDownloaded(episode: PodcastEpisode, in device: iPodDevice) -> Bool {
        guard let tracks = device.library?.tracks else { return false }
        let encStr = episode.enclosureURL.absoluteString.lowercased()
        let epTitle = episode.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        for track in tracks where track.isPodcast {
            if !track.podcastEnclosureURL.isEmpty && track.podcastEnclosureURL.lowercased() == encStr {
                return true
            }
            if !epTitle.isEmpty && track.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == epTitle {
                return true
            }
        }
        return false
    }

    /// Downloads a podcast episode directly to the iPod device
    public func downloadAndImportEpisode(
        episode: PodcastEpisode,
        from feed: PodcastFeed,
        to device: inout iPodDevice,
        isPortuguese: Bool = false,
        onProgress: (@Sendable (Double, String) -> Void)? = nil
    ) async throws -> iPodTrack {
        let fileManager = FileManager.default
        let mountURL = device.mountPath
        let ipodControl = mountURL.appendingPathComponent("iPod_Control", isDirectory: true)
        let musicDir = ipodControl.appendingPathComponent("Music", isDirectory: true)
        let itunesDir = ipodControl.appendingPathComponent("iTunes", isDirectory: true)

        try fileManager.createDirectory(at: musicDir, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: itunesDir, withIntermediateDirectories: true)

        var folders: [URL] = []
        for i in 0..<20 {
            let folderName = String(format: "F%02d", i)
            let folderURL = musicDir.appendingPathComponent(folderName, isDirectory: true)
            if !fileManager.fileExists(atPath: folderURL.path) {
                try? fileManager.createDirectory(at: folderURL, withIntermediateDirectories: true)
            }
            folders.append(folderURL)
        }

        let isPT = isPortuguese || (UserDefaults.standard.string(forKey: "monopod_language_preference") == "pt")

        // 1. Download episode media file to temporary location
        onProgress?(0.05, isPT ? "Iniciando download de \(episode.title)..." : "Starting download of \(episode.title)...")

        var request = URLRequest(url: episode.enclosureURL)
        request.setValue(NetworkClient.userAgent, forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 120

        let (tempDownloadedURL, response) = try await NetworkClient.shared.downloadSession.download(for: request)
        guard let httpRes = response as? HTTPURLResponse, (200...299).contains(httpRes.statusCode) else {
            try? fileManager.removeItem(at: tempDownloadedURL)
            throw PodcastDownloadError.downloadFailed("HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)")
        }

        defer {
            try? fileManager.removeItem(at: tempDownloadedURL)
        }

        onProgress?(0.50, isPT ? "Processando áudio e metadados..." : "Processing audio and metadata...")

        // Determine extension
        var ext = episode.enclosureURL.pathExtension.lowercased()
        if ext.isEmpty {
            if episode.isVideo {
                ext = "m4v"
            } else {
                ext = "mp3"
            }
        }
        if ext == "mp4" && !episode.isVideo {
            ext = "m4a"
        }

        var artworkData: Data? = nil
        if let artURL = episode.artworkURL ?? feed.artworkURL {
            onProgress?(0.60, isPT ? "Baixando capa oficial do podcast..." : "Downloading official podcast artwork...")
            if let (artBytes, _) = try? await NetworkClient.shared.fetchData(from: artURL, timeout: 15) {
                artworkData = artBytes
            }
        }

        // Copy to iPod filesystem first with the real media extension so ArtworkWriter recognizes the format
        onProgress?(0.75, isPT ? "Copiando para o iPod..." : "Copying to iPod...")
        let targetFolder = TrackImporter.selectBestMusicFolder(folders: folders)
        let folderName = targetFolder.lastPathComponent
        let randomFilename = TrackImporter.generateRandomFilename(extension: ext, in: targetFolder)
        let destinationURL = targetFolder.appendingPathComponent(randomFilename)

        try fileManager.copyItem(at: tempDownloadedURL, to: destinationURL)

        if let artData = artworkData {
            try? ArtworkWriter.writeArtwork(artData, to: destinationURL)
        }

        // Save show artwork to iPod_Control/MonoPod/Podcasts/Artwork/
        if let artData = artworkData {
            let monoPodArtDir = ipodControl.appendingPathComponent("MonoPod/Podcasts/Artwork", isDirectory: true)
            try? fileManager.createDirectory(at: monoPodArtDir, withIntermediateDirectories: true)
            let showKey = (feed.title.isEmpty ? "Podcast" : feed.title).addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "podcast"
            let showCoverURL = monoPodArtDir.appendingPathComponent("\(showKey).jpg")
            try? artData.write(to: showCoverURL, options: .atomic)
        }

        // 5. Extract accurate file size and audio attributes
        let attributes = try fileManager.attributesOfItem(atPath: destinationURL.path)
        let fileSize = (attributes[.size] as? NSNumber)?.uint32Value ?? UInt32(episode.enclosureLength)

        let asset = AVURLAsset(url: destinationURL)
        var durationMs = episode.durationMs
        var bitrate = 192
        var sampleRate = 44100

        if let dur = try? await asset.load(.duration) {
            let sec = CMTimeGetSeconds(dur)
            if !sec.isNaN && sec > 0 {
                durationMs = Int(sec * 1000)
            }
        }

        if let tracks = try? await asset.loadTracks(withMediaType: .audio), let audioTrack = tracks.first {
            if let desc = try? await audioTrack.load(.formatDescriptions), let firstDesc = desc.first {
                if let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(firstDesc) {
                    sampleRate = Int(asbd.pointee.mSampleRate)
                }
            }
            if let estimatedRate = try? await audioTrack.load(.estimatedDataRate), estimatedRate > 0 {
                bitrate = Int(estimatedRate / 1000)
            }
        }

        // 6. Build iPodTrack with firmware podcast flags
        var library = device.library ?? iPodLibrary()
        let currentTracks = library.tracks
        let nextID = (currentTracks.map(\.id).max() ?? 0) + 1
        let relativeIpodPath = ":iPod_Control:Music:\(folderName):\(randomFilename)"

        let showTitle = feed.title.isEmpty ? "Podcast" : feed.title
        let showAuthor = feed.author.isEmpty ? showTitle : feed.author
        let epTitle = episode.title.isEmpty ? (isPT ? "Episódio" : "Episode") : episode.title

        let isVid = episode.isVideo
        let mediaType: UInt32 = isVid ? 0x00000006 : 0x00000004
        let movieFlag: UInt8 = isVid ? 1 : 0

        var resolvedArtworkID: UInt32 = currentTracks
            .first(where: { $0.isPodcast && $0.podcastShow.caseInsensitiveCompare(showTitle) == .orderedSame && $0.artworkID > 0 })?
            .artworkID ?? 0
        if resolvedArtworkID == 0, let artData = artworkData {
            let artWriter = ArtworkDBWriter(mountPath: device.mountPath)
            if let aid = try? artWriter.addArtwork(imageData: artData) {
                resolvedArtworkID = aid
            }
        }

        let newTrack = iPodTrack(
            id: nextID,
            title: epTitle,
            artist: showAuthor,
            album: showTitle,
            albumArtist: showAuthor,
            genre: "Podcast",
            composer: showAuthor,
            year: Calendar.current.component(.year, from: episode.pubDate ?? Date()),
            trackNumber: episode.episodeNumber,
            totalTracks: 0,
            discNumber: max(1, episode.seasonNumber),
            totalDiscs: 1,
            bitrate: bitrate,
            sampleRate: sampleRate,
            durationMs: durationMs,
            fileSize: fileSize,
            ipodPath: relativeIpodPath,
            fileFormat: ext,
            dateAdded: Date(),
            artworkID: resolvedArtworkID,
            artworkCount: resolvedArtworkID > 0 ? 1 : 0,
            artworkSize: resolvedArtworkID > 0 ? 204800 : 0,
            hasLyrics: false,
            movieFlag: movieFlag,
            mediaType: mediaType,
            seasonNumber: episode.seasonNumber,
            episodeNumber: episode.episodeNumber,
            tvShow: showTitle,
            tvEpisode: epTitle,
            tvNetwork: "",
            videoDescription: episode.episodeDescription,
            rememberPlaybackPosition: true,
            skipWhenShuffling: true,
            isUnplayed: true,
            podcastEnclosureURL: episode.enclosureURL.absoluteString,
            podcastRSSURL: feed.feedURL.absoluteString
        )

        // 7. Update Library, Playlists & Sync iTunesDB
        onProgress?(0.90, isPT ? "Atualizando iTunesDB e assinando Hash58..." : "Updating iTunesDB and signing Hash58...")
        library.tracks.append(newTrack)

        let allIDs = library.tracks.map(\.id)
        if let masterIdx = library.playlists.firstIndex(where: { $0.isMaster }) {
            library.playlists[masterIdx].trackIDs = allIDs
        } else {
            library.playlists.insert(iPodPlaylist(name: "iPod", isMaster: true, trackIDs: allIDs), at: 0)
        }

        let podcastIDs = library.tracks.filter { $0.isPodcast }.map(\.id)
        if let podIdx = library.playlists.firstIndex(where: { $0.isPodcast }) {
            library.playlists[podIdx].trackIDs = podcastIDs
        } else {
            library.playlists.append(iPodPlaylist(name: "Podcasts", isMaster: false, trackIDs: podcastIDs, isPodcast: true))
        }

        device.library = library
        try TrackImporter.syncLibrary(device: &device, onProgress: onProgress)

        onProgress?(1.0, isPT ? "Episódio baixado com sucesso!" : "Episode downloaded successfully!")
        return newTrack
    }
}
