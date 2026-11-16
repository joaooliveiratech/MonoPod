import Testing
import Foundation
@testable import MonoPod

@Suite("iPodHardwareDatabaseTests")
struct iPodHardwareDatabaseTests {

    @Test("Resolves iPod Classic 7G correctly with ALAC support")
    func testClassic7G() {
        let profile = iPodHardwareDatabase.profile(modelNumStr: "MC297")
        #expect(profile.supportsALAC == true)
        #expect(profile.supportsAAC == true)
        #expect(profile.maxSampleRate == 48000)
        #expect(profile.recommendedProfile.codec == .alac)
        #expect(profile.recommendedProfile.sampleRate == 44100)
        #expect(profile.modelName.contains("Classic"))
    }

    @Test("Resolves user iPod Classic 6.5th Gen MB564 120GB with Cirrus DAC")
    func testClassic6_5G_MB564() {
        let profile = iPodHardwareDatabase.profile(modelNumStr: "MB564")
        #expect(profile.id == "ipod_classic_6_5g")
        #expect(profile.modelName == "iPod Classic (120GB)")
        #expect(profile.generation.contains("6.5th"))
        #expect(profile.dacInfo.contains("Cirrus Logic CS42L55"))
        #expect(profile.supportsALAC == true)

        let device = iPodDevice(name: "iPod", mountPath: URL(fileURLWithPath: "/Volumes/iPod"), modelNumber: "MB564")
        let devProfile = iPodHardwareDatabase.profile(for: device)
        #expect(devProfile.id == "ipod_classic_6_5g")
        #expect(devProfile.modelName == "iPod Classic (120GB)")
    }

    @Test("Resolves iPod Video 5.5G with Wolfson DAC and ALAC support")
    func testVideo5_5G() {
        let profile = iPodHardwareDatabase.profile(modelNumStr: "MA446")
        #expect(profile.supportsALAC == true)
        #expect(profile.dacInfo.contains("Wolfson WM8758"))
        #expect(profile.recommendedProfile.codec == .alac)
    }

    @Test("Resolves iPod Shuffle models with ALAC disabled and AAC recommended")
    func testShuffleModels() {
        let shuffle1 = iPodHardwareDatabase.profile(modelNumStr: "M9724")
        #expect(shuffle1.supportsALAC == false)
        #expect(shuffle1.supportsAAC == true)
        #expect(shuffle1.recommendedProfile.codec == .aac)

        let shuffle2 = iPodHardwareDatabase.profile(modelNumStr: "MA564")
        #expect(shuffle2.supportsALAC == false)
        #expect(shuffle2.recommendedProfile.codec == .aac)

        let shuffle4 = iPodHardwareDatabase.profile(modelNumStr: "MC584")
        #expect(shuffle4.supportsALAC == false)
        #expect(shuffle4.recommendedProfile.codec == .aac)
    }

    @Test("Resolves iPod 1st/2nd Gen with legacy MP3 only")
    func testLegacy1G2G() {
        let legacy = iPodHardwareDatabase.profile(modelNumStr: "M8541")
        #expect(legacy.supportsALAC == false)
        #expect(legacy.supportsAAC == false)
        #expect(legacy.recommendedProfile.codec == .mp3)
    }

    @Test("Resolves iPod Mini and Nano with ALAC support")
    func testMiniAndNano() {
        let mini = iPodHardwareDatabase.profile(modelNumStr: "M9800")
        #expect(mini.supportsALAC == true)
        #expect(mini.recommendedProfile.codec == .alac)

        let nano = iPodHardwareDatabase.profile(modelNumStr: "MB249")
        #expect(nano.supportsALAC == true)
        #expect(nano.modelName.contains("Nano"))
    }

    @Test("AudioProfile properties and codecs are valid")
    func testAudioProfiles() {
        #expect(AudioCodecType.alac.fileExtension == "m4a")
        #expect(AudioCodecType.alac.isLossless == true)
        #expect(AudioCodecType.aac.fileExtension == "m4a")
        #expect(AudioCodecType.aac.isLossless == false)
        #expect(AudioCodecType.mp3.fileExtension == "mp3")

        #expect(AudioProfile.alac16_441.sampleRate == 44100)
        #expect(AudioProfile.aac256.bitrateKbps == 256)
    }

    @Test("All known historic profiles registry has valid entries")
    func testAllKnownProfilesRegistry() {
        let list = iPodHardwareDatabase.allKnownProfiles
        #expect(!list.isEmpty)
        #expect(list.count >= 10)
        let ids = Set(list.map(\.id))
        #expect(ids.count == list.count)
    }
}
