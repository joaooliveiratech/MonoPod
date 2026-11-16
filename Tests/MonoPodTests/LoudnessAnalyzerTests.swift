import Testing
import Foundation
@testable import MonoPod

@Suite("LoudnessAnalyzerTests")
struct LoudnessAnalyzerTests {

    @Test("Sound Check value conversion and inverse gain roundtrip")
    func testSoundCheckConversion() {
        // 0 dB gain -> 1000
        let zeroGainVal = LoudnessAnalyzer.soundCheckValue(forGainDB: 0.0)
        #expect(zeroGainVal == 1000)
        let zeroGain = LoudnessAnalyzer.gainDB(forSoundCheck: zeroGainVal)
        #expect(zeroGain != nil && abs(zeroGain!) < 0.01)

        // -6 dB attenuation (quieter) -> ~3981
        let negGainVal = LoudnessAnalyzer.soundCheckValue(forGainDB: -6.0)
        #expect(negGainVal > 1000)
        let negGain = LoudnessAnalyzer.gainDB(forSoundCheck: negGainVal)
        #expect(negGain != nil && abs(negGain! - (-6.0)) < 0.1)

        // +3 dB boost (louder) -> ~501
        let posGainVal = LoudnessAnalyzer.soundCheckValue(forGainDB: 3.0)
        #expect(posGainVal < 1000)
        let posGain = LoudnessAnalyzer.gainDB(forSoundCheck: posGainVal)
        #expect(posGain != nil && abs(posGain! - 3.0) < 0.1)

        // Zero sound check means unanalyzed
        #expect(LoudnessAnalyzer.gainDB(forSoundCheck: 0) == nil)
    }

    @Test("Normalizes loud signals towards reference level and calibrates DAC volumeAdjustment")
    func testNormalizationGainAndVolumeAdjustment() {
        // A track mastered at -10 LUFS (very loud) needs attenuation towards -18 LUFS (-8 dB)
        let loud = LoudnessAnalyzer.Measurement(integratedLUFS: -10.0, samplePeak: 1.0)
        let gain = LoudnessAnalyzer.normalizationGain(for: loud)
        #expect(gain < 0)
        #expect(abs(gain - (-8.0)) < 0.01)

        let soundCheck = LoudnessAnalyzer.soundCheck(for: loud)
        #expect(soundCheck > 1000)

        let volAdj = LoudnessAnalyzer.volumeAdjustment(for: loud)
        #expect(volAdj < LoudnessAnalyzer.hardwareZeroMuteFloorAdjustment)
        #expect(volAdj >= -255)

        // Quiet track should never get a positive volumeAdjustment or < 1000 soundCheck boost
        // that would prevent volume 0 from muting on the iPod Classic DAC.
        let quiet = LoudnessAnalyzer.Measurement(integratedLUFS: -24.0, samplePeak: 0.25)
        let quietSoundCheck = LoudnessAnalyzer.soundCheck(for: quiet)
        let quietVolAdj = LoudnessAnalyzer.volumeAdjustment(for: quiet)
        #expect(quietSoundCheck == 1000)
        #expect(quietVolAdj <= LoudnessAnalyzer.hardwareZeroMuteFloorAdjustment)

        // Hot master target conversion gain attenuates towards -16.5 LUFS
        let convGain = LoudnessAnalyzer.targetConversionGainDB(for: loud)
        #expect(convGain < -5.0)
    }

    @Test("Measures synthetic stereo sine buffer using Accelerate vDSP")
    func testMeasureSyntheticSignal() {
        let sampleRate: Double = 44100
        let frameCount = Int(sampleRate * 1.0) // 1 second
        var left = [Float](repeating: 0, count: frameCount)
        var right = [Float](repeating: 0, count: frameCount)

        // Generate 1 kHz sine tone at 0.5 peak amplitude (~-6 dBFS)
        let freq = 1000.0
        for i in 0..<frameCount {
            let t = Double(i) / sampleRate
            let sample = Float(sin(2.0 * Double.pi * freq * t) * 0.5)
            left[i] = sample
            right[i] = sample
        }

        let measurement = LoudnessAnalyzer.measure(channels: [left, right], sampleRate: sampleRate)
        #expect(measurement != nil)
        if let measurement {
            #expect(measurement.integratedLUFS < 0)
            #expect(measurement.integratedLUFS > -30)
            #expect(measurement.samplePeak > 0.45 && measurement.samplePeak <= 0.55)
        }
    }

    @Test("iTunesDB writer and parser preserve soundCheck and volumeAdjustment fields")
    func testiTunesDBSoundCheckAndVolumeRoundtrip() throws {
        let originalTrack = iPodTrack(
            id: 42,
            title: "Sound Check Track",
            artist: "Test Artist",
            album: "Test Album",
            durationMs: 180000,
            fileFormat: "alac",
            soundCheck: 2512,
            volumeAdjustment: -84
        )

        let library = iPodLibrary(
            tracks: [originalTrack],
            playlists: [],
            version: 0x30
        )

        let writer = iTunesDBWriter()
        let data = try writer.write(library: library)

        let parser = iTunesDBParser()
        let parsedLibrary = try parser.parse(data: data)

        let parsedTrack = parsedLibrary.tracks.first { $0.id == 42 }
        #expect(parsedTrack != nil)
        #expect(parsedTrack?.soundCheck == 2512)
        #expect(parsedTrack?.volumeAdjustment == -84)
    }
}
