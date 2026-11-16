import Testing
import Foundation
@testable import MonoPod

@Suite("ReverseSyncTests")
struct ReverseSyncTests {

    @Test("Sanitizes path segments removing illegal characters")
    func testSanitizesPathSegments() {
        let dirty1 = "AC/DC: Live / Back In Black?"
        let clean1 = ReverseSyncService.sanitizePathSegment(dirty1)
        #expect(!clean1.contains("/"))
        #expect(!clean1.contains(":"))
        #expect(!clean1.contains("?"))
        #expect(clean1 == "AC-DC- Live - Back In Black")

        let dirty2 = "  ...Hidden Track*<>|\"  "
        let clean2 = ReverseSyncService.sanitizePathSegment(dirty2)
        #expect(!clean2.hasPrefix("."))
        #expect(!clean2.contains("*"))
        #expect(!clean2.contains("<"))
        #expect(!clean2.contains(">"))
        #expect(!clean2.contains("|"))
        #expect(!clean2.contains("\""))
        #expect(clean2 == "Hidden Track'")

        let empty = "   "
        let cleanEmpty = ReverseSyncService.sanitizePathSegment(empty, fallback: "Default Value")
        #expect(cleanEmpty == "Default Value")
    }

    @Test("Generates correct destination subpaths for all folder formats")
    func testDestinationSubpaths() {
        let track = iPodTrack(
            id: 101,
            title: "Bohemian Rhapsody",
            artist: "Queen",
            album: "A Night at the Opera",
            trackNumber: 4,
            fileFormat: "mp3"
        )

        // 1. Artist / Album
        let (sub1, file1) = ReverseSyncService.destinationSubpath(for: track, format: .artistAlbum)
        #expect(sub1 == "Queen/A Night at the Opera")
        #expect(file1 == "04 - Bohemian Rhapsody.mp3")

        // 2. Artist - Album
        let (sub2, file2) = ReverseSyncService.destinationSubpath(for: track, format: .artistAlbumFlat)
        #expect(sub2 == "Queen - A Night at the Opera")
        #expect(file2 == "04 - Bohemian Rhapsody.mp3")

        // 3. Artist Only
        let (sub3, file3) = ReverseSyncService.destinationSubpath(for: track, format: .artistOnly)
        #expect(sub3 == "Queen")
        #expect(file3 == "04 - Bohemian Rhapsody.mp3")

        // 4. Flat
        let (sub4, file4) = ReverseSyncService.destinationSubpath(for: track, format: .flat)
        #expect(sub4 == "")
        #expect(file4 == "Queen - 04 - Bohemian Rhapsody.mp3")
    }

    @Test("Resolves file collisions by appending incremental counters")
    func testCollisionResolution() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let originalFile = tempDir.appendingPathComponent("Track.mp3")
        try "audio data 1".write(to: originalFile, atomically: true, encoding: .utf8)

        let target1 = ReverseSyncService.uniqueDestinationURL(baseFolder: tempDir, subfolder: "", filename: "Track.mp3")
        #expect(target1.lastPathComponent == "Track (1).mp3")

