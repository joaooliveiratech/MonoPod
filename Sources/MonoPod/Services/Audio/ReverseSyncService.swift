import Foundation
import AppKit

public enum ReverseSyncError: LocalizedError, Sendable {
    case deviceNotMounted
    case destinationNotWritable(URL)
    case cancelled
    case trackSourceNotFound(String)
    case exportFailed(String)

    public var errorDescription: String? {
        switch self {
        case .deviceNotMounted:
            return "iPod não está conectado ou montado."
        case .destinationNotWritable(let url):
            return "Não foi possível gravar na pasta de destino: \(url.path)"
        case .cancelled:
            return "Exportação cancelada pelo usuário."
        case .trackSourceNotFound(let path):
            return "Arquivo original não encontrado no iPod: \(path)"
        case .exportFailed(let reason):
            return "Falha durante exportação: \(reason)"
        }
    }
}

public actor ReverseSyncService {
    public static let shared = ReverseSyncService()

    public init() {}

    // MARK: - Sanitization Helpers

    public static func sanitizePathSegment(_ name: String, fallback: String = "Unknown") -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return fallback }

        // Illegal characters in macOS/Unix and FAT/APFS: /, :, \, ?, *, ", <, >, |, control chars
        var sanitized = trimmed
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .replacingOccurrences(of: "?", with: "")
            .replacingOccurrences(of: "*", with: "")
            .replacingOccurrences(of: "\"", with: "'")
            .replacingOccurrences(of: "<", with: "")
            .replacingOccurrences(of: ">", with: "")
            .replacingOccurrences(of: "|", with: "")

        // Strip leading periods or hidden file prefixes
        while sanitized.hasPrefix(".") {
            sanitized.removeFirst()
        }

        sanitized = sanitized.trimmingCharacters(in: .whitespacesAndNewlines)
        return sanitized.isEmpty ? fallback : sanitized
    }

    public static func destinationSubpath(for track: iPodTrack, format: ReverseSyncFolderFormat) -> (subfolder: String, filename: String) {
        let artist = sanitizePathSegment(track.artist, fallback: "Unknown Artist")
        let album = sanitizePathSegment(track.album, fallback: "Unknown Album")
        let title = sanitizePathSegment(track.title, fallback: "Unknown Title")
        let ext = sanitizePathSegment(track.fileFormat.isEmpty ? "mp3" : track.fileFormat, fallback: "mp3").lowercased()

        let numPrefix = track.trackNumber > 0 ? String(format: "%02d - ", track.trackNumber) : ""
        let filename = "\(numPrefix)\(title).\(ext)"

        switch format {
        case .artistAlbum:
            return (subfolder: "\(artist)/\(album)", filename: filename)
        case .artistAlbumFlat:
            return (subfolder: "\(artist) - \(album)", filename: filename)
        case .artistOnly:
            return (subfolder: artist, filename: filename)
        case .flat:
            let flatFilename = "\(artist) - \(numPrefix)\(title).\(ext)"
            return (subfolder: "", filename: flatFilename)
        }
    }

    public static func uniqueDestinationURL(baseFolder: URL, subfolder: String, filename: String) -> URL {
        let folderURL = subfolder.isEmpty ? baseFolder : baseFolder.appendingPathComponent(subfolder)
        let nameWithoutExt = (filename as NSString).deletingPathExtension
        let ext = (filename as NSString).pathExtension

        var targetURL = folderURL.appendingPathComponent(filename)
        var counter = 1

        let fm = FileManager.default
        while fm.fileExists(atPath: targetURL.path) {
            let uniqueName: String
            if ext.isEmpty {
                uniqueName = "\(nameWithoutExt) (\(counter))"
            } else {
                uniqueName = "\(nameWithoutExt) (\(counter)).\(ext)"
            }
            targetURL = folderURL.appendingPathComponent(uniqueName)
            counter += 1
        }

        return targetURL
    }

    // MARK: - Main Export Execution

    public func export(
        configuration: ReverseSyncConfiguration,
        mountPath: URL,
        artworkProvider: (@Sendable (iPodTrack) async -> Data?)? = nil,
        progressHandler: (@Sendable (ReverseSyncProgress) -> Void)? = nil
    ) async throws -> ReverseSyncResult {
        let tracks = configuration.scope.tracks
        guard !tracks.isEmpty else {
            return ReverseSyncResult(
                totalRequested: 0,
                successfullyExported: 0,
                failedCount: 0,
                importedToAppleMusic: 0,
                destinationFolder: configuration.destinationFolder,
                exportedFiles: []
            )
        }

        let fm = FileManager.default
        do {
            try fm.createDirectory(at: configuration.destinationFolder, withIntermediateDirectories: true)
        } catch {
            throw ReverseSyncError.destinationNotWritable(configuration.destinationFolder)
        }

        var exportedURLs: [URL] = []
        var errors: [String] = []

        let total = tracks.count

        for (index, track) in tracks.enumerated() {
            if Task.isCancelled {
                throw ReverseSyncError.cancelled
            }

            let fraction = Double(index) / Double(total)
            progressHandler?(ReverseSyncProgress(
                currentTrackIndex: index + 1,
                totalTracks: total,
                currentTrackTitle: track.title.isEmpty ? "Track \(index + 1)" : track.title,
                currentTrackArtist: track.artist,
                fractionCompleted: fraction
            ))

            // 1. Resolve source file on iPod
            guard let sourceURL = AudioPlayerService.resolveFilePath(ipodPath: track.ipodPath, mountPath: mountPath) else {
                errors.append("File not found on iPod: \(track.title) - \(track.ipodPath)")
                continue
            }

            // 2. Prepare destination path
            let (subfolder, filename) = Self.destinationSubpath(for: track, format: configuration.folderFormat)
            let folderURL = subfolder.isEmpty ? configuration.destinationFolder : configuration.destinationFolder.appendingPathComponent(subfolder)

            do {
                if !fm.fileExists(atPath: folderURL.path) {
                    try fm.createDirectory(at: folderURL, withIntermediateDirectories: true)
                }

                let targetURL = Self.uniqueDestinationURL(baseFolder: configuration.destinationFolder, subfolder: subfolder, filename: filename)

                // 3. Copy file
                try fm.copyItem(at: sourceURL, to: targetURL)

                // 4. Optionally embed complete metadata, artwork and lyrics
                if configuration.embedArtworkAndLyrics {
                    var artData: Data? = nil
                    if let artworkProvider {
                        artData = await artworkProvider(track)
                    }

                    // Direct extraction fallback from source file if provider returned nil
                    if artData == nil || artData!.isEmpty {
                        artData = AudioMetadataWriter.extractArtworkData(from: sourceURL)
                    }

                    var lyricsStr: String? = nil
                    if track.hasLyrics {
                        lyricsStr = await LyricsService.readLyrics(from: sourceURL)
                    }

                    do {
                        try AudioMetadataWriter.writeMetadata(
                            for: track,
                            artworkData: artData,
                            lyrics: lyricsStr,
                            to: targetURL
                        )
                    } catch {
                        print("[ReverseSync] Warning: Failed to embed metadata in \(targetURL.lastPathComponent): \(error)")
                    }
                }

                exportedURLs.append(targetURL)
            } catch {
                errors.append("Failed to copy \(track.title): \(error.localizedDescription)")
            }
        }

        // 5. Apple Music import if requested
        var appleMusicCount = 0
        if configuration.destinationMode == .folderAndAppleMusic && !exportedURLs.isEmpty {
            progressHandler?(ReverseSyncProgress(
                currentTrackIndex: total,
                totalTracks: total,
                currentTrackTitle: "Importing to Apple Music...",
                currentTrackArtist: "",
                fractionCompleted: 0.95,
                isImportingToAppleMusic: true
            ))

            do {
                appleMusicCount = try await Self.importToAppleMusic(
                    fileURLs: exportedURLs,
                    createPlaylist: configuration.createPlaylistInAppleMusic,
                    playlistName: configuration.appleMusicPlaylistName ?? configuration.scope.suggestedPlaylistName
                )
            } catch {
                errors.append("Apple Music import notice: \(error.localizedDescription)")
            }
        }

        progressHandler?(ReverseSyncProgress(
            currentTrackIndex: total,
            totalTracks: total,
            currentTrackTitle: "Done",
            currentTrackArtist: "",
            fractionCompleted: 1.0
        ))

        return ReverseSyncResult(
            totalRequested: total,
            successfullyExported: exportedURLs.count,
            failedCount: tracks.count - exportedURLs.count,
            importedToAppleMusic: appleMusicCount,
            destinationFolder: configuration.destinationFolder,
            exportedFiles: exportedURLs,
            errorMessages: errors
        )
    }

    // MARK: - Apple Music Automation

    public static func generateAppleScript(fileURLs: [URL], playlistName: String?) -> String {
        let posixList = fileURLs.map { url in
            let escaped = url.path.replacingOccurrences(of: "\"", with: "\\\"")
            return "POSIX file \"\(escaped)\""
        }.joined(separator: ", ")

        if let playlistName = playlistName?.trimmingCharacters(in: .whitespacesAndNewlines), !playlistName.isEmpty {
            let escapedName = playlistName.replacingOccurrences(of: "\"", with: "\\\"")
            return """
            tell application "Music"
                set fileList to {\(posixList)}
                if not (exists user playlist "\(escapedName)") then
                    make new user playlist with properties {name:"\(escapedName)"}
                end if
                set targetPlaylist to user playlist "\(escapedName)"
                repeat with aFile in fileList
                    try
                        add aFile to targetPlaylist
                    end try
                end repeat
            end tell
            """
        } else {
            return """
            tell application "Music"
                set fileList to {\(posixList)}
                repeat with aFile in fileList
                    try
                        add aFile
                    end try
                end repeat
            end tell
            """
        }
    }

    public static func importToAppleMusic(fileURLs: [URL], createPlaylist: Bool, playlistName: String?) async throws -> Int {
        guard !fileURLs.isEmpty else { return 0 }

        let targetPlaylistName = createPlaylist ? playlistName : nil
        let scriptSource = generateAppleScript(fileURLs: fileURLs, playlistName: targetPlaylistName)

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                process.arguments = ["-e", scriptSource]

                let errorPipe = Pipe()
                process.standardError = errorPipe

                do {
                    try process.run()
                    process.waitUntilExit()

                    if process.terminationStatus == 0 {
                        continuation.resume(returning: fileURLs.count)
                    } else {
                        let errData = errorPipe.fileHandleForReading.readDataToEndOfFile()
                        let errMsg = String(data: errData, encoding: .utf8) ?? "Unknown AppleScript error"
                        continuation.resume(throwing: ReverseSyncError.exportFailed("Apple Music error: \(errMsg)"))
                    }
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
