import Testing
import Foundation
@testable import MonoPod

@Suite("DuplicateDetectorTests")
struct DuplicateDetectorTests {

    @Test("Metadata match: identifies duplicate tracks by title and approximate duration")
    func testMetadataMatch() {
        let track1 = iPodTrack(
            id: 1,
            title: "Smells Like Teen Spirit",
            artist: "Nirvana",
            album: "Nevermind",
            durationMs: 301000,
            fileSize: 7000000
        )

        // Duplicate with 1.5s difference (within 3.5s tolerance)
        let track2 = iPodTrack(
            id: 2,
            title: "smells like teen spirit",
            artist: "NIRVANA",
            album: "Greatest Hits",
            durationMs: 302500,
            fileSize: 8500000
        )

        let isMatch = DuplicateDetectorService.isDuplicateMetadataMatch(trackA: track1, trackB: track2)
        #expect(isMatch == true)

        // Duplicate with unknown artist
        let track3 = iPodTrack(
            id: 3,
            title: "\"Smells Like Teen Spirit\"",
            artist: "Unknown Artist",
            durationMs: 300000,
            fileSize: 6000000
        )
        let isMatch3 = DuplicateDetectorService.isDuplicateMetadataMatch(trackA: track1, trackB: track3)
        #expect(isMatch3 == true)

        // Non-duplicate: duration differs by 15 seconds
        let track4 = iPodTrack(
            id: 4,
            title: "Smells Like Teen Spirit",
            artist: "Nirvana",
            durationMs: 316000,
            fileSize: 7200000
        )
        let isMatch4 = DuplicateDetectorService.isDuplicateMetadataMatch(trackA: track1, trackB: track4)
        #expect(isMatch4 == false)

        // Non-duplicate: completely different artist for same song title
        let track5 = iPodTrack(
            id: 5,
            title: "Hello",
            artist: "Adele",
            durationMs: 295000,
            fileSize: 7000000
        )
        let track6 = iPodTrack(
            id: 6,
            title: "Hello",
            artist: "Lionel Richie",
            durationMs: 295500,
            fileSize: 6800000
        )
        let isMatch56 = DuplicateDetectorService.isDuplicateMetadataMatch(trackA: track5, trackB: track6)
        #expect(isMatch56 == false)
    }

    @Test("Normalization: strips punctuation, quotes and handles diacritics")
    func testNormalization() {
        #expect(DuplicateDetectorService.normalizeTitle("  “Coração Selvagem”  ") == "coracao selvagem")
        #expect(DuplicateDetectorService.normalizeTitle("[Live] Track 01") == "live] track 01".folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current))
        #expect(DuplicateDetectorService.normalizeArtist("  Legião Urbana  ") == "legiao urbana")
    }

    @Test("Quality heuristic: favors higher bitrate, lossless format, and artwork")
    func testQualityScore() {
        let lowQuality = iPodTrack(
            id: 1,
            title: "Song",
            bitrate: 128,
            fileFormat: "mp3",
            artworkID: 0
        )

        let highQuality = iPodTrack(
            id: 2,
            title: "Song",
            bitrate: 320,
            fileFormat: "mp3",
            artworkID: 100
        )

        let lossless = iPodTrack(
            id: 3,
            title: "Song",
            bitrate: 1000,
            fileFormat: "alac",
            artworkID: 100
        )

        let scoreLow = DuplicateDetectorService.qualityScore(for: lowQuality)
        let scoreHigh = DuplicateDetectorService.qualityScore(for: highQuality)
        let scoreLossless = DuplicateDetectorService.qualityScore(for: lossless)

        #expect(scoreHigh > scoreLow)
        #expect(scoreLossless > scoreHigh)
    }

    @Test("Scanner clustering: identifies duplicate groups and assigns best version as keeper")
    func testDuplicateClustering() async {
        let trackA = iPodTrack(
            id: 10,
            title: "Bohemian Rhapsody",
            artist: "Queen",
            bitrate: 128,
            durationMs: 354000,
            fileSize: 5000000,
            ipodPath: ":iPod_Control:Music:F01:A123.mp3",
            fileFormat: "mp3"
        )

        let trackB = iPodTrack(
            id: 11,
            title: "bohemian rhapsody",
            artist: "Queen",
            bitrate: 320,
            durationMs: 355000,
            fileSize: 12000000,
            ipodPath: ":iPod_Control:Music:F02:B456.mp3",
            fileFormat: "mp3"
        )

        let trackC = iPodTrack(
            id: 12,
            title: "Under Pressure",
            artist: "Queen",
            bitrate: 256,
            durationMs: 245000,
            fileSize: 8000000,
            ipodPath: ":iPod_Control:Music:F03:C789.mp3",
            fileFormat: "mp3"
        )

        let service = DuplicateDetectorService()
        let groups = await service.findDuplicates(tracks: [trackA, trackB, trackC], mountPath: nil)

        #expect(groups.count == 1)
        let group = groups[0]
        #expect(group.items.count == 2)
        #expect(group.title.lowercased() == "bohemian rhapsody")

        // 320kbps trackB must be keeper
        let keeper = group.keeperItem
        #expect(keeper?.id == 11)
        #expect(keeper?.isKeeper == true)
        #expect(keeper?.isSelectedForRemoval == false)

        // 128kbps trackA must be duplicate marked for removal
        let duplicate = group.duplicatesMarkedForRemoval.first
        #expect(duplicate?.id == 10)
        #expect(duplicate?.isKeeper == false)
        #expect(duplicate?.isSelectedForRemoval == true)
        #expect(group.reclaimableBytes == 5000000)
    }

