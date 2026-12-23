import Foundation
import AVFoundation
import Accelerate

/// Measures programme loudness (ITU-R BS.1770-4 / EBU R128 integrated loudness) and converts it
/// into the standard iTunesDB *Sound Check* (`0x4C`) metadata value (`-16 LUFS` Apple reference)
/// while keeping hardware DAC *Volume Adjustment* (`0x40`) neutral (`0`) just like Apple iTunes / Music.app.
public enum LoudnessAnalyzer {

    /// Official Apple Sound Check / Apple Music reference loudness level (-16.0 LUFS).
    public static let referenceLoudness: Double = -16.0
    /// Target loudness when optional PCM normalization is explicitly requested during conversion.
    public static let conversionTargetLoudness: Double = -14.0
    public static let maxAttenuationDB: Double = -18.0
    public static let maxBoostDB: Double = 9.0

    /// Neutral `mhit.volumeAdjustment` (`0x40`, range `-255...+255`, 0 = 0% unmodified).
    /// Matches Apple iTunes/Music.app so the iPod's volume curve stays full-range and natural.
    public static let defaultVolumeAdjustment: Int = 0

    public enum NormalizationMode: String, CaseIterable, Sendable {
        case trackGain
        case albumGain
    }

    public struct Measurement: Sendable, Equatable {
        public let integratedLUFS: Double
        public let samplePeak: Double

        public init(integratedLUFS: Double, samplePeak: Double) {
            self.integratedLUFS = integratedLUFS
            self.samplePeak = samplePeak
        }
    }

    // MARK: - Sound Check & Volume Adjustment conversion

    /// iTunesDB Sound Check: `X = 1000 * 10^(-gainDB / 10)`. 0 is reserved for "no value".
    public static func soundCheckValue(forGainDB gain: Double) -> UInt32 {
        let raw = (1000.0 * pow(10.0, -gain / 10.0)).rounded()
        guard raw.isFinite else { return 1000 }
        return UInt32(max(1, min(Double(UInt32.max), raw)))
    }

    public static func gainDB(forSoundCheck value: UInt32) -> Double? {
        guard value > 0 else { return nil }
        return -10.0 * log10(Double(value) / 1000.0)
    }

    /// Gain (dB) to bring a measurement to Apple's -16 LUFS reference level without clipping when boosting.
    public static func normalizationGain(for measurement: Measurement) -> Double {
        guard measurement.integratedLUFS > -65.0 else { return 0.0 }
        var gain = referenceLoudness - measurement.integratedLUFS
        if gain > 0, measurement.samplePeak > 0 {
            let headroom = -20.0 * log10(measurement.samplePeak) - 0.5
            gain = min(gain, max(0, headroom))
        }
        return min(maxBoostDB, max(maxAttenuationDB, gain))
    }

    /// Computes the standard Apple iTunesDB `soundCheck` (`0x4C`) value for a measurement.
    /// Applied non-destructively by the iPod only when Settings ▸ Sound Check is enabled.
    public static func soundCheck(for measurement: Measurement) -> UInt32 {
        let gain = normalizationGain(for: measurement)
        return soundCheckValue(forGainDB: gain)
    }

    /// Computes a unified Album Gain `soundCheck` value across all tracks of an album,
    /// preserving relative track-to-track dynamics while preventing clipping on the loudest peak.
    public static func albumSoundCheck(for measurements: [Measurement]) -> UInt32 {
        let valid = measurements.filter { $0.integratedLUFS > -65.0 }
        guard !valid.isEmpty else { return 1000 }
        let energies = valid.map { pow(10.0, ($0.integratedLUFS + 0.691) / 10.0) }
        let meanEnergy = energies.reduce(0, +) / Double(energies.count)
        let albumLUFS = meanEnergy > 0 ? (-0.691 + 10.0 * log10(meanEnergy)) : referenceLoudness
        let maxPeak = valid.map(\.samplePeak).max() ?? 1.0
        return soundCheck(for: Measurement(integratedLUFS: albumLUFS, samplePeak: maxPeak))
    }

    /// Computes the optional linear PCM attenuation (in dB, `<= 0`) if the user explicitly enables
    /// destructive loudness normalization during audio conversion.
    public static func targetConversionGainDB(for measurement: Measurement) -> Double {
        guard measurement.integratedLUFS > -65.0 else { return 0.0 }
        var gain = conversionTargetLoudness - measurement.integratedLUFS
        if measurement.samplePeak > 0.94 {
            let peakHeadroom = -20.0 * log10(measurement.samplePeak) - 0.5
            gain = min(gain, peakHeadroom)
        }
        guard gain < -0.5 else { return 0.0 }
        return max(-10.0, min(0.0, gain))
    }

