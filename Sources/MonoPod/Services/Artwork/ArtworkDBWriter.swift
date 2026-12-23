import AppKit
import Foundation

public final class ArtworkDBWriter: @unchecked Sendable {
    private let mountPath: URL
    private let artworkDir: URL
    private let fileManager = FileManager.default
    private let lock = NSLock()

    public init(mountPath: URL) {
        self.mountPath = mountPath
        self.artworkDir = mountPath.appendingPathComponent("iPod_Control/Artwork")
    }

    /// Adds an image (JPEG/PNG) to the iPod's native hardware ArtworkDB and appends to .ithmb files.
    /// Returns the assigned artworkID (> 0).
    /// Adds an image (JPEG/PNG) to the iPod's native hardware ArtworkDB and appends to .ithmb files.
    /// Returns the assigned artworkID (> 0).
    public func addArtwork(imageData: Data, trackDBID: UInt64 = 0) throws -> UInt32 {
        lock.lock()
        defer { lock.unlock() }

        guard let image = NSImage(data: imageData) else {
            throw ArtworkWriterError.writeFailed("Invalid image data")
        }

        // Native formats supported across iPod Video (5G/5.5G), iPod Classic (6G/7G), iPod Nano (1G-5G), and iPod Photo:
        // 1060: 320x320 - Classic / Nano 3G full screen / CoverFlow
        // 1055: 128x128 - Classic / Nano 3G+ Now Playing
        // 1028: 100x100 - iPod Video 5G/5.5G Now Playing & List
        // 1029: 200x200 - iPod Video 5G/5.5G Full Screen
        // 1061: 56x56   - Classic / Nano 3G small thumb
        // 1024: 100x100 - Photo / 5G fallback
        // 1027: 50x50   - Nano 1G/2G & Video small thumb
        guard let data1060 = ArtworkDBParser.encodeRGB565(image: image, width: 320, height: 320),
              let data1055 = ArtworkDBParser.encodeRGB565(image: image, width: 128, height: 128),
              let data1028 = ArtworkDBParser.encodeRGB565(image: image, width: 100, height: 100),
              let data1029 = ArtworkDBParser.encodeRGB565(image: image, width: 200, height: 200),
              let data1061 = ArtworkDBParser.encodeRGB565(image: image, width: 56, height: 56),
              let data1024 = ArtworkDBParser.encodeRGB565(image: image, width: 100, height: 100),
              let data1027 = ArtworkDBParser.encodeRGB565(image: image, width: 50, height: 50) else {
            throw ArtworkWriterError.writeFailed("Failed to encode RGB565 thumbnails")
        }

        try fileManager.createDirectory(at: artworkDir, withIntermediateDirectories: true)

        let dbURL = artworkDir.appendingPathComponent("ArtworkDB")
        let backupURL = artworkDir.appendingPathComponent("ArtworkDB.bak")
        let goldenURL = artworkDir.appendingPathComponent("ArtworkDB.original_golden_backup")

        // Safe backup before modifying
        if fileManager.fileExists(atPath: dbURL.path) {
            if !fileManager.fileExists(atPath: goldenURL.path) {
                try? fileManager.copyItem(at: dbURL, to: goldenURL)
            }
            try? fileManager.removeItem(at: backupURL)
            try? fileManager.copyItem(at: dbURL, to: backupURL)
        }

        let (offset1060, size1060) = try appendToIthmb(fileName: "F1060_1.ithmb", data: data1060)
        let (offset1055, size1055) = try appendToIthmb(fileName: "F1055_1.ithmb", data: data1055)
        let (offset1028, size1028) = try appendToIthmb(fileName: "F1028_1.ithmb", data: data1028)
        let (offset1029, size1029) = try appendToIthmb(fileName: "F1029_1.ithmb", data: data1029)
        let (offset1061, size1061) = try appendToIthmb(fileName: "F1061_1.ithmb", data: data1061)
        let (offset1024, size1024) = try appendToIthmb(fileName: "F1024_1.ithmb", data: data1024)
        let (offset1027, size1027) = try appendToIthmb(fileName: "F1027_1.ithmb", data: data1027)

        let parser = ArtworkDBParser(mountPath: mountPath)
        var entries = parser.allEntries()
        let newImageID = (entries.map(\.imageID).max() ?? 0) + 1

        let loc1060 = ArtworkLocation(
            formatID: 1060,
            ithmbFileName: "F1060_1.ithmb",
            offset: offset1060,
            size: size1060,
            width: 320,
            height: 320
        )
        let loc1055 = ArtworkLocation(
            formatID: 1055,
            ithmbFileName: "F1055_1.ithmb",
            offset: offset1055,
            size: size1055,
            width: 128,
            height: 128
        )
        let loc1028 = ArtworkLocation(
            formatID: 1028,
            ithmbFileName: "F1028_1.ithmb",
            offset: offset1028,
            size: size1028,
            width: 100,
            height: 100
        )
        let loc1029 = ArtworkLocation(
            formatID: 1029,
            ithmbFileName: "F1029_1.ithmb",
            offset: offset1029,
            size: size1029,
            width: 200,
            height: 200
        )
        let loc1061 = ArtworkLocation(
            formatID: 1061,
            ithmbFileName: "F1061_1.ithmb",
            offset: offset1061,
            size: size1061,
            width: 56,
            height: 56
        )
        let loc1024 = ArtworkLocation(
            formatID: 1024,
            ithmbFileName: "F1024_1.ithmb",
            offset: offset1024,
            size: size1024,
            width: 100,
            height: 100
        )
        let loc1027 = ArtworkLocation(
            formatID: 1027,
            ithmbFileName: "F1027_1.ithmb",
            offset: offset1027,
            size: size1027,
            width: 50,
            height: 50
        )

        entries.append(ArtworkEntry(
            imageID: newImageID,
            dbid: trackDBID,
            locations: [loc1060, loc1055, loc1028, loc1029, loc1061, loc1024, loc1027]
        ))

        let dbData = buildArtworkDB(entries: entries, nextImageID: newImageID + 1)
        try TrackImporter.durableWrite(data: dbData, to: dbURL)

        return newImageID
    }