    @Test("Identical file detection: finds tracks sharing identical files on disk via hash")
    func testIdenticalFileHashing() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let musicDir = tempDir.appendingPathComponent("iPod_Control/Music/F00", isDirectory: true)
        try FileManager.default.createDirectory(at: musicDir, withIntermediateDirectories: true)

        let fileA = musicDir.appendingPathComponent("TRK1.mp3")
        let fileB = musicDir.appendingPathComponent("TRK2.mp3")

        let audioData = Data(repeating: 0x42, count: 65536) // 64 KB identical payload
        try audioData.write(to: fileA)
        try audioData.write(to: fileB)

        let trackA = iPodTrack(
            id: 101,
            title: "Song Version 1",
            artist: "Artist",
            fileSize: 65536,
            ipodPath: ":iPod_Control:Music:F00:TRK1.mp3"
        )

        let trackB = iPodTrack(
            id: 102,
            title: "Song Version 2 (Remastered)",
            artist: "Artist",
            fileSize: 65536,
            ipodPath: ":iPod_Control:Music:F00:TRK2.mp3"
        )

        let service = DuplicateDetectorService()
        let groups = await service.findDuplicates(tracks: [trackA, trackB], mountPath: tempDir)

        #expect(groups.count == 1)
        let group = groups[0]
        #expect(group.matchReason.isIdenticalFile == true)
        #expect(group.items.count == 2)
    }

    @Test("Batch deletion: removes duplicates from library, playlists, and filesystem safely")
    func testBatchRemoval() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let musicDir = tempDir.appendingPathComponent("iPod_Control/Music/F05", isDirectory: true)
        try FileManager.default.createDirectory(at: musicDir, withIntermediateDirectories: true)

        let keeperFile = musicDir.appendingPathComponent("KEEP.mp3")
        let dupFile = musicDir.appendingPathComponent("DUP1.mp3")

        try Data("keeper data".utf8).write(to: keeperFile)
        try Data("duplicate data".utf8).write(to: dupFile)

        let keeperTrack = iPodTrack(
            id: 201,
            title: "My Song",
            artist: "Artist",
            fileSize: 11,
            ipodPath: ":iPod_Control:Music:F05:KEEP.mp3"
        )

        let dupTrack = iPodTrack(
            id: 202,
            title: "My Song",
            artist: "Artist",
            fileSize: 14,
            ipodPath: ":iPod_Control:Music:F05:DUP1.mp3"
        )

        let playlist = iPodPlaylist(
            name: "Favorites",
            trackIDs: [201, 202]
        )

        var device = iPodDevice(
            name: "Test iPod",
            mountPath: tempDir,
            totalSpaceBytes: 1000000,
            freeSpaceBytes: 500000,
            library: iPodLibrary(tracks: [keeperTrack, dupTrack], playlists: [playlist])
        )

        let group = DuplicateGroup(
            title: "My Song",
            artist: "Artist",
            matchReason: .sameTitleAndDuration(durationDeltaMs: 0),
            items: [
                DuplicateTrackItem(track: keeperTrack, isKeeper: true, isSelectedForRemoval: false, matchReason: .sameTitleAndDuration(durationDeltaMs: 0)),
                DuplicateTrackItem(track: dupTrack, isKeeper: false, isSelectedForRemoval: true, matchReason: .sameTitleAndDuration(durationDeltaMs: 0))
            ]
        )

        let result = try DuplicateDetectorService.removeDuplicates(groups: [group], device: &device)

        #expect(result.removedTrackCount == 1)
        #expect(result.freedBytes == 14)

        // Library must only retain keeperTrack
        #expect(device.library?.tracks.count == 1)
        #expect(device.library?.tracks.first?.id == 201)

        // Playlist must only have keeperTrack ID
        #expect(device.library?.playlists.first?.trackIDs == [201])

        // File system check: dupFile deleted, keeperFile preserved
        #expect(FileManager.default.fileExists(atPath: keeperFile.path) == true)
        #expect(FileManager.default.fileExists(atPath: dupFile.path) == false)
    }
}
