import Testing
import Foundation
@testable import MonoPod

@Suite("NewFeaturesTests")
struct NewFeaturesTests {

    @Test("PlaylistM3UService exports and parses M3U8 and matches iPod tracks")
    func testM3U8RoundtripAndMatching() throws {
        let tracks = [
            iPodTrack(id: 1, title: "Thunderstruck", artist: "AC/DC", album: "The Razors Edge", durationMs: 292_000, ipodPath: ":iPod_Control:Music:F00:ABCD.m4a", fileFormat: "alac"),
            iPodTrack(id: 2, title: "Waiting On A War", artist: "Foo Fighters", album: "Medicine At Midnight", durationMs: 253_000, ipodPath: ":iPod_Control:Music:F01:EFGH.m4a", fileFormat: "alac"),
            iPodTrack(id: 3, title: "Up In The Air", artist: "Thirty Seconds To Mars", album: "Love Lust Faith + Dreams", durationMs: 275_000, ipodPath: ":iPod_Control:Music:F02:IJKL.mp3", fileFormat: "mp3")
        ]
        let playlist = iPodPlaylist(id: 10, name: "Rock Classics", isMaster: false, trackIDs: [1, 2])

        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("test_\(UUID().uuidString).m3u8")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        try PlaylistM3UService.exportM3U8(playlist: playlist, tracks: tracks, to: tempURL)
        let parsed = try PlaylistM3UService.parseM3U(from: tempURL)

        #expect(parsed.name == "Rock Classics")
        #expect(parsed.entries.count == 2)
        #expect(parsed.entries[0].artist == "AC/DC")
        #expect(parsed.entries[0].title == "Thunderstruck")

        let match = PlaylistM3UService.matchEntries(parsed.entries, against: tracks)
        #expect(match.matchedIDs == [1, 2])
        #expect(match.unmatchedCount == 0)
    }

    @Test("OnlineLyricsService strips LRC synced timestamps cleanly")
    func testStripSyncedTimestamps() {
        let synced = """
        [00:12.34] First line of lyrics
        [00:18.90] Second line of lyrics
        [01:02.05] Chorus here
        """
        let plain = OnlineLyricsService.stripSyncedTimestamps(from: synced)
        #expect(plain == "First line of lyrics\nSecond line of lyrics\nChorus here")
    }

    @Test("LoudnessAnalyzer.albumSoundCheck computes unified energy-weighted album gain")
    func testAlbumSoundCheck() {
        let quietIntro = LoudnessAnalyzer.Measurement(integratedLUFS: -22.0, samplePeak: 0.4)
        let loudMain = LoudnessAnalyzer.Measurement(integratedLUFS: -10.0, samplePeak: 0.98)

        let albumSC = LoudnessAnalyzer.albumSoundCheck(for: [quietIntro, loudMain])
        let loudSC = LoudnessAnalyzer.soundCheck(for: loudMain)
        let quietSC = LoudnessAnalyzer.soundCheck(for: quietIntro)

        // Album gain should lie between the quiet track's gain and the loud track's gain
        #expect(albumSC > quietSC)
        #expect(albumSC < loudSC)
    }

    @Test("FolderSyncService identifies new files, already synced tracks, and extra tracks")
    func testFolderSyncDiff() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("monopod_sync_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let existingFile = tempDir.appendingPathComponent("Thunderstruck.mp3")
        let newFile = tempDir.appendingPathComponent("Back In Black.mp3")
        let ignoredFile = tempDir.appendingPathComponent("notes.txt")
        try Data("dummy".utf8).write(to: existingFile)
        try Data("dummy".utf8).write(to: newFile)
        try Data("hello".utf8).write(to: ignoredFile)

        let ipodTracks = [
            iPodTrack(id: 1, title: "Thunderstruck", artist: "AC/DC", fileFormat: "mp3"),
            iPodTrack(id: 2, title: "Old Song", artist: "Someone", fileFormat: "mp3")
        ]

        let plan = await FolderSyncService.computeSyncPlan(folderURL: tempDir, existingTracks: ipodTracks)
        #expect(plan.totalLocalFiles == 2)
        #expect(plan.alreadySyncedCount == 1)
        #expect(plan.filesToAdd.count == 1)
        #expect(plan.filesToAdd.first?.lastPathComponent == "Back In Black.mp3")
        #expect(plan.extraTracksOnDevice.map(\.id) == [2])
    }

    @Test("AppState Shift-click range selection selects contiguous track range")
    @MainActor
    func testRangeSelection() {
        let state = AppState()
        let tracks = [
            iPodTrack(id: 10, title: "A"),
            iPodTrack(id: 20, title: "B"),
            iPodTrack(id: 30, title: "C"),
            iPodTrack(id: 40, title: "D")
        ]

        state.selectTrack(10, toggle: false, range: false, in: tracks)
        #expect(state.selectedTrackIDs == [10])

        state.selectTrack(30, toggle: false, range: true, in: tracks)
        #expect(state.selectedTrackIDs == [10, 20, 30])

        state.selectTrack(20, toggle: true, range: false, in: tracks)
        #expect(state.selectedTrackIDs == [10, 30])
    }
}