    /// Prunes orphaned ArtworkDB entries safely without deleting original artwork.
    public func pruneOrphans(keepIDs: Set<UInt32>) throws {
        // Safe no-op: never delete artwork entries to avoid erasing original artwork
        // synced by iTunes or present on existing hardware.
    }

    private func appendToIthmb(fileName: String, data: Data) throws -> (offset: UInt64, size: UInt32) {
        let fileURL = artworkDir.appendingPathComponent(fileName)
        if !fileManager.fileExists(atPath: fileURL.path) {
            fileManager.createFile(atPath: fileURL.path, contents: nil)
        }
        let handle = try FileHandle(forWritingTo: fileURL)
        defer { try? handle.close() }

        let offset = try handle.seekToEnd()
        try handle.write(contentsOf: data)
        return (offset, UInt32(data.count))
    }

    private func buildArtworkDB(entries: [ArtworkEntry], nextImageID: UInt32? = nil) -> Data {
        let writer = BinaryWriter()

        let nextID = nextImageID ?? ((entries.map(\.imageID).max() ?? 0) + 1)

        // mhfd header (132 bytes / 0x84)
        let mhfdStart = writer.count
        let mhfdHeaderLen: UInt32 = 132
        writer.writeFourCC("mhfd")
        writer.writeUInt32(mhfdHeaderLen)
        let mhfdTotalLenOffset = writer.count
        writer.writeUInt32(0) // placeholder for total length
        writer.writeUInt32(0) // unk1
        writer.writeUInt32(2) // unk2 (type 2 = ArtworkDB)
        writer.writeUInt32(3) // dataset count = 3 (Image List, Album List, File List)
        writer.writeUInt32(0) // unk3
        writer.writeUInt32(nextID) // next_id at offset 28 (0x1C)
        writer.writeZeros(count: 16) // offset 32 to 48
        writer.writeUInt32(2) // unk at offset 48
        let mhfdHeaderWritten = writer.count - mhfdStart
        if mhfdHeaderWritten < Int(mhfdHeaderLen) {
            writer.writeZeros(count: Int(mhfdHeaderLen) - mhfdHeaderWritten)
        }

        // ==========================================
        // Dataset 1: Image List (mhsd type 1 -> mhli)
        // ==========================================
        let mhsd1Start = writer.count
        let mhsdHeaderLen: UInt32 = 96
        writer.writeFourCC("mhsd")
        writer.writeUInt32(mhsdHeaderLen)
        let mhsd1TotalLenOffset = writer.count
        writer.writeUInt32(0) // placeholder
        writer.writeUInt32(1) // dataset type 1 = Image List
        let mhsd1HeaderWritten = writer.count - mhsd1Start
        if mhsd1HeaderWritten < Int(mhsdHeaderLen) {
            writer.writeZeros(count: Int(mhsdHeaderLen) - mhsd1HeaderWritten)
        }

        // mhli image list (92 bytes / 0x5C)
        let mhliStart = writer.count
        let mhliHeaderLen: UInt32 = 92
        writer.writeFourCC("mhli")
        writer.writeUInt32(mhliHeaderLen)
        writer.writeUInt32(UInt32(entries.count)) // image count at offset 8
        let mhliHeaderWritten = writer.count - mhliStart
        if mhliHeaderWritten < Int(mhliHeaderLen) {
            writer.writeZeros(count: Int(mhliHeaderLen) - mhliHeaderWritten)
        }

        // mhii entries
        for entry in entries {
            let mhiiStart = writer.count
            let mhiiHeaderLen: UInt32 = 152 // 0x98
            writer.writeFourCC("mhii")
            writer.writeUInt32(mhiiHeaderLen)
            let mhiiTotalLenOffset = writer.count
            writer.writeUInt32(0) // placeholder
            writer.writeUInt32(UInt32(entry.locations.count)) // child count at offset 12
            writer.writeUInt32(entry.imageID) // imageID at offset 16
            writer.writeUInt64(entry.dbid) // dbid (correlation ID) at offset 20 (8 bytes)
            writer.writeZeros(count: 20) // offset 28 to 48
            let effectiveOrigSize: UInt32 = entry.locations.first?.size ?? 204800
            writer.writeUInt32(effectiveOrigSize) // orig_size at offset 48
            let mhiiHeaderWritten = writer.count - mhiiStart
            if mhiiHeaderWritten < Int(mhiiHeaderLen) {
                writer.writeZeros(count: Int(mhiiHeaderLen) - mhiiHeaderWritten)
            }

            // mhod children (one per format)
            for loc in entry.locations {
                let mhodStart = writer.count
                let mhodHeaderLen: UInt32 = 24 // 0x18
                writer.writeFourCC("mhod")
                writer.writeUInt32(mhodHeaderLen)
                let mhodTotalLenOffset = writer.count
                writer.writeUInt32(0) // placeholder
                writer.writeUInt32(2) // container type 2 = image info
                let mhodHeaderWritten = writer.count - mhodStart
                if mhodHeaderWritten < Int(mhodHeaderLen) {
                    writer.writeZeros(count: Int(mhodHeaderLen) - mhodHeaderWritten)
                }

                // mhni child format descriptor (76 bytes / 0x4C)
                let mhniStart = writer.count
                let mhniHeaderLen: UInt32 = 76 // 0x4C
                writer.writeFourCC("mhni")
                writer.writeUInt32(mhniHeaderLen)
                let mhniTotalLenOffset = writer.count
                writer.writeUInt32(0) // placeholder for total len
                writer.writeUInt32(1) // child count = 1 (child mhod filename string)
                writer.writeUInt32(loc.formatID) // offset 16: format ID
                writer.writeUInt32(UInt32(loc.offset)) // offset 20: byte offset in .ithmb file
                writer.writeUInt32(loc.size) // offset 24: size in bytes
                writer.writeUInt16(0) // offset 28: my (margin y)
                writer.writeUInt16(0) // offset 30: mx (margin x)
                writer.writeUInt16(UInt16(loc.height)) // offset 32: sy (scaled height)
                writer.writeUInt16(UInt16(loc.width)) // offset 34: sx (scaled width)
                writer.writeZeros(count: 4) // offset 36: padding
                writer.writeUInt32(loc.size) // offset 40: size
                let mhniHeaderWritten = writer.count - mhniStart
                if mhniHeaderWritten < Int(mhniHeaderLen) {
                    writer.writeZeros(count: Int(mhniHeaderLen) - mhniHeaderWritten)
                }

                // Inside mhni: child mhod string (type 3) with filename ":Fxxxx_1.ithmb"
                let strStart = writer.count
                let strHeaderLen: UInt32 = 24
                writer.writeFourCC("mhod")
                writer.writeUInt32(strHeaderLen)
                let strTotalLenOffset = writer.count
                writer.writeUInt32(0) // placeholder
                writer.writeUInt16(3) // type 3 = filename string
                let filenameStr = ":\(loc.ithmbFileName)"
                let utf16Data = filenameStr.data(using: .utf16LittleEndian) ?? Data()
                let strPadding = (utf16Data.count % 4 != 0) ? (4 - (utf16Data.count % 4)) : 0
                writer.writeUInt16(UInt16(strPadding)) // padding length at offset 14
                writer.writeZeros(count: 8) // offset 16: padding
                writer.writeUInt32(UInt32(utf16Data.count)) // offset 24: string byte length
                writer.writeUInt32(2) // offset 28: encoding 2 = UTF-16LE
                writer.writeUInt32(0) // offset 32
                writer.writeBytes(utf16Data)
                if strPadding > 0 {
                    writer.writeZeros(count: strPadding)
                }
                let strTotalLen = UInt32(writer.count - strStart)
                writer.patchUInt32(at: strTotalLenOffset, value: strTotalLen)

                let mhniTotalLen = UInt32(writer.count - mhniStart)
                writer.patchUInt32(at: mhniTotalLenOffset, value: mhniTotalLen)

                let mhodTotalLen = UInt32(writer.count - mhodStart)
                writer.patchUInt32(at: mhodTotalLenOffset, value: mhodTotalLen)
            }

            let mhiiTotalLen = UInt32(writer.count - mhiiStart)
            writer.patchUInt32(at: mhiiTotalLenOffset, value: mhiiTotalLen)
        }

        let mhsd1TotalLen = UInt32(writer.count - mhsd1Start)
        writer.patchUInt32(at: mhsd1TotalLenOffset, value: mhsd1TotalLen)

        // ==========================================
        // Dataset 2: Album List (mhsd type 2 -> mhla)
        // ==========================================
        let mhsd2Start = writer.count
        writer.writeFourCC("mhsd")
        writer.writeUInt32(mhsdHeaderLen)
        let mhsd2TotalLenOffset = writer.count
        writer.writeUInt32(0)
        writer.writeUInt32(2) // dataset type 2 = album list
        let mhsd2HeaderWritten = writer.count - mhsd2Start
        if mhsd2HeaderWritten < Int(mhsdHeaderLen) {
            writer.writeZeros(count: Int(mhsdHeaderLen) - mhsd2HeaderWritten)
        }

        let mhlaStart = writer.count
        let mhlaHeaderLen: UInt32 = 92
        writer.writeFourCC("mhla")
        writer.writeUInt32(mhlaHeaderLen)
        writer.writeUInt32(0) // album count = 0
        let mhlaHeaderWritten = writer.count - mhlaStart
        if mhlaHeaderWritten < Int(mhlaHeaderLen) {
            writer.writeZeros(count: Int(mhlaHeaderLen) - mhlaHeaderWritten)
        }

        let mhsd2TotalLen = UInt32(writer.count - mhsd2Start)
        writer.patchUInt32(at: mhsd2TotalLenOffset, value: mhsd2TotalLen)

        // ==========================================
        // Dataset 3: File List (mhsd type 3 -> mhlf -> mhif)
        // ==========================================
        let mhsd3Start = writer.count
        writer.writeFourCC("mhsd")
        writer.writeUInt32(mhsdHeaderLen)
        let mhsd3TotalLenOffset = writer.count
        writer.writeUInt32(0)
        writer.writeUInt32(3) // dataset type 3 = file list
        let mhsd3HeaderWritten = writer.count - mhsd3Start
        if mhsd3HeaderWritten < Int(mhsdHeaderLen) {
            writer.writeZeros(count: Int(mhsdHeaderLen) - mhsd3HeaderWritten)
        }

        let allFormats: [(fid: UInt32, size: UInt32)] = [
            (1060, 320 * 320 * 2), // 204800
            (1055, 128 * 128 * 2), // 32768
            (1028, 100 * 100 * 2), // 20000
            (1029, 200 * 200 * 2), // 80000
            (1061, 56 * 56 * 2),   // 6272
            (1024, 100 * 100 * 2), // 20000
            (1027, 50 * 50 * 2)    // 5000
        ]

        let mhlfStart = writer.count
        let mhlfHeaderLen: UInt32 = 92
        writer.writeFourCC("mhlf")
        writer.writeUInt32(mhlfHeaderLen)
        writer.writeUInt32(UInt32(allFormats.count)) // file count
        let mhlfHeaderWritten = writer.count - mhlfStart
        if mhlfHeaderWritten < Int(mhlfHeaderLen) {
            writer.writeZeros(count: Int(mhlfHeaderLen) - mhlfHeaderWritten)
        }

        for fmt in allFormats {
            let mhifStart = writer.count
            let mhifHeaderLen: UInt32 = 124 // 0x7C
            writer.writeFourCC("mhif")
            writer.writeUInt32(mhifHeaderLen)
            writer.writeUInt32(mhifHeaderLen) // total length = header length
            writer.writeUInt32(0)
            writer.writeUInt32(fmt.fid)  // offset 16: formatID
            writer.writeUInt32(fmt.size) // offset 20: size
            let mhifHeaderWritten = writer.count - mhifStart
            if mhifHeaderWritten < Int(mhifHeaderLen) {
                writer.writeZeros(count: Int(mhifHeaderLen) - mhifHeaderWritten)
            }
        }

        let mhsd3TotalLen = UInt32(writer.count - mhsd3Start)
        writer.patchUInt32(at: mhsd3TotalLenOffset, value: mhsd3TotalLen)

        let mhfdTotalLen = UInt32(writer.count - mhfdStart)
        writer.patchUInt32(at: mhfdTotalLenOffset, value: mhfdTotalLen)

        return writer.data
    }

