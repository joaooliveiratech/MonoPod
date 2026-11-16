import Foundation
import AVFoundation
import Accelerate

/// Measures programme loudness (ITU-R BS.1770-4 / EBU R128 integrated loudness) and converts it
/// into the iTunesDB *Sound Check* (`0x4C`) and hardware DAC *Volume Adjustment* (`0x40`) values
/// that the iPod firmware uses to normalize playback volume and guarantee full mute at volume 0.
///
/// Modern masters are often mastered around -5…-14 LUFS (`0 dBFS` brickwalled). Without normalization,
/// the iPod Classic DAC (Cirrus Logic CS42L55 / Wolfson WM8758) plays them at full digital scale,
/// causing audio bleed even when the Click Wheel volume slider is set to zero.
public enum LoudnessAnalyzer {

    /// ReplayGain 2.0 / Apple Sound Check reference level (≈ 89 dB SPL). Tracks louder than this are attenuated.
    public static let referenceLoudness: Double = -18.0
    /// Target digital loudness for transcoded files so hot masters do not clip the iPod DAC or bleed at volume 0.
    public static let conversionTargetLoudness: Double = -18.0
    public static let maxAttenuationDB: Double = -24.0
    public static let maxBoostDB: Double = 12.0

    /// Minimum negative `mhit.volumeAdjustment` (`0x40`) offset required to push the iPod Classic
    /// Click Wheel `volume = 0` step (`~ -56 dB`) below the CS42L55 / WM8758 hardware mute floor (`-64 dB`).
    /// `-205` corresponds to `-80%` on the `-255...+255` iTunes Volume Adjust scale (~ `-16 dB` DAC offset).
    public static let hardwareZeroMuteFloorAdjustment: Int = -205
    /// Baseline `mhit.soundCheck` (`0x4C`) value (`-10 dB` = `10000`) applied alongside `volumeAdjustment`
    /// so that iPods with Settings ▸ Sound Check enabled also attenuate the DAC floor at volume 0.
    public static let hardwareZeroMuteMinSoundCheck: UInt32 = 10_000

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

    /// Gain (dB) to bring a measurement to the reference level without clipping when boosting.
    public static func normalizationGain(for measurement: Measurement) -> Double {
        var gain = referenceLoudness - measurement.integratedLUFS
        if gain > 0, measurement.samplePeak > 0 {
            let headroom = -20.0 * log10(measurement.samplePeak)
            gain = min(gain, max(0, headroom))
        }
        return min(maxBoostDB, max(maxAttenuationDB, gain))
    }

    /// Computes the iTunesDB `soundCheck` (`0x4C`) value for a measurement.
    /// Clamped to `>= 1000` (no positive boost) so quiet tracks are never boosted above the volume-0 mute floor.
    public static func soundCheck(for measurement: Measurement) -> UInt32 {
        let gain = min(0.0, normalizationGain(for: measurement))
        return max(1000, soundCheckValue(forGainDB: gain))
    }

    /// Maps normalization gain (dB) to the iPod's `mhit.volumeAdjustment` (`0x40`, range `-255...255`).
    ///
    /// Unlike `soundCheck` (`0x4C`), which is ignored when Sound Check is disabled in iPod settings or
    /// bypassed on some ALAC firmware paths, `volumeAdjustment` (`0x40`) is unconditionally applied by
    /// the iPod firmware to the hardware DAC attenuation register and shifts Click Wheel position `0`
    /// into the hardware mute floor.
    public static func volumeAdjustment(forGainDB gain: Double) -> Int {
        guard gain.isFinite else { return hardwareZeroMuteFloorAdjustment }
        let clampedGain = min(0.0, max(maxAttenuationDB, gain))
        // Baseline -205 (-80%) guarantees volume=0 engages hardware mute; additional negative gain scales DAC attenuation.
        let raw = Double(hardwareZeroMuteFloorAdjustment) + (clampedGain * 2.0)
        return max(-248, min(hardwareZeroMuteFloorAdjustment, Int(raw.rounded())))
    }

    /// Computes the iPod `mhit.volumeAdjustment` (`0x40`) for a loudness measurement.
    public static func volumeAdjustment(for measurement: Measurement) -> Int {
        volumeAdjustment(for: measurement, baselineFloor: hardwareZeroMuteFloorAdjustment)
    }

    /// Computes `mhit.volumeAdjustment` (`0x40`) using a customizable baseline floor (`-255...-128`).
    public static func volumeAdjustment(for measurement: Measurement, baselineFloor: Int) -> Int {
        let clampedFloor = max(-255, min(-100, baselineFloor))
        guard measurement.integratedLUFS > -65.0 else { return clampedFloor }
        let gain = min(0.0, max(maxAttenuationDB, normalizationGain(for: measurement)))
        let raw = Double(clampedFloor) + (gain * 2.0)
        return max(-255, min(clampedFloor, Int(raw.rounded())))
    }

    /// Computes the linear PCM attenuation (in dB, `<= 0`) to apply during audio conversion
    /// so hot masters (`> -18.0 LUFS` or `0 dBFS` peaks) are normalized before encoding to ALAC/AAC/MP3.
    public static func targetConversionGainDB(for measurement: Measurement) -> Double {
        guard measurement.integratedLUFS > -65.0 else { return 0.0 }
        var gain = conversionTargetLoudness - measurement.integratedLUFS
        if measurement.samplePeak > 0.89 {
            let peakHeadroom = -20.0 * log10(measurement.samplePeak) - 1.0
            gain = min(gain, peakHeadroom)
        }
        guard gain < -0.4 else { return 0.0 }
        return max(-14.0, min(0.0, gain))
    }

    /// Decodes the file and returns both `(soundCheck, volumeAdjustment)` for iTunesDB.
    /// Ensures `soundCheck` is at least `hardwareZeroMuteMinSoundCheck` (`10000`, `-10 dB`) so tracks that were
    /// already normalized in PCM still engage the iPod's Sound Check floor at Click Wheel volume 0.
    /// Blocking: call from a background task, never from the main actor.
    public static func analyzeTrackVolume(
        forFileAt url: URL,
        baselineFloor: Int = hardwareZeroMuteFloorAdjustment
    ) -> (soundCheck: UInt32, volumeAdjustment: Int)? {
        guard let measurement = try? measure(fileAt: url) else { return nil }
        let rawSoundCheck = soundCheck(for: measurement)
        return (
            soundCheck: max(hardwareZeroMuteMinSoundCheck, rawSoundCheck),
            volumeAdjustment: volumeAdjustment(for: measurement, baselineFloor: baselineFloor)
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
