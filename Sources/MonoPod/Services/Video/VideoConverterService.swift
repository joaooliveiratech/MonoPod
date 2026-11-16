import Foundation
@preconcurrency import AVFoundation
import CoreMedia
import VideoToolbox

public enum VideoConversionError: LocalizedError, Sendable {
    case processFailed(String)
    case fileNotFound(URL)
    case unsupportedCodec(String)
    case deviceDoesNotSupportVideo
    case conversionCancelled

    public var errorDescription: String? {
        switch self {
        case .processFailed(let msg):
            return "Falha na conversão de vídeo: \(msg)"
        case .fileNotFound(let url):
            return "Arquivo de vídeo não encontrado: \(url.lastPathComponent)"
        case .unsupportedCodec(let codec):
            return "Codec de vídeo não suportado: \(codec)"
        case .deviceDoesNotSupportVideo:
            return "O iPod conectado não suporta reprodução de vídeos."
        case .conversionCancelled:
            return "Conversão de vídeo cancelada."
        }
    }
}

public struct VideoConversionTelemetry: Sendable, Equatable {
    public let progress: Double // 0.0 ... 1.0
    public let fps: Double
    public let speed: Double // e.g. 14.2x realtime
    public let currentSeconds: Double
    public let totalSeconds: Double
    public let remainingSeconds: Double
    public let hardwareAccelerated: Bool

    public init(
        progress: Double,
        fps: Double = 0,
        speed: Double = 0,
        currentSeconds: Double = 0,
        totalSeconds: Double = 0,
        remainingSeconds: Double = 0,
        hardwareAccelerated: Bool = true
    ) {
        self.progress = progress
        self.fps = fps
        self.speed = speed
        self.currentSeconds = currentSeconds
        self.totalSeconds = totalSeconds
        self.remainingSeconds = remainingSeconds
        self.hardwareAccelerated = hardwareAccelerated
    }
}

public enum VideoPresetMode: String, CaseIterable, Identifiable, Sendable {
    case auto
    case classic640x480
    case nano320x240

    public var id: String { rawValue }

    @MainActor
    public func title(loc: LocalizationManager) -> String {
        switch self {
        case .auto:
            return loc.language == .portuguese ? "Automático (Detectado pelo iPod)" : "Auto (Detected from iPod)"
        case .classic640x480:
            return loc.language == .portuguese ? "iPod Classic / Video (640x480 - Alta Fidelidade)" : "iPod Classic / Video (640x480 - High Fidelity)"
        case .nano320x240:
            return loc.language == .portuguese ? "iPod Nano 3G/4G/5G (320x240 - Econômico)" : "iPod Nano 3G/4G/5G (320x240 - Compact)"
        }
    }
}

public enum VideoAspectRatioMode: String, CaseIterable, Identifiable, Sendable {
    case letterbox
    case panAndScan

    public var id: String { rawValue }

    @MainActor
    public func title(loc: LocalizationManager) -> String {
        switch self {
        case .letterbox:
            return loc.language == .portuguese ? "Letterbox (Manter proporção original 16:9)" : "Letterbox (Preserve original 16:9)"
        case .panAndScan:
            return loc.language == .portuguese ? "Pan & Scan (Preencher tela 4:3 do iPod)" : "Pan & Scan (Fill iPod 4:3 screen)"
        }
    }
}

public struct VideoConversionTarget: Sendable {
    public let maxWidth: Int
    public let maxHeight: Int
    public let maxFPS: Float
    public let videoBitrate: Int
    public let audioBitrate: Int
    public let profileLevel: String

    public init(
        maxWidth: Int,
        maxHeight: Int,
        maxFPS: Float = 30.0,
        videoBitrate: Int,
        audioBitrate: Int = 160_000,
        profileLevel: String = AVVideoProfileLevelH264Baseline30
    ) {
        self.maxWidth = maxWidth
        self.maxHeight = maxHeight
        self.maxFPS = maxFPS
        self.videoBitrate = videoBitrate
        self.audioBitrate = audioBitrate
        self.profileLevel = profileLevel
    }

