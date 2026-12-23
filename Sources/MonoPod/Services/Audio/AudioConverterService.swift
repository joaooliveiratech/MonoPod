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

public struct AudioConversionEngineCapabilities: Sendable {
    public let ffmpegPath: String?
    public let hasAACAudioToolbox: Bool
    public let hasALACAudioToolbox: Bool
    public let hasLibMP3Lame: Bool
    public let hasSoxrResampler: Bool
    public let hasAfconvert: Bool

    public var hasFFmpeg: Bool { ffmpegPath != nil }

    public func engineBadge(for codec: AudioCodecType) -> String {
        switch codec {
        case .aac:
            if hasFFmpeg && hasAACAudioToolbox {
                return hasSoxrResampler ? "FFmpeg • Apple AudioToolbox (aac_at) + SoXR" : "FFmpeg • Apple AudioToolbox (aac_at)"
            }
            return hasAfconvert ? "Apple CoreAudio (afconvert VBR)" : "FFmpeg AAC"
        case .alac:
            if hasFFmpeg {
                return hasSoxrResampler ? "FFmpeg ALAC 16-bit + SoXR" : "FFmpeg ALAC 16-bit (TPDF Dither)"
            }
            return "Apple CoreAudio (afconvert ALAC)"
        case .mp3:
            return hasLibMP3Lame ? "FFmpeg • LAME MP3 (ID3v2.3)" : "FFmpeg MP3"
        case .wav, .aiff:
            return hasFFmpeg ? "FFmpeg PCM 16-bit (TPDF Dither)" : "Apple CoreAudio (afconvert PCM)"
        }
    }
}

public enum AudioConverterService {

    /// Extensions that are never natively supported by Apple classic iPod firmware
    public static let unsupportedExtensions: Set<String> = [
        "flac", "ogg", "oga", "opus", "wma", "ape", "wv", "webm", "dsf", "dff", "mka", "mpc", "tta"
    ]

    /// Cached runtime capabilities for FFmpeg (AudioToolbox, LAME, SoXR) and Apple `afconvert`.
    public static let engineCapabilities: AudioConversionEngineCapabilities = {
        let fm = FileManager.default
        let candidates = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/usr/bin/ffmpeg"]
        let ffmpegPath = candidates.first(where: { fm.isExecutableFile(atPath: $0) })
        let hasAfconvert = fm.isExecutableFile(atPath: "/usr/bin/afconvert")

        guard let ffmpegPath else {
            return AudioConversionEngineCapabilities(
                ffmpegPath: nil,
                hasAACAudioToolbox: false,
                hasALACAudioToolbox: false,
                hasLibMP3Lame: false,
                hasSoxrResampler: false,
                hasAfconvert: hasAfconvert
            )
        }

        let encodersOutput = runQuickProbe(executable: ffmpegPath, arguments: ["-hide_banner", "-encoders"])
        let buildConfOutput = runQuickProbe(executable: ffmpegPath, arguments: ["-hide_banner", "-buildconf"])

        return AudioConversionEngineCapabilities(
            ffmpegPath: ffmpegPath,
            hasAACAudioToolbox: encodersOutput.contains(" aac_at "),
            hasALACAudioToolbox: encodersOutput.contains(" alac_at "),
            hasLibMP3Lame: encodersOutput.contains(" libmp3lame "),
            hasSoxrResampler: buildConfOutput.contains("--enable-libsoxr"),
            hasAfconvert: hasAfconvert
        )
    }()

