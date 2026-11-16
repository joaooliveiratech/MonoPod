import Foundation
import AVFoundation
import Accelerate

public enum AudioConversionError: LocalizedError, Sendable {
    case processFailed(String)
    case fileNotFound(URL)
    case unsupportedCodec(String)
    case conversionCancelled

    public var errorDescription: String? {
        let isPT = ServiceLocalization.isPortuguese
        switch self {
        case .processFailed(let msg):
            return isPT ? "Falha na conversão de áudio: \(msg)" : "Audio conversion failed: \(msg)"
        case .fileNotFound(let url):
            return isPT ? "Arquivo não encontrado: \(url.lastPathComponent)" : "File not found: \(url.lastPathComponent)"
        case .unsupportedCodec(let codec):
            return isPT ? "Codec não suportado para conversão: \(codec)" : "Unsupported codec for conversion: \(codec)"
        case .conversionCancelled:
            return isPT ? "Conversão de áudio cancelada pelo usuário." : "Audio conversion cancelled by user."
        }
    }
}

public enum ConvertScope: String, CaseIterable, Sendable {
    case selected
    case incompatibleOnly
    case all

    public var titlePT: String {
        switch self {
        case .selected: return "Músicas selecionadas"
        case .incompatibleOnly: return "Apenas incompatíveis / Hi-Res (>48kHz)"
        case .all: return "Todas as músicas da biblioteca"
        }
    }

    public var titleEN: String {
        switch self {
        case .selected: return "Selected songs"
        case .incompatibleOnly: return "Incompatible / Hi-Res (>48kHz) only"
        case .all: return "All songs in library"
        }
    }
}

public enum AudioConverterService {

    /// Extensions that are never natively supported by Apple classic iPod firmware
    public static let unsupportedExtensions: Set<String> = [
        "flac", "ogg", "oga", "opus", "wma", "ape", "wv", "webm"
    ]

    /// Cached path to `ffmpeg` executable so batch conversions never stat the filesystem repeatedly.
    private static let cachedFFmpegPath: String? = {
        let fm = FileManager.default
        let candidates = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/usr/bin/ffmpeg"]
        return candidates.first(where: { fm.isExecutableFile(atPath: $0) })
    }()

    public static func needsConversion(metadata meta: ExtractedMetadata, fileExtension ext: String, for device: iPodDevice) -> Bool {
        let extLower = ext.lowercased()
        if unsupportedExtensions.contains(extLower) {
            return true
        }

        let profile = iPodHardwareDatabase.profile(for: device)

        if extLower == "alac" && !profile.supportsALAC {
            return true
        }

        if meta.sampleRate > profile.maxSampleRate {
            return true
        }
        let format = meta.fileFormat.lowercased()
        if (format == "alac" || format == "m4a") && !profile.supportsALAC {
            return true
        }
        if (format == "alac" || format == "m4a") && meta.bitrate > 1350 && profile.maxBitDepth <= 16 {
            return true
        }

        return false
    }

    /// Checks if a file needs transcoding for the given iPod device
    public static func needsConversion(url: URL, for device: iPodDevice) async -> Bool {
        let ext = url.pathExtension.lowercased()
        if unsupportedExtensions.contains(ext) {
            return true
        }

        if let meta = try? await MetadataExtractor.extract(from: url) {
            return needsConversion(metadata: meta, fileExtension: ext, for: device)
        }

        return false
    }

    /// Checks if a track already in the iPod's library needs conversion
    public static func needsConversion(track: iPodTrack, for device: iPodDevice) -> Bool {
        let profile = iPodHardwareDatabase.profile(for: device)

        if track.sampleRate > profile.maxSampleRate {
            return true
        }

        let fmt = track.fileFormat.lowercased()
        if fmt == "alac" && !profile.supportsALAC {
            return true
        }

        if unsupportedExtensions.contains(fmt) {
            return true
        }

        // Detect 24-bit Hi-Res audio in library: classic iPod hardware only supports 16-bit.
        // If bitrate exceeds 1350 kbps, it's 24-bit and will cause the iPod to skip or stutter.
        if (fmt == "alac" || fmt == "m4a") && track.bitrate > 1350 && profile.maxBitDepth <= 16 {
            return true
        }

        return false
    }

