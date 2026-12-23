import AppKit
import Foundation

public struct ArtworkLocation: Sendable {
    public let formatID: UInt32
    public let ithmbFileName: String
    public let offset: UInt64
    public let size: UInt32
    public let width: Int
    public let height: Int
}

public struct ArtworkEntry: Sendable {
    public let imageID: UInt32
    public let dbid: UInt64
    public let locations: [ArtworkLocation]

    public init(imageID: UInt32, dbid: UInt64 = 0, locations: [ArtworkLocation]) {
        self.imageID = imageID
        self.dbid = dbid
        self.locations = locations
    }
}

public final class ArtworkDBParser: @unchecked Sendable {
    private var artworkMap: [UInt32: ArtworkLocation] = [:]
    private var entriesList: [ArtworkEntry] = []
    private let artworkDir: URL
    private let queue = DispatchQueue(label: "org.monopod.artworkparser", qos: .userInitiated)

    public init(mountPath: URL) {
        self.artworkDir = mountPath.appendingPathComponent("iPod_Control/Artwork")
        parseArtworkDB()
    }

    public var count: Int {
        queue.sync { artworkMap.count }
    }

    public func location(for artworkID: UInt32) -> ArtworkLocation? {
        queue.sync { artworkMap[artworkID] }
    }

    public func maxImageID() -> UInt32 {
        queue.sync { entriesList.map(\.imageID).max() ?? 0 }
    }

    public func allEntries() -> [ArtworkEntry] {
        queue.sync { entriesList }
    }