    private static func runQuickProbe(executable: String, arguments: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return String(decoding: data, as: UTF8.self)
        } catch {
            return ""
        }
    }

    public static func recommendedProfile(for device: iPodDevice) -> AudioProfile {
        iPodHardwareDatabase.profile(for: device).recommendedProfile
    }

    public static func needsConversion(metadata meta: ExtractedMetadata, fileExtension ext: String, for device: iPodDevice) -> Bool {
        let extLower = ext.lowercased()
        if unsupportedExtensions.contains(extLower) {
            return true
        }

        let profile = iPodHardwareDatabase.profile(for: device)
        let format = meta.fileFormat.lowercased()
        let isALAC = extLower == "alac" || format == "alac"
        let isAAC = !isALAC && (extLower == "aac" || extLower == "m4a" || extLower == "m4b" || format == "aac" || format == "m4a" || format == "m4b")

        if isALAC && !profile.supportsALAC {
            return true
        }

        if isAAC && !profile.supportsAAC {
            return true
        }

        if meta.sampleRate > profile.maxSampleRate {
            return true
        }

        if meta.bitDepth > profile.maxBitDepth {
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

        let profile = iPodHardwareDatabase.profile(for: device)
        if ext == "alac" && !profile.supportsALAC {
            return true
        }
        if (ext == "aac" || ext == "m4a" || ext == "m4b") && !profile.supportsAAC {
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
        if unsupportedExtensions.contains(fmt) {
            return true
        }

        if fmt == "alac" && !profile.supportsALAC {
            return true
        }

        if (fmt == "aac" || fmt == "m4a" || fmt == "m4b") && !profile.supportsAAC {
            return true
        }

        // Detect 24-bit Hi-Res audio in library: classic iPod hardware only supports 16-bit.
        // If bitrate exceeds 1350 kbps, it's 24-bit and will cause the iPod to skip or stutter.
        if (fmt == "alac" || fmt == "m4a") && track.bitrate > 1350 && profile.maxBitDepth <= 16 {
            return true
        }

        return false
    }

    /// Returns `true` when an iPod library track already satisfies the target profile and device constraints,
    /// allowing batch conversion to skip it and avoid unnecessary re-encoding (especially for lossy codecs).
    public static func isAlreadyMatchingProfile(
        track: iPodTrack,
        targetProfile: AudioProfile,
        for device: iPodDevice
    ) -> Bool {
        if needsConversion(track: track, for: device) {
            return false
        }

        let fmt = track.fileFormat.lowercased()
        let sampleRateOK = track.sampleRate <= 0 || track.sampleRate <= targetProfile.sampleRate

        switch targetProfile.codec {
        case .alac:
            return fmt == "alac" && sampleRateOK
        case .aac:
            let isAAC = fmt == "aac" || fmt == "m4a" || fmt == "m4b"
            // If bitrate is already within a reasonable tolerance of target (or lower), avoid lossy-to-lossy re-encode
            let bitrateOK = track.bitrate <= 0 || track.bitrate <= targetProfile.bitrateKbps + 48
            return isAAC && sampleRateOK && bitrateOK
        case .mp3:
            let bitrateOK = track.bitrate <= 0 || track.bitrate <= targetProfile.bitrateKbps + 32
            return fmt == "mp3" && sampleRateOK && bitrateOK
        case .wav:
            return fmt == "wav" && sampleRateOK
        case .aiff:
            return (fmt == "aiff" || fmt == "aif") && sampleRateOK
        }
    }

    /// Converts an input audio file into the specified target AudioProfile.
    /// Preserves original audio dynamics and bit-perfect lossless loudness by default (`normalizeAudio = false`);
    /// non-destructive Apple Sound Check metadata is written separately in iTunesDB.
    public static func convert(
        inputURL: URL,
        targetProfile: AudioProfile,
        destinationDirectory: URL? = nil,
        normalizeAudio: Bool = false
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

        // Primary path when FFmpeg is installed:
        // Single-pass conversion using Apple AudioToolbox (`aac_at`), 16-bit ALAC, or LAME MP3 (ID3v2.3)
        // with high-precision resampling (SoXR when available + TPDF dither), full metadata/chapters,
        // embedded artwork preservation, and +faststart atom ordering.
        if engineCapabilities.hasFFmpeg {
            let ffmpegSuccess = await runFFmpeg(
                inputURL: inputURL,
                outputURL: outputURL,
                profile: targetProfile,
                gainDB: gainDB,
                preserveArtwork: true
            )
            if ffmpegSuccess && Self.isValidOutputFile(at: outputURL) {
                return outputURL
            }
            try? FileManager.default.removeItem(at: outputURL)

            // Retry without video/artwork stream copy in case the source had an exotic cover codec
            // (e.g. WebP/BMP) that MP4/M4A cannot mux as `attached_pic`.
            let ffmpegAudioOnlySuccess = await runFFmpeg(
                inputURL: inputURL,
                outputURL: outputURL,
                profile: targetProfile,
                gainDB: gainDB,
                preserveArtwork: false
            )
            if ffmpegAudioOnlySuccess && Self.isValidOutputFile(at: outputURL) {
                if let art = AudioTagUtils.embeddedArtwork(in: inputURL) {
                    try? ArtworkWriter.writeArtwork(art, to: outputURL)
                }
                return outputURL
            }
            try? FileManager.default.removeItem(at: outputURL)
        }

        // Native Apple CoreAudio fallback (`afconvert` with Apple Digital Masters quality flags)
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
            if targetProfile.codec == .alac || targetProfile.codec == .aac,
               let art = AudioTagUtils.embeddedArtwork(in: inputURL) {
                try? ArtworkWriter.writeArtwork(art, to: outputURL)
            }
            return outputURL
        }

        try? FileManager.default.removeItem(at: outputURL)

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

    private final class ProcessHolder: @unchecked Sendable {
        private let lock = NSLock()
        private var process: Process?
        private var cancelled = false

        func set(_ process: Process) {
            lock.lock()
            let shouldTerminate = cancelled
            self.process = process
            lock.unlock()
            if shouldTerminate && process.isRunning {
                process.terminate()
            }
        }

        func cancel() {
            lock.lock()
            cancelled = true
            let running = process
            lock.unlock()
            if let running, running.isRunning {
                running.terminate()
            }
        }
    }

    /// Runs `/usr/bin/afconvert` with Apple Digital Masters / CoreAudio reference quality settings:
    /// - Constrained VBR (`-s 2`) + maximum codec quality (`-q 127`) for AAC
    /// - Strict 16-bit (`/1`) for ALAC
    /// - Mastering-grade sample rate converter (`--src-complexity bats -r 127`)
    private static func runAfconvert(
        inputURL: URL,
        outputURL: URL,
        profile: AudioProfile
    ) async -> Bool {
        guard engineCapabilities.hasAfconvert else { return false }

        let holder = ProcessHolder()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    if Task.isCancelled {
                        continuation.resume(returning: false)
                        return
                    }
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: "/usr/bin/afconvert")

                    var args: [String] = []
                    let sr = profile.sampleRate

                    switch profile.codec {
                    case .alac:
                        // /1 specifies 16-bit format (0x00000001) required for Classic iPod hardware DACs.
                        args = ["-d", "alac@\(sr)/1", "-f", "m4af", "--src-complexity", "bats", "-r", "127", inputURL.path, outputURL.path]
                    case .aac:
                        let bps = max(64000, profile.bitrateKbps * 1000)
                        args = ["-d", "aac@\(sr)", "-f", "m4af", "-b", "\(bps)", "-s", "2", "-q", "127", "--src-complexity", "bats", "-r", "127", inputURL.path, outputURL.path]
                    case .wav:
                        args = ["-d", "LEI16@\(sr)", "-f", "WAVE", "--src-complexity", "bats", "-r", "127", inputURL.path, outputURL.path]
                    case .aiff:
                        args = ["-d", "BEI16@\(sr)", "-f", "AIFF", "--src-complexity", "bats", "-r", "127", inputURL.path, outputURL.path]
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
                        holder.set(process)
                        process.waitUntilExit()
                        continuation.resume(returning: !Task.isCancelled && process.terminationStatus == 0)
                    } catch {
                        continuation.resume(returning: false)
                    }
                }
            }
        } onCancel: {
            holder.cancel()
        }
    }

    /// Transcoding via FFmpeg with Apple AudioToolbox (`aac_at`), SoXR/TPDF dithering,
    /// EBU R128 headroom attenuation, ID3v2.3 for MP3, and metadata/chapter/artwork preservation.
    private static func runFFmpeg(
        inputURL: URL,
        outputURL: URL,
        profile: AudioProfile,
        gainDB: Double = 0.0,
        preserveArtwork: Bool = true
    ) async -> Bool {
        guard let ffmpegPath = engineCapabilities.ffmpegPath else {
            return false
        }

        let caps = engineCapabilities
        let holder = ProcessHolder()

        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    if Task.isCancelled {
                        continuation.resume(returning: false)
                        return
                    }
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: ffmpegPath)

                    var args: [String] = ["-y", "-v", "error", "-i", inputURL.path]

                    // Build high-precision audio filter chain (optional EBU R128 gain + resampling with TPDF dithering)
                    var filters: [String] = []
                    if gainDB < -0.4 {
                        filters.append(String(format: "volume=%.2fdB", gainDB))
                    }
                    if caps.hasSoxrResampler {
                        filters.append("aresample=\(profile.sampleRate):resampler=soxr:precision=28:dither_method=triangular")
                    } else {
                        filters.append("aresample=\(profile.sampleRate):dither_method=triangular")
                    }

                    args += ["-map", "0:a:0"]
                    let supportsAttachedPic = (profile.codec == .alac || profile.codec == .aac || profile.codec == .mp3)
                    if preserveArtwork && supportsAttachedPic {
                        args += ["-map", "0:v?"]
                    } else {
                        args += ["-vn"]
                    }

                    args += ["-map_metadata", "0", "-map_chapters", "0"]
                    args += ["-af", filters.joined(separator: ",")]

                    switch profile.codec {
                    case .alac:
                        args += ["-c:a", "alac", "-sample_fmt", "s16p"]
                        if preserveArtwork {
                            args += ["-c:v", "copy", "-disposition:v:0", "attached_pic"]
                        }
                        args += ["-movflags", "+faststart", outputURL.path]
                    case .aac:
                        if caps.hasAACAudioToolbox {
                            // Apple AudioToolbox Constrained VBR, max quality (`0` = kAudioCodecQuality_Max)
                            args += ["-c:a", "aac_at", "-aac_at_mode", "cvbr", "-aac_at_quality", "0", "-b:a", "\(profile.bitrateKbps)k"]
                        } else {
                            args += ["-c:a", "aac", "-b:a", "\(profile.bitrateKbps)k"]
                        }
                        if preserveArtwork {
                            args += ["-c:v", "copy", "-disposition:v:0", "attached_pic"]
                        }
                        args += ["-movflags", "+faststart", outputURL.path]
                    case .mp3:
                        // ID3v2.3 is required for maximum compatibility across all iPod 1G-7G firmwares
                        args += ["-c:a", "libmp3lame", "-b:a", "\(profile.bitrateKbps)k", "-q:a", "0", "-id3v2_version", "3"]
                        if preserveArtwork {
                            args += ["-c:v", "copy", "-disposition:v:0", "attached_pic"]
                        }
                        args += [outputURL.path]
                    case .wav:
                        args += ["-c:a", "pcm_s16le", outputURL.path]
                    case .aiff:
                        args += ["-c:a", "pcm_s16be", "-write_id3v2", "1", "-id3v2_version", "3", outputURL.path]
                    }

                    process.arguments = args
                    process.standardError = FileHandle.nullDevice
                    process.standardOutput = FileHandle.nullDevice

                    do {
                        try process.run()
                        holder.set(process)
                        process.waitUntilExit()
                        continuation.resume(returning: !Task.isCancelled && process.terminationStatus == 0)
                    } catch {
                        continuation.resume(returning: false)
                    }
                }
            }
        } onCancel: {
            holder.cancel()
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
        normalizeAudio: Bool = false,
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

        let convertedURL = try await convert(
            inputURL: sourceURL,
            targetProfile: targetProfile,
            normalizeAudio: normalizeAudio
        )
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
            // Atomically place the new file at finalDestinationURL before removing any different-extension source file.
            if rename(stagingDestinationURL.path, finalDestinationURL.path) != 0 {
                if fileManager.fileExists(atPath: finalDestinationURL.path) {
                    _ = try fileManager.replaceItemAt(finalDestinationURL, withItemAt: stagingDestinationURL)
                } else {
                    try fileManager.moveItem(at: stagingDestinationURL, to: finalDestinationURL)
                }
            }
            if sourceURL.path.caseInsensitiveCompare(finalDestinationURL.path) != .orderedSame && fileManager.fileExists(atPath: sourceURL.path) {
                try? fileManager.removeItem(at: sourceURL)
            }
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
        } else {
            updatedTrack.volumeAdjustment = LoudnessAnalyzer.defaultVolumeAdjustment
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