    /// Scans device library tracks that have artworkID == 0.
    /// If a track's audio file contains embedded artwork,
    /// generates hardware artwork thumbnail in ArtworkDB and assigns artworkID, artworkCount = 1, artworkSize = 204800.
    public static func syncMissingArtwork(
        for device: inout iPodDevice,
        onProgress: (@Sendable (Double, String) -> Void)? = nil
    ) async -> Int {
        guard var library = device.library, !library.tracks.isEmpty else { return 0 }
        let writer = ArtworkDBWriter(mountPath: device.mountPath)
        var updatedCount = 0
        var albumCoverCache: [String: UInt32] = [:]

        let parser = ArtworkDBParser(mountPath: device.mountPath)
        let existingIDs = Set(parser.allEntries().map(\.imageID))

        let missing = library.tracks.enumerated().filter {
            $0.element.artworkID == 0 || !existingIDs.contains($0.element.artworkID)
        }
        guard !missing.isEmpty else { return 0 }

        let totalMissing = missing.count
        for (stepIdx, (idx, track)) in missing.enumerated() {
            let progressFraction = Double(stepIdx) / Double(totalMissing)
            let trackName = track.title.isEmpty ? track.album : track.title
            onProgress?(progressFraction, "Codificando capas para hardware (\(stepIdx + 1)/\(totalMissing)): \(trackName)")

            let cleanAlbum = track.album.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanArtist = track.artist.trimmingCharacters(in: .whitespacesAndNewlines)
            let albumKey = "\(cleanAlbum.lowercased())|\(cleanArtist.lowercased())"

            if !cleanAlbum.isEmpty && albumKey != "|", let cachedID = albumCoverCache[albumKey] {
                library.tracks[idx].artworkID = cachedID
                library.tracks[idx].artworkCount = 1
                library.tracks[idx].artworkSize = 204800
                updatedCount += 1
                continue
            }

            guard let fileURL = AudioPlayerService.resolveFilePath(ipodPath: track.ipodPath, mountPath: device.mountPath) else {
                continue
            }

            var artData: Data? = nil
            if let meta = try? await MetadataExtractor.extract(from: fileURL) {
                artData = meta.artworkData
            }

            // Fallback 1: Video poster / frame
            if artData == nil && (track.isVideo || track.movieFlag > 0) {
                if let frameData = try? await VideoMetadataService.captureFrameData(from: fileURL), !frameData.isEmpty {
                    artData = frameData
                }
            }

            // Fallback 2: Podcast show artwork in iPod_Control/MonoPod/Podcasts/Artwork/
            if artData == nil && track.isPodcast {
                let showKey = track.podcastShow.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "podcast"
                let artDir = device.mountPath.appendingPathComponent("iPod_Control/MonoPod/Podcasts/Artwork", isDirectory: true)
                let showCoverURL = artDir.appendingPathComponent("\(showKey).jpg")
                let altCoverURL = artDir.appendingPathComponent("\(track.podcastShow).jpg")
                if FileManager.default.fileExists(atPath: showCoverURL.path) {
                    artData = try? Data(contentsOf: showCoverURL)
                } else if FileManager.default.fileExists(atPath: altCoverURL.path) {
                    artData = try? Data(contentsOf: altCoverURL)
                }
            }

            // Fallback 3: Check cached artwork from ArtworkCache disk storage
            if artData == nil {
                let cacheDir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
                    .appendingPathComponent("com.antigravity.monopod/Artwork")
                let safeKey: String
                if track.isPodcast {
                    safeKey = "podcast_\(track.podcastShow)"
                } else if track.isVideo || track.movieFlag > 0 {
                    safeKey = "video_\(track.id)"
                } else if track.isAudiobook {
                    safeKey = "audiobook_\(track.id)"
                } else {
                    safeKey = "\(track.album)_\(track.artist)"
                }
                let cleanSafe = safeKey.replacingOccurrences(of: "/", with: "_")
                    .replacingOccurrences(of: ":", with: "_")
                    .replacingOccurrences(of: "|", with: "_")
                let diskURL = cacheDir.appendingPathComponent("\(cleanSafe).jpg")
                if FileManager.default.fileExists(atPath: diskURL.path) {
                    artData = try? Data(contentsOf: diskURL)
                }
            }

            if let artData, let newID = try? writer.addArtwork(imageData: artData, trackDBID: UInt64(track.id)) {
                if !cleanAlbum.isEmpty && albumKey != "|" {
                    albumCoverCache[albumKey] = newID
                }
                library.tracks[idx].artworkID = newID
                library.tracks[idx].artworkCount = 1
                library.tracks[idx].artworkSize = 204800
                updatedCount += 1
            }
        }

        onProgress?(1.0, "Capas codificadas com sucesso (\(updatedCount) capas)")

        if updatedCount > 0 {
            device.library = library
        }
        return updatedCount
    }
}