    /// Profile for iPod 5G/5.5G (Video) and iPod Classic (6G/7G): up to 640x480, 30 fps, Baseline L3.0, AAC-LC 160kbps
    public static let ipodClassicVideo = VideoConversionTarget(
        maxWidth: 640,
        maxHeight: 480,
        maxFPS: 30.0,
        videoBitrate: 1_500_000,
        audioBitrate: 160_000,
        profileLevel: AVVideoProfileLevelH264Baseline30
    )

    /// Profile for iPod Nano 3G/4G/5G: 320x240, 30 fps, Baseline, AAC-LC 160kbps
    public static let ipodNano = VideoConversionTarget(
        maxWidth: 320,
        maxHeight: 240,
        maxFPS: 30.0,
        videoBitrate: 750_000,
        audioBitrate: 160_000,
        profileLevel: AVVideoProfileLevelH264BaselineAutoLevel
    )

    public static func target(for device: iPodDevice, preset: VideoPresetMode = .auto) -> VideoConversionTarget {
        switch preset {
        case .classic640x480:
            return .ipodClassicVideo
        case .nano320x240:
            return .ipodNano
        case .auto:
            let profile = iPodHardwareDatabase.profile(for: device)
            if let maxRes = profile.maxVideoResolution, maxRes.width <= 320 {
                return .ipodNano
            }
            return .ipodClassicVideo
        }
    }
}

private final class UncheckedSendableBox<T>: @unchecked Sendable {
    let value: T
    init(_ value: T) { self.value = value }
}

public enum VideoConverterService {

    public static let videoExtensions: Set<String> = [
        "mp4", "m4v", "mov", "mkv", "avi", "webm", "wmv", "flv", "ts", "m2ts", "mpg", "mpeg", "3gp"
    ]

    public static func isVideoFile(url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return videoExtensions.contains(ext)
    }

    /// Calculates aspect-fit target dimensions ensuring dimensions are even multiples of 2
    public static func calculateAspectFitDimensions(
        sourceWidth: Int,
        sourceHeight: Int,
        maxWidth: Int,
        maxHeight: Int
    ) -> (width: Int, height: Int) {
        guard sourceWidth > 0, sourceHeight > 0 else {
            return (maxWidth, maxHeight)
        }

        let sourceRatio = Double(sourceWidth) / Double(sourceHeight)
        let maxRatio = Double(maxWidth) / Double(maxHeight)

        var targetW: Double
        var targetH: Double

        if sourceRatio > maxRatio {
            targetW = min(Double(sourceWidth), Double(maxWidth))
            targetH = targetW / sourceRatio
        } else {
            targetH = min(Double(sourceHeight), Double(maxHeight))
            targetW = targetH * sourceRatio
        }

        var w = Int(targetW.rounded())
        var h = Int(targetH.rounded())
        if w % 2 != 0 { w -= 1 }
        if h % 2 != 0 { h -= 1 }
        return (max(2, w), max(2, h))
    }

    /// Calculates pan & scan (center-crop to 4:3) target dimensions
    public static func calculatePanAndScanDimensions(
        sourceWidth: Int,
        sourceHeight: Int,
        maxWidth: Int,
        maxHeight: Int
    ) -> (width: Int, height: Int) {
        var w = maxWidth
        var h = maxHeight
        if w % 2 != 0 { w -= 1 }
        if h % 2 != 0 { h -= 1 }
        return (max(2, w), max(2, h))
    }