    private func parseArtworkDB() {
        let dbURL = artworkDir.appendingPathComponent("ArtworkDB")
        let goldenURL = artworkDir.appendingPathComponent("ArtworkDB.original_golden_backup")
        let bakURL = artworkDir.appendingPathComponent("ArtworkDB.bak")

        // Read the live ArtworkDB first; only fall back to backups if the live file is missing or yields no entries.
        var candidateURLs: [URL] = []
        if FileManager.default.fileExists(atPath: dbURL.path) { candidateURLs.append(dbURL) }
        if FileManager.default.fileExists(atPath: bakURL.path) { candidateURLs.append(bakURL) }
        if FileManager.default.fileExists(atPath: goldenURL.path) { candidateURLs.append(goldenURL) }

        guard !candidateURLs.isEmpty else { return }

        var map: [UInt32: ArtworkLocation] = [:]
        var entries: [ArtworkEntry] = []

        for candidate in candidateURLs {
            guard let data = try? Data(contentsOf: candidate, options: .mappedIfSafe) else { continue }
            var pos = 0
            let totalBytes = data.count

        while pos + 20 <= totalBytes {
            let magic = data.subdata(in: pos..<(pos + 4))
            guard let tag = String(data: magic, encoding: .ascii) else {
                pos += 4
                continue
            }

            if tag == "mhii" {
                let hlen = Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: pos + 4, as: UInt32.self).littleEndian })
                let tlen = Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: pos + 8, as: UInt32.self).littleEndian })
                let imageID = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: pos + 16, as: UInt32.self).littleEndian }
                let dbid: UInt64 = (pos + 28 <= totalBytes) ? data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: pos + 20, as: UInt64.self).littleEndian } : 0

                guard hlen > 0, tlen >= hlen, pos + tlen <= totalBytes else {
                    pos += 4
                    continue
                }

                var childPos = pos + hlen
                let mhiiEnd = pos + tlen
                var mhiiLocations: [ArtworkLocation] = []

                while childPos + 16 <= mhiiEnd {
                    let childMagic = data.subdata(in: childPos..<(childPos + 4))
                    guard let childTag = String(data: childMagic, encoding: .ascii) else {
                        break
                    }

                    let chlen = Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: childPos + 4, as: UInt32.self).littleEndian })
                    let ctlen = Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: childPos + 8, as: UInt32.self).littleEndian })

                    guard ctlen > 0, childPos + ctlen <= mhiiEnd else { break }

                    if childTag == "mhod" && childPos + chlen + 28 <= mhiiEnd {
                        let subtagMagic = data.subdata(in: (childPos + chlen)..<(childPos + chlen + 4))
                        if let subtag = String(data: subtagMagic, encoding: .ascii), subtag == "mhni" {
                            let mhniPos = childPos + chlen
                            let fmt = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: mhniPos + 16, as: UInt32.self).littleEndian }
                            let offset = UInt64(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: mhniPos + 20, as: UInt32.self).littleEndian })
                            let size = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: mhniPos + 24, as: UInt32.self).littleEndian }

                            let (width, height) = dimensions(for: fmt, size: size)
                            let loc = ArtworkLocation(
                                formatID: fmt,
                                ithmbFileName: "F\(fmt)_1.ithmb",
                                offset: offset,
                                size: size,
                                width: width,
                                height: height
                            )

                            mhiiLocations.append(loc)

                            if let existing = map[imageID] {
                                if fmt == 1060 || loc.width > existing.width {
                                    map[imageID] = loc
                                }
                            } else {
                                map[imageID] = loc
                            }
                        }
                    }

                    childPos += ctlen
                }

                if !mhiiLocations.isEmpty, !entries.contains(where: { $0.imageID == imageID }) {
                    entries.append(ArtworkEntry(imageID: imageID, dbid: dbid, locations: mhiiLocations))
                }

                pos += tlen
            } else {
                pos += 1
            }
        }
            if !entries.isEmpty {
                break
            }
        }

        queue.sync {
            self.artworkMap = map
            self.entriesList = entries
        }
    }

    private func dimensions(for formatID: UInt32, size: UInt32) -> (Int, Int) {
        switch formatID {
        case 1060:
            return (320, 320)
        case 1055, 1068:
            return (128, 128)
        case 1028:
            return (100, 100)
        case 1029:
            return (200, 200)
        case 1024:
            return (100, 100)
        case 1027:
            return (50, 50)
        case 1061:
            return (56, 56)
        case 1031:
            return (42, 42)
        default:
            let pixels = Int(size) / 2
            let side = Int(Double(pixels).squareRoot())
            if side * side == pixels {
                return (side, side)
            }
            return (128, 128)
        }
    }

    /// Decodes an image for the given artwork ID directly from the iPod .ithmb file.
    public func decodeArtwork(for artworkID: UInt32) -> NSImage? {
        guard let location = location(for: artworkID) else { return nil }
        let ithmbURL = artworkDir.appendingPathComponent(location.ithmbFileName)

        guard let handle = try? FileHandle(forReadingFrom: ithmbURL) else { return nil }
        defer { try? handle.close() }

        do {
            try handle.seek(toOffset: location.offset)
            guard let rawData = try handle.read(upToCount: Int(location.size)),
                  rawData.count == Int(location.size) else {
                return nil
            }

            guard let cgImage = Self.decodeRGB565(data: rawData, width: location.width, height: location.height) else {
                return nil
            }

            return NSImage(cgImage: cgImage, size: NSSize(width: location.width, height: location.height))
        } catch {
            return nil
        }
    }

    /// Converts 16-bit RGB565 little-endian pixel data into a 32-bit RGBA CGImage.
    public static func decodeRGB565(data: Data, width: Int, height: Int) -> CGImage? {
        let pixelCount = width * height
        guard data.count >= pixelCount * 2 else { return nil }

        var rgbaData = Data(count: pixelCount * 4)

        data.withUnsafeBytes { rawBuffer in
            guard let rawPtr = rawBuffer.bindMemory(to: UInt16.self).baseAddress else { return }
            rgbaData.withUnsafeMutableBytes { outBuffer in
                guard let outPtr = outBuffer.bindMemory(to: UInt8.self).baseAddress else { return }
                for i in 0..<pixelCount {
                    let pixel = UInt16(littleEndian: rawPtr[i])
                    let r = UInt8(((pixel >> 11) & 0x1F) * 255 / 31)
                    let g = UInt8(((pixel >> 5) & 0x3F) * 255 / 63)
                    let b = UInt8((pixel & 0x1F) * 255 / 31)

                    let offset = i * 4
                    outPtr[offset] = r
                    outPtr[offset + 1] = g
                    outPtr[offset + 2] = b
                    outPtr[offset + 3] = 255
                }
            }
        }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
        guard let provider = CGDataProvider(data: rgbaData as CFData),
              let cgImage = CGImage(
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bitsPerPixel: 32,
                  bytesPerRow: width * 4,
                  space: colorSpace,
                  bitmapInfo: bitmapInfo,
                  provider: provider,
                  decode: nil,
                  shouldInterpolate: true,
                  intent: .defaultIntent
              ) else {
            return nil
        }

        return cgImage
    }

    /// Converts an NSImage into raw 16-bit RGB565 little-endian pixel data at the specified width and height.
    public static func encodeRGB565(image: NSImage, width: Int, height: Int) -> Data? {
        guard width > 0, height > 0 else { return nil }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)

        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo.rawValue
        ) else {
            return nil
        }

        context.setFillColor(CGColor(gray: 0.0, alpha: 1.0))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        var cgImageOpt: CGImage? = nil
        var proposedRect = CGRect(x: 0, y: 0, width: image.size.width, height: image.size.height)
        if let cg = image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil) {
            cgImageOpt = cg
        } else if let tiff = image.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: tiff),
                  let cg = rep.cgImage {
            cgImageOpt = cg
        }

        if let cgImage = cgImageOpt {
            let scaleX = CGFloat(width) / CGFloat(cgImage.width)
            let scaleY = CGFloat(height) / CGFloat(cgImage.height)
            let scale = max(scaleX, scaleY)
            let targetW = CGFloat(cgImage.width) * scale
            let targetH = CGFloat(cgImage.height) * scale
            let targetX = (CGFloat(width) - targetW) / 2.0
            let targetY = (CGFloat(height) - targetH) / 2.0

            context.interpolationQuality = .high
            context.draw(cgImage, in: CGRect(x: targetX, y: targetY, width: targetW, height: targetH))
        } else {
            NSGraphicsContext.saveGraphicsState()
            let nsContext = NSGraphicsContext(cgContext: context, flipped: false)
            NSGraphicsContext.current = nsContext
            image.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
            NSGraphicsContext.restoreGraphicsState()
        }

        guard let rawPtr = context.data?.bindMemory(to: UInt8.self, capacity: width * height * 4) else {
            return nil
        }

        let pixelCount = width * height
        var outData = Data(count: pixelCount * 2)

        outData.withUnsafeMutableBytes { outBuffer in
            guard let outPtr = outBuffer.bindMemory(to: UInt16.self).baseAddress else { return }
            for i in 0..<pixelCount {
                let offset = i * 4
                let r = UInt16(rawPtr[offset])
                let g = UInt16(rawPtr[offset + 1])
                let b = UInt16(rawPtr[offset + 2])

                let r5 = (r * 31 + 127) / 255
                let g6 = (g * 63 + 127) / 255
                let b5 = (b * 31 + 127) / 255

                let pixel565 = (r5 << 11) | (g6 << 5) | b5
                outPtr[i] = pixel565.littleEndian
            }
        }

        return outData
    }
}
