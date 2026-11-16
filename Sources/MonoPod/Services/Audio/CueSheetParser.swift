import AVFoundation
import Foundation

public struct CueTrackEntry: Sendable, Equatable {
    public var trackNumber: Int
    public var title: String
    public var performer: String
    public var startSeconds: Double
    public var endSeconds: Double?

    public init(
        trackNumber: Int,
        title: String,
        performer: String,
        startSeconds: Double,
        endSeconds: Double? = nil
    ) {
        self.trackNumber = trackNumber
        self.title = title
        self.performer = performer
        self.startSeconds = startSeconds
        self.endSeconds = endSeconds
    }
}

public struct CueSheetDocument: Sendable, Equatable {
    public var albumTitle: String
    public var albumPerformer: String
    public var genre: String
    public var year: Int
    public var referencedAudioFileName: String
    public var tracks: [CueTrackEntry]

    public init(
        albumTitle: String = "",
        albumPerformer: String = "",
        genre: String = "",
        year: Int = 0,
        referencedAudioFileName: String = "",
        tracks: [CueTrackEntry] = []
    ) {
        self.albumTitle = albumTitle
        self.albumPerformer = albumPerformer
        self.genre = genre
        self.year = year
        self.referencedAudioFileName = referencedAudioFileName
        self.tracks = tracks
    }
}

public struct CueSplitTrackItem: Sendable {
    public let audioURL: URL
    public let title: String
    public let artist: String
    public let album: String
    public let albumArtist: String
    public let genre: String
    public let year: Int
    public let trackNumber: Int
    public let totalTracks: Int
}

public enum CueSheetParser {
    /// Parses a `.cue` text string into a `CueSheetDocument`.
    public static func parse(content: String) -> CueSheetDocument {
        var doc = CueSheetDocument()
        var currentTrackNumber: Int?
        var currentTrackTitle = ""
        var currentTrackPerformer = ""
        var currentTrackStart: Double?

        func flushCurrentTrack() {
            guard let trackNum = currentTrackNumber, let start = currentTrackStart else { return }
            let title = currentTrackTitle.isEmpty ? "Track \(trackNum)" : currentTrackTitle
            let performer = currentTrackPerformer.isEmpty ? doc.albumPerformer : currentTrackPerformer
            doc.tracks.append(CueTrackEntry(
                trackNumber: trackNum,
                title: title,
                performer: performer,
                startSeconds: start
            ))
        }

        let lines = content.components(separatedBy: .newlines)
        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            let upper = line.uppercased()
            if upper.hasPrefix("REM GENRE ") {
                let rawGenre = String(line.dropFirst("REM GENRE ".count))
                doc.genre = unquote(rawGenre)
            } else if upper.hasPrefix("REM DATE ") {
                let rawDate = unquote(String(line.dropFirst("REM DATE ".count)))
                if let yr = Int(rawDate.prefix(4)) {
                    doc.year = yr
                }
            } else if upper.hasPrefix("FILE ") {
                if let quoted = firstQuotedString(in: line) {
                    doc.referencedAudioFileName = quoted
                } else {
                    let parts = line.split(whereSeparator: \.isWhitespace)
                    if parts.count >= 2 {
                        doc.referencedAudioFileName = String(parts[1])
                    }
                }
            } else if upper.hasPrefix("TRACK ") {
                flushCurrentTrack()
                let parts = line.split(whereSeparator: \.isWhitespace)
                if parts.count >= 2, let num = Int(parts[1]) {
                    currentTrackNumber = num
                } else {
                    currentTrackNumber = doc.tracks.count + 1
                }
                currentTrackTitle = ""
                currentTrackPerformer = ""
                currentTrackStart = nil
            } else if upper.hasPrefix("TITLE ") {
                let value = extractValue(from: line, commandLength: "TITLE ".count)
                if currentTrackNumber == nil {
                    doc.albumTitle = value
                } else {
                    currentTrackTitle = value
                }
            } else if upper.hasPrefix("PERFORMER ") {
                let value = extractValue(from: line, commandLength: "PERFORMER ".count)
                if currentTrackNumber == nil {
                    doc.albumPerformer = value
                } else {
                    currentTrackPerformer = value
                }
            } else if upper.hasPrefix("INDEX 01 ") {
                let timeStr = String(line.dropFirst("INDEX 01 ".count)).trimmingCharacters(in: .whitespaces)
                if let seconds = parseCueTimestamp(timeStr) {
                    currentTrackStart = seconds
                }
            } else if upper.hasPrefix("INDEX 00 ") && currentTrackStart == nil {
                let timeStr = String(line.dropFirst("INDEX 00 ".count)).trimmingCharacters(in: .whitespaces)
                if let seconds = parseCueTimestamp(timeStr) {
                    currentTrackStart = seconds
                }
            }
        }

