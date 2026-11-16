import Testing
import Foundation
@testable import MonoPod

@Suite("TrackManagementTests")
struct TrackManagementTests {
    @Test("Detects duplicate tracks based on title and artist")
    func testDuplicateDetection() {
        let existing = [
            iPodTrack(
                id: 1,
                title: "Come As You Are",
                artist: "Nirvana",
                album: "Nevermind",
                durationMs: 219000,
                fileSize: 5000000
            ),
            iPodTrack(
                id: 2,
                title: "Billie Jean",
                artist: "Michael Jackson",
                album: "Thriller",
                durationMs: 294000,
                fileSize: 7000000
            )
        ]

        // 1. Exact match with case difference
        let meta1 = ExtractedMetadata(
            title: "come as you are",
            artist: "nirvana"
        )
        let dup1 = TrackImporter.isDuplicate(
            meta: meta1,
            fileURL: URL(fileURLWithPath: "/path/to/Nirvana - Come As You Are.mp3"),
            existingTracks: existing
        )
        #expect(dup1 == true)

        // 2. New different track
        let meta2 = ExtractedMetadata(
            title: "Smells Like Teen Spirit",
            artist: "Nirvana"
        )
        let dup2 = TrackImporter.isDuplicate(
            meta: meta2,
            fileURL: URL(fileURLWithPath: "/path/to/Smells Like Teen Spirit.mp3"),
            existingTracks: existing
        )
        #expect(dup2 == false)

        // 3. Filename fallback duplicate when metadata title is empty
        let meta3 = ExtractedMetadata(
            title: "",
            artist: "",
            durationMs: 219050,
            fileSize: 5000000
        )
        let dup3 = TrackImporter.isDuplicate(
            meta: meta3,
            fileURL: URL(fileURLWithPath: "/path/to/Come As You Are.mp3"),
            existingTracks: existing
        )
        #expect(dup3 == true)
    }

    @Test("TrackEditDraft initializes and produces updated iPodTrack correctly")
    @MainActor
    func testTrackEditDraft() {
        let original = iPodTrack(
            id: 42,
            title: "Old Title",
            artist: "Old Artist",
            album: "Old Album",
            albumArtist: "Old Album Artist",
            genre: "Rock",
            composer: "Composer",
            year: 1999,
            trackNumber: 1,
            totalTracks: 10,
            discNumber: 1,
            totalDiscs: 1,
            bitrate: 320,
            sampleRate: 44100,
            durationMs: 180000,
            fileSize: 4000000,
            ipodPath: ":iPod_Control:Music:F00:ABCD.mp3",
            fileFormat: "mp3",
            rating: 60
        )

        let draft = TrackEditDraft(track: original)
        #expect(draft.title == "Old Title")
        #expect(draft.artist == "Old Artist")
        #expect(draft.yearString == "1999")
        #expect(draft.rating == 60)

        draft.title = "New Title"
        draft.artist = "New Artist"
        draft.yearString = "2024abc99" // should filter non-digits and clamp to 4 chars
        #expect(draft.yearString == "2024")
        draft.rating = 100

        let updated = draft.buildUpdatedTrack(from: original)
        #expect(updated.id == 42)
        #expect(updated.title == "New Title")
        #expect(updated.artist == "New Artist")
        #expect(updated.year == 2024)
        #expect(updated.rating == 100)
        #expect(updated.ipodPath == ":iPod_Control:Music:F00:ABCD.mp3")

        // Check standard Apple Music genres list
        #expect(TrackEditDraft.appleMusicGenres.contains("Rock"))
        #expect(TrackEditDraft.appleMusicGenres.contains("Pop"))
        #expect(TrackEditDraft.appleMusicGenres.contains("Hip-Hop/Rap"))
    }

    @Test("Safe eject protects against premature disconnection when syncing or importing")
    @MainActor
    func testSafeEjectProtection() {
        let appState = AppState()
        let mockDevice = iPodDevice(
            name: "Mock iPod",
            mountPath: URL(fileURLWithPath: "/tmp/mock_ipod"),
            modelName: "iPod Classic",
            generation: "6th Gen",
            firewireGUID: Data([0x00, 0x0A, 0x27, 0x00, 0x13, 0x82, 0x9B, 0x2F]),
            serialNumber: "8M8382XY2C7",
            totalSpaceBytes: 120_000_000_000,
            freeSpaceBytes: 60_000_000_000
        )

        // 1. When syncing, eject is blocked and sets warning toast
        appState.isSyncing = true
        appState.requestEject(device: mockDevice)
        #expect(appState.alertMessage == appState.loc.tr(.syncInProgressWarning))

        // 2. When importing, eject is blocked and sets warning toast
        appState.isSyncing = false
        appState.isImporting = true
        appState.requestEject(device: mockDevice)
        #expect(appState.alertMessage == appState.loc.tr(.syncInProgressWarning))
    }

    @Test("AppState selectTrack single and toggle selection behavior")
    @MainActor
    func testSelectTrackSingleAndToggle() {
        let appState = AppState()

        // 1. Single select
        appState.selectTrack(10, toggle: false)
        #expect(appState.selectedTrackIDs == [10])
        #expect(appState.selectedTrackID == 10)

        // 2. Single select replaces previous
        appState.selectTrack(20, toggle: false)
        #expect(appState.selectedTrackIDs == [20])
        #expect(appState.selectedTrackID == 20)

        // 3. Toggle (Command+click) adds to selection
        appState.selectTrack(30, toggle: true)
        #expect(appState.selectedTrackIDs.contains(20))
        #expect(appState.selectedTrackIDs.contains(30))
        #expect(appState.selectedTrackIDs.count == 2)

        // 4. Toggle existing track removes it
        appState.selectTrack(20, toggle: true)
        #expect(!appState.selectedTrackIDs.contains(20))
        #expect(appState.selectedTrackIDs == [30])

        // 5. Localization of video search placeholder
        appState.loc.language = .portuguese
        #expect(appState.loc.tr(.searchVideosPlaceholder) == "Buscar vídeos, filmes, séries...")
        appState.loc.language = .english
        #expect(appState.loc.tr(.searchVideosPlaceholder) == "Search videos, movies, shows...")
    }

    @Test("Optimistic video metadata edit in AppState updates immediately")
    @MainActor
    func testOptimisticVideoEdit() {
        let appState = AppState()
        let video = iPodTrack(
            id: 999,
            title: "Original Video",
            artist: "Director",
            album: "Movies",
            durationMs: 7200000,
            movieFlag: 1,
            mediaType: 0x02
        )
        let lib = iPodLibrary(tracks: [video], playlists: [])
        let dev = iPodDevice(name: "Test iPod", mountPath: URL(fileURLWithPath: "/tmp/mock_ipod"), modelName: "iPod Classic", library: lib)
        appState.detector.selectedDevice = dev

        var updated = video
        updated.title = "Renamed Video"
        updated.rememberPlaybackPosition = true

        appState.saveEditedVideo(original: video, updated: updated)

        // Verify optimistic update is immediate on MainActor
        let current = appState.detector.selectedDevice?.library?.tracks.first { $0.id == 999 }
        #expect(current?.title == "Renamed Video")
        #expect(current?.rememberPlaybackPosition == true)
        #expect(appState.isEditVideoModalPresented == false)
    }
}
