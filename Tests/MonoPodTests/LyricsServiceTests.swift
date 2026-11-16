import Foundation
import Testing
@testable import MonoPod

@Suite("LyricsServiceTests")
struct LyricsServiceTests {

    // Helper: Creates a temporary file URL with given extension
    private func createTempFileURL(extension ext: String) -> URL {
        let filename = "test_lyrics_\(UUID().uuidString).\(ext)"
        return FileManager.default.temporaryDirectory.appendingPathComponent(filename)
    }

    // Helper: Creates a mock MP3 file with dummy audio frames
    private func createMockMP3(withInitialID3: Bool = false) throws -> (URL, Data) {
        let url = createTempFileURL(extension: "mp3")
        var data = Data()

        if withInitialID3 {
            // Header: ID3 2.3.0
            // TIT2 frame: "Sample Title"
            let tit2Payload = Data([0x00]) + "Sample Title".data(using: .isoLatin1)!
            var tit2Frame = Data()
            tit2Frame.append(contentsOf: "TIT2".utf8)
            let frameSize = UInt32(tit2Payload.count).bigEndian
            withUnsafeBytes(of: frameSize) { tit2Frame.append(contentsOf: $0) }
            tit2Frame.append(contentsOf: [0x00, 0x00]) // Flags
            tit2Frame.append(tit2Payload)

            var id3Tag = Data([0x49, 0x44, 0x33, 0x03, 0x00, 0x00])
            let tagSize = LyricsService.intToSynchsafe(UInt32(tit2Frame.count))
            id3Tag.append(tagSize)
            id3Tag.append(tit2Frame)

            data.append(id3Tag)
        }

        // Mock MP3 audio frame header (0xFF, 0xFB) + 512 bytes dummy audio
        data.append(contentsOf: [0xFF, 0xFB, 0x90, 0x44])
        data.append(Data(repeating: 0xAA, count: 512))

        try data.write(to: url)
        return (url, data)
    }

    // Helper: Creates a minimal valid MP4 container with ftyp, moov, and mdat
    private func createMockMP4() throws -> URL {
        let url = createTempFileURL(extension: "m4a")

        var data = Data()

        // ftyp atom
        var ftypPayload = Data("M4A ".utf8)
        ftypPayload.append(contentsOf: [0x00, 0x00, 0x00, 0x00]) // minor version
        ftypPayload.append(contentsOf: "M4A mp42isom".utf8)
        let ftypSize = UInt32(8 + ftypPayload.count).bigEndian
        withUnsafeBytes(of: ftypSize) { data.append(contentsOf: $0) }
        data.append(contentsOf: "ftyp".utf8)
        data.append(ftypPayload)

        // moov atom
        // moov.mvhd
        var mvhdPayload = Data(repeating: 0, count: 100)
        let mvhdSize = UInt32(8 + mvhdPayload.count).bigEndian
        var mvhdAtom = Data()
        withUnsafeBytes(of: mvhdSize) { mvhdAtom.append(contentsOf: $0) }
        mvhdAtom.append(contentsOf: "mvhd".utf8)
        mvhdAtom.append(mvhdPayload)

        // moov.trak.mdia.minf.stbl.stco
        // stco: 4 size, 4 type, 1 ver, 3 flags, 4 count (1), 4 offset (1000)
        var stcoPayload = Data([0x00, 0x00, 0x00, 0x00]) // ver & flags
        stcoPayload.append(contentsOf: [0x00, 0x00, 0x00, 0x01]) // 1 entry
        let chunkOffset = UInt32(1000).bigEndian
        withUnsafeBytes(of: chunkOffset) { stcoPayload.append(contentsOf: $0) }
        let stcoSize = UInt32(8 + stcoPayload.count).bigEndian
        var stcoAtom = Data()
        withUnsafeBytes(of: stcoSize) { stcoAtom.append(contentsOf: $0) }
        stcoAtom.append(contentsOf: "stco".utf8)
        stcoAtom.append(stcoPayload)

        // stbl
        let stblSize = UInt32(8 + stcoAtom.count).bigEndian
        var stblAtom = Data()
        withUnsafeBytes(of: stblSize) { stblAtom.append(contentsOf: $0) }
        stblAtom.append(contentsOf: "stbl".utf8)
        stblAtom.append(stcoAtom)

        // minf
        let minfSize = UInt32(8 + stblAtom.count).bigEndian
        var minfAtom = Data()
        withUnsafeBytes(of: minfSize) { minfAtom.append(contentsOf: $0) }
        minfAtom.append(contentsOf: "minf".utf8)
        minfAtom.append(stblAtom)

        // mdia
        let mdiaSize = UInt32(8 + minfAtom.count).bigEndian
        var mdiaAtom = Data()
        withUnsafeBytes(of: mdiaSize) { mdiaAtom.append(contentsOf: $0) }
        mdiaAtom.append(contentsOf: "mdia".utf8)
        mdiaAtom.append(minfAtom)

        // trak
        let trakSize = UInt32(8 + mdiaAtom.count).bigEndian
        var trakAtom = Data()
        withUnsafeBytes(of: trakSize) { trakAtom.append(contentsOf: $0) }
        trakAtom.append(contentsOf: "trak".utf8)
        trakAtom.append(mdiaAtom)

        // moov total
        var moovPayload = Data()
        moovPayload.append(mvhdAtom)
        moovPayload.append(trakAtom)
        let moovSize = UInt32(8 + moovPayload.count).bigEndian
        withUnsafeBytes(of: moovSize) { data.append(contentsOf: $0) }
        data.append(contentsOf: "moov".utf8)
        data.append(moovPayload)

        // mdat atom
        let mdatPayload = Data(repeating: 0xBB, count: 256)
        let mdatSize = UInt32(8 + mdatPayload.count).bigEndian
        withUnsafeBytes(of: mdatSize) { data.append(contentsOf: $0) }
        data.append(contentsOf: "mdat".utf8)
        data.append(mdatPayload)

        try data.write(to: url)
        return url
    }

