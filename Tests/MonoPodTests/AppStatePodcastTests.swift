import Testing
import Foundation
@testable import MonoPod

@Suite("AppStatePodcastTests")
struct AppStatePodcastTests {
    @Test("Separation of normal songs, videos, and podcasts in AppState")
    @MainActor
    func testSeparationOfMediaTypes() {
        let appState = AppState()

        let song1 = iPodTrack(id: 1, title: "Bohemian Rhapsody", artist: "Queen", album: "A Night at the Opera", mediaType: 0x01)
        let song2 = iPodTrack(id: 2, title: "Hotel California", artist: "Eagles", album: "Hotel California", mediaType: 0x01)

        let video1 = iPodTrack(id: 3, title: "Inception", artist: "Nolan", album: "Movies", movieFlag: 1, mediaType: 0x02)

        let podAudio = iPodTrack(
            id: 4,
            title: "iPod History Part 1",
            artist: "Retro Tech",
            album: "The Retro Tech Show",
            genre: "Podcast",
            mediaType: 0x04,
            isUnplayed: true
        )

        let podVideo = iPodTrack(
            id: 5,
            title: "iPod Teardown Video",
            artist: "Retro Tech",
            album: "The Retro Tech Show",
            genre: "Podcast",
            movieFlag: 1,
            mediaType: 0x06,
            isUnplayed: true
        )

        let lib = iPodLibrary(tracks: [song1, song2, video1, podAudio, podVideo])
        let dev = iPodDevice(name: "My iPod", mountPath: URL(fileURLWithPath: "/tmp/mock_ipod"), modelName: "iPod Classic", library: lib)
        appState.detector.selectedDevice = dev

        // 1. Normal songs (activeTracks) must contain ONLY the 2 songs!
        #expect(appState.activeTracks.count == 2)
        #expect(appState.activeTracks.contains { $0.id == 1 })
        #expect(appState.activeTracks.contains { $0.id == 2 })
        #expect(!appState.activeTracks.contains { $0.id == 3 })
        #expect(!appState.activeTracks.contains { $0.id == 4 })
        #expect(!appState.activeTracks.contains { $0.id == 5 })

        // 2. Videos list must contain video1 and video podcast podVideo
        #expect(appState.allVideosList.contains { $0.id == 3 })

        // 3. Podcasts list must contain both audio and video podcasts
        #expect(appState.allPodcastsList.count == 2)
        #expect(appState.allPodcastsList.contains { $0.id == 4 })
        #expect(appState.allPodcastsList.contains { $0.id == 5 })

        // 4. Grouping by show
        #expect(appState.podcastShows.count == 1)
        let show = appState.podcastShows[0]
        #expect(show.name == "The Retro Tech Show")
        #expect(show.author == "Retro Tech")
        #expect(show.totalEpisodes == 2)
        #expect(show.unplayedCount == 2)
        #expect(show.hasVideo == true)

        // 5. Toggle played status
        appState.togglePodcastPlayedStatus(track: podAudio)
        let updatedPod = appState.allPodcastsList.first { $0.id == 4 }
        #expect(updatedPod?.isUnplayed == false)

        // 6. Mark all episodes as played
        appState.markAllEpisodes(in: "The Retro Tech Show", unplayed: false)
        let showAfterMark = appState.podcastShows[0]
        #expect(showAfterMark.unplayedCount == 0)
    }

    @Test("Verify BackgroundSyncTask lifecycle and modal open/close/cancel")
    @MainActor
    func testBackgroundSyncTaskLifecycle() {
        let appState = AppState()
        #expect(appState.activeBackgroundTask == nil)
        #expect(appState.isBackgroundSyncModalPresented == false)

        let task = BackgroundSyncTask(
            title: "Sincronizando Músicas...",
            detail: "F01/song.mp3",
            progress: 0.45,
            mediaDomain: .music,
            isCancellable: true
        )
        appState.activeBackgroundTask = task
        #expect(appState.activeBackgroundTask != nil)
        #expect(appState.activeBackgroundTask?.mediaDomain == .music)
        #expect(appState.activeBackgroundTask?.progress == 0.45)

        // Open modal
        appState.openBackgroundSyncModal()
        #expect(appState.isBackgroundSyncModalPresented == true)

        // Close modal (leaves task active in background)
        appState.closeBackgroundSyncModal()
        #expect(appState.isBackgroundSyncModalPresented == false)
        #expect(appState.activeBackgroundTask != nil)

        // Cancel active background task
        appState.cancelActiveBackgroundTask()
        #expect(appState.activeBackgroundTask == nil)
        #expect(appState.isBackgroundSyncModalPresented == false)
    }
}