    /// Decodes the file and returns standard Apple `(soundCheck, volumeAdjustment: 0)` for iTunesDB.
    /// Blocking: call from a background task, never from the main actor.
    public static func analyzeTrackVolume(
        forFileAt url: URL
    ) -> (soundCheck: UInt32, volumeAdjustment: Int)? {
        guard let measurement = try? measure(fileAt: url) else { return nil }
        return (
            soundCheck: soundCheck(for: measurement),
            volumeAdjustment: defaultVolumeAdjustment
        )
    }

    /// Decodes the file and returns its Sound Check value, or `nil` if it cannot be analyzed.
    /// Blocking: call from a background task, never from the main actor.
    public static func soundCheck(forFileAt url: URL) -> UInt32? {
        guard let measurement = try? measure(fileAt: url) else { return nil }
        return soundCheck(for: measurement)
    }

    // MARK: - File measurement

    public static func measure(fileAt url: URL) throws -> Measurement? {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let channelCount = Int(format.channelCount)
        guard channelCount > 0, format.sampleRate > 0, file.length > 0 else { return nil }

        let meter = Meter(sampleRate: format.sampleRate, channelCount: channelCount)
        let chunk: AVAudioFrameCount = 65_536
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { return nil }

        while file.framePosition < file.length {
            try Task.checkCancellation()
            try file.read(into: buffer, frameCount: chunk)
            let frames = Int(buffer.frameLength)
            guard frames > 0, let data = buffer.floatChannelData else { break }
            meter.process(channels: data, frameCount: frames)
        }
        return meter.result()
    }

    /// Measures in-memory deinterleaved samples (used by tests and synthetic signals).
    public static func measure(channels: [[Float]], sampleRate: Double) -> Measurement? {
        guard let frames = channels.first?.count, frames > 0,
              channels.allSatisfy({ $0.count == frames }) else { return nil }
        let meter = Meter(sampleRate: sampleRate, channelCount: channels.count)
        let buffers: [UnsafeMutablePointer<Float>] = channels.map { samples in
            let pointer = UnsafeMutablePointer<Float>.allocate(capacity: frames)
            pointer.initialize(from: samples, count: frames)
            return pointer
        }
        defer { buffers.forEach { $0.deallocate() } }
        buffers.withUnsafeBufferPointer { ptrs in
            meter.process(channels: ptrs.baseAddress!, frameCount: frames)
        }
        return meter.result()
    }

    // MARK: - Hardware-Accelerated BS.1770 Meter (Accelerate / vDSP)

    private struct Biquad {
        let b0, b1, b2, a1, a2: Double
        var z1 = 0.0, z2 = 0.0

        @inline(__always)
        mutating func processBlock(_ buffer: UnsafeMutablePointer<Double>, count: Int) {
            var s1 = z1
            var s2 = z2
            let cB0 = b0, cB1 = b1, cB2 = b2, cA1 = a1, cA2 = a2
            for i in 0..<count {
                let x = buffer[i]
                let y = cB0 * x + s1
                s1 = cB1 * x - cA1 * y + s2
                s2 = cB2 * x - cA2 * y
                buffer[i] = y
            }
            z1 = s1
            z2 = s2
        }
    }

    private final class Meter {
        private let channelCount: Int
        private let segmentLength: Int
        private let weights: [Double]
        private var shelf: [Biquad]
        private var highPass: [Biquad]
        private var segmentEnergy = 0.0
        private var segmentFill = 0
        private var segments: [Double] = []
        private var peak: Float = 0
        private var workBuffer: [Double]