    @Test("Write and read lyrics in raw MP3 file")
    func testMP3LyricsWriteAndRead() throws {
        let (fileURL, _) = try createMockMP3(withInitialID3: false)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let testLyrics = "Is this the real life?\nIs this just fantasy?\nCaught in a landslide\nNo escape from reality"
        try LyricsService.writeLyrics(testLyrics, to: fileURL)

        let readLyrics = LyricsService.readID3Lyrics(from: fileURL)
        #expect(readLyrics != nil)
        #expect(readLyrics == testLyrics)
    }

    @Test("Remove lyrics from MP3 file")
    func testMP3LyricsRemoval() throws {
        let (fileURL, _) = try createMockMP3(withInitialID3: false)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        try LyricsService.writeLyrics("Some temporary lyrics", to: fileURL)
        #expect(LyricsService.readID3Lyrics(from: fileURL) != nil)

        // Removing lyrics
        try LyricsService.writeLyrics(nil, to: fileURL)
        #expect(LyricsService.readID3Lyrics(from: fileURL) == nil)

        // Also test empty string removal
        try LyricsService.writeLyrics("Another line", to: fileURL)
        try LyricsService.writeLyrics("", to: fileURL)
        #expect(LyricsService.readID3Lyrics(from: fileURL) == nil)
    }

    @Test("Preserve other ID3 frames when writing lyrics to MP3")
    func testMP3PreservesExistingID3Frames() throws {
        let (fileURL, _) = try createMockMP3(withInitialID3: true)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let testLyrics = "Line 1\nLine 2\nLine 3"
        try LyricsService.writeLyrics(testLyrics, to: fileURL)

        let readLyrics = LyricsService.readID3Lyrics(from: fileURL)
        #expect(readLyrics == testLyrics)

        // Verify TIT2 is still preserved in the raw file data
        let reloadedData = try Data(contentsOf: fileURL)
        let hasTIT2 = String(decoding: reloadedData, as: UTF8.self).contains("TIT2")
        #expect(hasTIT2 == true)
        let hasTitle = String(decoding: reloadedData, as: UTF8.self).contains("Sample Title")
        #expect(hasTitle == true)
    }

    @Test("Write and read lyrics in MP4 / M4A file")
    func testMP4LyricsWriteAndRead() throws {
        let fileURL = try createMockMP4()
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let testLyrics = "Hello darkness, my old friend\nI've come to talk with you again"
        try LyricsService.writeLyrics(testLyrics, to: fileURL)

        let readLyrics = LyricsService.readMP4Lyrics(from: fileURL)
        #expect(readLyrics != nil)
        #expect(readLyrics == testLyrics)
    }

    @Test("Remove lyrics from MP4 / M4A file")
    func testMP4LyricsRemoval() throws {
        let fileURL = try createMockMP4()
        defer { try? FileManager.default.removeItem(at: fileURL) }

        try LyricsService.writeLyrics("Lyrics before delete", to: fileURL)
        #expect(LyricsService.readMP4Lyrics(from: fileURL) != nil)

        try LyricsService.writeLyrics(nil, to: fileURL)
        #expect(LyricsService.readMP4Lyrics(from: fileURL) == nil)
    }

    @Test("MP4 chunk offset (stco) is adjusted after inserting lyrics")
    func testMP4ChunkOffsetAdjustment() throws {
        let fileURL = try createMockMP4()
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let originalData = try Data(contentsOf: fileURL)

        let testLyrics = "Testing chunk offset adjustment with some text lines for iPod Classic compatibility."
        try LyricsService.writeLyrics(testLyrics, to: fileURL)

        let modifiedData = try Data(contentsOf: fileURL)

        // Find stco in modified file
        let stcoFourCC = Data("stco".utf8)
        var cursor = 0
        var foundStco = false
        var newChunkOffset: UInt32 = 0

        while cursor + 8 <= modifiedData.count {
            if modifiedData[cursor..<(cursor + 4)] == stcoFourCC {
                foundStco = true
                // stco: cursor is at type (offset 4). Cursor - 4 is size.
                // count is at cursor + 8
                // first offset is at cursor + 12
                newChunkOffset = modifiedData.withUnsafeBytes { ptr in
                    ptr.loadUnaligned(fromByteOffset: cursor + 12, as: UInt32.self).bigEndian
                }
                break
            }
            cursor += 1
        }

        #expect(foundStco == true)
        // Original offset was 1000. New offset must be 1000 + delta (where delta > 0)
        #expect(newChunkOffset > 1000)
    }

    @Test("Write and read lyrics in M4B audiobook file")
    func testM4BLyricsWriting() throws {
        let baseMP4 = try createMockMP4()
        let fileURL = createTempFileURL(extension: "m4b")
        try FileManager.default.copyItem(at: baseMP4, to: fileURL)
        try? FileManager.default.removeItem(at: baseMP4)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let sampleLyrics = "Chapter 1: The Gathering Storm"
        try LyricsService.writeLyrics(sampleLyrics, to: fileURL)

        let read = LyricsService.readMP4Lyrics(from: fileURL)
        #expect(read == sampleLyrics)

        try LyricsService.writeLyrics(nil, to: fileURL)
        #expect(LyricsService.readMP4Lyrics(from: fileURL) == nil)
    }
}