        // Create Track (1).mp3 and test again
        try "audio data 2".write(to: target1, atomically: true, encoding: .utf8)
        let target2 = ReverseSyncService.uniqueDestinationURL(baseFolder: tempDir, subfolder: "", filename: "Track.mp3")
        #expect(target2.lastPathComponent == "Track (2).mp3")
    }

    @Test("Generates valid AppleScript commands for Apple Music import")
    func testAppleScriptGeneration() {
        let url1 = URL(fileURLWithPath: "/Users/test/Music/Queen/04 - Bohemian Rhapsody.mp3")
        let url2 = URL(fileURLWithPath: "/Users/test/Music/Queen/05 - '39.mp3")

        // Without playlist
        let scriptNoPlaylist = ReverseSyncService.generateAppleScript(fileURLs: [url1, url2], playlistName: nil)
        #expect(scriptNoPlaylist.contains("tell application \"Music\""))
        #expect(scriptNoPlaylist.contains("POSIX file \"/Users/test/Music/Queen/04 - Bohemian Rhapsody.mp3\""))
        #expect(scriptNoPlaylist.contains("add aFile"))
        #expect(!scriptNoPlaylist.contains("make new user playlist"))

        // With playlist containing quotes
        let scriptWithPlaylist = ReverseSyncService.generateAppleScript(fileURLs: [url1], playlistName: "Best of \"Queen\"")
        #expect(scriptWithPlaylist.contains("Best of \\\"Queen\\\""))
        #expect(scriptWithPlaylist.contains("make new user playlist with properties {name:\"Best of \\\"Queen\\\"\"}"))
        #expect(scriptWithPlaylist.contains("add aFile to targetPlaylist"))
    }

    @Test("Exports mock track from simulated iPod filesystem into destination directory")
    func testExportSimulatedTrack() async throws {
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let mountPath = tempRoot.appendingPathComponent("iPod")
        let destPath = tempRoot.appendingPathComponent("Export")
        let ipodMusicDir = mountPath.appendingPathComponent("iPod_Control/Music/F00")

        try FileManager.default.createDirectory(at: ipodMusicDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destPath, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        // Create simulated audio file on iPod
        let mockAudioData = "ID3MOCK_AUDIO_PAYLOAD".data(using: .utf8)!
        let mockIpodFile = ipodMusicDir.appendingPathComponent("ABCD.mp3")
        try mockAudioData.write(to: mockIpodFile)

        let track = iPodTrack(
            id: 201,
            title: "Under Pressure",
            artist: "Queen & David Bowie",
            album: "Hot Space",
            trackNumber: 11,
            fileSize: UInt32(mockAudioData.count),
            ipodPath: ":iPod_Control:Music:F00:ABCD.mp3",
            fileFormat: "mp3"
        )

        let config = ReverseSyncConfiguration(
            scope: .selected([track]),
            destinationFolder: destPath,
            destinationMode: .folderOnly,
            folderFormat: .artistAlbum,
            createPlaylistInAppleMusic: false,
            embedArtworkAndLyrics: false
        )

        let result = try await ReverseSyncService.shared.export(
            configuration: config,
            mountPath: mountPath
        )

        #expect(result.successfullyExported == 1)
        #expect(result.failedCount == 0)
        #expect(result.exportedFiles.count == 1)

        let exportedURL = result.exportedFiles[0]
        #expect(FileManager.default.fileExists(atPath: exportedURL.path))
        #expect(exportedURL.path.contains("Queen & David Bowie/Hot Space/11 - Under Pressure.mp3"))

        let readData = try Data(contentsOf: exportedURL)
        #expect(readData == mockAudioData)
    }

    @Test("ReverseSyncScope properties, counts, and titles format properly")
    func testReverseSyncScope() {
        let t1 = iPodTrack(id: 1, title: "Song 1", artist: "Artist", album: "Album")
        let t2 = iPodTrack(id: 2, title: "Song 2", artist: "Artist", album: "Album")

        let scopeSelected = ReverseSyncScope.selected([t1, t2])
        #expect(scopeSelected.count == 2)
        #expect(scopeSelected.suggestedPlaylistName == nil)

        let scopeAlbum = ReverseSyncScope.album(name: "A Night at the Opera", tracks: [t1, t2])
        #expect(scopeAlbum.suggestedPlaylistName == "A Night at the Opera")

        let scopePlaylist = ReverseSyncScope.playlist(name: "Road Trip", tracks: [t1])
        #expect(scopePlaylist.suggestedPlaylistName == "Road Trip")

        let scopeAll = ReverseSyncScope.allTracks([t1, t2])
        #expect(scopeAll.count == 2)
    }

    @Test("AudioMetadataWriter embeds complete metadata, lyrics, and artwork into MP3")
    func testEmbedsCompleteMetadataAndArtworkIntoMP3() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let mp3URL = tempDir.appendingPathComponent("track.mp3")
        // Build minimal valid MP3 frame: MPEG 1 Layer 3, 128kbps, 44.1kHz
        var mp3Bytes = Data([0xFF, 0xFB, 0x90, 0x64])
        mp3Bytes.append(Data(repeating: 0x00, count: 413)) // Frame payload
        try mp3Bytes.write(to: mp3URL)

        let track = iPodTrack(
            id: 999,
            title: "Bohemian Rhapsody",
            artist: "Queen",
            album: "A Night at the Opera",
            albumArtist: "Queen",
            genre: "Rock",
            composer: "Freddie Mercury",
            year: 1975,
            trackNumber: 4,
            totalTracks: 12,
            discNumber: 1,
            totalDiscs: 1,
            hasLyrics: true
        )

        // Mock 1x1 JPEG image bytes (FF D8 ... FF D9)
        let mockJPEG = Data([
            0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00, 0x01,
            0x01, 0x01, 0x00, 0x48, 0x00, 0x48, 0x00, 0x00, 0xFF, 0xDB, 0x00, 0x43,
            0x00, 0x08, 0x06, 0x06, 0x07, 0x06, 0x05, 0x08, 0x07, 0x07, 0x07, 0x09,
            0x09, 0x08, 0x0A, 0x0C, 0x14, 0x0D, 0x0C, 0x0B, 0x0B, 0x0C, 0x19, 0x12,
            0x13, 0x0F, 0x14, 0x1D, 0x1A, 0x1F, 0x1E, 0x1D, 0x1A, 0x1C, 0x1C, 0x20,
            0x24, 0x2E, 0x27, 0x20, 0x22, 0x2C, 0x23, 0x1C, 0x1C, 0x28, 0x37, 0x29,
            0x2C, 0x30, 0x31, 0x34, 0x34, 0x34, 0x1F, 0x27, 0x39, 0x3D, 0x38, 0x32,
            0x3C, 0x2E, 0x33, 0x34, 0x32, 0xFF, 0xC0, 0x00, 0x0B, 0x08, 0x00, 0x01,
            0x00, 0x01, 0x01, 0x01, 0x11, 0x00, 0xFF, 0xC4, 0x00, 0x1F, 0x00, 0x00,
            0x01, 0x05, 0x01, 0x01, 0x01, 0x01, 0x01, 0x01, 0x00, 0x00, 0x00, 0x00,
            0x00, 0x00, 0x00, 0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08,
            0x09, 0x0A, 0x0B, 0xFF, 0xDA, 0x00, 0x08, 0x01, 0x01, 0x00, 0x00, 0x3F,
            0x00, 0xBF, 0x80, 0xFF, 0xD9
        ])

        try AudioMetadataWriter.writeMetadata(
            for: track,
            artworkData: mockJPEG,
            lyrics: "Mama, just killed a man...",
            to: mp3URL
        )

        // Read and verify using MetadataExtractor
        let extracted = try await MetadataExtractor.extract(from: mp3URL)
        #expect(extracted.title == "Bohemian Rhapsody")
        #expect(extracted.artist == "Queen")
        #expect(extracted.album == "A Night at the Opera")
        #expect(extracted.year == 1975)
        #expect(extracted.trackNumber == 4)
        #expect(extracted.artworkData != nil)
        #expect(extracted.artworkData?.count == mockJPEG.count)
    }

    @Test("AudioMetadataWriter embeds complete metadata, artwork, and hdlr atom into M4A")
    func testEmbedsCompleteMetadataAndArtworkIntoM4A() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let m4aURL = tempDir.appendingPathComponent("track.m4a")

        // Build minimal valid M4A container with ftyp, moov, and mdat
        var data = Data()

        // ftyp
        var ftypPayload = Data("M4A ".utf8)
        ftypPayload.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        ftypPayload.append(contentsOf: "M4A mp42isom".utf8)
        let ftypAtom = AudioTagUtils.buildAtom(fourCC: "ftyp", payload: ftypPayload)
        data.append(ftypAtom)

        // moov: trak, udta
        let stcoPayload = Data([0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x03, 0xE8])
        let stcoAtom = AudioTagUtils.buildAtom(fourCC: "stco", payload: stcoPayload)
        let stblAtom = AudioTagUtils.buildAtom(fourCC: "stbl", payload: stcoAtom)
        let minfAtom = AudioTagUtils.buildAtom(fourCC: "minf", payload: stblAtom)
        let mdiaAtom = AudioTagUtils.buildAtom(fourCC: "mdia", payload: minfAtom)
        let trakAtom = AudioTagUtils.buildAtom(fourCC: "trak", payload: mdiaAtom)

        let udtaAtom = AudioTagUtils.buildAtom(fourCC: "udta", payload: Data())
        var moovPayload = Data()
        moovPayload.append(trakAtom)
        moovPayload.append(udtaAtom)
        let moovAtom = AudioTagUtils.buildAtom(fourCC: "moov", payload: moovPayload)
        data.append(moovAtom)

        // mdat
        let mdatAtom = AudioTagUtils.buildAtom(fourCC: "mdat", payload: Data(repeating: 0xEE, count: 64))
        data.append(mdatAtom)

        try data.write(to: m4aURL)

        let track = iPodTrack(
            id: 1001,
            title: "Man in the Box",
            artist: "Alice in Chains",
            album: "Facelift",
            albumArtist: "Alice in Chains",
            genre: "Grunge",
            composer: "Jerry Cantrell, Layne Staley",
            year: 1990,
            trackNumber: 2,
            totalTracks: 12,
            discNumber: 1,
            totalDiscs: 1,
            fileFormat: "m4a",
            hasLyrics: true
        )

        let mockJPEG = Data([
            0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00, 0x01,
            0x01, 0x01, 0x00, 0x48, 0x00, 0x48, 0x00, 0x00, 0xFF, 0xDA, 0x00, 0x08,
            0x01, 0x01, 0x00, 0x00, 0x3F, 0x00, 0xBF, 0x80, 0xFF, 0xD9
        ])

        try AudioMetadataWriter.writeMetadata(
            for: track,
            artworkData: mockJPEG,
            lyrics: "I'm the man in the box...",
            to: m4aURL
        )

        // 1. Verify direct binary artwork extraction
        let extractedArt = AudioMetadataWriter.extractArtworkData(from: m4aURL)
        #expect(extractedArt != nil)
        #expect(extractedArt == mockJPEG)

        // 2. Verify meta atom contains hdlr box with mdir and appl
        let fileData = try Data(contentsOf: m4aURL)
        guard let moovInfo = AudioTagUtils.findTopLevelAtom(data: fileData, fourCC: "moov") else {
            Issue.record("moov atom missing")
            return
        }
        let moovData = fileData.subdata(in: moovInfo.range)
        guard let udtaRange = AudioTagUtils.findChildAtomRange(data: moovData.subdata(in: 8..<moovData.count), fourCC: "udta") else {
            Issue.record("udta atom missing")
            return
        }
        let udtaPayload = moovData.subdata(in: 8..<moovData.count).subdata(in: (udtaRange.lowerBound + 8)..<udtaRange.upperBound)
        guard let metaRange = AudioTagUtils.findChildAtomRange(data: udtaPayload, fourCC: "meta") else {
            Issue.record("meta atom missing")
            return
        }
        let metaPayload = udtaPayload.subdata(in: (metaRange.lowerBound + 12)..<metaRange.upperBound)
        guard let hdlrRange = AudioTagUtils.findChildAtomRange(data: metaPayload, fourCC: "hdlr") else {
            Issue.record("hdlr atom missing in meta! Finder/QuickLook will reject metadata without it")
            return
        }
        let hdlrData = metaPayload.subdata(in: hdlrRange)
        let hdlrStr = String(decoding: hdlrData, as: UTF8.self)
        #expect(hdlrStr.contains("mdir"))
        #expect(hdlrStr.contains("appl"))

        // 3. Verify that passing artworkData == nil preserves existing artwork
        try AudioMetadataWriter.writeMetadata(
            for: track,
            artworkData: nil,
            lyrics: nil,
            to: m4aURL
        )
        let preservedArt = AudioMetadataWriter.extractArtworkData(from: m4aURL)
        #expect(preservedArt == mockJPEG)
    }
}
