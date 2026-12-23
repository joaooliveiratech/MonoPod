import Testing
import Foundation
@testable import MonoPod

@Suite("AudioConverterTests")
struct AudioConverterTests {

    @Test("Needs conversion detects unsupported extensions like FLAC and OGG")
    func testNeedsConversionExtensions() async {
        let dummyMount = URL(fileURLWithPath: "/Volumes/TESTIPOD")
        let classic = iPodDevice(name: "My Classic", mountPath: dummyMount, modelNumber: "MC297")

        let flacURL = URL(fileURLWithPath: "/Music/song.flac")
        let oggURL = URL(fileURLWithPath: "/Music/song.ogg")
        let opusURL = URL(fileURLWithPath: "/Music/song.opus")

        let flacNeeds = await AudioConverterService.needsConversion(url: flacURL, for: classic)
        #expect(flacNeeds == true)

        let oggNeeds = await AudioConverterService.needsConversion(url: oggURL, for: classic)
        #expect(oggNeeds == true)

        let opusNeeds = await AudioConverterService.needsConversion(url: opusURL, for: classic)
        #expect(opusNeeds == true)

        // mp3 doesn't need conversion by default if valid
        #expect(AudioConverterService.unsupportedExtensions.contains("mp3") == false)
    }

    @Test("Track in library needs conversion when sample rate is hi-res > 48kHz")
    func testHiResTrackNeedsConversion() {
        let dummyMount = URL(fileURLWithPath: "/Volumes/TESTIPOD")
        let classic = iPodDevice(name: "My Classic", mountPath: dummyMount, modelNumber: "MC297")

        let hiResTrack = iPodTrack(
            id: 10,
            title: "Hi-Res Symphony",
            sampleRate: 96000,
            fileFormat: "wav"
        )
        #expect(AudioConverterService.needsConversion(track: hiResTrack, for: classic) == true)

        let normalTrack = iPodTrack(
            id: 11,
            title: "Standard CD Track",
            sampleRate: 44100,
            fileFormat: "mp3"
        )
        #expect(AudioConverterService.needsConversion(track: normalTrack, for: classic) == false)

        // 24-bit Hi-Res track with bitrate > 1350 kbps (e.g. 2372 kbps like user's iPod tracks)
        let hiRes24Track = iPodTrack(
            id: 12,
            title: "18 and Life",
            bitrate: 2372,
            sampleRate: 44100,
            fileFormat: "m4a"
        )
        #expect(AudioConverterService.needsConversion(track: hiRes24Track, for: classic) == true)

        let standardALACTrack = iPodTrack(
            id: 13,
            title: "Standard 16-bit ALAC",
            bitrate: 980,
            sampleRate: 44100,
            fileFormat: "alac"
        )
        #expect(AudioConverterService.needsConversion(track: standardALACTrack, for: classic) == false)
        #expect(AudioConverterService.isAlreadyMatchingProfile(track: standardALACTrack, targetProfile: .alac16_441, for: classic) == true)
        #expect(AudioConverterService.isAlreadyMatchingProfile(track: standardALACTrack, targetProfile: .aac256, for: classic) == false)
        #expect(AudioConverterService.isAlreadyMatchingProfile(track: hiRes24Track, targetProfile: .alac16_441, for: classic) == false)
    }

    @Test("Track in library needs conversion when ALAC is on Shuffle 1G/2G, while AAC m4a does not")
    func testALACShuffleNeedsConversion() {
        let dummyMount = URL(fileURLWithPath: "/Volumes/SHUFFLE")
        let shuffle2 = iPodDevice(name: "My Shuffle 2G", mountPath: dummyMount, modelNumber: "MA564")

        let alacTrack = iPodTrack(
            id: 20,
            title: "Lossless Acoustic",
            sampleRate: 44100,
            fileFormat: "alac"
        )
        #expect(AudioConverterService.needsConversion(track: alacTrack, for: shuffle2) == true)

        let aacTrack = iPodTrack(
            id: 21,
            title: "Compressed Song",
            sampleRate: 44100,
            fileFormat: "m4a"
        )
        #expect(AudioConverterService.needsConversion(track: aacTrack, for: shuffle2) == false)

        // Metadata check: AAC .m4a on Shuffle 2G must NOT be wrongly flagged as ALAC
        let aacMeta = ExtractedMetadata(bitrate: 256, sampleRate: 44100, bitDepth: 16, fileFormat: "m4a")
        #expect(AudioConverterService.needsConversion(metadata: aacMeta, fileExtension: "m4a", for: shuffle2) == false)

        // iPod 1G/2G lacks AAC support: .m4a MUST be flagged for conversion to MP3
        let legacy1G = iPodDevice(name: "iPod 1G", mountPath: dummyMount, modelNumber: "M8541")
        #expect(AudioConverterService.needsConversion(metadata: aacMeta, fileExtension: "m4a", for: legacy1G) == true)
        #expect(AudioConverterService.needsConversion(track: aacTrack, for: legacy1G) == true)

        // 24-bit file even with low bitrate MUST be flagged for conversion on 16-bit iPods
        let quiet24BitMeta = ExtractedMetadata(bitrate: 900, sampleRate: 44100, bitDepth: 24, fileFormat: "alac")
        let classic = iPodDevice(name: "Classic", mountPath: dummyMount, modelNumber: "MC297")
        #expect(AudioConverterService.needsConversion(metadata: quiet24BitMeta, fileExtension: "m4a", for: classic) == true)
    }

