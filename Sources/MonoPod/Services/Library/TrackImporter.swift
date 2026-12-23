import Foundation

public struct ImportResult: Sendable {
    public var importedTracks: [iPodTrack]
    public var failedFiles: [(url: URL, error: String)]
    public var skippedDuplicatesCount: Int

    public init(
        importedTracks: [iPodTrack] = [],
        failedFiles: [(url: URL, error: String)] = [],
        skippedDuplicatesCount: Int = 0
    ) {
        self.importedTracks = importedTracks
        self.failedFiles = failedFiles
        self.skippedDuplicatesCount = skippedDuplicatesCount
    }
}

enum ServiceLocalization {
    static var isPortuguese: Bool {
        UserDefaults.standard.string(forKey: "monopod_language_preference") == AppLanguage.portuguese.rawValue
    }

    static func text(_ english: String, _ portuguese: String) -> String {
        isPortuguese ? portuguese : english
    }
}

enum BufferedFileCopier {
    static let chunkSize = 1 << 20

    static func copy(from source: URL, to destination: URL) throws {
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }

        let descriptor = open(destination.path, O_WRONLY | O_CREAT | O_EXCL, 0o644)
        guard descriptor >= 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        _ = fcntl(descriptor, F_NOCACHE, 1)
        let output = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)

        var completed = false
        defer {
            try? output.close()
            if !completed {
                try? FileManager.default.removeItem(at: destination)
            }
        }

        while true {
            try Task.checkCancellation()
            guard let chunk = try input.read(upToCount: chunkSize), !chunk.isEmpty else { break }
            try output.write(contentsOf: chunk)
        }
        completed = true
    }

    static func isAlreadyExistsError(_ error: Error) -> Bool {
        (error as? POSIXError)?.code == .EEXIST
    }

    static func fileSize(at url: URL) -> UInt32? {
        guard let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber else {
            return nil
        }
        return UInt32(clamping: size.int64Value)
    }
}

struct iPodMusicStorage {
    private static let requiredFolderCount = 20
    private static let maximumFolderCount = 50
    private static let filenameAlphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
    private static let maximumNamingAttempts = 256

    private var folders: [(name: String, url: URL, fileCount: Int)]
    private(set) var createdFiles: [URL] = []

