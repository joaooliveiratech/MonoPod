import Foundation
import Testing
@testable import MonoPod

@Suite("AudiobookTests")
struct AudiobookTests {

    @Test("Audiobook properties, flags and duration formatting")
    func testAudiobookProperties() {
        let m4bTrack = iPodTrack(
            id: 1,
            title: "The Hobbit",
            artist: "J.R.R. Tolkien",
            album: "The Hobbit",
            durationMs: 36_000_000, // 10 hours
            fileFormat: "m4b",
            bookmarkTimeMs: 9_000_000 // 2.5 hours (9000s)
        )

        #expect(m4bTrack.isAudiobook == true)
        #expect(m4bTrack.rememberPlaybackPosition == true)
        #expect(m4bTrack.skipWhenShuffling == true)
        #expect(m4bTrack.bookmarkProgress == 0.25)
        #expect(m4bTrack.formattedDuration == "10:00:00")
        #expect(m4bTrack.formattedBookmark == "2:30:00")

        let explicitTypeTrack = iPodTrack(
            id: 2,
            title: "Clean Code",
            artist: "Robert C. Martin",
            album: "Clean Code",
            durationMs: 7_325_000, // 2h 2m 5s
            fileFormat: "mp3",
            mediaType: 0x08,
            bookmarkTimeMs: 3_660_000 // 1h 1m 0s
        )

        #expect(explicitTypeTrack.isAudiobook == true)
        #expect(explicitTypeTrack.rememberPlaybackPosition == true)
        #expect(explicitTypeTrack.skipWhenShuffling == true)
        #expect(explicitTypeTrack.formattedDuration == "2:02:05")
        #expect(explicitTypeTrack.formattedBookmark == "1:01:00")
    }

    @Test("iTunesDB writer and parser serialization of audiobooks and bookmarkTimeMs")
    func testAudiobookSerializationRoundtrip() throws {
        let audiobook = iPodTrack(
            id: 10,
            title: "Foundation",
            artist: "Isaac Asimov",
            album: "Foundation Book 1",
            durationMs: 18_000_000,
            fileSize: 150_000_000,
            ipodPath: ":iPod_Control:Music:F00:ABCD.m4b",
            fileFormat: "m4b",
            mediaType: 0x08,
            rememberPlaybackPosition: true,
            skipWhenShuffling: true,
            bookmarkTimeMs: 4_500_000 // 1h 15m
        )

        let library = iPodLibrary(
            tracks: [audiobook],
            playlists: [
                iPodPlaylist(name: "iPod", isMaster: true, trackIDs: [10])
            ],
            dbID: 0x0123456789ABCDEF,
            version: 0x30
        )

        let writer = iTunesDBWriter()
        let data = try writer.write(library: library)

        #expect(!data.isEmpty)

        let parser = iTunesDBParser()
        let parsedLibrary = try parser.parse(data: data)

        #expect(parsedLibrary.tracks.count == 1)
        let parsedTrack = try #require(parsedLibrary.tracks.first)

        #expect(parsedTrack.title == "Foundation")
        #expect(parsedTrack.artist == "Isaac Asimov")
        #expect(parsedTrack.mediaType == 0x08)
        #expect(parsedTrack.isAudiobook == true)
        #expect(parsedTrack.bookmarkTimeMs == 4_500_000)
        #expect(parsedTrack.rememberPlaybackPosition == true)
        #expect(parsedTrack.skipWhenShuffling == true)
        #expect(parsedTrack.fileFormat == "m4b")
    }

    @Test("PlayCountsParser parses mhdp binary and extracts bookmark and play count")
    func testPlayCountsParser() {
        var data = Data()
        // Header
        data.append(contentsOf: "mhdp".utf8)
        let headerLen: UInt32 = 0x60
        let entryCount: UInt32 = 2
        let entryLen: UInt32 = 28

        var hLen = headerLen.littleEndian
        var eCount = entryCount.littleEndian
        var eLen = entryLen.littleEndian

        data.append(Data(bytes: &hLen, count: 4))
        data.append(Data(bytes: &eCount, count: 4))
        data.append(Data(bytes: &eLen, count: 4))

        // Pad header to 0x60 (96 bytes)
        data.append(Data(repeating: 0, count: 96 - data.count))

        // Entry 0
        var p0 = UInt32(3).littleEndian
        var lastP0 = UInt32(100_000).littleEndian
        var bm0 = UInt32(720_000).littleEndian // 12 minutes in ms
        var r0 = UInt32(80).littleEndian
        var dummy0: UInt32 = 0
        var skip0 = UInt32(1).littleEndian
        var lastS0 = UInt32(50_000).littleEndian

        data.append(Data(bytes: &p0, count: 4))
        data.append(Data(bytes: &lastP0, count: 4))
        data.append(Data(bytes: &bm0, count: 4))
        data.append(Data(bytes: &r0, count: 4))
        data.append(Data(bytes: &dummy0, count: 4))
        data.append(Data(bytes: &skip0, count: 4))
        data.append(Data(bytes: &lastS0, count: 4))

        // Entry 1
        var p1 = UInt32(1).littleEndian
        var lastP1 = UInt32(200_000).littleEndian
        var bm1 = UInt32(3_600_000).littleEndian // 1 hour in ms
        var r1 = UInt32(100).littleEndian
        var dummy1: UInt32 = 0
        var skip1: UInt32 = 0
        var lastS1: UInt32 = 0

        data.append(Data(bytes: &p1, count: 4))
        data.append(Data(bytes: &lastP1, count: 4))
        data.append(Data(bytes: &bm1, count: 4))
        data.append(Data(bytes: &r1, count: 4))
        data.append(Data(bytes: &dummy1, count: 4))
        data.append(Data(bytes: &skip1, count: 4))
        data.append(Data(bytes: &lastS1, count: 4))

        let entries = PlayCountsParser.parse(data: data)

        #expect(entries.count == 2)
        #expect(entries[0].playCount == 3)
        #expect(entries[0].bookmarkTimeMs == 720_000)
        #expect(entries[0].rating == 80)

        #expect(entries[1].playCount == 1)
        #expect(entries[1].bookmarkTimeMs == 3_600_000)
        #expect(entries[1].rating == 100)
    }

