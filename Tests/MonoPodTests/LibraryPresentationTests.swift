import AppKit
import Foundation
import Testing
@testable import MonoPod

@Suite("LibraryPresentationTests")
@MainActor
struct LibraryPresentationTests {
    private func makeMount(coverPixels: Int) throws -> URL {
        let mount = FileManager.default.temporaryDirectory.appendingPathComponent("monopod-cover-\(UUID().uuidString)", isDirectory: true)
        let music = mount.appendingPathComponent("Music", isDirectory: true)
        try FileManager.default.createDirectory(at: music, withIntermediateDirectories: true)
        try Data([0]).write(to: music.appendingPathComponent("song.mp3"))
        let rep = try makeBitmap(pixels: coverPixels)
        let jpeg = try #require(rep.representation(using: .jpeg, properties: [:]))
        try jpeg.write(to: music.appendingPathComponent("cover.jpg"))
        return mount
    }

    private func makeBitmap(pixels: Int) throws -> NSBitmapImageRep {
        try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
    }

    private func makeTrack() -> iPodTrack {
        iPodTrack(id: 1, title: "Song", artist: "Artist", album: "Album \(UUID().uuidString)", ipodPath: ":Music:song.mp3")
    }

    @Test("Looking up an album cover before it is loaded does not block the real load")
    func albumLookupDoesNotPoisonLoad() async throws {
        let mount = try makeMount(coverPixels: 64)
        defer { try? FileManager.default.removeItem(at: mount) }
        let cache = ArtworkCache()
        let track = makeTrack()

        #expect(cache.artwork(for: track) == nil)
        #expect(!cache.hasArtwork(for: track))
        let loaded = await cache.loadArtwork(for: track, mountPath: mount)

        #expect(loaded != nil)
        #expect(cache.artwork(for: track) != nil)
        #expect(cache.hasArtwork(for: track))
        cache.removeImage(for: track)
    }

    @Test("Covers kept in memory are bounded to the display size")
    func inMemoryCoversAreBounded() async throws {
        let mount = try makeMount(coverPixels: 1200)
        defer { try? FileManager.default.removeItem(at: mount) }
        let cache = ArtworkCache()
        let track = makeTrack()

        let loaded = try #require(await cache.loadArtwork(for: track, mountPath: mount))

        #expect(loaded.size.width == 480)
        cache.removeImage(for: track)
    }

    @Test("Playlist lists follow the search query")
    func playlistSearch() {
        let state = AppState()
        let library = iPodLibrary(playlists: [
            iPodPlaylist(id: 10, name: "Road Trip"),
            iPodPlaylist(id: 11, name: "Café da Manhã")
        ])
        state.detector.selectedDevice = iPodDevice(
            name: "iPod", mountPath: URL(fileURLWithPath: "/tmp/mock_ipod"), library: library
        )

        state.searchQuery = "cafe"
        #expect(state.filteredPlaylists(videos: false).map(\.name) == ["Café da Manhã"])
        #expect(state.musicPlaylistsList.count == 2)

        state.searchQuery = ""
        #expect(state.filteredPlaylists(videos: false).count == 2)
    }

    @Test("Domain lists refresh right after the library changes")
    func domainListsRefresh() {
        let state = AppState()
        let mount = URL(fileURLWithPath: "/tmp/mock_ipod")
        var device = iPodDevice(name: "iPod", mountPath: mount, library: iPodLibrary(tracks: [
            iPodTrack(id: 1, title: "Book", fileFormat: "m4b", mediaType: 0x08),
            iPodTrack(id: 2, title: "Movie", movieFlag: 1, mediaType: 0x02)
        ]))
        state.detector.selectedDevice = device
        #expect(state.filteredAudiobooksList.map(\.id) == [1])
        #expect(state.filteredVideosList.map(\.id) == [2])

        device.library = iPodLibrary(tracks: [iPodTrack(id: 3, title: "Song")])
        state.detector.selectedDevice = device
        #expect(state.filteredAudiobooksList.isEmpty)
        #expect(state.filteredVideosList.isEmpty)
        #expect(state.activeTracks.map(\.id) == [3])
    }

