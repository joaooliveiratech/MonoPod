import Foundation
import AppKit

public enum AudioMetadataWriter {

    /// Embeds complete track metadata (Title, Artist, Album, Year, Track/Disc, Genre, Composer, Lyrics, Cover) into target file.
    public static func writeMetadata(
        for track: iPodTrack,
        artworkData: Data?,
        lyrics: String?,
        to fileURL: URL
    ) throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }

        let ext = fileURL.pathExtension.lowercased()
        if ext == "mp3" {
            try writeMP3Metadata(for: track, artworkData: artworkData, lyrics: lyrics, to: fileURL)
        } else if ext == "m4a" || ext == "alac" || ext == "aac" || ext == "mp4" || ext == "m4v" || ext == "m4b" {
            try writeMP4Metadata(for: track, artworkData: artworkData, lyrics: lyrics, to: fileURL)
        }
    }

    // MARK: - MP3 / ID3v2.3 Writing

    private static func writeMP3Metadata(
        for track: iPodTrack,
        artworkData: Data?,
        lyrics: String?,
        to fileURL: URL
    ) throws {
        let fileData = try Data(contentsOf: fileURL)

        var existingTagSize = 0
        var retainedFramesData = Data()

        let hasID3 = fileData.count >= 10 &&
            fileData[0] == 0x49 && fileData[1] == 0x44 && fileData[2] == 0x33

        var managedFrames: Set<String> = [
            "TIT2", "TPE1", "TALB", "TPE2", "TYER", "TRCK", "TPOS", "TCON", "TCOM"
        ]
        if lyrics != nil {
            managedFrames.insert("USLT")
        }
        if artworkData != nil && !artworkData!.isEmpty {
            managedFrames.insert("APIC")
        }

        if hasID3 {
            let majorVersion = fileData[3]
            let rawTagSize = AudioTagUtils.synchsafeToInt(fileData[6], fileData[7], fileData[8], fileData[9])
            existingTagSize = 10 + Int(rawTagSize)
            guard existingTagSize <= fileData.count else { return }

            var offset = 10
            while offset + 10 <= existingTagSize {
                if fileData[offset] == 0 { break } // Padding area
                let frameID = String(decoding: fileData[offset..<(offset + 4)], as: UTF8.self)

                let rawSize: UInt32
                if majorVersion == 4 {
                    rawSize = AudioTagUtils.synchsafeToInt(fileData[offset + 4], fileData[offset + 5], fileData[offset + 6], fileData[offset + 7])
                } else {
                    rawSize = fileData.withUnsafeBytes { ptr in
                        ptr.loadUnaligned(fromByteOffset: offset + 4, as: UInt32.self).bigEndian
                    }
                }
                let frameSize = Int(rawSize)
                let fullFrameSize = 10 + frameSize
                guard offset + fullFrameSize <= existingTagSize else { break }

                // Retain frames not managed by us
                if !managedFrames.contains(frameID) {
                    retainedFramesData.append(fileData[offset..<(offset + fullFrameSize)])
                }

                offset += fullFrameSize
            }
        }

        var newFramesData = retainedFramesData

        // 1. Text frames
        if !track.title.isEmpty {
            newFramesData.append(buildID3TextFrame(id: "TIT2", text: track.title))
        }
        if !track.artist.isEmpty {
            newFramesData.append(buildID3TextFrame(id: "TPE1", text: track.artist))
        }
        if !track.album.isEmpty {
            newFramesData.append(buildID3TextFrame(id: "TALB", text: track.album))
        }
        let albumArtist = track.albumArtist.isEmpty ? track.artist : track.albumArtist
        if !albumArtist.isEmpty {
            newFramesData.append(buildID3TextFrame(id: "TPE2", text: albumArtist))
        }
        if track.year > 0 {
            newFramesData.append(buildID3TextFrame(id: "TYER", text: "\(track.year)"))
        }
        if track.trackNumber > 0 {
            let trckStr = track.totalTracks > 0 ? "\(track.trackNumber)/\(track.totalTracks)" : "\(track.trackNumber)"
            newFramesData.append(buildID3TextFrame(id: "TRCK", text: trckStr))
        }
        if track.discNumber > 0 {
            let discStr = track.totalDiscs > 0 ? "\(track.discNumber)/\(track.totalDiscs)" : "\(track.discNumber)"
            newFramesData.append(buildID3TextFrame(id: "TPOS", text: discStr))
        }
        if !track.genre.isEmpty {
            newFramesData.append(buildID3TextFrame(id: "TCON", text: track.genre))
        }
        if !track.composer.isEmpty {
            newFramesData.append(buildID3TextFrame(id: "TCOM", text: track.composer))
        }

        // 2. Lyrics (USLT)
        if let lyrics, !lyrics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            newFramesData.append(buildID3USLTFrame(lyrics: lyrics))
        }

        // 3. Artwork (APIC)
        if let artworkData, !artworkData.isEmpty {
            newFramesData.append(buildID3APICFrame(imageData: artworkData))
        }

        // Assemble new ID3 tag
        let paddingSize = 1024
        let tagPayloadSize = newFramesData.count + paddingSize
        let synchsafe = AudioTagUtils.intToSynchsafe(UInt32(tagPayloadSize))

        var newTagHeader = Data()
        newTagHeader.append(contentsOf: [0x49, 0x44, 0x33]) // "ID3"
        newTagHeader.append(contentsOf: [0x03, 0x00])       // ID3v2.3
        newTagHeader.append(0x00)                           // Flags
        newTagHeader.append(contentsOf: synchsafe)          // 4-byte synchsafe length

        var outputData = Data()
        outputData.append(newTagHeader)
        outputData.append(newFramesData)
        outputData.append(Data(repeating: 0x00, count: paddingSize))

        let audioOffset = hasID3 ? existingTagSize : 0
        if audioOffset < fileData.count {
            outputData.append(fileData.subdata(in: audioOffset..<fileData.count))
        }

        try outputData.write(to: fileURL, options: .atomic)
    }

    private static func buildID3TextFrame(id: String, text: String) -> Data {
        guard id.count == 4, !text.isEmpty else { return Data() }

        var payload = Data()
        payload.append(0x01) // Encoding = UTF-16 with BOM
        payload.append(contentsOf: [0xFF, 0xFE]) // UTF-16 LE BOM
        payload.append(text.data(using: .utf16LittleEndian) ?? Data())

        let frameSize = UInt32(payload.count).bigEndian
        var frame = Data()
        frame.append(contentsOf: id.utf8)
        withUnsafeBytes(of: frameSize) { frame.append(contentsOf: $0) }
        frame.append(contentsOf: [0x00, 0x00]) // Flags
        frame.append(payload)
        return frame
    }

    private static func buildID3USLTFrame(lyrics: String) -> Data {
        var payload = Data()
        payload.append(0x01) // UTF-16 with BOM
        payload.append(contentsOf: "eng".utf8) // Language ISO-639-2
        payload.append(contentsOf: [0xFF, 0xFE, 0x00, 0x00]) // Empty descriptor UTF-16LE + null terminator
        payload.append(contentsOf: [0xFF, 0xFE]) // BOM
        payload.append(lyrics.data(using: .utf16LittleEndian) ?? Data())

        let frameSize = UInt32(payload.count).bigEndian
        var frame = Data()
        frame.append(contentsOf: "USLT".utf8)
        withUnsafeBytes(of: frameSize) { frame.append(contentsOf: $0) }
        frame.append(contentsOf: [0x00, 0x00])
        frame.append(payload)
        return frame
    }

    private static func buildID3APICFrame(imageData: Data) -> Data {
        let isPNG = imageData.count >= 8 &&
            imageData[0] == 0x89 && imageData[1] == 0x50 && imageData[2] == 0x4E && imageData[3] == 0x47
        let mimeType = isPNG ? "image/png" : "image/jpeg"

        var apicPayload = Data()
        apicPayload.append(0x00) // Encoding = ISO-8859-1
        apicPayload.append(contentsOf: mimeType.utf8)
        apicPayload.append(0x00) // Null terminator
        apicPayload.append(0x03) // Picture type = Cover (front)
        apicPayload.append(0x00) // Empty description null terminator
        apicPayload.append(imageData)

        let apicFrameSize = UInt32(apicPayload.count).bigEndian
        var apicFrame = Data()
        apicFrame.append(contentsOf: "APIC".utf8)
        withUnsafeBytes(of: apicFrameSize) { apicFrame.append(contentsOf: $0) }
        apicFrame.append(contentsOf: [0x00, 0x00]) // Flags
        apicFrame.append(apicPayload)
        return apicFrame
    }

    // MARK: - MP4 / M4A Writing

    private static func writeMP4Metadata(
        for track: iPodTrack,
        artworkData: Data?,
        lyrics: String?,
        to fileURL: URL
    ) throws {
        let fileData = try Data(contentsOf: fileURL)

        guard let moovInfo = AudioTagUtils.findTopLevelAtom(data: fileData, fourCC: "moov") else {
            return
        }

        let moovRange = moovInfo.range
        let moovData = fileData.subdata(in: moovRange)

        let newMoovData = try buildModifiedMoov(
            moovData: moovData,
            track: track,
            artworkData: artworkData,
            lyrics: lyrics
        )

        let delta = newMoovData.count - moovData.count
        var adjustedMoov = newMoovData
        if delta != 0 {
            AudioTagUtils.adjustChunkOffsets(in: &adjustedMoov, delta: delta, affectingOffsetsFrom: moovRange.upperBound)
        }

        var newFileData = Data()
        newFileData.reserveCapacity(fileData.count + delta)
        newFileData.append(fileData.subdata(in: 0..<moovRange.lowerBound))
        newFileData.append(adjustedMoov)
        newFileData.append(fileData.subdata(in: moovRange.upperBound..<fileData.count))

        try newFileData.write(to: fileURL, options: .atomic)
    }

    private static func buildModifiedMoov(
        moovData: Data,
        track: iPodTrack,
        artworkData: Data?,
        lyrics: String?
    ) throws -> Data {
        guard moovData.count >= 8 else { return moovData }

        let moovPayload = moovData.subdata(in: 8..<moovData.count)
        let udtaRange = AudioTagUtils.findChildAtomRange(data: moovPayload, fourCC: "udta")

        var udtaPayload: Data
        if let r = udtaRange {
            udtaPayload = moovPayload.subdata(in: (r.lowerBound + 8)..<r.upperBound)
        } else {
            udtaPayload = Data()
        }

        let metaRange = AudioTagUtils.findChildAtomRange(data: udtaPayload, fourCC: "meta")
        var metaPayload: Data
        if let r = metaRange {
            let start = r.lowerBound + 12
            metaPayload = udtaPayload.subdata(in: min(start, r.upperBound)..<r.upperBound)
        } else {
            metaPayload = Data()
        }

        let ilstRange = AudioTagUtils.findChildAtomRange(data: metaPayload, fourCC: "ilst")
        var ilstPayload: Data
        if let r = ilstRange {
            ilstPayload = metaPayload.subdata(in: (r.lowerBound + 8)..<r.upperBound)
        } else {
            ilstPayload = Data()
        }

        // Managed fourCCs in ilst
        var managedAtoms = [
            "©nam", "©ART", "©alb", "aART", "©day", "©gen", "©wrt", "trkn", "disk"
        ]
        if lyrics != nil {
            managedAtoms.append("©lyr")
        }
        if artworkData != nil && !artworkData!.isEmpty {
            managedAtoms.append("covr")
        }
        for tag in managedAtoms {
            AudioTagUtils.removeAtom(data: &ilstPayload, fourCC: tag)
        }

        // 1. Text atoms
        if !track.title.isEmpty {
            ilstPayload.append(buildMP4TextAtom(fourCC: "©nam", text: track.title))
        }
        if !track.artist.isEmpty {
            ilstPayload.append(buildMP4TextAtom(fourCC: "©ART", text: track.artist))
        }
        if !track.album.isEmpty {
            ilstPayload.append(buildMP4TextAtom(fourCC: "©alb", text: track.album))
        }
        let albumArtist = track.albumArtist.isEmpty ? track.artist : track.albumArtist
        if !albumArtist.isEmpty {
            ilstPayload.append(buildMP4TextAtom(fourCC: "aART", text: albumArtist))
        }
        if track.year > 0 {
            ilstPayload.append(buildMP4TextAtom(fourCC: "©day", text: "\(track.year)"))
        }
        if !track.genre.isEmpty {
            ilstPayload.append(buildMP4TextAtom(fourCC: "©gen", text: track.genre))
        }
        if !track.composer.isEmpty {
            ilstPayload.append(buildMP4TextAtom(fourCC: "©wrt", text: track.composer))
        }

        // 2. Track & Disc numbers (binary data)
        if track.trackNumber > 0 {
            var trknData = Data([0x00, 0x00, 0x00, 0x00]) // flags (0) + locale (0)
            let trkNum = UInt16(track.trackNumber).bigEndian
            let totTrk = UInt16(track.totalTracks).bigEndian
            withUnsafeBytes(of: trkNum) { trknData.append(contentsOf: $0) }
            withUnsafeBytes(of: totTrk) { trknData.append(contentsOf: $0) }
            trknData.append(contentsOf: [0x00, 0x00]) // 2 padding bytes

            let trknDataAtom = AudioTagUtils.buildAtom(fourCC: "data", payload: trknData)
            ilstPayload.append(AudioTagUtils.buildAtom(fourCC: "trkn", payload: trknDataAtom))
        }
        if track.discNumber > 0 {
            var diskData = Data([0x00, 0x00, 0x00, 0x00])
            let dskNum = UInt16(track.discNumber).bigEndian
            let totDsk = UInt16(track.totalDiscs).bigEndian
            withUnsafeBytes(of: dskNum) { diskData.append(contentsOf: $0) }
            withUnsafeBytes(of: totDsk) { diskData.append(contentsOf: $0) }
            diskData.append(contentsOf: [0x00, 0x00])

            let diskDataAtom = AudioTagUtils.buildAtom(fourCC: "data", payload: diskData)
            ilstPayload.append(AudioTagUtils.buildAtom(fourCC: "disk", payload: diskDataAtom))
        }

        // 3. Lyrics
        if let lyrics, !lyrics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            ilstPayload.append(buildMP4TextAtom(fourCC: "©lyr", text: lyrics))
        }

        // 4. Artwork
        if let artworkData, !artworkData.isEmpty {
            let isPNG = artworkData.count >= 8 &&
                artworkData[0] == 0x89 && artworkData[1] == 0x50 && artworkData[2] == 0x4E && artworkData[3] == 0x47
            let typeFlag: UInt32 = isPNG ? 14 : 13 // 13 = JPEG, 14 = PNG

            var dataPayload = Data()
            withUnsafeBytes(of: typeFlag.bigEndian) { dataPayload.append(contentsOf: $0) }
            dataPayload.append(contentsOf: [0x00, 0x00, 0x00, 0x00]) // locale
            dataPayload.append(artworkData)

            let covrDataAtom = AudioTagUtils.buildAtom(fourCC: "data", payload: dataPayload)
            ilstPayload.append(AudioTagUtils.buildAtom(fourCC: "covr", payload: covrDataAtom))
        }

        let newIlstAtom = AudioTagUtils.buildAtom(fourCC: "ilst", payload: ilstPayload)

        let defaultHdlrData = Data([
            0x00, 0x00, 0x00, 0x21, // 33 bytes length
            0x68, 0x64, 0x6C, 0x72, // 'hdlr'
            0x00, 0x00, 0x00, 0x00, // version + flags
            0x00, 0x00, 0x00, 0x00, // pre-defined
            0x6D, 0x64, 0x69, 0x72, // 'mdir'
            0x61, 0x70, 0x70, 0x6C, // 'appl'
            0x00, 0x00, 0x00, 0x00, // component flags
            0x00, 0x00, 0x00, 0x00, // component flags mask
            0x00                    // component name
        ])

        var newMetaPayload = Data([0x00, 0x00, 0x00, 0x00]) // FullBox version + flags
        if let hdlrRange = AudioTagUtils.findChildAtomRange(data: metaPayload, fourCC: "hdlr") {
            newMetaPayload.append(metaPayload.subdata(in: hdlrRange))
        } else {
            newMetaPayload.append(defaultHdlrData)
        }
        newMetaPayload.append(newIlstAtom)
        let newMetaAtom = AudioTagUtils.buildAtom(fourCC: "meta", payload: newMetaPayload)

        var newUdtaPayload = Data()
        if let r = udtaRange {
            var existingUdta = moovPayload.subdata(in: (r.lowerBound + 8)..<r.upperBound)
            AudioTagUtils.removeAtom(data: &existingUdta, fourCC: "meta")
            newUdtaPayload.append(existingUdta)
        }
        newUdtaPayload.append(newMetaAtom)
        let newUdtaAtom = AudioTagUtils.buildAtom(fourCC: "udta", payload: newUdtaPayload)

        var newMoovPayload = moovPayload
        if let r = udtaRange {
            newMoovPayload.replaceSubrange(r, with: newUdtaAtom)
        } else {
            newMoovPayload.append(newUdtaAtom)
        }

        return AudioTagUtils.buildAtom(fourCC: "moov", payload: newMoovPayload)
    }

    private static func buildMP4TextAtom(fourCC: String, text: String) -> Data {
        let utf8Data = Data(text.utf8)
        var dataPayload = Data([0x00, 0x00, 0x00, 0x01]) // type = 1 (UTF-8 text)
        dataPayload.append(contentsOf: [0x00, 0x00, 0x00, 0x00]) // locale = 0
        dataPayload.append(utf8Data)

        let dataAtom = AudioTagUtils.buildAtom(fourCC: "data", payload: dataPayload)
        return AudioTagUtils.buildAtom(fourCC: fourCC, payload: dataAtom)
    }

    // MARK: - Direct Artwork Extraction

    public static func extractArtworkData(from fileURL: URL) -> Data? {
        guard let fileData = try? Data(contentsOf: fileURL) else { return nil }
        let ext = fileURL.pathExtension.lowercased()
        if ext == "mp3" {
            return extractID3Artwork(from: fileData)
        } else if ["m4a", "m4b", "m4p", "mp4", "aac", "alac"].contains(ext) {
            return extractMP4Artwork(from: fileData)
        }
        return nil
    }

    private static func extractMP4Artwork(from data: Data) -> Data? {
        guard let moovInfo = AudioTagUtils.findTopLevelAtom(data: data, fourCC: "moov") else { return nil }
        let moovData = data.subdata(in: moovInfo.range)
        guard moovData.count >= 8 else { return nil }
        let moovPayload = moovData.subdata(in: 8..<moovData.count)

        guard let udtaRange = AudioTagUtils.findChildAtomRange(data: moovPayload, fourCC: "udta") else { return nil }
        let udtaPayload = moovPayload.subdata(in: (udtaRange.lowerBound + 8)..<udtaRange.upperBound)

        guard let metaRange = AudioTagUtils.findChildAtomRange(data: udtaPayload, fourCC: "meta") else { return nil }
        let metaStart = min(metaRange.lowerBound + 12, metaRange.upperBound)
        let metaPayload = udtaPayload.subdata(in: metaStart..<metaRange.upperBound)

        guard let ilstRange = AudioTagUtils.findChildAtomRange(data: metaPayload, fourCC: "ilst") else { return nil }
        let ilstPayload = metaPayload.subdata(in: (ilstRange.lowerBound + 8)..<ilstRange.upperBound)

        guard let covrRange = AudioTagUtils.findChildAtomRange(data: ilstPayload, fourCC: "covr") else { return nil }
        let covrPayload = ilstPayload.subdata(in: (covrRange.lowerBound + 8)..<covrRange.upperBound)

        guard let dataRange = AudioTagUtils.findChildAtomRange(data: covrPayload, fourCC: "data") else { return nil }
        let dataPayloadStart = dataRange.lowerBound + 8
        guard dataRange.upperBound - dataPayloadStart > 8 else { return nil }
        return covrPayload.subdata(in: (dataPayloadStart + 8)..<dataRange.upperBound)
    }

    private static func extractID3Artwork(from data: Data) -> Data? {
        guard data.count >= 10,
              data[0] == 0x49, data[1] == 0x44, data[2] == 0x33 else { return nil }
        let majorVersion = data[3]
        let rawTagSize = AudioTagUtils.synchsafeToInt(data[6], data[7], data[8], data[9])
        let tagEnd = min(10 + Int(rawTagSize), data.count)

        var offset = 10
        while offset + 10 <= tagEnd {
            if data[offset] == 0 { break }
            let frameID = String(decoding: data[offset..<(offset + 4)], as: UTF8.self)
            let rawSize: UInt32
            if majorVersion == 4 {
                rawSize = AudioTagUtils.synchsafeToInt(data[offset + 4], data[offset + 5], data[offset + 6], data[offset + 7])
            } else {
                rawSize = data.withUnsafeBytes { ptr in
                    ptr.loadUnaligned(fromByteOffset: offset + 4, as: UInt32.self).bigEndian
                }
            }
            let frameSize = Int(rawSize)
            let fullSize = 10 + frameSize
            guard offset + fullSize <= tagEnd else { break }

            if frameID == "APIC" {
                let payload = data.subdata(in: (offset + 10)..<(offset + fullSize))
                guard payload.count > 4 else { return nil }
                var cursor = 1
                while cursor < payload.count && payload[cursor] != 0 {
                    cursor += 1
                }
                cursor += 1
                guard cursor < payload.count else { return nil }
                cursor += 1
                if payload[0] == 0x01 || payload[0] == 0x02 {
                    while cursor + 1 < payload.count && !(payload[cursor] == 0 && payload[cursor + 1] == 0) {
                        cursor += 2
                    }
                    cursor += 2
                } else {
                    while cursor < payload.count && payload[cursor] != 0 {
                        cursor += 1
                    }
                    cursor += 1
                }
                if cursor < payload.count {
                    return payload.subdata(in: cursor..<payload.count)
                }
            }
            offset += fullSize
        }
        return nil
    }
}