    @Test("AudioPlayerService playback speed and bookmark update callback")
    @MainActor
    func testAudioPlayerSpeedAndBookmark() {
        let player = AudioPlayerService.shared

        player.setPlaybackRate(1.0)
        #expect(player.playbackRate == 1.0)

        player.togglePlaybackRate()
        #expect(player.playbackRate == 2.0)

        player.togglePlaybackRate()
        #expect(player.playbackRate == 1.0)

        var savedTrackID: UInt32? = nil
        var savedPositionMs: Int? = nil

        player.onBookmarkUpdated = { id, pos in
            savedTrackID = id
            savedPositionMs = pos
        }

        let book = iPodTrack(
            id: 42,
            title: "Dune",
            artist: "Frank Herbert",
            mediaType: 0x08,
            rememberPlaybackPosition: true
        )

        player.currentTrack = book
        player.currentTime = 120.0
        player.saveCurrentBookmark()

        #expect(savedTrackID == 42)
        #expect(savedPositionMs == 120_000)

        player.currentTrack = nil
        player.onBookmarkUpdated = nil
    }

    @Test("AppState isolates audiobooks from normal music activeTracks")
    @MainActor
    func testAppStateAudiobookIsolation() {
        let appState = AppState()

        let song = iPodTrack(id: 1, title: "Bohemian Rhapsody", artist: "Queen", mediaType: 0x01)
        let audiobook = iPodTrack(id: 2, title: "1984", artist: "George Orwell", mediaType: 0x08)
        let podcast = iPodTrack(id: 3, title: "Hardcore History", artist: "Dan Carlin", mediaType: 0x04)
        let video = iPodTrack(id: 4, title: "Inception", artist: "Christopher Nolan", mediaType: 0x02)

        var device = iPodDevice(name: "Test iPod", mountPath: URL(fileURLWithPath: "/tmp/mock_ipod"))
        device.library = iPodLibrary(tracks: [song, audiobook, podcast, video])
        appState.detector.selectedDevice = device
        appState.invalidateTrackCache()

        // Songs tab / activeTracks should only contain regular songs
        #expect(appState.activeTracks.count == 1)
        #expect(appState.activeTracks.first?.id == 1)

        // Audiobooks list should only contain audiobooks
        #expect(appState.allAudiobooksList.count == 1)
        #expect(appState.allAudiobooksList.first?.id == 2)
        #expect(appState.allAudiobooksList.first?.title == "1984")

        // Podcasts list
        #expect(appState.allPodcastsList.count == 1)
        #expect(appState.allPodcastsList.first?.id == 3)

        // Videos list
        #expect(appState.allVideosList.count == 1)
        #expect(appState.allVideosList.first?.id == 4)

        // Bookmark update
        appState.updateBookmark(trackID: 2, positionMs: 50_000)
        #expect(appState.allAudiobooksList.first?.bookmarkTimeMs == 50_000)

        appState.resetBookmark(track: appState.allAudiobooksList.first!)
        #expect(appState.allAudiobooksList.first?.bookmarkTimeMs == 0)
    }

    @Test("AppState prepareImport accepts .m4b audiobooks without unsupportedAudioFormat error")
    @MainActor
    func testPrepareImportAcceptsM4B() {
        let appState = AppState()
        var device = iPodDevice(name: "Test iPod", mountPath: URL(fileURLWithPath: "/tmp/mock_ipod"))
        device.library = iPodLibrary()
        appState.detector.selectedDevice = device

        let mockM4B1 = URL(fileURLWithPath: "/tmp/mock_book1.m4b")
        let mockM4B2 = URL(fileURLWithPath: "/tmp/mock_book2.m4b")

        appState.prepareImport(urls: [mockM4B1, mockM4B2])

        #expect(appState.alertMessage == nil)
        #expect(appState.isConfirmImportPresented == true)
        #expect(appState.pendingImportURLs.count == 2)
    }

