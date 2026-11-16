import Testing
import Foundation
@testable import MonoPod

@Suite("PlaylistTests")
struct PlaylistTests {
    @Test("Creating, renaming, adding and removing tracks in playlists")
    @MainActor
    func testPlaylistOperations() {
        let appState = AppState()
        
        // Mock device and library
        let t1 = iPodTrack(id: 101, title: "Song One", artist: "Artist A", album: "Album X", durationMs: 180000)
        let t2 = iPodTrack(id: 102, title: "Song Two", artist: "Artist B", album: "Album Y", durationMs: 200000)
        let t3 = iPodTrack(id: 103, title: "Song Three", artist: "Artist C", album: "Album Z", durationMs: 220000)
        
        let initialPlaylist = iPodPlaylist(id: 1, name: "Favorites", trackIDs: [101])
        let lib = iPodLibrary(tracks: [t1, t2, t3], playlists: [initialPlaylist])
        let dev = iPodDevice(name: "Test iPod", mountPath: URL(fileURLWithPath: "/tmp/mock_ipod"), modelName: "iPod Classic", totalSpaceBytes: 1000, freeSpaceBytes: 500, library: lib)
        
        appState.detector.selectedDevice = dev
        
        #expect(appState.playlistsList.count == 1)
        #expect(appState.playlistsList[0].name == "Favorites")
        #expect(appState.playlistsList[0].trackIDs == [101])
        
        // Add tracks to playlist
        appState.addTracksToPlaylist(trackIDs: [102, 103], playlist: appState.playlistsList[0])
        #expect(appState.playlistsList[0].trackIDs == [101, 102, 103])
        
        // Avoid duplicate track IDs in playlist
        appState.addTracksToPlaylist(trackIDs: [101, 102], playlist: appState.playlistsList[0])
        #expect(appState.playlistsList[0].trackIDs == [101, 102, 103])
        
        // Remove track from playlist
        appState.removeTrackFromPlaylist(trackID: 102, playlist: appState.playlistsList[0])
        #expect(appState.playlistsList[0].trackIDs == [101, 103])
        
        // Edit playlist (name, description, sort order)
        appState.savePlaylistEdit(
            playlist: appState.playlistsList[0],
            name: "Best Hits",
            description: "Top driving tunes",
            sortOrder: 1,
            artworkImage: nil,
            artworkRemoved: false
        )
        #expect(appState.playlistsList[0].name == "Best Hits")
        #expect(appState.playlistsList[0].playlistDescription == "Top driving tunes")
        #expect(appState.playlistsList[0].sortOrder == 1)
        
        // Create new playlist
        appState.createPlaylist(name: "Workout")
        #expect(appState.playlistsList.count == 2)
        #expect(appState.playlistsList.contains { $0.name == "Workout" && $0.trackIDs.isEmpty })
        
        // Delete playlist
        let workoutPl = appState.playlistsList.first { $0.name == "Workout" }!
        appState.confirmDeletePlaylist(playlist: workoutPl)
        #expect(appState.isConfirmDeletePlaylistPresented == true)
        appState.executeDeletePlaylist()
        #expect(appState.playlistsList.count == 1)
        #expect(appState.playlistsList[0].name == "Best Hits")
        // Verify library tracks still remain intact
        #expect(appState.detector.selectedDevice?.library?.tracks.count == 3)
    }

    @Test("Filtering ghost, podcast, video, and master playlists from playlistsList")
    @MainActor
    func testFilteringGhostAndSpecialPlaylists() {
        let appState = AppState()
        
        let pMaster = iPodPlaylist(id: 1, name: "iPod", isMaster: true, trackIDs: [1, 2])
        let pUser = iPodPlaylist(id: 2, name: "My Hits", isMaster: false, trackIDs: [1])
        let pPodcast = iPodPlaylist(id: 3, name: "Podcasts", isMaster: false, trackIDs: [2], isPodcast: true)
        let pFolder = iPodPlaylist(id: 4, name: "Folder", isMaster: false, trackIDs: [], isFolder: true)
        let pVideo = iPodPlaylist(id: 5, name: "Videos", isMaster: false, trackIDs: [], isVideo: true)

        let lib = iPodLibrary(tracks: [], playlists: [pMaster, pUser, pPodcast, pFolder, pVideo])
        let dev = iPodDevice(name: "Test iPod", mountPath: URL(fileURLWithPath: "/tmp/mock_ipod"), modelName: "iPod Classic", library: lib)
        appState.detector.selectedDevice = dev

        // Only the real user music playlist should be exposed
        #expect(appState.playlistsList.count == 1)
        #expect(appState.playlistsList[0].name == "My Hits")
    }

    @Test("Creating, listing and managing video playlists")
    @MainActor
    func testVideoPlaylistsManagement() {
        let appState = AppState()

        let v1 = iPodTrack(id: 201, title: "Movie 1", artist: "Director A", album: "Film", durationMs: 7200000, movieFlag: 1, mediaType: 0x02)
        let v2 = iPodTrack(id: 202, title: "Episode 1", artist: "Showrunner B", album: "Show", durationMs: 2700000, movieFlag: 1, mediaType: 0x40)
        let m1 = iPodTrack(id: 101, title: "Song 1", artist: "Singer C", album: "Album", durationMs: 180000)

        let pMusic = iPodPlaylist(id: 1, name: "Road Trip", trackIDs: [101])
        let pVideo = iPodPlaylist(id: 2, name: "Favorite Movies", trackIDs: [201], isVideo: true)

        let lib = iPodLibrary(tracks: [v1, v2, m1], playlists: [pMusic, pVideo])
        let dev = iPodDevice(name: "Test iPod Video", mountPath: URL(fileURLWithPath: "/tmp/mock_ipod"), modelName: "iPod Video 5.5G", library: lib)
        appState.detector.selectedDevice = dev

        // Check separation
        #expect(appState.musicPlaylistsList.count == 1)
        #expect(appState.musicPlaylistsList[0].name == "Road Trip")

        #expect(appState.videoPlaylistsList.count == 1)
        #expect(appState.videoPlaylistsList[0].name == "Favorite Movies")
        #expect(appState.videoPlaylistsList[0].isVideo == true)

        // Create new video playlist
        appState.createPlaylist(name: "TV Shows", isVideo: true)
        #expect(appState.videoPlaylistsList.count == 2)
        #expect(appState.videoPlaylistsList.contains { $0.name == "TV Shows" && $0.isVideo })
        #expect(appState.musicPlaylistsList.count == 1) // Unchanged

        // Add video track to video playlist
        let tvPl = appState.videoPlaylistsList.first { $0.name == "TV Shows" }!
        appState.addTracksToPlaylist(trackIDs: [202], playlist: tvPl)
        let updatedTvPl = appState.videoPlaylistsList.first { $0.name == "TV Shows" }!
        #expect(updatedTvPl.trackIDs == [202])
    }
}