    /// Checks if a video file requires transcoding for iPod compatibility
    public static func needsConversion(
        url: URL,
        for device: iPodDevice,
        preset: VideoPresetMode = .auto,
        aspectRatio: VideoAspectRatioMode = .letterbox,
        hasSubtitle: Bool = false,
        hasCustomChapters: Bool = false
    ) async -> Bool {
        if hasSubtitle || hasCustomChapters || aspectRatio == .panAndScan {
            return true
        }

        let profile = iPodHardwareDatabase.profile(for: device)
        guard profile.supportsVideo else { return true }

        let target = VideoConversionTarget.target(for: device, preset: preset)
        let ext = url.pathExtension.lowercased()

        // Non-standard Apple containers must always be transcoded
        if ext != "m4v" && ext != "mp4" {
            return true
        }

        let asset = AVURLAsset(url: url)
        guard let videoTrack = try? await asset.loadTracks(withMediaType: .video).first else {
            return true
        }

        guard let naturalSize = try? await videoTrack.load(.naturalSize),
              let nominalFrameRate = try? await videoTrack.load(.nominalFrameRate) else {
            return true
        }

        // Check resolution
        if naturalSize.width > CGFloat(target.maxWidth) || naturalSize.height > CGFloat(target.maxHeight) {
            return true
        }

        // Check frame rate
        if nominalFrameRate > target.maxFPS + 0.5 {
            return true
        }

        // Check video codec format descriptions
        if let formats = try? await videoTrack.load(.formatDescriptions) {
            for format in formats {
                let subType = CMFormatDescriptionGetMediaSubType(format)
                if subType != kCMVideoCodecType_H264 {
                    return true
                }
            }
        }

        // Check audio track
        if let audioTrack = try? await asset.loadTracks(withMediaType: .audio).first,
           let formats = try? await audioTrack.load(.formatDescriptions) {
            for format in formats {
                let subType = CMFormatDescriptionGetMediaSubType(format)
                if subType != kAudioFormatMPEG4AAC {
                    return true
                }
            }
        }

        return false
    }

    /// Converts video to iPod-compatible .m4v using VideoToolbox / AVFoundation or FFmpeg
    public static func convert(
        inputURL: URL,
        for device: iPodDevice,
        preset: VideoPresetMode = .auto,
        aspectRatio: VideoAspectRatioMode = .letterbox,
        subtitleURL: URL? = nil,
        chapters: [VideoChapter] = [],
        destinationDirectory: URL? = nil,
        onProgress: (@Sendable (Double) -> Void)? = nil,
        onTelemetry: (@Sendable (VideoConversionTelemetry) -> Void)? = nil
    ) async throws -> URL {
        guard FileManager.default.fileExists(atPath: inputURL.path) else {
            throw VideoConversionError.fileNotFound(inputURL)
        }

        let profile = iPodHardwareDatabase.profile(for: device)
        guard profile.supportsVideo else {
            throw VideoConversionError.deviceDoesNotSupportVideo
        }

        let target = VideoConversionTarget.target(for: device, preset: preset)
        let tempDir = destinationDirectory ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let outputFilename = "video_\(UUID().uuidString.prefix(8)).m4v"
        let outputURL = tempDir.appendingPathComponent(outputFilename)

        let asset = AVURLAsset(url: inputURL)
        let totalDuration = (try? await asset.load(.duration).seconds) ?? 0.0

        // 1. If subtitles, chapters or Pan & Scan are requested, try FFmpeg with Apple Silicon HW accel first
        let requiresAdvancedMuxing = subtitleURL != nil || !chapters.isEmpty || aspectRatio == .panAndScan

        if requiresAdvancedMuxing || hasFFmpeg() {
            let ffmpegSuccess = await runFFmpeg(
                inputURL: inputURL,
                outputURL: outputURL,
                totalDuration: totalDuration,
                target: target,
                aspectRatio: aspectRatio,
                subtitleURL: subtitleURL,
                chapters: chapters,
                onProgress: onProgress,
                onTelemetry: onTelemetry
            )

            if ffmpegSuccess && FileManager.default.fileExists(atPath: outputURL.path) {
                let size = (try? FileManager.default.attributesOfItem(atPath: outputURL.path)[.size] as? Int64) ?? 0
                if size > 10_240 {
                    return outputURL
                }
            }

            try? FileManager.default.removeItem(at: outputURL)
        }

        // 2. Fallback to native AVFoundation / VideoToolbox
        let nativeSuccess = await runNativeConversion(
            inputURL: inputURL,
            outputURL: outputURL,
            totalDuration: totalDuration,
            target: target,
            aspectRatio: aspectRatio,
            onProgress: onProgress,
            onTelemetry: onTelemetry
        )

        if nativeSuccess && FileManager.default.fileExists(atPath: outputURL.path) {
            let size = (try? FileManager.default.attributesOfItem(atPath: outputURL.path)[.size] as? Int64) ?? 0
            if size > 10_240 {
                return outputURL
            }
        }

        try? FileManager.default.removeItem(at: outputURL)

        throw VideoConversionError.processFailed("Não foi possível transcodificar o vídeo \(inputURL.lastPathComponent).")
    }

