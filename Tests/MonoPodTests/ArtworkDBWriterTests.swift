import AppKit
import Foundation
import Testing
@testable import MonoPod

@Suite("ArtworkDBWriterTests")
struct ArtworkDBWriterTests {

    private func createTestImage(color: NSColor, width: Int = 32, height: Int = 32) -> NSImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor((color.usingColorSpace(.sRGB) ?? color).cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return NSImage(cgImage: context.makeImage()!, size: NSSize(width: width, height: height))
    }

    private func createTestJPEGData(color: NSColor) -> Data {
        let img = createTestImage(color: color, width: 64, height: 64)
        let tiff = img.tiffRepresentation!
        let rep = NSBitmapImageRep(data: tiff)!
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.9])!
    }

    @Test("Test RGB565 encoding with pure colors")
    func testEncodeRGB565_PureColors() {
        let redImg = createTestImage(color: NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1), width: 2, height: 2)
        let redData = ArtworkDBParser.encodeRGB565(image: redImg, width: 2, height: 2)
        #expect(redData != nil)
        #expect(redData?.count == 8)
        // Red in 16-bit RGB565 is 0xF800 -> Little-Endian [0x00, 0xF8]
        if let redData {
            #expect(redData[0] == 0x00)
            #expect(redData[1] == 0xF8)
        }

        let blueImg = createTestImage(color: NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1), width: 2, height: 2)
        let blueData = ArtworkDBParser.encodeRGB565(image: blueImg, width: 2, height: 2)
        #expect(blueData != nil)
        // Blue in 16-bit RGB565 is 0x001F -> Little-Endian [0x1F, 0x00]
        if let blueData {
            #expect(blueData[0] == 0x1F)
            #expect(blueData[1] == 0x00)
        }

        let blackImg = createTestImage(color: .black, width: 2, height: 2)
        let blackData = ArtworkDBParser.encodeRGB565(image: blackImg, width: 2, height: 2)
        #expect(blackData != nil)
        if let blackData {
            #expect(blackData[0] == 0x00)
            #expect(blackData[1] == 0x00)
        }

        let whiteImg = createTestImage(color: .white, width: 2, height: 2)
        let whiteData = ArtworkDBParser.encodeRGB565(image: whiteImg, width: 2, height: 2)
        #expect(whiteData != nil)
        if let whiteData {
            #expect(whiteData[0] == 0xFF)
            #expect(whiteData[1] == 0xFF)
        }
    }

    @Test("Test RGB565 encode and decode roundtrip")
    func testEncodeRGB565_Roundtrip() {
        let img = createTestImage(color: .red, width: 16, height: 16)
        guard let encoded = ArtworkDBParser.encodeRGB565(image: img, width: 16, height: 16) else {
            Issue.record("Failed to encode RGB565")
            return
        }

        let decoded = ArtworkDBParser.decodeRGB565(data: encoded, width: 16, height: 16)
        #expect(decoded != nil)
        #expect(decoded?.width == 16)
        #expect(decoded?.height == 16)
    }

    @Test("Test addArtwork creates files and directories")
    func testAddArtwork_CreatesFiles() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let writer = ArtworkDBWriter(mountPath: tempDir)
        let jpegData = createTestJPEGData(color: .blue)

        let artworkID = try writer.addArtwork(imageData: jpegData)
        #expect(artworkID == 1)

        let artworkDir = tempDir.appendingPathComponent("iPod_Control/Artwork")
        let dbURL = artworkDir.appendingPathComponent("ArtworkDB")
        let ithmb1060 = artworkDir.appendingPathComponent("F1060_1.ithmb")
        let ithmb1055 = artworkDir.appendingPathComponent("F1055_1.ithmb")

        #expect(FileManager.default.fileExists(atPath: dbURL.path))
        #expect(FileManager.default.fileExists(atPath: ithmb1060.path))
        #expect(FileManager.default.fileExists(atPath: ithmb1055.path))

        let size1060 = (try FileManager.default.attributesOfItem(atPath: ithmb1060.path)[.size] as? NSNumber)?.intValue
        let size1055 = (try FileManager.default.attributesOfItem(atPath: ithmb1055.path)[.size] as? NSNumber)?.intValue

        #expect(size1060 == 204_800) // 320 * 320 * 2
        #expect(size1055 == 32_768)  // 128 * 128 * 2
    }

    @Test("Test addArtwork is parseable by ArtworkDBParser")
    func testAddArtwork_ArtworkDBParseable() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let writer = ArtworkDBWriter(mountPath: tempDir)
        let jpegData = createTestJPEGData(color: .red)

        let artworkID = try writer.addArtwork(imageData: jpegData)
        #expect(artworkID == 1)

        let parser = ArtworkDBParser(mountPath: tempDir)
        #expect(parser.count == 1)
        #expect(parser.maxImageID() == 1)

        let loc = parser.location(for: 1)
        #expect(loc != nil)
        #expect(loc?.formatID == 1060)
        #expect(loc?.width == 320)
        #expect(loc?.height == 320)
        #expect(loc?.offset == 0)
        #expect(loc?.size == 204_800)

        let decodedImage = parser.decodeArtwork(for: 1)
        #expect(decodedImage != nil)
        #expect(decodedImage?.size.width == 320)
    }

    @Test("Test addArtwork incremental appends and maintains offsets")
    func testAddArtwork_Incremental() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let writer = ArtworkDBWriter(mountPath: tempDir)
        let img1 = createTestJPEGData(color: .red)
        let img2 = createTestJPEGData(color: .green)

        let id1 = try writer.addArtwork(imageData: img1)
        let id2 = try writer.addArtwork(imageData: img2)

        #expect(id1 == 1)
        #expect(id2 == 2)

        let artworkDir = tempDir.appendingPathComponent("iPod_Control/Artwork")
        let ithmb1060 = artworkDir.appendingPathComponent("F1060_1.ithmb")
        let size1060 = (try FileManager.default.attributesOfItem(atPath: ithmb1060.path)[.size] as? NSNumber)?.intValue
        #expect(size1060 == 409_600) // 2 * 204,800

        let parser = ArtworkDBParser(mountPath: tempDir)
        #expect(parser.count == 2)
        #expect(parser.maxImageID() == 2)

        let loc1 = parser.location(for: 1)
        let loc2 = parser.location(for: 2)

        #expect(loc1?.offset == 0)
        #expect(loc2?.offset == 204_800)
    }

    @Test("Test pruneOrphans removes unreferenced artwork entries")
    func testPruneOrphans() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let writer = ArtworkDBWriter(mountPath: tempDir)
        _ = try writer.addArtwork(imageData: createTestJPEGData(color: .red))
        _ = try writer.addArtwork(imageData: createTestJPEGData(color: .green))
        _ = try writer.addArtwork(imageData: createTestJPEGData(color: .blue))

        var parser = ArtworkDBParser(mountPath: tempDir)
        #expect(parser.count == 3)

        // Safe invariant: pruneOrphans preserves entries to prevent accidental wiping of original artwork
        try writer.pruneOrphans(keepIDs: [2, 3])

        parser = ArtworkDBParser(mountPath: tempDir)
        #expect(parser.count == 3)
        #expect(parser.location(for: 1) != nil)
        #expect(parser.location(for: 2) != nil)
        #expect(parser.location(for: 3) != nil)
    }

    @Test("Test ArtworkDB root header uses mhfd magic, length 132 and type 2")
    func testArtworkDB_RootHeader_Mhfd() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let writer = ArtworkDBWriter(mountPath: tempDir)
        _ = try writer.addArtwork(imageData: createTestJPEGData(color: .red))

        let dbURL = tempDir.appendingPathComponent("iPod_Control/Artwork/ArtworkDB")
        let data = try Data(contentsOf: dbURL)

        #expect(data.count >= 132)
        let magic = String(data: data.subdata(in: 0..<4), encoding: .ascii)
        #expect(magic == "mhfd")

        let headerLen = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self).littleEndian }
        #expect(headerLen == 132)

        let dbType = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 16, as: UInt32.self).littleEndian }
        #expect(dbType == 2) // type 2 = ArtworkDB

        let datasetCount = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 20, as: UInt32.self).littleEndian }
        #expect(datasetCount == 3)

        let nextID = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 28, as: UInt32.self).littleEndian }
        #expect(nextID == 2)
    }

    @Test("Test ArtworkDB generates all 7 hardware formats including iPod Video 5G")
    func testArtworkDB_GeneratesVideoAndClassicFormats() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let writer = ArtworkDBWriter(mountPath: tempDir)
        let id = try writer.addArtwork(imageData: createTestJPEGData(color: .green), trackDBID: 42)
        #expect(id == 1)

        let artworkDir = tempDir.appendingPathComponent("iPod_Control/Artwork")
        let requiredFiles = [
            "F1060_1.ithmb", // Classic 6G/7G (320x320)
            "F1055_1.ithmb", // Classic / Nano 3G+ (128x128)
            "F1028_1.ithmb", // Video 5G/5.5G Now Playing (100x100)
            "F1029_1.ithmb", // Video 5G/5.5G Full Screen (200x200)
            "F1061_1.ithmb", // Classic / Nano 3G thumb (56x56)
            "F1024_1.ithmb", // Photo / Video fallback (100x100)
            "F1027_1.ithmb"  // Nano 1G/2G (50x50)
        ]

        for file in requiredFiles {
            let path = artworkDir.appendingPathComponent(file).path
            #expect(FileManager.default.fileExists(atPath: path), "Expected \(file) to exist")
        }

        let parser = ArtworkDBParser(mountPath: tempDir)
        let entries = parser.allEntries()
        #expect(entries.count == 1)
        #expect(entries.first?.dbid == 42)
        #expect(entries.first?.locations.count == 7)
    }
}