    @Test("Real root m4b audiobooks extract metadata properly")
    func testRealRootAudiobooks() async throws {
        let candidateFiles = [
            "ArtOfWar_32kb.m4b",
            "DraculaPart1.m4b",
            "MobyDickOrTheWhalePart1.m4b"
        ]

        let fm = FileManager.default
        let currentDir = URL(fileURLWithPath: fm.currentDirectoryPath)

        for filename in candidateFiles {
            let fileURL = currentDir.appendingPathComponent(filename)
            guard fm.fileExists(atPath: fileURL.path) else { continue }

            let meta = try await MetadataExtractor.extract(from: fileURL)
            #expect(!meta.title.isEmpty)
            #expect(!meta.artist.isEmpty)
            #expect(meta.durationMs > 3_600_000) // Each is > 1 hour
            #expect(meta.fileFormat == "m4b")
            #expect(meta.fileSize > 10_000_000) // Each is > 10MB
        }
    }

    @Test("Import real or simulated m4b files into mock device library")
    func testImportM4BIntoDevice() async throws {
        let fm = FileManager.default
        let currentDir = URL(fileURLWithPath: fm.currentDirectoryPath)
        let candidate = currentDir.appendingPathComponent("ArtOfWar_32kb.m4b")

        guard fm.fileExists(atPath: candidate.path) else { return }

        let tmpMount = fm.temporaryDirectory.appendingPathComponent("monopod_test_ipod_\(UUID().uuidString)")
        try fm.createDirectory(at: tmpMount, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmpMount) }

        var device = iPodDevice(name: "Test iPod", mountPath: tmpMount)
        device.library = iPodLibrary()

        let result = try await TrackImporter.importFiles(urls: [candidate], to: &device, autoFetchArtwork: false)
        #expect(result.failedFiles.isEmpty)
        #expect(result.importedTracks.count == 1)

        let imported = result.importedTracks[0]
        #expect(imported.isAudiobook == true)
        #expect(imported.mediaType == 0x08)
        #expect(imported.rememberPlaybackPosition == true)
        #expect(imported.skipWhenShuffling == true)
        #expect(imported.fileFormat == "m4b")
        #expect(imported.durationMs > 6_000_000) // ~1h53m
    }

    @Test("iTunesDB automatically creates and syncs Audiobooks playlist for iPod")
    func testAudiobookAutomaticPlaylistCreation() throws {
        let bookTrack = iPodTrack(
            id: 42,
            title: "Dune",
            artist: "Frank Herbert",
            album: "Dune",
            fileFormat: "m4b",
            mediaType: 0x08
        )
        let songTrack = iPodTrack(
            id: 43,
            title: "Space Oddity",
            artist: "David Bowie",
            album: "Space Oddity",
            fileFormat: "mp3",
            mediaType: 0x01
        )

        let library = iPodLibrary(
            tracks: [bookTrack, songTrack],
            playlists: [
                iPodPlaylist(name: "iPod", isMaster: true, trackIDs: [42, 43])
            ],
            dbID: 0xABCDEF123456,
            version: 0x30
        )

        let writer = iTunesDBWriter()
        let data = try writer.write(library: library)

        let parser = iTunesDBParser()
        let parsed = try parser.parse(data: data)

        let audiobookPlaylist = parsed.playlists.first(where: { $0.name.lowercased() == "audiobooks" })
        #expect(audiobookPlaylist != nil)
        #expect(audiobookPlaylist?.trackIDs.contains(42) == true)
        #expect(audiobookPlaylist?.trackIDs.contains(43) == false)
    }

    @Test("Artwork search modal isolates audiobooks from songs")
    @MainActor
    func testArtworkSearchAudiobookIsolation() {
        let appState = AppState()
        let bookTrack = iPodTrack(id: 1, title: "1984", artist: "George Orwell", album: "1984", fileFormat: "m4b", mediaType: 0x08)
        let songTrack = iPodTrack(id: 2, title: "Paranoid Android", artist: "Radiohead", album: "OK Computer", fileFormat: "mp3", mediaType: 0x01)

        let device = iPodDevice(
            name: "Test iPod",
            mountPath: URL(fileURLWithPath: "/tmp/mock_ipod"),
            generation: "6th Gen",
            totalSpaceBytes: 160_000_000_000,
            freeSpaceBytes: 80_000_000_000,
            library: iPodLibrary(tracks: [bookTrack, songTrack], playlists: [])
        )
        appState.detector.selectedDevice = device

        // Opening for Audiobooks
        appState.openArtworkSearchModal(scope: .all, category: .audiobooks)
        #expect(appState.artworkSearchCategory == .audiobooks)
        let targets = appState.targetTracksForArtworkSearch()
        #expect(targets.count == 1)
        #expect(targets.first?.id == 1)
        #expect(targets.first?.isAudiobook == true)

        // Opening for Music
        appState.openArtworkSearchModal(scope: .all, category: .music)
        #expect(appState.artworkSearchCategory == .music)
        let musicTargets = appState.targetTracksForArtworkSearch()
        #expect(musicTargets.count == 1)
        #expect(musicTargets.first?.id == 2)
        #expect(musicTargets.first?.isAudiobook == false)
    }
}