    @Test("Converts audio to ALAC and AAC via AudioConverterService")
    func testActualAudioConversion() async throws {
        // Create synthetic test WAV file (0.2s of 440Hz sine wave)
        let sampleRate: Int = 44100
        let durationSeconds: Double = 0.2
        let totalSamples = Int(Double(sampleRate) * durationSeconds)
        let numChannels: UInt16 = 2
        let bitsPerSample: UInt16 = 16
        let bytesPerSample = Int(bitsPerSample / 8 * numChannels)
        let dataSize = UInt32(totalSamples * bytesPerSample)
        let totalChunkSize = 36 + dataSize

        var wavData = Data()
        wavData.append(contentsOf: "RIFF".utf8)
        var chunkSize = totalChunkSize
        withUnsafeBytes(of: &chunkSize) { wavData.append(contentsOf: $0) }
        wavData.append(contentsOf: "WAVEfmt ".utf8)

        var subchunk1Size: UInt32 = 16
        var audioFormat: UInt16 = 1 // PCM
        var channels = numChannels
        var sRate = UInt32(sampleRate)
        var byteRate = UInt32(sampleRate * bytesPerSample)
        var blockAlign: UInt16 = UInt16(bytesPerSample)
        var bPerSample = bitsPerSample

        withUnsafeBytes(of: &subchunk1Size) { wavData.append(contentsOf: $0) }
        withUnsafeBytes(of: &audioFormat) { wavData.append(contentsOf: $0) }
        withUnsafeBytes(of: &channels) { wavData.append(contentsOf: $0) }
        withUnsafeBytes(of: &sRate) { wavData.append(contentsOf: $0) }
        withUnsafeBytes(of: &byteRate) { wavData.append(contentsOf: $0) }
        withUnsafeBytes(of: &blockAlign) { wavData.append(contentsOf: $0) }
        withUnsafeBytes(of: &bPerSample) { wavData.append(contentsOf: $0) }

        wavData.append(contentsOf: "data".utf8)
        var dSize = dataSize
        withUnsafeBytes(of: &dSize) { wavData.append(contentsOf: $0) }

        for i in 0..<totalSamples {
            let sampleVal = Int16(sin(Double(i) * 2.0 * .pi * 440.0 / Double(sampleRate)) * 16000.0)
            var left = sampleVal
            var right = sampleVal
            withUnsafeBytes(of: &left) { wavData.append(contentsOf: $0) }
            withUnsafeBytes(of: &right) { wavData.append(contentsOf: $0) }
        }

        let tempDir = FileManager.default.temporaryDirectory
        let inputURL = tempDir.appendingPathComponent("test_sine_\(UUID().uuidString).wav")
        try wavData.write(to: inputURL)
        defer { try? FileManager.default.removeItem(at: inputURL) }

        // Test ALAC conversion
        let alacOutput = try await AudioConverterService.convert(inputURL: inputURL, targetProfile: .alac16_441)
        defer { try? FileManager.default.removeItem(at: alacOutput) }

        #expect(FileManager.default.fileExists(atPath: alacOutput.path))
        #expect(alacOutput.pathExtension == "m4a")
        let alacSize = (try? FileManager.default.attributesOfItem(atPath: alacOutput.path)[.size] as? Int64) ?? 0
        #expect(alacSize > 1000)

        // Test AAC conversion (AudioToolbox aac_at or CoreAudio afconvert)
        let aacOutput = try await AudioConverterService.convert(inputURL: inputURL, targetProfile: .aac256)
        defer { try? FileManager.default.removeItem(at: aacOutput) }

        #expect(FileManager.default.fileExists(atPath: aacOutput.path))
        #expect(aacOutput.pathExtension == "m4a")
        let aacSize = (try? FileManager.default.attributesOfItem(atPath: aacOutput.path)[.size] as? Int64) ?? 0
        #expect(aacSize > 500)

        // Test MP3 conversion (LAME ID3v2.3) when FFmpeg is available
        if AudioConverterService.engineCapabilities.hasFFmpeg {
            let mp3Output = try await AudioConverterService.convert(inputURL: inputURL, targetProfile: .mp3_320)
            defer { try? FileManager.default.removeItem(at: mp3Output) }

            #expect(FileManager.default.fileExists(atPath: mp3Output.path))
            #expect(mp3Output.pathExtension == "mp3")
            let mp3Size = (try? FileManager.default.attributesOfItem(atPath: mp3Output.path)[.size] as? Int64) ?? 0
            #expect(mp3Size > 500)
        }
    }
}