        init(sampleRate fs: Double, channelCount: Int) {
            self.channelCount = channelCount
            let segLen = max(1, Int((fs * 0.1).rounded()))
            self.segmentLength = segLen
            self.workBuffer = [Double](repeating: 0.0, count: segLen)

            // BS.1770 channel weights; for 5.1 skip LFE and boost surrounds.
            if channelCount == 6 {
                weights = [1, 1, 1, 0, 1.41, 1.41]
            } else {
                weights = Array(repeating: 1.0, count: channelCount)
            }

            // K-weighting stage 1: high-shelf (+4 dB above ~1.7 kHz), sample-rate independent design.
            var f0 = 1681.974450955533
            let gainDB = 3.999843853973347
            var q = 0.7071752369554196
            var k = tan(Double.pi * f0 / fs)
            let vh = pow(10.0, gainDB / 20.0)
            let vb = pow(vh, 0.4996667741545416)
            var a0 = 1.0 + k / q + k * k
            let shelfFilter = Biquad(
                b0: (vh + vb * k / q + k * k) / a0,
                b1: 2.0 * (k * k - vh) / a0,
                b2: (vh - vb * k / q + k * k) / a0,
                a1: 2.0 * (k * k - 1.0) / a0,
                a2: (1.0 - k / q + k * k) / a0
            )

            // K-weighting stage 2: RLB high-pass (~38 Hz).
            f0 = 38.13547087602444
            q = 0.5003270373238773
            k = tan(Double.pi * f0 / fs)
            a0 = 1.0 + k / q + k * k
            let highPassFilter = Biquad(
                b0: 1.0 / a0,
                b1: -2.0 / a0,
                b2: 1.0 / a0,
                a1: 2.0 * (k * k - 1.0) / a0,
                a2: (1.0 - k / q + k * k) / a0
            )

            shelf = Array(repeating: shelfFilter, count: channelCount)
            highPass = Array(repeating: highPassFilter, count: channelCount)
        }

        func process(channels: UnsafePointer<UnsafeMutablePointer<Float>>, frameCount: Int) {
            var offset = 0
            let length = vDSP_Length(frameCount)
            if length > 0 {
                for ch in 0..<channelCount {
                    var chPeak: Float = 0
                    vDSP_maxmgv(channels[ch], 1, &chPeak, length)
                    if chPeak > peak { peak = chPeak }
                }
            }

            workBuffer.withUnsafeMutableBufferPointer { workPtr in
                guard let baseWork = workPtr.baseAddress else { return }
                while offset < frameCount {
                    let take = min(segmentLength - segmentFill, frameCount - offset)
                    let vTake = vDSP_Length(take)

                    for channel in 0..<channelCount {
                        let weight = weights[channel]
                        guard weight > 0 else { continue }
                        let srcPtr = channels[channel].advanced(by: offset)

                        // SIMD Float -> Double conversion
                        vDSP_vspdp(srcPtr, 1, baseWork, 1, vTake)

                        // Two-stage K-weighting biquad filter
                        shelf[channel].processBlock(baseWork, count: take)
                        highPass[channel].processBlock(baseWork, count: take)

                        // SIMD sum of squares
                        var sumSquares: Double = 0.0
                        vDSP_svesqD(baseWork, 1, &sumSquares, vTake)
                        segmentEnergy += weight * sumSquares
                    }

                    segmentFill += take
                    offset += take
                    if segmentFill == segmentLength {
                        segments.append(segmentEnergy / Double(segmentLength))
                        segmentEnergy = 0
                        segmentFill = 0
                    }
                }
            }
        }

        func result() -> Measurement? {
            // 400 ms gating blocks with 75 % overlap = 4 consecutive 100 ms segments.
            guard segments.count >= 4 else {
                guard !segments.isEmpty || segmentFill > 0 else { return nil }
                let total = segments.reduce(0, +) + (segmentFill > 0 ? segmentEnergy / Double(segmentFill) : 0)
                let count = Double(segments.count + (segmentFill > 0 ? 1 : 0))
                let mean = total / count
                guard mean > 0 else { return Measurement(integratedLUFS: -70, samplePeak: Double(peak)) }
                return Measurement(integratedLUFS: -0.691 + 10 * log10(mean), samplePeak: Double(peak))
            }

            var blocks: [Double] = []
            blocks.reserveCapacity(segments.count - 3)
            for start in 0...(segments.count - 4) {
                blocks.append((segments[start] + segments[start + 1] + segments[start + 2] + segments[start + 3]) / 4.0)
            }

            func loudness(_ energy: Double) -> Double { -0.691 + 10 * log10(energy) }

            let absoluteGated = blocks.filter { $0 > 0 && loudness($0) > -70.0 }
            guard !absoluteGated.isEmpty else {
                return Measurement(integratedLUFS: -70, samplePeak: Double(peak))
            }
            let relativeThreshold = loudness(absoluteGated.reduce(0, +) / Double(absoluteGated.count)) - 10.0
            let gated = absoluteGated.filter { loudness($0) > relativeThreshold }
            let source = gated.isEmpty ? absoluteGated : gated
            let integrated = loudness(source.reduce(0, +) / Double(source.count))
            return Measurement(integratedLUFS: integrated, samplePeak: Double(peak))
        }
    }
}
