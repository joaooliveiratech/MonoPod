import Foundation
import AppKit
import Testing
@testable import MonoPod

@Suite("ArtworkServiceTests")
struct ArtworkServiceTests {

    private func createTempFileURL(extension ext: String) -> URL {
        let filename = "test_art_\(UUID().uuidString).\(ext)"
        return FileManager.default.temporaryDirectory.appendingPathComponent(filename)
    }

    private func createMockMP3(withInitialID3: Bool = false) throws -> (URL, Data) {
        let url = createTempFileURL(extension: "mp3")
        var data = Data()

        if withInitialID3 {
            let tit2Payload = Data([0x00]) + "Sample Title".data(using: .isoLatin1)!
            var tit2Frame = Data()
            tit2Frame.append(contentsOf: "TIT2".utf8)
            let frameSize = UInt32(tit2Payload.count).bigEndian
            withUnsafeBytes(of: frameSize) { tit2Frame.append(contentsOf: $0) }
            tit2Frame.append(contentsOf: [0x00, 0x00])
            tit2Frame.append(tit2Payload)

            var id3Tag = Data([0x49, 0x44, 0x33, 0x03, 0x00, 0x00])
            let tagSize = AudioTagUtils.intToSynchsafe(UInt32(tit2Frame.count))
            id3Tag.append(tagSize)
            id3Tag.append(tit2Frame)

            data.append(id3Tag)
        }

        data.append(contentsOf: [0xFF, 0xFB, 0x90, 0x44])
        data.append(Data(repeating: 0xAA, count: 512))

        try data.write(to: url)
        return (url, data)
    }

    private func createMockMP4() throws -> URL {
        let url = createTempFileURL(extension: "m4a")
        var data = Data()

        // ftyp
        var ftypPayload = Data("M4A ".utf8)
        ftypPayload.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        ftypPayload.append(contentsOf: "M4A mp42isom".utf8)
        let ftypSize = UInt32(8 + ftypPayload.count).bigEndian
        withUnsafeBytes(of: ftypSize) { data.append(contentsOf: $0) }
        data.append(contentsOf: "ftyp".utf8)
        data.append(ftypPayload)

        // stco
        var stcoPayload = Data([0x00, 0x00, 0x00, 0x00])
        stcoPayload.append(contentsOf: [0x00, 0x00, 0x00, 0x01])
        let chunkOffset = UInt32(1000).bigEndian
        withUnsafeBytes(of: chunkOffset) { stcoPayload.append(contentsOf: $0) }
        let stcoSize = UInt32(8 + stcoPayload.count).bigEndian
        var stcoAtom = Data()
        withUnsafeBytes(of: stcoSize) { stcoAtom.append(contentsOf: $0) }
        stcoAtom.append(contentsOf: "stco".utf8)
        stcoAtom.append(stcoPayload)

        // stbl -> minf -> mdia -> trak
        let stblAtom = AudioTagUtils.buildAtom(fourCC: "stbl", payload: stcoAtom)
        let minfAtom = AudioTagUtils.buildAtom(fourCC: "minf", payload: stblAtom)
        let mdiaAtom = AudioTagUtils.buildAtom(fourCC: "mdia", payload: minfAtom)
        let trakAtom = AudioTagUtils.buildAtom(fourCC: "trak", payload: mdiaAtom)

        // udta
        let udtaAtom = AudioTagUtils.buildAtom(fourCC: "udta", payload: Data())

        // moov
        var moovPayload = Data()
        moovPayload.append(trakAtom)
        moovPayload.append(udtaAtom)
        let moovAtom = AudioTagUtils.buildAtom(fourCC: "moov", payload: moovPayload)
        data.append(moovAtom)

        // mdat
        data.append(contentsOf: [0x00, 0x00, 0x01, 0x00])
        data.append(contentsOf: "mdat".utf8)
        data.append(Data(repeating: 0xBB, count: 248))

        try data.write(to: url)
        return url
    }

    private func createTestJPEGData() -> Data {
        let size = NSSize(width: 100, height: 100)
        let image = NSImage(size: size)
        image.lockFocus()
        NSColor.red.setFill()
        NSRect(origin: .zero, size: size).fill()
        image.unlockFocus()

        let tiff = image.tiffRepresentation!
        let rep = NSBitmapImageRep(data: tiff)!
        return rep.representation(using: .jpeg, properties: [:])!
    }