    /// Converts an input audio file into the specified target AudioProfile, optionally applying
    /// EBU R128 digital headroom normalization so hot masters do not clip the iPod DAC or bleed at volume 0.
    public static func convert(
        inputURL: URL,
        targetProfile: AudioProfile,
        destinationDirectory: URL? = nil,
        normalizeAudio: Bool = true
    ) async throws -> URL {
        try Task.checkCancellation()
        guard FileManager.default.fileExists(atPath: inputURL.path) else {
            throw AudioConversionError.fileNotFound(inputURL)
        }

        let tempDir = destinationDirectory ?? FileManager.default.temporaryDirectory
        let outExtension = targetProfile.codec.fileExtension
        let outputFilename = "conv_\(UUID().uuidString.prefix(8)).\(outExtension)"
        let outputURL = tempDir.appendingPathComponent(outputFilename)

        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        // Measure programme loudness to determine if hot digital master needs headroom attenuation
        let gainDB: Double = {
            guard normalizeAudio, let measurement = try? LoudnessAnalyzer.measure(fileAt: inputURL) else {
                return 0.0
            }
            return LoudnessAnalyzer.targetConversionGainDB(for: measurement)
        }()

        // When gain attenuation is required and ffmpeg is installed, perform single-pass conversion
        // with metadata/artwork preservation, 16-bit sample format, and faststart atom ordering.
        if gainDB < -0.4 && cachedFFmpegPath != nil {
            let ffmpegNormalized = await runFFmpeg(
                inputURL: inputURL,
                outputURL: outputURL,
                profile: targetProfile,
                gainDB: gainDB
            )
            if ffmpegNormalized, Self.isValidOutputFile(at: outputURL) {
                return outputURL
            }
            try? FileManager.default.removeItem(at: outputURL)
        }

        // Prepare scaled PCM input if gain attenuation is needed and afconvert is used
        var scaledTempURL: URL?
        if gainDB < -0.4 {
            scaledTempURL = try? scaleAudioPCMWithAccelerate(inputURL: inputURL, gainDB: gainDB, tempDir: tempDir)
        }
        defer {
            if let scaledTempURL {
                try? FileManager.default.removeItem(at: scaledTempURL)
            }
        }

        let afconvertSource = scaledTempURL ?? inputURL
        let afconvertSuccess = await runAfconvert(
            inputURL: afconvertSource,
            outputURL: outputURL,
            profile: targetProfile
        )

        if afconvertSuccess && Self.isValidOutputFile(at: outputURL) {
            return outputURL
        }

        try? FileManager.default.removeItem(at: outputURL)

        let ffmpegSuccess = await runFFmpeg(
            inputURL: inputURL,
            outputURL: outputURL,
            profile: targetProfile,
            gainDB: gainDB
        )

        if ffmpegSuccess && Self.isValidOutputFile(at: outputURL) {
            return outputURL
        }

        throw AudioConversionError.processFailed(
            ServiceLocalization.text(
                "Could not convert \(inputURL.lastPathComponent). Verify that the audio format is valid.",
                "Não foi possível converter o arquivo \(inputURL.lastPathComponent). Verifique se o formato de áudio é válido."
            )
        )
    }