        flushCurrentTrack()

        // Populate endSeconds of each track from the next track's startSeconds
        for idx in doc.tracks.indices where idx + 1 < doc.tracks.count {
            doc.tracks[idx].endSeconds = doc.tracks[idx + 1].startSeconds
        }

        return doc
    }

    public static func parseFile(at url: URL) -> CueSheetDocument? {
        guard let rawData = try? Data(contentsOf: url) else { return nil }
        let content = String(data: rawData, encoding: .utf8)
            ?? String(data: rawData, encoding: .isoLatin1)
            ?? String(data: rawData, encoding: .windowsCP1252)
        guard let content else { return nil }
        let doc = parse(content: content)
        return doc.tracks.isEmpty ? nil : doc
    }

    /// Converts `MM:SS:FF` (where FF is 1/75th of a second CD sector frame) into seconds.
    public static func parseCueTimestamp(_ raw: String) -> Double? {
        let token = raw.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? raw
        let parts = token.split(separator: ":")
        guard parts.count == 3,
              let minutes = Int(parts[0]),
              let seconds = Int(parts[1]),
              let frames = Int(parts[2]),
              minutes >= 0, (0..<60).contains(seconds), (0..<75).contains(frames) else {
            return nil
        }
        return Double(minutes * 60 + seconds) + (Double(frames) / 75.0)
    }

    /// Resolves the audio file referenced by a `.cue` file in the same directory.
    public static func resolveAudioFile(for cueURL: URL, document: CueSheetDocument) -> URL? {
        let dir = cueURL.deletingLastPathComponent()
        let fileManager = FileManager.default
        if !document.referencedAudioFileName.isEmpty {
            let direct = dir.appendingPathComponent(document.referencedAudioFileName)
            if fileManager.fileExists(atPath: direct.path) {
                return direct
            }
        }
        // Fallback: look for an audio file with the same base name as the .cue file
        let stem = cueURL.deletingPathExtension().lastPathComponent
        let candidateExts = ["flac", "wav", "aiff", "m4a", "alac", "mp3", "ogg"]
        for ext in candidateExts {
            let candidate = dir.appendingPathComponent("\(stem).\(ext)")
            if fileManager.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }

    /// Splits the single-file album referenced by `cueURL` into temporary audio files ready for import.
    public static func splitAlbum(
        cueURL: URL,
        targetProfile: AudioProfile,
        onProgress: (@Sendable (Double, String) -> Void)? = nil
    ) async throws -> [CueSplitTrackItem] {
        guard let doc = parseFile(at: cueURL),
              let sourceAudioURL = resolveAudioFile(for: cueURL, document: doc) else {
            throw NSError(domain: "CueSheetParser", code: 404, userInfo: [
                NSLocalizedDescriptionKey: ServiceLocalization.text(
                    "Referenced audio file not found for \(cueURL.lastPathComponent).",
                    "Arquivo de áudio referenciado não encontrado para \(cueURL.lastPathComponent)."
                )
            ])
        }

        let totalTracks = doc.tracks.count
        var splitItems: [CueSplitTrackItem] = []
        splitItems.reserveCapacity(totalTracks)

        for (index, entry) in doc.tracks.enumerated() {
            try Task.checkCancellation()
            let fraction = Double(index) / Double(max(1, totalTracks))
            onProgress?(fraction, entry.title)

            let segmentURL = try await extractTrackSegment(
                from: sourceAudioURL,
                startSeconds: entry.startSeconds,
                endSeconds: entry.endSeconds,
                targetProfile: targetProfile
            )

            splitItems.append(CueSplitTrackItem(
                audioURL: segmentURL,
                title: entry.title,
                artist: entry.performer.isEmpty ? (doc.albumPerformer.isEmpty ? "Unknown Artist" : doc.albumPerformer) : entry.performer,
                album: doc.albumTitle.isEmpty ? cueURL.deletingPathExtension().lastPathComponent : doc.albumTitle,
                albumArtist: doc.albumPerformer,
                genre: doc.genre,
                year: doc.year,
                trackNumber: entry.trackNumber,
                totalTracks: totalTracks
            ))
        }

        return splitItems
    }

    private static func extractTrackSegment(
        from sourceURL: URL,
        startSeconds: Double,
        endSeconds: Double?,
        targetProfile: AudioProfile
    ) async throws -> URL {
        let outExt = targetProfile.codec.fileExtension
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("monopod_cue_\(UUID().uuidString).\(outExt)")

        if let ffmpegPath = findFFmpeg() {
            var args = [
                "-y",
                "-ss", String(format: "%.3f", max(0, startSeconds))
            ]
            if let endSeconds, endSeconds > startSeconds {
                args.append(contentsOf: ["-to", String(format: "%.3f", endSeconds)])
            }
            args.append(contentsOf: [
                "-i", sourceURL.path,
                "-vn",
                "-ar", "\(targetProfile.sampleRate)",
                "-ac", "2"
            ])

            switch targetProfile.codec {
            case .alac:
                args.append(contentsOf: ["-c:a", "alac", "-movflags", "+faststart"])
            case .aac:
                args.append(contentsOf: ["-c:a", "aac", "-b:a", "\(targetProfile.bitrateKbps)k", "-movflags", "+faststart"])
            case .mp3:
                args.append(contentsOf: ["-c:a", "libmp3lame", "-b:a", "\(targetProfile.bitrateKbps)k"])
            case .wav:
                args.append(contentsOf: ["-c:a", "pcm_s16le"])
            case .aiff:
                args.append(contentsOf: ["-c:a", "pcm_s16be"])
            }
            args.append(outputURL.path)

            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: ffmpegPath)
            proc.arguments = args
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            try proc.run()
            proc.waitUntilExit()

            if proc.terminationStatus == 0, FileManager.default.fileExists(atPath: outputURL.path) {
                return outputURL
            }
        }

        // CoreAudio AVAudioFile fallback for native formats
        let inputFile = try AVAudioFile(forReading: sourceURL)
        let format = inputFile.processingFormat
        let sampleRate = format.sampleRate
        let startFrame = AVAudioFramePosition(max(0, startSeconds) * sampleRate)
        let totalFrames = inputFile.length
        let endFrame = endSeconds.map { min(totalFrames, AVAudioFramePosition($0 * sampleRate)) } ?? totalFrames
        guard endFrame > startFrame else {
            throw AudioConversionError.processFailed("Invalid CUE segment range")
        }

        let wavTempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("monopod_cue_pcm_\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: wavTempURL) }

        inputFile.framePosition = startFrame
        let outputFile = try AVAudioFile(forWriting: wavTempURL, settings: format.settings)
        let chunkFrames: AVAudioFrameCount = 32_768
        var remaining = endFrame - startFrame

        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunkFrames) else {
            throw AudioConversionError.processFailed("Buffer allocation failed")
        }

        while remaining > 0 {
            let toRead = AVAudioFrameCount(min(AVAudioFramePosition(chunkFrames), remaining))
            try inputFile.read(into: buffer, frameCount: toRead)
            guard buffer.frameLength > 0 else { break }
            try outputFile.write(from: buffer)
            remaining -= AVAudioFramePosition(buffer.frameLength)
        }

        return try await AudioConverterService.convert(inputURL: wavTempURL, targetProfile: targetProfile)
    }

    private static func findFFmpeg() -> String? {
        for path in ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/usr/bin/ffmpeg"] {
            if FileManager.default.isExecutableFile(atPath: path) {
                return path
            }
        }
        return nil
    }

    private static func extractValue(from line: String, commandLength: Int) -> String {
        let rest = String(line.dropFirst(commandLength)).trimmingCharacters(in: .whitespaces)
        return unquote(rest)
    }

    private static func unquote(_ str: String) -> String {
        var s = str.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.count >= 2 && s.hasPrefix("\"") && s.hasSuffix("\"") {
            s.removeFirst()
            s.removeLast()
        }
        return s
    }

    private static func firstQuotedString(in line: String) -> String? {
        guard let firstQuote = line.firstIndex(of: "\"") else { return nil }
        let afterFirst = line.index(after: firstQuote)
        guard afterFirst < line.endIndex,
              let secondQuote = line[afterFirst...].firstIndex(of: "\"") else {
            return nil
        }
        return String(line[afterFirst..<secondQuote])
    }
}
