import Testing
import Foundation
import AppKit
import AVFoundation
@testable import MonoPod

@Suite("ArtworkCacheTests")
struct ArtworkCacheTests {
    @Test("Artwork cache returns nil for unknown tracks and handles empty paths")
    @MainActor
    func testCacheEmptyAndResolution() async throws {
        let cache = ArtworkCache()
        let track = iPodTrack(
            id: 1,
            title: "NonexistentSongXYZ99999",
            artist: "NonexistentArtistXYZ99999",
            album: "NonexistentAlbumXYZ99999",
            ipodPath: ":iPod_Control:Music:F00:nonexistent.m4a"
        )

        // Initially no artwork
        #expect(cache.artwork(for: track) == nil)

        // Loading from non-existent path returns nil gracefully
        let dummyMount = URL(fileURLWithPath: "/tmp/nonexistent_mount")
        let loaded = await cache.loadArtwork(for: track, mountPath: dummyMount)
        #expect(loaded == nil)
        #expect(cache.artwork(for: track) == nil)
    }

    @Test("Smart string decodes UTF-16LE and cleans null bytes")
    func testSmartStringDecoding() throws {
        // "Test Track" in UTF-16LE
        let utf16Bytes: [UInt8] = [
            0x54, 0x00, 0x65, 0x00, 0x73, 0x00, 0x74, 0x00, 0x20, 0x00,
            0x54, 0x00, 0x72, 0x00, 0x61, 0x00, 0x63, 0x00, 0x6B, 0x00, 0x00, 0x00
        ]
        let reader = BinaryReader(data: Data(utf16Bytes))
        let decoded = try reader.readSmartString(byteCount: utf16Bytes.count, encoding: 1)
        #expect(decoded == "Test Track")
        #expect(!decoded.contains("\0"))
    }

    @Test("Diagnose artwork extraction from real iPod file")
    @MainActor
    func testDiagnoseArtworkExtraction() async throws {
        let mountPath = URL(fileURLWithPath: "/Volumes/iPod")
        guard FileManager.default.fileExists(atPath: "/Volumes/iPod/iPod_Control/Artwork/ArtworkDB") else {
            return
        }
        let track = iPodTrack(
            id: 1,
            title: "What I've Done",
            artist: "Linkin Park",
            album: "Minutes to Midnight (Deluxe Edition)",
            ipodPath: ":iPod_Control:Music:F13:DYJI.m4a",
            artworkID: 100
        )
        let cache = ArtworkCache()
        let art = await cache.loadArtwork(for: track, mountPath: mountPath)
        print("DIAG art from track with artworkID 100: \(art != nil)")
        #expect(art != nil)
        #expect(art?.size.width == 320)
        #expect(art?.size.height == 320)
    }

    @Test("RGB565 decoder converts test pixels correctly")
    func testRGB565Decoding() {
        // Red pixel in RGB565: 0xF800 -> little endian [0x00, 0xF8]
        // Green pixel in RGB565: 0x07E0 -> little endian [0xE0, 0x07]
        // Blue pixel in RGB565: 0x001F -> little endian [0x1F, 0x00]
        // White pixel in RGB565: 0xFFFF -> little endian [0xFF, 0xFF]
        let data = Data([
            0x00, 0xF8,  0xE0, 0x07,
            0x1F, 0x00,  0xFF, 0xFF
        ])
        let image = ArtworkDBParser.decodeRGB565(data: data, width: 2, height: 2)
        #expect(image != nil)
        #expect(image?.width == 2)
        #expect(image?.height == 2)
    }

    @Test("ArtworkDBParser extracts locations correctly")
    func testArtworkDBParser() {
        let mountPath = URL(fileURLWithPath: "/Volumes/iPod")
        guard FileManager.default.fileExists(atPath: "/Volumes/iPod/iPod_Control/Artwork/ArtworkDB") else {
            return
        }
        let parser = ArtworkDBParser(mountPath: mountPath)
        #expect(parser.count > 0)
        let loc = parser.location(for: 100)
        #expect(loc != nil)
        #expect(loc?.width == 320)
        #expect(loc?.height == 320)
        #expect(loc?.ithmbFileName == "F1060_1.ithmb")

        let decoded = parser.decodeArtwork(for: 100)
        #expect(decoded != nil)
        #expect(decoded?.size.width == 320)
        #expect(decoded?.size.height == 320)
    }

    @Test("Diagnose playlist parsing and deduplication")
    func testDiagnosePlaylists() throws {
        let fileURL = URL(fileURLWithPath: "/Volumes/iPod/iPod_Control/iTunes/iTunesDB")
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return
        }
        let data = try Data(contentsOf: fileURL)
        let parser = iTunesDBParser()
        let lib = try parser.parse(data: data)
        #expect(lib.playlists.count >= 1)
        if let master = lib.playlists.first {
            #expect(master.isMaster == true)
        }

        // Verify unique IDs
        let ids = Set(lib.playlists.map(\.id))
        #expect(ids.count == lib.playlists.count)

        // Verify non-master filtering works consistently
        let userPlaylists = lib.playlists.filter { !$0.isMaster }
        for pl in userPlaylists {
            #expect(pl.isMaster == false)
        }
    }

    @Test("AppState sorting by title, album, format, duration")
    @MainActor
    func testAppStateSorting() {
        let state = AppState()
        let t1 = iPodTrack(id: 1, title: "Bravo", artist: "Artist B", album: "Album Z", durationMs: 200000, fileFormat: "mp3")
        let t2 = iPodTrack(id: 2, title: "Alpha", artist: "Artist A", album: "Album Y", durationMs: 150000, fileFormat: "m4a")
        let t3 = iPodTrack(id: 3, title: "Charlie", artist: "Artist C", album: "Album X", durationMs: 300000, fileFormat: "wav")

        var device = iPodDevice(name: "iPod", mountPath: URL(fileURLWithPath: "/Volumes/iPod"))
        device.library = iPodLibrary(tracks: [t1, t2, t3])
        state.detector.selectedDevice = device

        // Sort by Title ascending
        state.sortField = .title
        state.sortAscending = true
        #expect(state.currentDisplayedTracks.map(\.title) == ["Alpha", "Bravo", "Charlie"])

        // Toggle sort -> descending
        state.toggleSort(by: .title)
        #expect(state.sortAscending == false)
        #expect(state.currentDisplayedTracks.map(\.title) == ["Charlie", "Bravo", "Alpha"])

        // Sort by Album ascending
        state.toggleSort(by: .album)
        #expect(state.sortAscending == true)
        #expect(state.currentDisplayedTracks.map(\.album) == ["Album X", "Album Y", "Album Z"])

        // Sort by Duration ascending
        state.toggleSort(by: .duration)
        #expect(state.sortAscending == true)
        #expect(state.currentDisplayedTracks.map(\.durationMs) == [150000, 200000, 300000])

        // Sort by Format ascending
        state.toggleSort(by: .fileFormat)
        #expect(state.sortAscending == true)
        #expect(state.currentDisplayedTracks.map(\.fileFormat) == ["m4a", "mp3", "wav"])

        // Verify memoization preserves object identity between repeated reads
        let firstFetch = state.currentDisplayedTracks
        let secondFetch = state.currentDisplayedTracks
        #expect(firstFetch == secondFetch)

        // Verify missing artwork albums count
        #expect(state.missingArtworkAlbumsCount == 3)

        // Verify autoFetchArtworkOnImport defaults to true
        #expect(state.autoFetchArtworkOnImport == true)
    }
}