    private static func isValidOutputFile(at url: URL) -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
        return size > 512
    }

    /// Scales PCM audio samples using Apple Silicon Accelerate (`vDSP_vsmul`) when native attenuation is needed.
    private static func scaleAudioPCMWithAccelerate(inputURL: URL, gainDB: Double, tempDir: URL) throws -> URL? {
        let inputFile = try AVAudioFile(forReading: inputURL)
        let format = inputFile.processingFormat
        guard format.channelCount > 0, inputFile.length > 0 else { return nil }

        var linearGain = Float(pow(10.0, gainDB / 20.0))
        let scaledURL = tempDir.appendingPathComponent("scaled_\(UUID().uuidString.prefix(8)).caf")
        let outputFile = try AVAudioFile(
            forWriting: scaledURL,
            settings: format.settings,
            commonFormat: format.commonFormat,
            interleaved: format.isInterleaved
        )

        let chunkCapacity: AVAudioFrameCount = 65_536
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunkCapacity) else {
            try? FileManager.default.removeItem(at: scaledURL)
            return nil
        }

        let channels = Int(format.channelCount)
        while inputFile.framePosition < inputFile.length {
            try Task.checkCancellation()
            try inputFile.read(into: buffer, frameCount: chunkCapacity)
            let frames = Int(buffer.frameLength)
            guard frames > 0, let floatChannels = buffer.floatChannelData else { break }
            let vLength = vDSP_Length(frames)
            for ch in 0..<channels {
                vDSP_vsmul(floatChannels[ch], 1, &linearGain, floatChannels[ch], 1, vLength)
            }
            try outputFile.write(from: buffer)
        }

        return scaledURL
    }

    /// Runs /usr/bin/afconvert with discrete arguments
    private static func runAfconvert(
        inputURL: URL,
        outputURL: URL,
        profile: AudioProfile
    ) async -> Bool {
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/afconvert")

                var args: [String] = []
                let sr = profile.sampleRate

                switch profile.codec {
                case .alac:
                    // /1 specifies 16-bit format (0x00000001) required for Classic iPod hardware DACs.
                    // Without /1, 24-bit sources remain 24-bit ALAC which crashes/skips on iPod Classic.
                    args = ["-d", "alac@\(sr)/1", "-f", "m4af", inputURL.path, outputURL.path]
                case .aac:
                    let bps = max(64000, profile.bitrateKbps * 1000)
                    args = ["-d", "aac@\(sr)", "-f", "m4af", "-b", "\(bps)", inputURL.path, outputURL.path]
                case .wav:
                    args = ["-d", "LEI16@\(sr)", "-f", "WAVE", inputURL.path, outputURL.path]
                case .aiff:
                    args = ["-d", "BEI16@\(sr)", "-f", "AIFF", inputURL.path, outputURL.path]
                case .mp3:
                    // afconvert has no MP3 encoder on macOS
                    continuation.resume(returning: false)
                    return
                }

                process.arguments = args
                process.standardError = FileHandle.nullDevice
                process.standardOutput = FileHandle.nullDevice

                do {
                    try process.run()
                    process.waitUntilExit()
                    continuation.resume(returning: process.terminationStatus == 0)
                } catch {
                    continuation.resume(returning: false)
                }
            }
        }
    }

    /// Transcoding via ffmpeg with optional EBU R128 volume attenuation and faststart optimization
    private static func runFFmpeg(
        inputURL: URL,
        outputURL: URL,
        profile: AudioProfile,
        gainDB: Double = 0.0
    ) async -> Bool {
        guard let ffmpegPath = cachedFFmpegPath else {
            return false
        }

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: ffmpegPath)

                var args: [String] = ["-y", "-v", "error", "-i", inputURL.path]

                if gainDB < -0.4 {
                    args += ["-af", String(format: "volume=%.2fdB", gainDB)]
                }

                args += ["-map_metadata", "0", "-ar", "\(profile.sampleRate)"]

                switch profile.codec {
                case .alac:
                    args += ["-c:v", "copy", "-c:a", "alac", "-sample_fmt", "s16p", "-movflags", "+faststart", outputURL.path]
                case .aac:
                    args += ["-c:v", "copy", "-c:a", "aac", "-b:a", "\(profile.bitrateKbps)k", "-movflags", "+faststart", outputURL.path]
                case .mp3:
                    args += ["-c:a", "libmp3lame", "-b:a", "\(profile.bitrateKbps)k", outputURL.path]
                case .wav:
                    args += ["-c:a", "pcm_s16le", outputURL.path]
                case .aiff:
                    args += ["-c:a", "pcm_s16be", outputURL.path]
                }

                process.arguments = args
                process.standardError = FileHandle.nullDevice
                process.standardOutput = FileHandle.nullDevice

                do {
                    try process.run()
                    process.waitUntilExit()
                    continuation.resume(returning: process.terminationStatus == 0)
                } catch {
                    continuation.resume(returning: false)
                }
            }
        }
    }

    /// Resolves the full URL for a track stored on the iPod
    public static func trackFileURL(track: iPodTrack, device: iPodDevice) -> URL? {
        trackFileURL(track: track, mountPath: device.mountPath)
    }

    /// Resolves the full URL for a track stored on an iPod mount path
    public static func trackFileURL(track: iPodTrack, mountPath: URL) -> URL? {
        let separators = CharacterSet(charactersIn: ":/\\")
        let components = track.ipodPath.components(separatedBy: separators).filter { !$0.isEmpty }
        guard !components.isEmpty else { return nil }

        var url = mountPath
        for c in components {
            url = url.appendingPathComponent(c)
        }
        return url
    }

    /// Transcodes a track's audio file on disk and returns the updated `iPodTrack` model (parallel-safe, does not mutate `iPodDevice`).
    public static func transcodeTrackFile(
        track: iPodTrack,
        targetProfile: AudioProfile,
        mountPath: URL,
        onProgress: (@Sendable (Double, String) -> Void)? = nil
    ) async throws -> iPodTrack {
        try Task.checkCancellation()
        guard let sourceURL = trackFileURL(track: track, mountPath: mountPath),
              FileManager.default.fileExists(atPath: sourceURL.path) else {
            throw AudioConversionError.fileNotFound(URL(fileURLWithPath: track.ipodPath))
        }

        let existingLyrics = await LyricsService.readLyrics(from: sourceURL)

        onProgress?(0.15, ServiceLocalization.text(
            "Converting '\(track.title)'...",
            "Convertendo áudio de '\(track.title)'..."
        ))

        let convertedURL = try await convert(inputURL: sourceURL, targetProfile: targetProfile, normalizeAudio: true)
        defer {
            try? FileManager.default.removeItem(at: convertedURL)
        }

        try Task.checkCancellation()

        // Restore lyrics if present on original file
        if let existingLyrics, !existingLyrics.isEmpty {
            try? LyricsService.writeLyrics(existingLyrics, to: convertedURL)
        }

        // Measure calibrated Sound Check & DAC Volume Adjustment on the converted file
        let volumeCalibration = LoudnessAnalyzer.analyzeTrackVolume(forFileAt: convertedURL)
        let updatedMeta = try? await MetadataExtractor.extract(from: convertedURL)

        onProgress?(0.75, ServiceLocalization.text(
            "Updating '\(track.title)' on iPod...",
            "Atualizando '\(track.title)' no iPod..."
        ))

        let parentDir = sourceURL.deletingLastPathComponent()
        let folderName = parentDir.lastPathComponent
        let newExt = targetProfile.codec.fileExtension
        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let targetFilename = "\(baseName).\(newExt)"
        let finalDestinationURL = parentDir.appendingPathComponent(targetFilename)

        let fileManager = FileManager.default
        let stagingDestinationURL = parentDir.appendingPathComponent(".conv_\(UUID().uuidString.prefix(6))_\(targetFilename)")
        do {
            try BufferedFileCopier.copy(from: convertedURL, to: stagingDestinationURL)
            if sourceURL.path != finalDestinationURL.path && fileManager.fileExists(atPath: sourceURL.path) {
                try? fileManager.removeItem(at: sourceURL)
            }
            if fileManager.fileExists(atPath: finalDestinationURL.path) {
                try fileManager.removeItem(at: finalDestinationURL)
            }
            try fileManager.moveItem(at: stagingDestinationURL, to: finalDestinationURL)
        } catch {
            try? fileManager.removeItem(at: stagingDestinationURL)
            throw error
        }

        let newFileSize = BufferedFileCopier.fileSize(at: finalDestinationURL) ?? track.fileSize
        let newIpodPath = ":iPod_Control:Music:\(folderName):\(targetFilename)"

        var updatedTrack = track
        updatedTrack.fileFormat = targetProfile.codec == .alac ? "alac" : newExt
        updatedTrack.ipodPath = newIpodPath
        updatedTrack.fileSize = newFileSize
        if let dur = updatedMeta?.durationMs, dur > 0 {
            updatedTrack.durationMs = dur
        }
        if let sr = updatedMeta?.sampleRate, sr > 0 {
            updatedTrack.sampleRate = sr
        } else {
            updatedTrack.sampleRate = targetProfile.sampleRate
        }
        if let br = updatedMeta?.bitrate, br > 0 {
            updatedTrack.bitrate = br
        } else {
            updatedTrack.bitrate = targetProfile.bitrateKbps
        }
        if let volumeCalibration {
            updatedTrack.soundCheck = volumeCalibration.soundCheck
            updatedTrack.volumeAdjustment = volumeCalibration.volumeAdjustment
        } else if updatedTrack.volumeAdjustment > LoudnessAnalyzer.hardwareZeroMuteFloorAdjustment {
            updatedTrack.soundCheck = max(LoudnessAnalyzer.hardwareZeroMuteMinSoundCheck, updatedTrack.soundCheck)
            updatedTrack.volumeAdjustment = LoudnessAnalyzer.hardwareZeroMuteFloorAdjustment
        }
        if let updatedMeta, updatedMeta.sampleCount > 0 {
            updatedTrack.pregap = updatedMeta.pregap
            updatedTrack.sampleCount = updatedMeta.sampleCount
            updatedTrack.postgap = updatedMeta.postgap
            updatedTrack.gaplessData = updatedMeta.gaplessData
            updatedTrack.gaplessTrackFlag = updatedMeta.gaplessTrackFlag
        }

        onProgress?(1.0, track.title)
        return updatedTrack
    }

    /// Replaces an existing track in the iPod's library with a converted version
    public static func transcodeExistingTrack(
        track: iPodTrack,
        targetProfile: AudioProfile,
        in device: inout iPodDevice,
        onProgress: (@Sendable (Double, String) -> Void)? = nil
    ) async throws -> iPodTrack {
        let updatedTrack = try await transcodeTrackFile(
            track: track,
            targetProfile: targetProfile,
            mountPath: device.mountPath,
            onProgress: onProgress
        )

        guard var library = device.library,
              let idx = library.tracks.firstIndex(where: { $0.id == track.id }) else {
            return updatedTrack
        }

        library.tracks[idx] = updatedTrack
        device.library = library

        return updatedTrack
    }
}