    private static func hasFFmpeg() -> Bool {
        let ffmpegPaths = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/usr/bin/ffmpeg"]
        return ffmpegPaths.contains { FileManager.default.fileExists(atPath: $0) }
    }

    // MARK: - Native AVFoundation / VideoToolbox Conversion

    private static func runNativeConversion(
        inputURL: URL,
        outputURL: URL,
        totalDuration: Double,
        target: VideoConversionTarget,
        aspectRatio: VideoAspectRatioMode,
        onProgress: (@Sendable (Double) -> Void)? = nil,
        onTelemetry: (@Sendable (VideoConversionTelemetry) -> Void)? = nil
    ) async -> Bool {
        let asset = AVURLAsset(url: inputURL)

        guard let videoTrack = try? await asset.loadTracks(withMediaType: .video).first else {
            return false
        }

        let naturalSize = (try? await videoTrack.load(.naturalSize)) ?? CGSize(width: 640, height: 480)
        let (outW, outH): (Int, Int)
        if aspectRatio == .panAndScan {
            outW = target.maxWidth
            outH = target.maxHeight
        } else {
            (outW, outH) = calculateAspectFitDimensions(
                sourceWidth: Int(naturalSize.width),
                sourceHeight: Int(naturalSize.height),
                maxWidth: target.maxWidth,
                maxHeight: target.maxHeight
            )
        }

        guard let reader = try? AVAssetReader(asset: asset),
              let writer = try? AVAssetWriter(outputURL: outputURL, fileType: .m4v) else {
            return false
        }

        let readerVideoSettings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        ]
        let readerVideoOutput = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: readerVideoSettings)
        readerVideoOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(readerVideoOutput) else { return false }
        reader.add(readerVideoOutput)

        let writerVideoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: outW,
            AVVideoHeightKey: outH,
            AVVideoCompressionPropertiesKey: [
                AVVideoProfileLevelKey: target.profileLevel,
                AVVideoAverageBitRateKey: target.videoBitrate,
                AVVideoMaxKeyFrameIntervalKey: 30
            ]
        ]
        let writerVideoInput = AVAssetWriterInput(mediaType: .video, outputSettings: writerVideoSettings)
        writerVideoInput.expectsMediaDataInRealTime = false
        guard writer.canAdd(writerVideoInput) else { return false }
        writer.add(writerVideoInput)

        var readerAudioOutput: AVAssetReaderTrackOutput?
        var writerAudioInput: AVAssetWriterInput?

        if let audioTrack = try? await asset.loadTracks(withMediaType: .audio).first {
            let readerAudioSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM
            ]
            let aOut = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: readerAudioSettings)
            if reader.canAdd(aOut) {
                reader.add(aOut)
                readerAudioOutput = aOut

                let writerAudioSettings: [String: Any] = [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: 44100,
                    AVNumberOfChannelsKey: 2,
                    AVEncoderBitRateKey: target.audioBitrate
                ]
                let aIn = AVAssetWriterInput(mediaType: .audio, outputSettings: writerAudioSettings)
                aIn.expectsMediaDataInRealTime = false
                if writer.canAdd(aIn) {
                    writer.add(aIn)
                    writerAudioInput = aIn
                }
            }
        }

        guard reader.startReading() else { return false }
        guard writer.startWriting() else { return false }
        writer.startSession(atSourceTime: .zero)

        let totalDur = totalDuration > 0 ? totalDuration : 1.0

        let videoQueue = DispatchQueue(label: "com.monopod.videoconvert.video")
        let audioQueue = DispatchQueue(label: "com.monopod.videoconvert.audio")
        let group = DispatchGroup()

        let writerVideoInputBox = UncheckedSendableBox(writerVideoInput)
        let readerVideoOutputBox = UncheckedSendableBox(readerVideoOutput)

        group.enter()
        writerVideoInput.requestMediaDataWhenReady(on: videoQueue) {
            let vInput = writerVideoInputBox.value
            let vOutput = readerVideoOutputBox.value
            while vInput.isReadyForMoreMediaData {
                if let sampleBuffer = vOutput.copyNextSampleBuffer() {
                    let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
                    if totalDur > 0 {
                        let prog = min(1.0, pts / totalDur)
                        onProgress?(prog)
                        let telemetry = VideoConversionTelemetry(
                            progress: prog,
                            fps: 30.0,
                            speed: 0.0,
                            currentSeconds: pts,
                            totalSeconds: totalDur,
                            remainingSeconds: max(0, totalDur - pts),
                            hardwareAccelerated: true
                        )
                        onTelemetry?(telemetry)
                    }
                    vInput.append(sampleBuffer)
                } else {
                    vInput.markAsFinished()
                    group.leave()
                    break
                }
            }
        }

        if let writerAudioInput, let readerAudioOutput {
            let writerAudioInputBox = UncheckedSendableBox(writerAudioInput)
            let readerAudioOutputBox = UncheckedSendableBox(readerAudioOutput)

            group.enter()
            writerAudioInput.requestMediaDataWhenReady(on: audioQueue) {
                let aInput = writerAudioInputBox.value
                let aOutput = readerAudioOutputBox.value
                while aInput.isReadyForMoreMediaData {
                    if let sampleBuffer = aOutput.copyNextSampleBuffer() {
                        aInput.append(sampleBuffer)
                    } else {
                        aInput.markAsFinished()
                        group.leave()
                        break
                    }
                }
            }
        }

        await withCheckedContinuation { continuation in
            group.notify(queue: DispatchQueue.global(qos: .userInitiated)) {
                continuation.resume()
            }
        }

        let writerBox = UncheckedSendableBox(writer)
        return await withCheckedContinuation { continuation in
            writerBox.value.finishWriting {
                continuation.resume(returning: writerBox.value.status == .completed)
            }
        }
    }

    // MARK: - FFmpeg VideoToolbox with Streaming Stderr & Telemetry

    private static func runFFmpeg(
        inputURL: URL,
        outputURL: URL,
        totalDuration: Double,
        target: VideoConversionTarget,
        aspectRatio: VideoAspectRatioMode,
        subtitleURL: URL?,
        chapters: [VideoChapter],
        onProgress: (@Sendable (Double) -> Void)? = nil,
        onTelemetry: (@Sendable (VideoConversionTelemetry) -> Void)? = nil
    ) async -> Bool {
        let ffmpegPaths = [
            "/opt/homebrew/bin/ffmpeg",
            "/usr/local/bin/ffmpeg",
            "/usr/bin/ffmpeg"
        ]
        guard let ffmpegBinary = ffmpegPaths.first(where: { FileManager.default.fileExists(atPath: $0) }) else {
            return false
        }

        var tempMetadataURL: URL? = nil
        if !chapters.isEmpty {
            let metaString = ChapterService.generateFFMetadata(chapters: chapters, title: inputURL.deletingPathExtension().lastPathComponent)
            let tempMeta = FileManager.default.temporaryDirectory.appendingPathComponent("ffmeta_\(UUID().uuidString.prefix(8)).txt")
            if (try? metaString.write(to: tempMeta, atomically: true, encoding: .utf8)) != nil {
                tempMetadataURL = tempMeta
            }
        }

        defer {
            if let meta = tempMetadataURL {
                try? FileManager.default.removeItem(at: meta)
            }
        }

        let scaleFilter: String
        if aspectRatio == .panAndScan {
            scaleFilter = "crop=ih*4/3:ih,scale=w=\(target.maxWidth):h=\(target.maxHeight):force_original_aspect_ratio=decrease,scale=trunc(iw/2)*2:trunc(ih/2)*2,fps=30"
        } else {
            scaleFilter = "scale=w=\(target.maxWidth):h=\(target.maxHeight):force_original_aspect_ratio=decrease,scale=trunc(iw/2)*2:trunc(ih/2)*2,fps=30"
        }

        var args = ["-y", "-threads", "0", "-i", inputURL.path]
        var inputIndex = 1

        var subInputIndex: Int? = nil
        if let subURL = subtitleURL, FileManager.default.fileExists(atPath: subURL.path) {
            args.append(contentsOf: ["-i", subURL.path])
            subInputIndex = inputIndex
            inputIndex += 1
        }

        var metaInputIndex: Int? = nil
        if let metaURL = tempMetadataURL {
            args.append(contentsOf: ["-i", metaURL.path])
            metaInputIndex = inputIndex
            inputIndex += 1
        }

        // Video and Audio encoding using Apple Silicon VideoToolbox
        args.append(contentsOf: [
            "-c:v", "h264_videotoolbox",
            "-profile:v", "baseline",
            "-level", "3.0",
            "-b:v", "\(target.videoBitrate)",
            "-vf", scaleFilter,
            "-c:a", "aac",
            "-b:a", "\(target.audioBitrate)",
            "-ar", "44100",
            "-ac", "2"
        ])

        // Map streams
        args.append(contentsOf: ["-map", "0:v:0", "-map", "0:a:0?"])

        // Soft Subtitles (tx3g / mov_text)
        if let sIdx = subInputIndex {
            args.append(contentsOf: [
                "-map", "\(sIdx):s:0?",
                "-c:s", "mov_text",
                "-metadata:s:s:0", "language=por"
            ])
        }

        // Chapters
        if let mIdx = metaInputIndex {
            args.append(contentsOf: [
                "-map_metadata", "\(mIdx)"
            ])
        } else {
            args.append(contentsOf: ["-map_chapters", "0"])
        }

        args.append(contentsOf: [
            "-movflags", "+faststart",
            "-progress", "pipe:2",
            outputURL.path
        ])

        let process = Process()
        process.executableURL = URL(fileURLWithPath: ffmpegBinary)
        process.arguments = args

        let pipe = Pipe()
        process.standardError = pipe
        process.standardOutput = FileHandle.nullDevice

        let totalDur = totalDuration > 0 ? totalDuration : 1.0

        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                // Stream stderr in background to eliminate kernel pipe buffer deadlock
                let readQueue = DispatchQueue(label: "com.monopod.ffmpeg.stream", qos: .userInitiated)
                readQueue.async {
                    let handle = pipe.fileHandleForReading
                    var buffer = Data()
                    var outTimeUs: Int64 = 0
                    var currentSpeed: Double = 0
                    var currentFps: Double = 0

                    while true {
                        let chunk = handle.availableData
                        if chunk.isEmpty {
                            break
                        }
                        buffer.append(chunk)

                        while let newlineRange = buffer.range(of: Data([0x0A])) {
                            let lineData = buffer.subdata(in: 0..<newlineRange.lowerBound)
                            buffer.removeSubrange(0..<newlineRange.upperBound)

                            if let line = String(data: lineData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) {
                                if line.hasPrefix("out_time_us=") {
                                    let raw = line.dropFirst("out_time_us=".count)
                                    outTimeUs = Int64(raw) ?? outTimeUs
                                } else if line.hasPrefix("speed=") {
                                    let raw = line.dropFirst("speed=".count).replacingOccurrences(of: "x", with: "").trimmingCharacters(in: .whitespaces)
                                    currentSpeed = Double(raw) ?? currentSpeed
                                } else if line.hasPrefix("fps=") {
                                    let raw = line.dropFirst("fps=".count).trimmingCharacters(in: .whitespaces)
                                    currentFps = Double(raw) ?? currentFps
                                } else if line == "progress=continue" || line == "progress=end" {
                                    let curSecs = Double(outTimeUs) / 1_000_000.0
                                    let prog = min(1.0, max(0.0, curSecs / totalDur))
                                    let remainingSecs = currentSpeed > 0.05 ? max(0, (totalDur - curSecs) / currentSpeed) : 0

                                    let telemetry = VideoConversionTelemetry(
                                        progress: prog,
                                        fps: currentFps,
                                        speed: currentSpeed,
                                        currentSeconds: curSecs,
                                        totalSeconds: totalDur,
                                        remainingSeconds: remainingSecs,
                                        hardwareAccelerated: true
                                    )
                                    onTelemetry?(telemetry)
                                    onProgress?(prog)
                                }
                            }
                        }
                    }
                }

                do {
                    try process.run()
                    process.waitUntilExit()
                    continuation.resume(returning: process.terminationStatus == 0)
                } catch {
                    continuation.resume(returning: false)
                }
            }
        } onCancel: {
            if process.isRunning {
                process.terminate()
            }
        }
    }
}
