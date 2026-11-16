import Foundation
import Testing
@testable import MonoPod

@Suite("Advanced Improvements Tests")
struct AdvancedImprovementsTests {

    @Test("Gapless playback iTunSMPB parsing and iTunesDB mhit round-trip")
    func gaplessMetadataAndDatabaseRoundTrip() throws {
        let smpString = " 00000000 00000840 000001C0 000000000043E600 00000000 00042B00 00000000 00000000"
        let parsedSMPB = MetadataExtractor.parseITunSMPB(smpString)
        #expect(parsedSMPB != nil)
        #expect(parsedSMPB?.pregap == 0x840)
        #expect(parsedSMPB?.postgap == 0x1C0)
        #expect(parsedSMPB?.sampleCount == 0x43E600)
        #expect(parsedSMPB?.gaplessData == 0x42B00)
        #expect(parsedSMPB?.gaplessTrackFlag == 1)

        let track = iPodTrack(
            id: 1,
            title: "Speak to Me / Breathe",
            artist: "Pink Floyd",
            album: "The Dark Side of the Moon",
            sampleRate: 44100,
            durationMs: 238_000,
            fileSize: 15_400_000,
            ipodPath: ":iPod_Control:Music:F00:ABCD.m4a",
            fileFormat: "alac",
            soundCheck: 1398,
            volumeAdjustment: -48,
            pregap: 2112,
            sampleCount: 10_495_800,
            postgap: 448,
            gaplessData: 273_152,
            gaplessTrackFlag: 1
        )

        let library = iPodLibrary(tracks: [track], playlists: [
            iPodPlaylist(id: 1, name: "iPod", isMaster: true, trackIDs: [1])
        ])

        let data = try iTunesDBWriter().write(library: library)
        let decoded = try iTunesDBParser().parse(data: data)
        #expect(decoded.tracks.count == 1)
        let roundTripped = decoded.tracks[0]
        #expect(roundTripped.pregap == 2112)
        #expect(roundTripped.sampleCount == 10_495_800)
        #expect(roundTripped.postgap == 448)
        #expect(roundTripped.gaplessData == 273_152)
        #expect(roundTripped.gaplessTrackFlag == 1)
        #expect(roundTripped.soundCheck == 1398)
        #expect(roundTripped.volumeAdjustment == -48)
    }

    @Test("Smart Playlist mhod 50 & 51 SLst binary rules serialization")
    func smartPlaylistBinarySerialization() throws {
        let smartDef = SmartPlaylistDefinition.mostPlayed(id: 10, limit: 25)
        let smartPlaylist = iPodPlaylist(
            id: 10,
            name: "Top 25 Most Played",
            isMaster: false,
            trackIDs: [1],
            isSmart: true,
            smartDefinition: smartDef
        )
        let track = iPodTrack(id: 1, title: "Song A", artist: "Artist A", album: "Album A", playCount: 12)
        let library = iPodLibrary(
            tracks: [track],
            playlists: [
                iPodPlaylist(id: 1, name: "iPod", isMaster: true, trackIDs: [1]),
                smartPlaylist
            ]
        )

        let data = try iTunesDBWriter().write(library: library)
        // Verify SLst magic exists in the serialized binary
        #expect(data.range(of: Data("SLst".utf8)) != nil)

        let parsed = try iTunesDBParser().parse(data: data)
        let parsedSmart = parsed.playlists.first(where: { $0.name == "Top 25 Most Played" })
        #expect(parsedSmart != nil)
        #expect(parsedSmart?.isSmart == true)
        #expect(parsedSmart?.trackIDs == [1])
    }

    @Test("OTGPlaylistParser parses mhpo On-The-Go binary files")
    func otgPlaylistParserReadsIndices() {
        let writer = BinaryWriter(capacity: 64)
        writer.writeFourCC("mhpo")
        writer.writeUInt32(20) // headerLength = 0x14
        writer.writeUInt32(4)  // entryLength = 4
        writer.writeUInt32(3)  // entryCount = 3
        writer.writeUInt32(0)  // unk
        // 3 zero-based track indices: 4, 0, 2
        writer.writeUInt32(4)
        writer.writeUInt32(0)
        writer.writeUInt32(2)

        let indices = OTGPlaylistParser.parse(data: writer.data)
        #expect(indices == [4, 0, 2])
    }

