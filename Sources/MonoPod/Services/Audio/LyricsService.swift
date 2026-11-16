import AVFoundation
import Foundation

public enum LyricsError: LocalizedError, Sendable {
    case fileNotFound(URL)
    case unsupportedFormat(String)
    case readFailed(String)
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .fileNotFound(let url):
            return "Arquivo de áudio não encontrado: \(url.lastPathComponent)"
        case .unsupportedFormat(let ext):
            return "Formato não suportado para letras: .\(ext)"
        case .readFailed(let msg):
            return "Falha ao ler letras: \(msg)"
        case .writeFailed(let msg):
            return "Falha ao gravar letras: \(msg)"
        }
    }
}

public enum LyricsService: Sendable {

    // MARK: - Public API

    /// Reads lyrics from an audio file (.mp3, .m4a, .alac, .aac, .flac, etc.)
    public static func readLyrics(from fileURL: URL) async -> String? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }

        // 1. Try AVAsset metadata first
        let asset = AVURLAsset(url: fileURL)
        if let lyrics = await extractLyricsFromAsset(asset) {
            let trimmed = lyrics.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }

        // 2. Binary fallback by file extension
        let ext = fileURL.pathExtension.lowercased()
        if ext == "mp3" {
            if let binaryLyrics = readID3Lyrics(from: fileURL) {
                let trimmed = binaryLyrics.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    return trimmed
                }
            }
        } else if ext == "m4a" || ext == "alac" || ext == "aac" || ext == "mp4" || ext == "m4b" {
            if let binaryLyrics = readMP4Lyrics(from: fileURL) {
                let trimmed = binaryLyrics.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    return trimmed
                }
            }
        }

        return nil
    }

    /// Writes or removes lyrics in an audio file on disk (.mp3 or .m4a/.alac/.aac/.m4b)
    public static func writeLyrics(_ lyrics: String?, to fileURL: URL) throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw LyricsError.fileNotFound(fileURL)
        }

        let cleanLyrics = lyrics?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveLyrics = (cleanLyrics?.isEmpty ?? true) ? nil : cleanLyrics
        let ext = fileURL.pathExtension.lowercased()

        if ext == "mp3" {
            try writeID3Lyrics(effectiveLyrics, to: fileURL)
        } else if ext == "m4a" || ext == "alac" || ext == "aac" || ext == "mp4" || ext == "m4b" {
            try writeMP4Lyrics(effectiveLyrics, to: fileURL)
        } else {
            throw LyricsError.unsupportedFormat(ext)
        }
    }

    // MARK: - AVAsset Extraction

    private static func extractLyricsFromAsset(_ asset: AVURLAsset) async -> String? {
        guard let items = try? await asset.load(.metadata) else { return nil }

        for item in items {
            let keyStr = (item.key as? String) ?? item.commonKey?.rawValue ?? ""
            let idStr = item.identifier?.rawValue ?? ""

            let isLyricsKey = keyStr.lowercased() == "lyrics" ||
                keyStr.caseInsensitiveCompare("uslt") == .orderedSame ||
                keyStr.caseInsensitiveCompare("©lyr") == .orderedSame ||
                idStr == AVMetadataIdentifier.iTunesMetadataLyrics.rawValue ||
                idStr == AVMetadataIdentifier.id3MetadataUnsynchronizedLyric.rawValue ||
                item.commonKey?.rawValue == "lyrics"

            if isLyricsKey {
                if let val = try? await item.load(.value) {
                    if let s = val as? String, !s.isEmpty {
                        return s
                    }
                    if let dict = val as? [String: Any], let s = dict["text"] as? String, !s.isEmpty {
                        return s
                    }
                    if let data = val as? Data {
                        if let s = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) {
                            return s
                        }
                    }
                }
            }
        }
        return nil
    }

    // MARK: - MP3 / ID3v2.3 USLT Reading

    public static func readID3Lyrics(from fileURL: URL) -> String? {
        guard let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe), data.count >= 10 else {
            return nil
        }

        // Check "ID3"
        guard data[0] == 0x49, data[1] == 0x44, data[2] == 0x33 else {
            return nil
        }

        let majorVersion = data[3]
        guard majorVersion == 3 || majorVersion == 4 else { return nil }

        let tagSize = synchsafeToInt(data[6], data[7], data[8], data[9])
        let headerSize = 10
        let totalTagLimit = min(data.count, headerSize + Int(tagSize))

        var offset = headerSize
        while offset + 10 <= totalTagLimit {
            let frameIDBytes = data[offset..<(offset + 4)]
            if frameIDBytes[offset] == 0 { break } // Padding
            let frameID = String(decoding: frameIDBytes, as: UTF8.self)

            let rawSize: UInt32
            if majorVersion == 4 {
                rawSize = synchsafeToInt(data[offset + 4], data[offset + 5], data[offset + 6], data[offset + 7])
            } else {
                rawSize = data.withUnsafeBytes { ptr in
                    ptr.loadUnaligned(fromByteOffset: offset + 4, as: UInt32.self).bigEndian
                }
            }
            let frameSize = Int(rawSize)
            offset += 10 // Skip header

            guard frameSize > 0, offset + frameSize <= totalTagLimit else { break }

            if frameID == "USLT" {
                let payload = data[offset..<(offset + frameSize)]
                if let text = parseUSLTPayload(payload) {
                    return text
                }
            }

            offset += frameSize
        }

        return nil
    }

    private static func parseUSLTPayload(_ payload: Data) -> String? {
        guard payload.count >= 5 else { return nil }
        let encoding = payload[payload.startIndex]
        // Skip encoding (1) + language (3)
        var cursor = payload.startIndex + 4

        // Skip descriptor terminated by null
        if encoding == 1 || encoding == 2 {
            // UTF-16: find double null aligned
            while cursor + 1 < payload.endIndex {
                if payload[cursor] == 0 && payload[cursor + 1] == 0 {
                    cursor += 2
                    break
                }
                cursor += 2
            }
        } else {
            // Single byte null
            while cursor < payload.endIndex {
                if payload[cursor] == 0 {
                    cursor += 1
                    break
                }
                cursor += 1
            }
        }

        guard cursor < payload.endIndex else { return nil }
        let lyricsData = payload[cursor..<payload.endIndex]

        switch encoding {
        case 0:
            return String(data: lyricsData, encoding: .isoLatin1)
        case 1:
            return String(data: lyricsData, encoding: .utf16) ?? String(data: lyricsData, encoding: .utf16LittleEndian)
        case 2:
            return String(data: lyricsData, encoding: .utf16BigEndian)
        case 3:
            return String(data: lyricsData, encoding: .utf8)
        default:
            return String(data: lyricsData, encoding: .utf8) ?? String(data: lyricsData, encoding: .isoLatin1)
        }
    }

    // MARK: - MP3 / ID3v2.3 USLT Writing

    public static func writeID3Lyrics(_ lyrics: String?, to fileURL: URL) throws {
        let fileData = try Data(contentsOf: fileURL)

        var existingTagSize = 0
        var retainedFramesData = Data()

        let hasID3 = fileData.count >= 10 &&
            fileData[0] == 0x49 && fileData[1] == 0x44 && fileData[2] == 0x33

        if hasID3 {
            let majorVersion = fileData[3]
            let rawTagSize = synchsafeToInt(fileData[6], fileData[7], fileData[8], fileData[9])
            existingTagSize = 10 + Int(rawTagSize)
            guard existingTagSize <= fileData.count else {
                throw LyricsError.writeFailed("Tag ID3 corrompida no arquivo.")
            }

            var offset = 10
            while offset + 10 <= existingTagSize {
                if fileData[offset] == 0 { break } // Padding area reached
                let frameID = String(decoding: fileData[offset..<(offset + 4)], as: UTF8.self)

                let rawSize: UInt32
                if majorVersion == 4 {
                    rawSize = synchsafeToInt(fileData[offset + 4], fileData[offset + 5], fileData[offset + 6], fileData[offset + 7])
                } else {
                    rawSize = fileData.withUnsafeBytes { ptr in
                        ptr.loadUnaligned(fromByteOffset: offset + 4, as: UInt32.self).bigEndian
                    }
                }
                let frameSize = Int(rawSize)
                let fullFrameSize = 10 + frameSize

                guard offset + fullFrameSize <= existingTagSize else { break }

                // Keep all frames EXCEPT existing USLT frames
                if frameID != "USLT" {
                    retainedFramesData.append(fileData[offset..<(offset + fullFrameSize)])
                }

                offset += fullFrameSize
            }
        }

        // Build new USLT frame if lyrics provided
        if let lyrics, !lyrics.isEmpty {
            let usltFrame = buildID3v23USLTFrame(lyrics: lyrics)
            retainedFramesData.append(usltFrame)
        }

        let audioData = fileData.subdata(in: existingTagSize..<fileData.count)

        // If no frames exist and no lyrics, write raw audio without ID3
        if retainedFramesData.isEmpty {
            try audioData.write(to: fileURL, options: .atomic)
            return
        }

        // Build new ID3v2.3 tag
        let paddingSize = 1024
        let totalTagPayloadSize = retainedFramesData.count + paddingSize
        var newTag = Data()
        newTag.reserveCapacity(10 + totalTagPayloadSize)

        // Header: "ID3", version 2.3.0, flags 0, synchsafe size
        newTag.append(contentsOf: [0x49, 0x44, 0x33, 0x03, 0x00, 0x00])
        newTag.append(intToSynchsafe(UInt32(totalTagPayloadSize)))

        // Frames
        newTag.append(retainedFramesData)
        // Padding
        newTag.append(Data(repeating: 0, count: paddingSize))

        // Recombine and write
        var finalData = Data()
        finalData.reserveCapacity(newTag.count + audioData.count)
        finalData.append(newTag)
        finalData.append(audioData)

        try finalData.write(to: fileURL, options: .atomic)
    }

    private static func buildID3v23USLTFrame(lyrics: String) -> Data {
        var payload = Data()
        // Encoding: 0x01 = UTF-16 with BOM (preferred for iPod Classic ID3v2.3)
        payload.append(0x01)
        // Language: "eng"
        payload.append(contentsOf: [0x65, 0x6E, 0x67])
        // Descriptor: empty UTF-16 with BOM and double null: [0xFF, 0xFE, 0x00, 0x00]
        payload.append(contentsOf: [0xFF, 0xFE, 0x00, 0x00])
        // Lyrics: BOM + UTF-16LE text
        payload.append(contentsOf: [0xFF, 0xFE])
        if let textData = lyrics.data(using: .utf16LittleEndian) {
            payload.append(textData)
        }

        var frame = Data()
        // Frame ID: "USLT"
        frame.append(contentsOf: [0x55, 0x53, 0x4C, 0x54])
        // Frame size (big-endian 32-bit for ID3v2.3)
        let frameSize = UInt32(payload.count).bigEndian
        withUnsafeBytes(of: frameSize) { frame.append(contentsOf: $0) }
        // Flags: 2 bytes zeros
        frame.append(contentsOf: [0x00, 0x00])
        // Payload
        frame.append(payload)

        return frame
    }

    // MARK: - MP4 / M4A ©lyr Reading

    public static func readMP4Lyrics(from fileURL: URL) -> String? {
        guard let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe), data.count >= 8 else {
            return nil
        }

        guard let moovRange = findAtomRange(data: data, range: 0..<data.count, fourCC: "moov"),
              let udtaRange = findAtomRange(data: data, range: moovRange, fourCC: "udta"),
              let metaRange = findAtomRange(data: data, range: udtaRange, fourCC: "meta") else {
            return nil
        }

        // meta is FullBox: skip 4-byte size + 4-byte 'meta' + 4-byte version/flags = 12 bytes
        let metaPayloadRange = (metaRange.lowerBound + 4)..<metaRange.upperBound
        guard let ilstRange = findAtomRange(data: data, range: metaPayloadRange, fourCC: "ilst") else {
            return nil
        }

        let lyrFourCC = Data([0xA9, 0x6C, 0x79, 0x72]) // ©lyr
        guard let lyrRange = findAtomRange(data: data, range: ilstRange, fourCCData: lyrFourCC),
              let dataRange = findAtomRange(data: data, range: lyrRange, fourCC: "data") else {
            return nil
        }

        // data atom: 4-byte size + 4-byte 'data' + 4-byte type + 4-byte locale = 16 bytes header
        let contentStart = dataRange.lowerBound + 8
        guard contentStart < dataRange.upperBound else { return nil }
        let payload = data[contentStart..<dataRange.upperBound]
        return String(data: payload, encoding: .utf8)
    }

    // MARK: - MP4 / M4A ©lyr Writing

    public static func writeMP4Lyrics(_ lyrics: String?, to fileURL: URL) throws {
        var fileData = try Data(contentsOf: fileURL)

        guard let moovAtom = findTopLevelAtom(data: fileData, fourCC: "moov") else {
            throw LyricsError.writeFailed("Átomo 'moov' não encontrado no arquivo MP4.")
        }

        let oldMoovData = fileData.subdata(in: moovAtom.range)
        guard let newMoovData = modifyMoovLyrics(moovData: oldMoovData, lyrics: lyrics) else {
            throw LyricsError.writeFailed("Não foi possível atualizar metadados no átomo 'moov'.")
        }

        let delta = Int(newMoovData.count) - Int(oldMoovData.count)

        var finalMoovData = newMoovData
        if delta != 0 {
            // Check if moov is before mdat
            if let mdatAtom = findTopLevelAtom(data: fileData, fourCC: "mdat"),
               moovAtom.range.lowerBound < mdatAtom.range.lowerBound {
                adjustChunkOffsets(in: &finalMoovData, delta: delta)
            }
        }

        fileData.replaceSubrange(moovAtom.range, with: finalMoovData)
        try fileData.write(to: fileURL, options: .atomic)
    }

    private static func modifyMoovLyrics(moovData: Data, lyrics: String?) -> Data? {
        // Find or create udta -> meta -> ilst -> ©lyr
        let moovPayload = moovData.subdata(in: 8..<moovData.count)
        let udtaRange = findChildAtomRange(data: moovPayload, fourCC: "udta")

        var udtaPayload: Data
        if let r = udtaRange {
            udtaPayload = moovPayload.subdata(in: (r.lowerBound + 8)..<r.upperBound)
        } else {
            udtaPayload = Data()
        }

        let metaRange = findChildAtomRange(data: udtaPayload, fourCC: "meta")
        var metaPayload: Data
        if let r = metaRange {
            // meta is FullBox: skip header (8) + version/flags (4)
            let start = r.lowerBound + 12
            metaPayload = udtaPayload.subdata(in: min(start, r.upperBound)..<r.upperBound)
        } else {
            metaPayload = Data()
        }

        let ilstRange = findChildAtomRange(data: metaPayload, fourCC: "ilst")
        var ilstPayload: Data
        if let r = ilstRange {
            ilstPayload = metaPayload.subdata(in: (r.lowerBound + 8)..<r.upperBound)
        } else {
            ilstPayload = Data()
        }

        // Remove existing ©lyr
        let lyrFourCC = Data([0xA9, 0x6C, 0x79, 0x72])
        removeAtom(data: &ilstPayload, fourCCData: lyrFourCC)

        // Add new ©lyr if lyrics non-empty
        if let lyrics, !lyrics.isEmpty, let utf8Text = lyrics.data(using: .utf8) {
            let dataAtomSize = UInt32(16 + utf8Text.count)
            var dataAtom = Data()
            withUnsafeBytes(of: dataAtomSize.bigEndian) { dataAtom.append(contentsOf: $0) }
            dataAtom.append(contentsOf: [0x64, 0x61, 0x74, 0x61]) // 'data'
            dataAtom.append(contentsOf: [0x00, 0x00, 0x00, 0x01]) // type = 1 (UTF-8 text)
            dataAtom.append(contentsOf: [0x00, 0x00, 0x00, 0x00]) // locale = 0
            dataAtom.append(utf8Text)

            let lyrAtomSize = UInt32(8 + dataAtom.count)
            var lyrAtom = Data()
            withUnsafeBytes(of: lyrAtomSize.bigEndian) { lyrAtom.append(contentsOf: $0) }
            lyrAtom.append(lyrFourCC)
            lyrAtom.append(dataAtom)

            ilstPayload.append(lyrAtom)
        }

        // Rebuild ilst atom
        let newIlstAtom = buildAtom(fourCC: "ilst", payload: ilstPayload)

        // Rebuild meta atom: 4-byte size + 'meta' + 4-byte 0x00000000 + ilst
        var newMetaPayload = Data([0x00, 0x00, 0x00, 0x00])
        newMetaPayload.append(newIlstAtom)
        let newMetaAtom = buildAtom(fourCC: "meta", payload: newMetaPayload)

        // Rebuild udta atom
        var newUdtaPayload = Data()
        if let r = udtaRange {
            // Keep other items in udta
            var existingUdta = moovPayload.subdata(in: (r.lowerBound + 8)..<r.upperBound)
            removeAtom(data: &existingUdta, fourCC: "meta")
            newUdtaPayload.append(existingUdta)
        }
        newUdtaPayload.append(newMetaAtom)
        let newUdtaAtom = buildAtom(fourCC: "udta", payload: newUdtaPayload)

        // Rebuild moov atom
        var newMoovPayload = moovPayload
        if let r = udtaRange {
            newMoovPayload.replaceSubrange(r, with: newUdtaAtom)
        } else {
            newMoovPayload.append(newUdtaAtom)
        }

        return buildAtom(fourCC: "moov", payload: newMoovPayload)
    }

    // MARK: - Atom & Synchsafe Helpers (Delegated to AudioTagUtils)

    private static func buildAtom(fourCC: String, payload: Data) -> Data {
        AudioTagUtils.buildAtom(fourCC: fourCC, payload: payload)
    }

    private static func findTopLevelAtom(data: Data, fourCC: String) -> (range: Range<Int>, size: Int)? {
        AudioTagUtils.findTopLevelAtom(data: data, fourCC: fourCC)
    }

    private static func findAtomRange(data: Data, range: Range<Int>, fourCC: String) -> Range<Int>? {
        AudioTagUtils.findAtomRange(data: data, range: range, fourCC: fourCC)
    }

    private static func findAtomRange(data: Data, range: Range<Int>, fourCCData: Data) -> Range<Int>? {
        AudioTagUtils.findAtomRange(data: data, range: range, fourCCData: fourCCData)
    }

    private static func findChildAtomRange(data: Data, fourCC: String) -> Range<Int>? {
        AudioTagUtils.findChildAtomRange(data: data, fourCC: fourCC)
    }

    private static func removeAtom(data: inout Data, fourCC: String) {
        AudioTagUtils.removeAtom(data: &data, fourCC: fourCC)
    }

    private static func removeAtom(data: inout Data, fourCCData: Data) {
        AudioTagUtils.removeAtom(data: &data, fourCCData: fourCCData)
    }

    private static func adjustChunkOffsets(in moovData: inout Data, delta: Int) {
        AudioTagUtils.adjustChunkOffsets(in: &moovData, delta: delta)
    }

    public static func synchsafeToInt(_ b0: UInt8, _ b1: UInt8, _ b2: UInt8, _ b3: UInt8) -> UInt32 {
        AudioTagUtils.synchsafeToInt(b0, b1, b2, b3)
    }

    public static func intToSynchsafe(_ value: UInt32) -> Data {
        AudioTagUtils.intToSynchsafe(value)
    }
}