    @Test("Exports still get the original cover size")
    func fullResolutionCoverIsKept() async throws {
        let cache = ArtworkCache()
        let track = makeTrack()
        let cover = NSImage(size: NSSize(width: 1200, height: 1200))
        cover.addRepresentation(try makeBitmap(pixels: 1200))
        cache.saveImage(cover, for: track)
        #expect(cache.artwork(for: track)?.size.width == 480)

        var original: NSImage?
        for _ in 0..<40 where original?.size.width != 1200 {
            try await Task.sleep(for: .milliseconds(50))
            original = await cache.fullResolutionArtwork(for: track)
        }
        #expect(original?.size.width == 1200)
        cache.removeImage(for: track)
    }

    @Test("Editing metadata also updates the connected device kept for later scans")
    func connectedDeviceKeepsEdits() async throws {
        let mount = FileManager.default.temporaryDirectory.appendingPathComponent("monopod-device-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: mount.appendingPathComponent("iPod_Control"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: mount) }
        let detector = iPodDetector(monitorsVolumes: false)
        detector.selectCustomFolder(url: mount)
        for _ in 0..<40 where detector.selectedDevice == nil {
            try await Task.sleep(for: .milliseconds(25))
        }

        detector.selectedDevice?.library = iPodLibrary(tracks: [iPodTrack(id: 1, title: "Before")])
        detector.selectedDevice?.library = iPodLibrary(tracks: [iPodTrack(id: 1, title: "After")])

        #expect(detector.connectedDevices.first?.library?.tracks.first?.title == "After")
    }

    private func makeState(tracks: [iPodTrack], playlists: [iPodPlaylist] = []) -> AppState {
        let state = AppState(detector: iPodDetector(monitorsVolumes: false))
        state.detector.selectedDevice = iPodDevice(
            name: "iPod",
            mountPath: URL(fileURLWithPath: "/tmp/mock_ipod"),
            library: iPodLibrary(tracks: tracks, playlists: playlists)
        )
        return state
    }

    @Test("Albums with the same title by different artists stay separate")
    func sameTitleAlbumsStaySeparate() throws {
        let state = makeState(tracks: [
            iPodTrack(id: 1, title: "One", artist: "Artist A", album: "Greatest Hits"),
            iPodTrack(id: 2, title: "Two", artist: "Artist B", album: "Greatest Hits")
        ])
        let album = try #require(state.albumsList.first { $0.artist == "Artist B" })

        state.openAlbum(album)
        #expect(state.currentDisplayedTracks.map(\.id) == [2])

        state.selectedAlbum = "Greatest Hits"
        #expect(Set(state.currentDisplayedTracks.map(\.id)) == [1, 2])
    }

    @Test("Opening an album from an artist page shows only the album")
    func openingAlbumLeavesArtistFilter() throws {
        let state = makeState(tracks: [
            iPodTrack(id: 1, title: "One", artist: "Artist A", album: "First"),
            iPodTrack(id: 2, title: "Two", artist: "Artist A", album: "Second")
        ])
        state.selectedTab = .artists
        state.selectedArtist = "Artist A"
        let album = try #require(state.albumsList.first { $0.title == "Second" })

        state.openAlbum(album)

        #expect(state.selectedTab == .albums)
        #expect(state.selectedArtist == nil)
        #expect(state.currentDisplayedTracks.map(\.id) == [2])
    }

    @Test("Focusing the search keeps the current query")
    func focusSearchKeepsQuery() {
        let state = makeState(tracks: [])
        state.searchQuery = "miles"
        let previous = state.searchFocusRequest

        state.focusSearch()

        #expect(state.searchQuery == "miles")
        #expect(state.searchFocusRequest != previous)
    }
}