    @Test("CueSheetParser parses album metadata, tracks, and MM:SS:FF timestamps")
    func cueSheetParsing() {
        let cueText = """
        REM GENRE "Progressive Rock"
        REM DATE 1973
        PERFORMER "Pink Floyd"
        TITLE "The Dark Side of the Moon"
        FILE "DarkSide.flac" WAVE
          TRACK 01 AUDIO
            TITLE "Speak to Me"
            PERFORMER "Pink Floyd"
            INDEX 01 00:00:00
          TRACK 02 AUDIO
            TITLE "Breathe (In the Air)"
            PERFORMER "Pink Floyd"
            INDEX 01 01:07:25
          TRACK 03 AUDIO
            TITLE "On the Run"
            INDEX 01 03:55:50
        """

        let doc = CueSheetParser.parse(content: cueText)
        #expect(doc.albumTitle == "The Dark Side of the Moon")
        #expect(doc.albumPerformer == "Pink Floyd")
        #expect(doc.genre == "Progressive Rock")
        #expect(doc.year == 1973)
        #expect(doc.referencedAudioFileName == "DarkSide.flac")
        #expect(doc.tracks.count == 3)

        #expect(doc.tracks[0].trackNumber == 1)
        #expect(doc.tracks[0].title == "Speak to Me")
        #expect(doc.tracks[0].startSeconds == 0.0)
        #expect(abs((doc.tracks[0].endSeconds ?? 0) - (67.0 + 25.0 / 75.0)) < 0.001)

        #expect(doc.tracks[1].trackNumber == 2)
        #expect(doc.tracks[1].title == "Breathe (In the Air)")
        #expect(abs(doc.tracks[1].startSeconds - (67.0 + 25.0 / 75.0)) < 0.001)
        #expect(abs((doc.tracks[1].endSeconds ?? 0) - (235.0 + 50.0 / 75.0)) < 0.001)

        #expect(doc.tracks[2].trackNumber == 3)
        #expect(doc.tracks[2].title == "On the Run")
        #expect(doc.tracks[2].performer == "Pink Floyd")
        #expect(doc.tracks[2].endSeconds == nil)
    }

    @Test("OrphanedFilesService detects unindexed files in iPod_Control/Music")
    func orphanedFilesDetectionAndDeletion() async throws {
        let tempMount = FileManager.default.temporaryDirectory
            .appendingPathComponent("monopod_orphan_test_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempMount) }

        let f00Dir = tempMount
            .appendingPathComponent("iPod_Control/Music/F00", isDirectory: true)
        try FileManager.default.createDirectory(at: f00Dir, withIntermediateDirectories: true)

        let indexedURL = f00Dir.appendingPathComponent("INDX.m4a")
        let orphanedURL = f00Dir.appendingPathComponent("ORPH.m4a")
        try Data(repeating: 0xAA, count: 4096).write(to: indexedURL)
        try Data(repeating: 0xBB, count: 8192).write(to: orphanedURL)

        let indexedTrack = iPodTrack(
            id: 1,
            title: "Indexed Song",
            fileSize: 4096,
            ipodPath: ":iPod_Control:Music:F00:INDX.m4a",
            fileFormat: "m4a"
        )
        var device = iPodDevice(
            name: "Test iPod",
            mountPath: tempMount,
            library: iPodLibrary(tracks: [indexedTrack])
        )

        let orphans = await OrphanedFilesService.scanOrphanedFiles(device: device)
        #expect(orphans.count == 1)
        #expect(orphans[0].ipodPath == ":iPod_Control:Music:F00:ORPH.m4a")
        #expect(orphans[0].fileSize == 8192)

        let deletion = OrphanedFilesService.deleteOrphanedFiles(orphans, from: &device)
        #expect(deletion.deletedCount == 1)
        #expect(deletion.freedBytes == 8192)
        #expect(!FileManager.default.fileExists(atPath: orphanedURL.path))
        #expect(FileManager.default.fileExists(atPath: indexedURL.path))
    }
}
