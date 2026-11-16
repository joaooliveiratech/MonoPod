import Testing
import Foundation
@testable import MonoPod

@Suite("AudioPlayerTests")
struct AudioPlayerTests {
    @Test("Format time calculates minutes and seconds accurately")
    @MainActor
    func testTimeFormatting() {
        let player = AudioPlayerService.shared
        player.currentTime = 65.0
        player.duration = 200.0

        #expect(player.formattedCurrentTime == "1:05")
        #expect(player.formattedRemainingTime == "-2:15")
        #expect(player.formattedDuration == "3:20")
    }

    @Test("Volume and mute behavior")
    @MainActor
    func testVolumeAndMute() {
        let player = AudioPlayerService.shared
        player.volume = 0.8
        player.isMuted = false

        #expect(player.volume == 0.8)
        #expect(player.isMuted == false)

        player.toggleMute()
        #expect(player.isMuted == true)

        player.toggleMute()
        #expect(player.isMuted == false)
    }

    @Test("Resolve file path with various separators")
    func testPathResolution() {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("MonoPodTestPath_\(UUID().uuidString)")
        let musicDir = tempDir.appendingPathComponent("iPod_Control").appendingPathComponent("Music").appendingPathComponent("F00")
        try? FileManager.default.createDirectory(at: musicDir, withIntermediateDirectories: true)

        let sampleFile = musicDir.appendingPathComponent("TEST.mp3")
        try? "audio".write(to: sampleFile, atomically: true, encoding: .utf8)

        defer {
            try? FileManager.default.removeItem(at: tempDir)
        }

        // Test with colon separator (standard iPod path)
        let resolvedColon = AudioPlayerService.resolveFilePath(
            ipodPath: ":iPod_Control:Music:F00:TEST.mp3",
            mountPath: tempDir
        )
        #expect(resolvedColon != nil)
        #expect(resolvedColon?.lastPathComponent == "TEST.mp3")

        // Test with slash separator
        let resolvedSlash = AudioPlayerService.resolveFilePath(
            ipodPath: "iPod_Control/Music/F00/TEST.mp3",
            mountPath: tempDir
        )
        #expect(resolvedSlash != nil)

        // Test case insensitivity
        let resolvedCase = AudioPlayerService.resolveFilePath(
            ipodPath: ":ipod_control:music:f00:test.mp3",
            mountPath: tempDir
        )
        #expect(resolvedCase != nil)
    }

    @Test("Queue navigation boundaries")
    @MainActor
    func testQueueBoundaries() {
        let player = AudioPlayerService.shared
        let track1 = iPodTrack(id: 1, title: "Track 1", artist: "Artist", durationMs: 180000)
        let track2 = iPodTrack(id: 2, title: "Track 2", artist: "Artist", durationMs: 200000)

        player.queue = [track1, track2]
        player.queueIndex = 0
        player.currentTime = 5.0

        // previousTrack while playing > 3s rewinds to 0
        player.previousTrack()
        #expect(player.currentTime == 0.0)

        // previousTrack while at 0 stays at 0
        player.previousTrack()
        #expect(player.queueIndex == 0)

        // stop resets player state
        player.stop()
        #expect(player.isPlaying == false)
        #expect(player.currentTrack == nil)
        #expect(player.isVisible == false)
    }
}