    @Test("Write and remove APIC artwork in raw MP3 file")
    func testMP3ArtworkRoundtrip() throws {
        let (url, _) = try createMockMP3(withInitialID3: false)
        defer { try? FileManager.default.removeItem(at: url) }

        let testImageData = createTestJPEGData()

        // 1. Write artwork
        try ArtworkWriter.writeArtwork(testImageData, to: url)
        let writtenData = try Data(contentsOf: url)

        // Verify ID3 header exists
        #expect(writtenData.count > 10)
        #expect(writtenData[0] == 0x49 && writtenData[1] == 0x44 && writtenData[2] == 0x33)

        // Verify APIC frame exists
        let apicRange = writtenData.range(of: Data("APIC".utf8))
        #expect(apicRange != nil)

        // 2. Remove artwork
        try ArtworkWriter.writeArtwork(nil, to: url)
        let clearedData = try Data(contentsOf: url)
        let clearedApic = clearedData.range(of: Data("APIC".utf8))
        #expect(clearedApic == nil)
    }

    @Test("Preserve other ID3 frames when writing APIC to MP3")
    func testMP3ArtworkPreservesExistingFrames() throws {
        let (url, _) = try createMockMP3(withInitialID3: true)
        defer { try? FileManager.default.removeItem(at: url) }

        let testImageData = createTestJPEGData()
        try ArtworkWriter.writeArtwork(testImageData, to: url)

        let updatedData = try Data(contentsOf: url)
        // Both TIT2 and APIC must exist
        #expect(updatedData.range(of: Data("TIT2".utf8)) != nil)
        #expect(updatedData.range(of: Data("APIC".utf8)) != nil)
    }

    @Test("Write and remove covr atom in MP4 / M4A file")
    func testMP4ArtworkRoundtrip() throws {
        let url = try createMockMP4()
        defer { try? FileManager.default.removeItem(at: url) }

        let testImageData = createTestJPEGData()

        // 1. Write covr atom
        try ArtworkWriter.writeArtwork(testImageData, to: url)
        let updatedData = try Data(contentsOf: url)
        #expect(updatedData.range(of: Data("covr".utf8)) != nil)

        // 2. Remove covr atom
        try ArtworkWriter.writeArtwork(nil, to: url)
        let removedData = try Data(contentsOf: url)
        #expect(removedData.range(of: Data("covr".utf8)) == nil)
    }

    @Test("fitMaxDimension preserves aspect ratio and scales appropriately")
    func testFitMaxDimension() {
        let original = NSImage(size: NSSize(width: 2000, height: 1000))
        let resized = ArtworkCache.fitMaxDimension(original, maxDimension: 1000)

        #expect(resized.size.width == 1000)
        #expect(resized.size.height == 500)

        let small = NSImage(size: NSSize(width: 400, height: 400))
        let kept = ArtworkCache.fitMaxDimension(small, maxDimension: 1200)
        #expect(kept.size.width == 400)
        #expect(kept.size.height == 400)
    }

    @Test("ArtworkSearchScope enum properties and localization")
    @MainActor
    func testArtworkSearchScope() {
        let loc = LocalizationManager.shared
        #expect(ArtworkSearchScope.missingOnly.title(loc: loc).count > 0)
        #expect(ArtworkSearchScope.selectedOnly.title(loc: loc).count > 0)
        #expect(ArtworkSearchScope.all.title(loc: loc).count > 0)
    }

    @Test("Write artwork to M4V video file")
    func testM4VArtworkWriting() throws {
        let url = createTempFileURL(extension: "m4v")
        let baseMP4 = try createMockMP4()
        try FileManager.default.copyItem(at: baseMP4, to: url)
        try? FileManager.default.removeItem(at: baseMP4)
        defer { try? FileManager.default.removeItem(at: url) }

        let testImageData = createTestJPEGData()
        try ArtworkWriter.writeArtwork(testImageData, to: url)
        let updatedData = try Data(contentsOf: url)
        #expect(updatedData.range(of: Data("covr".utf8)) != nil)
    }

    @Test("Write artwork to M4B audiobook file")
    func testM4BArtworkWriting() throws {
        let url = createTempFileURL(extension: "m4b")
        let baseMP4 = try createMockMP4()
        try FileManager.default.copyItem(at: baseMP4, to: url)
        try? FileManager.default.removeItem(at: baseMP4)
        defer { try? FileManager.default.removeItem(at: url) }

        let testImageData = createTestJPEGData()
        try ArtworkWriter.writeArtwork(testImageData, to: url)
        let updatedData = try Data(contentsOf: url)
        #expect(updatedData.range(of: Data("covr".utf8)) != nil)
    }

    @Test("ArtworkSearchMediaCategory enum and domain isolation")
    func testArtworkSearchMediaCategory() {
        #expect(ArtworkSearchMediaCategory.allCases.count == 5)
        for cat in ArtworkSearchMediaCategory.allCases {
            #expect(!cat.iconName.isEmpty)
            #expect(!cat.localizedLabel(isPortuguese: true).isEmpty)
            #expect(!cat.localizedLabel(isPortuguese: false).isEmpty)
        }
    }
}