    init(mountPath: URL) throws {
        let fileManager = FileManager.default
        let controlDirectory = mountPath.appendingPathComponent("iPod_Control", isDirectory: true)
        let musicDirectory = controlDirectory.appendingPathComponent("Music", isDirectory: true)
        try fileManager.createDirectory(at: musicDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(
            at: controlDirectory.appendingPathComponent("iTunes", isDirectory: true),
            withIntermediateDirectories: true
        )

        let existingNames = (try? fileManager.contentsOfDirectory(atPath: musicDirectory.path)) ?? []
        let existingByUppercasedName = Dictionary(
            existingNames.map { ($0.uppercased(), $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var folders: [(name: String, url: URL, fileCount: Int)] = []
        for index in 0..<Self.maximumFolderCount {
            let canonicalName = String(format: "F%02d", index)
            if let existingName = existingByUppercasedName[canonicalName] {
                let url = musicDirectory.appendingPathComponent(existingName, isDirectory: true)
                let fileCount = (try? fileManager.contentsOfDirectory(atPath: url.path).count) ?? 0
                folders.append((existingName, url, fileCount))
            } else if index < Self.requiredFolderCount {
                let url = musicDirectory.appendingPathComponent(canonicalName, isDirectory: true)
                try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
                folders.append((canonicalName, url, 0))
            }
        }
        self.folders = folders
    }

    static func sanitizedExtension(_ rawExtension: String, fallback: String) -> String {
        let lowered = rawExtension.lowercased()
        let isSafe = (1...5).contains(lowered.count) && lowered.unicodeScalars.allSatisfy {
            CharacterSet.lowercaseLetters.contains($0) || CharacterSet.decimalDigits.contains($0)
        } && lowered.allSatisfy(\.isASCII)
        return isSafe ? lowered : fallback
    }

    static func copy(_ source: URL, intoFolder folder: URL, fileExtension: String) throws -> URL {
        for _ in 0..<maximumNamingAttempts {
            let destination = folder.appendingPathComponent(randomFilename(fileExtension: fileExtension))
            do {
                try BufferedFileCopier.copy(from: source, to: destination)
                return destination
            } catch where BufferedFileCopier.isAlreadyExistsError(error) {
                continue
            }
        }
        throw POSIXError(.EEXIST)
    }

    mutating func copyIntoDevice(_ source: URL, fileExtension: String) throws -> (fileURL: URL, ipodPath: String) {
        guard let folderIndex = folders.indices.min(by: { folders[$0].fileCount < folders[$1].fileCount }) else {
            throw POSIXError(.ENOENT)
        }
        let folder = folders[folderIndex]
        let safeExtension = Self.sanitizedExtension(fileExtension, fallback: "mp3")
        let destination = try Self.copy(source, intoFolder: folder.url, fileExtension: safeExtension)
        folders[folderIndex].fileCount += 1
        createdFiles.append(destination)
        return (destination, ":iPod_Control:Music:\(folder.name):\(destination.lastPathComponent)")
    }

    func removeCreatedFiles() {
        for file in createdFiles {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private static func randomFilename(fileExtension: String) -> String {
        var generator = SystemRandomNumberGenerator()
        let stem = String((0..<4).map { _ in filenameAlphabet.randomElement(using: &generator) ?? "A" })
        return "\(stem).\(fileExtension)"
    }
}

public enum TrackImporter {
    private static let embeddedArtworkSize: UInt32 = 204_800
    private static let minimumAuthenticBackupSize: Int64 = 50_000
    public static let supportedAudioExtensions: Set<String> = [
        "mp3", "m4a", "m4b", "aac", "wav", "aiff", "alac", "flac", "ogg", "oga", "opus", "wma", "cue"
    ]
    private static let audiobookGenres: Set<String> = ["audiobook", "audiobooks", "livro em áudio", "audiolivro"]
    private static let videoExtensions: Set<String> = ["m4v", "mp4", "mov"]

    private struct DuplicateIndex {
        private var artistsByTitle: [String: Set<String>] = [:]
        private var durationsBySize: [UInt32: [Int]] = [:]

        init(tracks: [iPodTrack]) {
            tracks.forEach { insert($0) }
        }

        mutating func insert(_ track: iPodTrack) {
            artistsByTitle[TrackImporter.normalized(track.title), default: []].insert(TrackImporter.normalized(track.artist))
            if track.durationMs > 0 {
                durationsBySize[track.fileSize, default: []].append(track.durationMs)
            }
        }

        func contains(meta: ExtractedMetadata, fileURL: URL) -> Bool {
            let title = TrackImporter.normalized(meta.title)
            let artist = TrackImporter.normalized(meta.artist)
            if !title.isEmpty, let artists = artistsByTitle[title],
               artist.isEmpty || artists.contains("") || artists.contains(artist) {
                return true
            }
            if artistsByTitle[fileURL.deletingPathExtension().lastPathComponent.lowercased()] != nil {
                return true
            }
            return durationsBySize[meta.fileSize]?.contains { abs($0 - meta.durationMs) < 2000 } ?? false
        }
    }

    private static func normalized(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func artworkKey(album: String, artist: String) -> String? {
        let key = "\(normalized(album))|\(normalized(artist))"
        return key == "|" ? nil : key
    }

    public static func isDuplicate(
        meta: ExtractedMetadata,
        fileURL: URL,
        existingTracks: [iPodTrack]
    ) -> Bool {
        DuplicateIndex(tracks: existingTracks).contains(meta: meta, fileURL: fileURL)
    }

    static func appendTracks(_ tracks: [iPodTrack], to library: inout iPodLibrary) {
        library.tracks.append(contentsOf: tracks)
        let allIDs = library.tracks.map(\.id)
        if let masterIndex = library.playlists.firstIndex(where: { $0.isMaster }) {
            library.playlists[masterIndex].trackIDs = allIDs
        } else {
            library.playlists.insert(iPodPlaylist(name: "iPod", isMaster: true, trackIDs: allIDs), at: 0)
        }
    }

    private static func commit(
        _ newTracks: [iPodTrack],
        storage: iPodMusicStorage,
        to device: inout iPodDevice,
        onProgress: (@Sendable (Double, String) -> Void)?
    ) throws {
        let originalLibrary = device.library
        var library = originalLibrary ?? iPodLibrary()
        appendTracks(newTracks, to: &library)
        device.library = library
        do {
            try syncLibrary(device: &device, onProgress: onProgress)
        } catch {
            device.library = originalLibrary
            storage.removeCreatedFiles()
            throw error
        }
    }

    public static func importFiles(
        urls: [URL],
        to device: inout iPodDevice,
        autoFetchArtwork: Bool = false,
        onProgress: (@Sendable (Double, String) -> Void)? = nil
    ) async throws -> ImportResult {
        var storage = try iPodMusicStorage(mountPath: device.mountPath)
        var nextID: UInt32 = device.library?.tracks.map(\.id).max() ?? 0
        var duplicateIndex = DuplicateIndex(tracks: device.library?.tracks ?? [])
        var importedTracks: [iPodTrack] = []
        var failedFiles: [(url: URL, error: String)] = []
        var skippedDuplicatesCount = 0
        var fetchedArtworkByAlbum: [String: Data] = [:]
        var artworkIDByAlbum: [String: UInt32] = [:]
        let artworkDBWriter = ArtworkDBWriter(mountPath: device.mountPath)
        let targetProfile = iPodHardwareDatabase.profile(for: device).recommendedProfile

        var tempCueURLs: [URL] = []
        defer {
            for tempURL in tempCueURLs {
                try? FileManager.default.removeItem(at: tempURL)
            }
        }

        // Pre-expand any .cue files into split track segments
        var expandedItems: [(fileURL: URL, cueOverride: CueSplitTrackItem?)] = []
        for rawURL in urls {
            if rawURL.pathExtension.lowercased() == "cue" {
                do {
                    onProgress?(0.02, ServiceLocalization.text(
                        "Splitting CUE album \(rawURL.lastPathComponent)...",
                        "Dividindo álbum CUE \(rawURL.lastPathComponent)..."
                    ))
                    let splitTracks = try await CueSheetParser.splitAlbum(cueURL: rawURL, targetProfile: targetProfile)
                    for splitItem in splitTracks {
                        tempCueURLs.append(splitItem.audioURL)
                        expandedItems.append((splitItem.audioURL, splitItem))
                    }
                } catch {
                    failedFiles.append((rawURL, error.localizedDescription))
                }
            } else {
                expandedItems.append((rawURL, nil))
            }
        }

        do {
            for (index, item) in expandedItems.enumerated() {
                try Task.checkCancellation()
                let fileURL = item.fileURL
                let progress = Double(index) / Double(max(1, expandedItems.count))
                let ext = fileURL.pathExtension.lowercased()

                guard supportedAudioExtensions.contains(ext) else {
                    failedFiles.append((fileURL, ServiceLocalization.text("Unsupported format: .\(ext)", "Formato não suportado: .\(ext)")))
                    continue
                }

                do {
                    var meta = try await MetadataExtractor.extract(from: fileURL)
                    if let cue = item.cueOverride {
                        meta.title = cue.title
                        meta.artist = cue.artist
                        meta.album = cue.album
                        if !cue.albumArtist.isEmpty { meta.albumArtist = cue.albumArtist }
                        if !cue.genre.isEmpty { meta.genre = cue.genre }
                        if cue.year > 0 { meta.year = cue.year }
                        meta.trackNumber = cue.trackNumber
                        meta.totalTracks = cue.totalTracks
                    }

                    if duplicateIndex.contains(meta: meta, fileURL: fileURL) {
                        skippedDuplicatesCount += 1
                        continue
                    }

                    let shouldConvert = AudioConverterService.needsConversion(metadata: meta, fileExtension: ext, for: device)
                    var sourceToCopy = fileURL
                    var finalExt = ext
                    var convertedURL: URL?
                    defer {
                        if let convertedURL {
                            try? FileManager.default.removeItem(at: convertedURL)
                        }
                    }

                    if shouldConvert {
                        onProgress?(progress, ServiceLocalization.text(
                            "Converting \(fileURL.lastPathComponent) (\(targetProfile.name))...",
                            "Convertendo \(fileURL.lastPathComponent) (\(targetProfile.name))..."
                        ))
                        let converted = try await AudioConverterService.convert(inputURL: fileURL, targetProfile: targetProfile)
                        convertedURL = converted
                        sourceToCopy = converted
                        finalExt = targetProfile.codec.fileExtension

                        let convertedMeta = try? await MetadataExtractor.extract(from: converted)
                        if let convertedMeta, convertedMeta.durationMs > 0 {
                            meta.durationMs = convertedMeta.durationMs
                        }
                        if let convertedMeta, convertedMeta.sampleCount > 0 {
                            meta.pregap = convertedMeta.pregap
                            meta.sampleCount = convertedMeta.sampleCount
                            meta.postgap = convertedMeta.postgap
                            meta.gaplessData = convertedMeta.gaplessData
                            meta.gaplessTrackFlag = convertedMeta.gaplessTrackFlag
                        }
                        meta.sampleRate = convertedMeta.flatMap { $0.sampleRate > 0 ? $0.sampleRate : nil } ?? targetProfile.sampleRate
                        meta.bitrate = convertedMeta.flatMap { $0.bitrate > 0 ? $0.bitrate : nil } ?? targetProfile.bitrateKbps
                        meta.fileFormat = targetProfile.codec == .alac ? "alac" : finalExt
                    }

                    onProgress?(progress, ServiceLocalization.text(
                        "Analyzing volume of \(fileURL.lastPathComponent)...",
                        "Analisando volume de \(fileURL.lastPathComponent)..."
                    ))
                    let volumeCalibration = LoudnessAnalyzer.analyzeTrackVolume(forFileAt: sourceToCopy)
                    let soundCheck = volumeCalibration?.soundCheck ?? 1000
                    let volumeAdjustment = volumeCalibration?.volumeAdjustment ?? LoudnessAnalyzer.defaultVolumeAdjustment
                    try Task.checkCancellation()

                    onProgress?(progress, ServiceLocalization.text(
                        "Copying \(fileURL.lastPathComponent)...",
                        "Copiando \(fileURL.lastPathComponent)..."
                    ))
                    let placement = try storage.copyIntoDevice(sourceToCopy, fileExtension: finalExt)

                    if shouldConvert, let lyrics = meta.lyrics, !lyrics.isEmpty {
                        try? LyricsService.writeLyrics(lyrics, to: placement.fileURL)
                    }

                    let albumKey = artworkKey(album: meta.album, artist: meta.artist)
                    if autoFetchArtwork && meta.artworkData == nil && (!meta.album.isEmpty || !meta.title.isEmpty) {
                        var artwork = albumKey.flatMap { fetchedArtworkByAlbum[$0] }
                        if artwork == nil {
                            let cleanAlbum = meta.album.trimmingCharacters(in: .whitespacesAndNewlines)
                            onProgress?(progress, ServiceLocalization.text(
                                "Searching HD artwork: \(cleanAlbum.isEmpty ? meta.title : cleanAlbum)...",
                                "Buscando capa HD: \(cleanAlbum.isEmpty ? meta.title : cleanAlbum)..."
                            ))
                            artwork = await ArtworkSearchService.shared.searchArtwork(
                                album: cleanAlbum,
                                artist: meta.artist.trimmingCharacters(in: .whitespacesAndNewlines),
                                title: meta.title,
                                isAudiobook: finalExt == "m4b"
                            )?.data
                            if let albumKey, let artwork {
                                fetchedArtworkByAlbum[albumKey] = artwork
                            }
                        }
                        if let artwork {
                            try? ArtworkWriter.writeArtwork(artwork, to: placement.fileURL)
                            meta.artworkData = artwork
                        }
                    }

                    if let size = BufferedFileCopier.fileSize(at: placement.fileURL) {
                        meta.fileSize = size
                    }

                    nextID += 1

                    var artworkID: UInt32 = 0
                    if let artwork = meta.artworkData {
                        if let albumKey, let cachedID = artworkIDByAlbum[albumKey] {
                            artworkID = cachedID
                        } else if let newID = try? artworkDBWriter.addArtwork(imageData: artwork, trackDBID: UInt64(nextID)) {
                            artworkID = newID
                            if let albumKey {
                                artworkIDByAlbum[albumKey] = newID
                            }
                        }
                    }

                    let isAudiobook = meta.fileFormat.lowercased() == "m4b" || audiobookGenres.contains(meta.genre.lowercased())

                    let newTrack = iPodTrack(
                        id: nextID,
                        title: meta.title,
                        artist: meta.artist,
                        album: meta.album,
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
                        durationMs: meta.durationMs,
                        fileSize: meta.fileSize,
                        ipodPath: placement.ipodPath,
                        fileFormat: meta.fileFormat,
                        dateAdded: Date(),
                        artworkID: artworkID,
                        artworkCount: artworkID > 0 ? 1 : 0,
                        artworkSize: artworkID > 0 ? embeddedArtworkSize : 0,
                        hasLyrics: meta.hasLyrics,
                        mediaType: isAudiobook ? 0x08 : 0x01,
                        rememberPlaybackPosition: isAudiobook ? true : nil,
                        skipWhenShuffling: isAudiobook ? true : nil,
                        soundCheck: soundCheck,
                        volumeAdjustment: volumeAdjustment,
                        pregap: meta.pregap,
                        sampleCount: meta.sampleCount,
                        postgap: meta.postgap,
                        gaplessData: meta.gaplessData,
                        gaplessTrackFlag: meta.gaplessTrackFlag
                    )

                    importedTracks.append(newTrack)
                    duplicateIndex.insert(newTrack)
                } catch {
                    failedFiles.append((fileURL, error.localizedDescription))
                }
            }
            try Task.checkCancellation()
        } catch {
            storage.removeCreatedFiles()
            throw error
        }

        guard !importedTracks.isEmpty else {
            return ImportResult(failedFiles: failedFiles, skippedDuplicatesCount: skippedDuplicatesCount)
        }

        onProgress?(0.85, writingDatabaseStatus)
        try commit(importedTracks, storage: storage, to: &device, onProgress: onProgress)
        onProgress?(1.0, syncCompletedStatus)

        return ImportResult(
            importedTracks: importedTracks,
            failedFiles: failedFiles,
            skippedDuplicatesCount: skippedDuplicatesCount
        )
    }

    public struct VideoImportItem: Sendable {
        public let url: URL
        public let kind: VideoKind
        public let show: String
        public let season: Int
        public let episode: Int
        public let episodeTitle: String
        public let description: String
        public let customPosterData: Data?
        public let subtitleURL: URL?
        public let preset: VideoPresetMode
        public let aspectRatio: VideoAspectRatioMode
        public let autoChapters: Bool
        public let rememberPlaybackPosition: Bool
        public let skipWhenShuffling: Bool

        public init(
            url: URL,
            kind: VideoKind,
            show: String = "",
            season: Int = 0,
            episode: Int = 0,
            episodeTitle: String = "",
            description: String = "",
            customPosterData: Data? = nil,
            subtitleURL: URL? = nil,
            preset: VideoPresetMode = .auto,
            aspectRatio: VideoAspectRatioMode = .letterbox,
            autoChapters: Bool = false,
            rememberPlaybackPosition: Bool = true,
            skipWhenShuffling: Bool = true
        ) {
            self.url = url
            self.kind = kind
            self.show = show
            self.season = season
            self.episode = episode
            self.episodeTitle = episodeTitle
            self.description = description
            self.customPosterData = customPosterData
            self.subtitleURL = subtitleURL
            self.preset = preset
            self.aspectRatio = aspectRatio
            self.autoChapters = autoChapters
            self.rememberPlaybackPosition = rememberPlaybackPosition
            self.skipWhenShuffling = skipWhenShuffling
        }
    }

    public struct VideoBatchTelemetry: Sendable {
        public let currentItemIndex: Int
        public let totalItemsCount: Int
        public let currentItemTitle: String
        public let currentItemProgress: Double
        public let overallProgress: Double
        public let conversionTelemetry: VideoConversionTelemetry?
        public let statusText: String

        public init(
            currentItemIndex: Int,
            totalItemsCount: Int,
            currentItemTitle: String,
            currentItemProgress: Double,
            overallProgress: Double,
            conversionTelemetry: VideoConversionTelemetry? = nil,
            statusText: String
        ) {
            self.currentItemIndex = currentItemIndex
            self.totalItemsCount = totalItemsCount
            self.currentItemTitle = currentItemTitle
            self.currentItemProgress = currentItemProgress
            self.overallProgress = overallProgress
            self.conversionTelemetry = conversionTelemetry
            self.statusText = statusText
        }
    }

    public static func importVideos(
        items: [VideoImportItem],
        to device: inout iPodDevice,
        onProgress: (@Sendable (Double, String) -> Void)? = nil,
        onTelemetry: (@Sendable (VideoBatchTelemetry) -> Void)? = nil
    ) async throws -> ImportResult {
        guard iPodHardwareDatabase.profile(for: device).supportsVideo else {
            throw VideoConversionError.deviceDoesNotSupportVideo
        }

        let fileManager = FileManager.default
        var storage = try iPodMusicStorage(mountPath: device.mountPath)
        var nextID: UInt32 = device.library?.tracks.map(\.id).max() ?? 0
        var importedTracks: [iPodTrack] = []
        var failedFiles: [(url: URL, error: String)] = []
        let artworkDBWriter = ArtworkDBWriter(mountPath: device.mountPath)
        let itemShare = 1.0 / Double(max(1, items.count))

        do {
            for (index, item) in items.enumerated() {
                try Task.checkCancellation()
                let progress = Double(index) * itemShare
                let fileURL = item.url
                let fileName = fileURL.lastPathComponent
                let displayName = item.episodeTitle.isEmpty ? fileName : item.episodeTitle

                @Sendable func report(itemProgress: Double, status: String, conversion: VideoConversionTelemetry? = nil) {
                    onTelemetry?(VideoBatchTelemetry(
                        currentItemIndex: index,
                        totalItemsCount: items.count,
                        currentItemTitle: displayName,
                        currentItemProgress: itemProgress,
                        overallProgress: progress + itemProgress * itemShare,
                        conversionTelemetry: conversion,
                        statusText: status
                    ))
                }

                var workingCopyURL: URL?
                defer {
                    if let workingCopyURL {
                        try? fileManager.removeItem(at: workingCopyURL)
                    }
                }

                do {
                    let analyzingText = ServiceLocalization.text("Analyzing \(fileName)...", "Analisando \(fileName)...")
                    onProgress?(progress, analyzingText)
                    report(itemProgress: 0.0, status: analyzingText)
                    let meta = try await VideoMetadataService.extractMetadata(from: fileURL)

                    let needsConversion = await VideoConverterService.needsConversion(
                        url: fileURL,
                        for: device,
                        preset: item.preset,
                        aspectRatio: item.aspectRatio,
                        hasSubtitle: item.subtitleURL != nil,
                        hasCustomChapters: item.autoChapters
                    )

                    if needsConversion {
                        let transcodingWord = ServiceLocalization.text("Transcoding", "Transcodificando")
                        onProgress?(progress, ServiceLocalization.text(
                            "Converting \(fileName) (H.264 Baseline)...",
                            "Convertendo \(fileName) (H.264 Baseline)..."
                        ))
                        let chapters = item.autoChapters
                            ? ChapterService.generateAutomaticChapters(
                                totalDuration: meta.durationSeconds,
                                chapterPrefix: ServiceLocalization.text("Chapter", "Capítulo")
                            )
                            : []

                        workingCopyURL = try await VideoConverterService.convert(
                            inputURL: fileURL,
                            for: device,
                            preset: item.preset,
                            aspectRatio: item.aspectRatio,
                            subtitleURL: item.subtitleURL,
                            chapters: chapters,
                            onProgress: { conversionProgress in
                                onProgress?(
                                    progress + conversionProgress * itemShare * 0.8,
                                    "\(transcodingWord) \(fileName) (\(Int(conversionProgress * 100))%)..."
                                )
                            },
                            onTelemetry: { telemetry in
                                report(
                                    itemProgress: telemetry.progress * 0.8,
                                    status: "\(transcodingWord) \(fileName)...",
                                    conversion: telemetry
                                )
                            }
                        )
                    } else {
                        let copyingText = ServiceLocalization.text("Copying \(fileName)...", "Copiando \(fileName)...")
                        onProgress?(progress, copyingText)
                        report(itemProgress: 0.8, status: copyingText)
                    }

                    var posterData = item.customPosterData.flatMap { $0.isEmpty ? nil : $0 }
                    if posterData == nil {
                        posterData = try? await VideoMetadataService.captureFrameData(from: workingCopyURL ?? fileURL)
                    }

                    if let posterData {
                        if workingCopyURL == nil {
                            let clone = fileManager.temporaryDirectory
                                .appendingPathComponent("monopod_video_\(UUID().uuidString).\(fileURL.pathExtension)")
                            try fileManager.copyItem(at: fileURL, to: clone)
                            workingCopyURL = clone
                        }
                        if let workingCopyURL {
                            do {
                                try ArtworkWriter.writeArtwork(posterData, to: workingCopyURL)
                            } catch {
                                LoggerService.shared.warn("Failed to embed poster in video: \(error)")
                            }
                        }
                    }

                    let placement = try storage.copyIntoDevice(workingCopyURL ?? fileURL, fileExtension: "m4v")

                    nextID += 1
                    var artworkID: UInt32 = 0
                    if let posterData, let newID = try? artworkDBWriter.addArtwork(imageData: posterData, trackDBID: UInt64(nextID)) {
                        artworkID = newID
                    }

                    let fileSize = BufferedFileCopier.fileSize(at: placement.fileURL) ?? meta.fileSize

                    var trackTitle = item.episodeTitle.isEmpty ? meta.title : item.episodeTitle
                    if item.kind == .movie && trackTitle.isEmpty {
                        trackTitle = fileURL.deletingPathExtension().lastPathComponent
                    }
                    let isMovie = item.kind == .movie
                    let genre: String
                    switch item.kind {
                    case .tvShow: genre = "TV Shows"
                    case .musicVideo: genre = "Music Video"
                    default: genre = "Movie"
                    }

                    let newTrack = iPodTrack(
                        id: nextID,
                        title: trackTitle,
                        artist: item.show.isEmpty
                            ? (isMovie ? ServiceLocalization.text("Movie", "Filme") : ServiceLocalization.text("Video", "Vídeo"))
                            : item.show,
                        album: item.show.isEmpty
                            ? (isMovie ? ServiceLocalization.text("Movies", "Filmes") : ServiceLocalization.text("Videos", "Vídeos"))
                            : item.show,
                        albumArtist: item.show,
                        genre: genre,
                        composer: "",
                        year: Calendar.current.component(.year, from: Date()),
                        trackNumber: item.episode,
                        totalTracks: 0,
                        discNumber: max(1, item.season),
                        totalDiscs: 1,
                        bitrate: 1500,
                        sampleRate: 44100,
                        durationMs: meta.durationMs,
                        fileSize: fileSize,
                        ipodPath: placement.ipodPath,
                        fileFormat: "m4v",
                        dateAdded: Date(),
                        artworkID: artworkID,
                        artworkCount: artworkID > 0 ? 1 : 0,
                        artworkSize: artworkID > 0 ? embeddedArtworkSize : 0,
                        hasLyrics: false,
                        movieFlag: 1,
                        mediaType: item.kind.rawValue,
                        seasonNumber: item.season,
                        episodeNumber: item.episode,
                        tvShow: item.show,
                        tvEpisode: item.episodeTitle,
                        tvNetwork: "",
                        videoDescription: item.description,
                        rememberPlaybackPosition: item.rememberPlaybackPosition,
                        skipWhenShuffling: item.skipWhenShuffling
                    )

                    importedTracks.append(newTrack)
                } catch {
                    failedFiles.append((fileURL, error.localizedDescription))
                }
            }
            try Task.checkCancellation()
        } catch {
            storage.removeCreatedFiles()
            throw error
        }

        guard !importedTracks.isEmpty else {
            return ImportResult(failedFiles: failedFiles)
        }

        onProgress?(0.90, writingDatabaseStatus)
        try commit(importedTracks, storage: storage, to: &device, onProgress: onProgress)
        onProgress?(1.0, ServiceLocalization.text("Videos imported successfully!", "Vídeos importados com sucesso!"))

        return ImportResult(importedTracks: importedTracks, failedFiles: failedFiles)
    }

    private static var writingDatabaseStatus: String {
        ServiceLocalization.text("Writing iTunesDB database...", "Gravando base de dados iTunesDB...")
    }

    private static var syncCompletedStatus: String {
        ServiceLocalization.text("Sync complete!", "Sincronização concluída!")
    }

    private static func iTunesDirectory(for device: iPodDevice) -> URL {
        device.mountPath.appendingPathComponent("iPod_Control/iTunes", isDirectory: true)
    }

    public static func syncLibrary(
        device: inout iPodDevice,
        onProgress: (@Sendable (Double, String) -> Void)? = nil
    ) throws {
        guard var library = device.library else { return }
        let fileManager = FileManager.default
        let itunesDir = iTunesDirectory(for: device)
        let itdbURL = itunesDir.appendingPathComponent("iTunesDB")
        let backupURL = itunesDir.appendingPathComponent("iTunesDB.bak")
        let goldenURL = itunesDir.appendingPathComponent("iTunesDB.original_golden_backup")

        try fileManager.createDirectory(at: itunesDir, withIntermediateDirectories: true)

        onProgress?(0.90, writingDatabaseStatus)

        let hasExistingDatabase = fileManager.fileExists(atPath: itdbURL.path)
        if hasExistingDatabase && !fileManager.fileExists(atPath: goldenURL.path) {
            try? fileManager.copyItem(at: itdbURL, to: goldenURL)
        }

        if library.referenceInfo == nil {
            if let referenceURL = findBestBackupURL(for: device) ?? (hasExistingDatabase ? itdbURL : nil),
               let existingData = try? Data(contentsOf: referenceURL),
               let parsed = try? iTunesDBParser().parse(data: existingData) {
                library.referenceInfo = parsed.referenceInfo
            } else {
                var reference = ITunesDBReferenceInfo()
                reference.platform = 1
                library.referenceInfo = reference
            }
        }

        // Last-resort USB recovery if the device FireWire GUID was not populated yet.
        if device.firewireGUID.count < 8 && iPodDetector.isEjectableVolume(device.mountPath) {
            let usbInfo = iPodDetector.findConnectedAppleIPodUSBInfo()
            if let usbSerial = usbInfo.serialNumber {
                let parsedGUID = SysInfoParser.parseHexGUID(usbSerial)
                if parsedGUID.count == 8 {
                    device.firewireGUID = parsedGUID
                    let sysInfoURL = device.mountPath
                        .appendingPathComponent("iPod_Control", isDirectory: true)
                        .appendingPathComponent("Device", isDirectory: true)
                        .appendingPathComponent("SysInfo")
                    iPodDetector.persistFirewireGUID(usbSerial, modelNumber: device.modelNumber, sysInfoURL: sysInfoURL)
                    LoggerService.shared.info("Recovered missing FireWire GUID 0x\(usbSerial) before iTunesDB sync", category: "Sync")
                }
            }
        }

        let requiresHash58 = library.hashingScheme == Hash58.hashingScheme
            || Self.requiresHash58Signature(for: device)
        let itdbData = try iTunesDBWriter().write(
            library: library,
            firewireID: device.firewireGUID,
            requireSignature: requiresHash58 && iPodDetector.isEjectableVolume(device.mountPath)
        )

        if hasExistingDatabase {
            try? fileManager.removeItem(at: backupURL)
            try? fileManager.copyItem(at: itdbURL, to: backupURL)
        }

        try durableWrite(data: itdbData, to: itdbURL)

        if let fsAttrs = try? fileManager.attributesOfFileSystem(forPath: device.mountPath.path) {
            if let total = (fsAttrs[.systemSize] as? NSNumber)?.int64Value, total > 0 {
                device.totalSpaceBytes = total
            }
            if let free = (fsAttrs[.systemFreeSize] as? NSNumber)?.int64Value {
                device.freeSpaceBytes = free
            }
        }

        onProgress?(0.98, syncCompletedStatus)
        device.library = library
    }

    public static func durableWrite(data: Data, to targetURL: URL) throws {
        let fileManager = FileManager.default
        let directory = targetURL.deletingLastPathComponent()
        let tempURL = directory.appendingPathComponent(".monopod_tmp_\(UUID().uuidString)")

        guard fileManager.createFile(atPath: tempURL.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: tempURL.path])
        }

        do {
            let handle = try FileHandle(forWritingTo: tempURL)
            defer { try? handle.close() }
            try handle.write(contentsOf: data)
            _ = fcntl(handle.fileDescriptor, F_FULLFSYNC)
        } catch {
            try? fileManager.removeItem(at: tempURL)
            throw error
        }

        if rename(tempURL.path, targetURL.path) != 0 {
            do {
                if fileManager.fileExists(atPath: targetURL.path) {
                    try fileManager.removeItem(at: targetURL)
                }
                try fileManager.moveItem(at: tempURL, to: targetURL)
            } catch {
                try? fileManager.removeItem(at: tempURL)
                throw error
            }
        }

        let directoryDescriptor = open(directory.path, O_RDONLY)
        if directoryDescriptor >= 0 {
            _ = fcntl(directoryDescriptor, F_FULLFSYNC)
            close(directoryDescriptor)
        }
    }

    public static func updateTrack(
        original: iPodTrack,
        updated: iPodTrack,
        in device: inout iPodDevice,
        newLyrics: String? = nil,
        newArtworkData: Data? = nil,
        removeArtwork: Bool = false
    ) throws {
        guard var library = device.library,
              let index = library.tracks.firstIndex(where: { $0.id == original.id }) else { return }

        var finalUpdated = updated
        let fileURL = AudioPlayerService.resolveFilePath(ipodPath: original.ipodPath, mountPath: device.mountPath)
        let embedsArtworkInFile = fileURL.map { !videoExtensions.contains($0.pathExtension.lowercased()) } ?? false

        if let newLyrics {
            if let fileURL {
                try? LyricsService.writeLyrics(newLyrics, to: fileURL)
            }
            finalUpdated.hasLyrics = !newLyrics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        if let newArtworkData {
            if let fileURL, embedsArtworkInFile {
                do {
                    try ArtworkWriter.writeArtwork(newArtworkData, to: fileURL)
                } catch {
                    LoggerService.shared.warn("Failed to write artwork to \(fileURL.lastPathComponent): \(error)")
                }
            }
            if let newID = try? ArtworkDBWriter(mountPath: device.mountPath).addArtwork(imageData: newArtworkData, trackDBID: UInt64(finalUpdated.id)) {
                finalUpdated.artworkID = newID
                finalUpdated.artworkCount = 1
                finalUpdated.artworkSize = embeddedArtworkSize
            }
        } else if removeArtwork {
            if let fileURL, embedsArtworkInFile {
                try? ArtworkWriter.writeArtwork(nil, to: fileURL)
            }
            finalUpdated.artworkID = 0
            finalUpdated.artworkCount = 0
            finalUpdated.artworkSize = 0
        }

        if newLyrics != nil || newArtworkData != nil || removeArtwork,
           let fileURL, let size = BufferedFileCopier.fileSize(at: fileURL) {
            finalUpdated.fileSize = size
        }

        library.tracks[index] = finalUpdated
        device.library = library
        try syncLibrary(device: &device, onProgress: nil)
    }

    public static func deleteTrack(
        track: iPodTrack,
        from device: inout iPodDevice
    ) throws {
        try deleteTracks(tracks: [track], from: &device)
    }

    public static func deleteTracks(
        tracks: [iPodTrack],
        from device: inout iPodDevice,
        onProgress: (@Sendable (Double, String) -> Void)? = nil
    ) throws {
        guard var library = device.library, !tracks.isEmpty else { return }

        let idsToDelete = Set(tracks.map(\.id))
        library.tracks.removeAll(where: { idsToDelete.contains($0.id) })
        for index in library.playlists.indices {
            library.playlists[index].trackIDs.removeAll(where: { idsToDelete.contains($0) })
        }

        let remainingPaths = Set(library.tracks.map(\.ipodPath))

        // Commit iTunesDB first so a database write error never leaves deleted audio files orphaned.
        device.library = library
        try syncLibrary(device: &device, onProgress: onProgress)

        for track in tracks {
            if !remainingPaths.contains(track.ipodPath),
               let fileURL = AudioPlayerService.resolveFilePath(ipodPath: track.ipodPath, mountPath: device.mountPath) {
                try? FileManager.default.removeItem(at: fileURL)
            }
        }
    }

    private static let hash58USBProductIDs: Set<Int> = [0x1261, 0x1262, 0x1263, 0x1265, 0x1266, 0x1267]

    private static func requiresHash58Signature(for device: iPodDevice) -> Bool {
        if let pid = device.usbProductID, hash58USBProductIDs.contains(pid) {
            return true
        }
        return false
    }

    private static func fileSize(at url: URL) -> Int64 {
        ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.int64Value ?? 0
    }

    private static func modificationDate(of url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }

    public static func findBestBackupURL(for device: iPodDevice) -> URL? {
        let fileManager = FileManager.default
        let iOpenPodBase = fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/iOpenPod/backups", isDirectory: true)

        if fileManager.fileExists(atPath: iOpenPodBase.path), !device.serialNumber.isEmpty {
            let deviceDir = iOpenPodBase.appendingPathComponent(device.serialNumber, isDirectory: true)
            let candidateDirs = fileManager.fileExists(atPath: deviceDir.path) ? [deviceDir] : []

            for dir in candidateDirs {
                let snapshotsDir = dir.appendingPathComponent("snapshots", isDirectory: true)
                guard let snapshots = try? fileManager.contentsOfDirectory(at: snapshotsDir, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) else {
                    continue
                }
                let newestFirst = snapshots
                    .filter { $0.pathExtension == "json" }
                    .map { ($0, modificationDate(of: $0)) }
                    .sorted { $0.1 > $1.1 }
                    .map(\.0)
                for snapshot in newestFirst {
                    guard let snapshotData = try? Data(contentsOf: snapshot),
                          let json = try? JSONSerialization.jsonObject(with: snapshotData) as? [String: Any],
                          let files = json["files"] as? [String: Any],
                          let itdbInfo = files["iPod_Control/iTunes/iTunesDB"] as? [String: Any],
                          let hash = itdbInfo["hash"] as? String,
                          hash.count >= 2,
                          hash.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else {
                        continue
                    }
                    let blobURL = iOpenPodBase.appendingPathComponent("blobs/\(hash.prefix(2))/\(hash)")
                    if fileSize(at: blobURL) > minimumAuthenticBackupSize {
                        return blobURL
                    }
                }
            }
        }

        let itunesDir = iTunesDirectory(for: device)
        return ["iTunesDB.bak", "iTunesDB.backup", "iTunesDB.original_golden_backup"]
            .map { itunesDir.appendingPathComponent($0) }
            .filter { fileSize(at: $0) > minimumAuthenticBackupSize }
            .max { modificationDate(of: $0) < modificationDate(of: $1) }
    }

    public static func restoreDatabaseBackup(for device: inout iPodDevice) throws -> Bool {
        guard let backupURL = findBestBackupURL(for: device) else {
            return false
        }

        let fileManager = FileManager.default
        let itunesDir = iTunesDirectory(for: device)
        let goldenURL = itunesDir.appendingPathComponent("iTunesDB.original_golden_backup")
        if fileSize(at: backupURL) > minimumAuthenticBackupSize && !fileManager.fileExists(atPath: goldenURL.path) {
            try? fileManager.copyItem(at: backupURL, to: goldenURL)
        }

        let data = try Data(contentsOf: backupURL)
        let parsed = try iTunesDBParser().parse(data: data)
        try durableWrite(data: data, to: itunesDir.appendingPathComponent("iTunesDB"))

        device.library = parsed
        try syncLibrary(device: &device, onProgress: nil)
        return true
    }

    public static func exportDatabaseBackup(from device: iPodDevice, to destinationURL: URL) throws {
        let itdbURL = iTunesDirectory(for: device).appendingPathComponent("iTunesDB")
        guard FileManager.default.fileExists(atPath: itdbURL.path) else {
            throw NSError(domain: "MonoPod", code: 404, userInfo: [
                NSLocalizedDescriptionKey: ServiceLocalization.text("iTunesDB not found on the iPod.", "iTunesDB não encontrado no iPod.")
            ])
        }
        try Data(contentsOf: itdbURL).write(to: destinationURL, options: .atomic)
    }

    public static func restoreDatabaseBackup(from sourceURL: URL, for device: inout iPodDevice) throws {
        let data = try Data(contentsOf: sourceURL)
        guard data.count > 100 else {
            throw NSError(domain: "MonoPod", code: 400, userInfo: [
                NSLocalizedDescriptionKey: ServiceLocalization.text("Invalid or empty backup file.", "Arquivo de backup inválido ou vazio.")
            ])
        }
        let parsed = try iTunesDBParser().parse(data: data)
        try durableWrite(data: data, to: iTunesDirectory(for: device).appendingPathComponent("iTunesDB"))

        device.library = parsed
        try syncLibrary(device: &device, onProgress: nil)
    }

    public static func selectBestMusicFolder(folders: [URL]) -> URL {
        guard let first = folders.first else {
            fatalError("No music folders provided")
        }
        var bestFolder = first
        var minFiles = Int.max
        let fm = FileManager.default

        for folder in folders {
            let count = (try? fm.contentsOfDirectory(atPath: folder.path).count) ?? 0
            if count < minFiles {
                minFiles = count
                bestFolder = folder
            }
        }

        return bestFolder
    }

    public static func generateRandomFilename(extension ext: String, in folder: URL) -> String {
        let letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
        let fm = FileManager.default

        for _ in 0..<1000 {
            let name = String((0..<4).compactMap { _ in letters.randomElement() }) + ".\(ext)"
            let candidate = folder.appendingPathComponent(name)
            if !fm.fileExists(atPath: candidate.path) {
                return name
            }
        }
        return "\(UUID().uuidString.prefix(4)).\(ext)"
    }
}
