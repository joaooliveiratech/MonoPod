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
            return "Audio file not found: \(url.lastPathComponent)"
        case .unsupportedFormat(let ext):
            return "Unsupported format for lyrics: .\(ext)"
        case .readFailed(let msg):
            return "Failed to read lyrics: \(msg)"
        case .writeFailed(let msg):
            return "Failed to write lyrics: \(msg)"
        }
    }
}

public struct SyncedLyricLine: Identifiable, Hashable, Sendable {
    public let id: TimeInterval
    public let timestamp: TimeInterval
    public let text: String

    public init(timestamp: TimeInterval, text: String) {
        self.id = timestamp
        self.timestamp = timestamp
        self.text = text
    }
}

public struct OnlineLyricsResult: Sendable {
    public let plainLyrics: String
    public let syncedLyrics: String?
    public let syncedLines: [SyncedLyricLine]
    public let isInstrumental: Bool
    public let source: String

    public init(
        plainLyrics: String,
        syncedLyrics: String? = nil,
        syncedLines: [SyncedLyricLine] = [],
        isInstrumental: Bool = false,
        source: String = "LRCLIB"
    ) {
        self.plainLyrics = plainLyrics
        self.syncedLyrics = syncedLyrics
        self.syncedLines = syncedLines
        self.isInstrumental = isInstrumental
        self.source = source
    }
}

public enum LyricsService: Sendable {
    private static let mp4Extensions: Set<String> = ["m4a", "alac", "aac", "mp4", "m4b"]

    public static func intToSynchsafe(_ value: UInt32) -> Data {
        AudioTagUtils.intToSynchsafe(value)
    }

    // MARK: - Local Read / Write

    public static func readLyrics(from fileURL: URL) async -> String? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }

        let asset = AVURLAsset(url: fileURL)
        if let lyrics = await extractLyricsFromAsset(asset) {
            let trimmed = lyrics.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }

        let ext = fileURL.pathExtension.lowercased()
        if ext == "mp3" {
            if let binaryLyrics = readID3Lyrics(from: fileURL)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !binaryLyrics.isEmpty {
                return binaryLyrics
            }
        } else if mp4Extensions.contains(ext) {
            if let binaryLyrics = readMP4Lyrics(from: fileURL)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !binaryLyrics.isEmpty {
                return binaryLyrics
            }
        }

        return nil
    }

    public static func writeLyrics(_ lyrics: String?, to fileURL: URL) throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw LyricsError.fileNotFound(fileURL)
        }

        let cleanLyrics = lyrics?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveLyrics = (cleanLyrics?.isEmpty ?? true) ? nil : cleanLyrics
        let ext = fileURL.pathExtension.lowercased()

        if ext == "mp3" {
            try writeID3Lyrics(effectiveLyrics, to: fileURL)
        } else if mp4Extensions.contains(ext) {
            try writeMP4Lyrics(effectiveLyrics, to: fileURL)
        } else {
            throw LyricsError.unsupportedFormat(ext)
        }
    }

    // MARK: - Online Lyrics (LRCLIB)

    public static func fetchOnlineLyrics(
        title: String,
        artist: String,
        album: String = "",
        durationSeconds: Double? = nil
    ) async -> OnlineLyricsResult? {
        let cleanTitle = ArtworkSearchService.shared.normalizeTitle(title.trimmingCharacters(in: .whitespacesAndNewlines))
        let cleanArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAlbum = ArtworkSearchService.shared.normalizeTitle(album.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !cleanTitle.isEmpty, !cleanArtist.isEmpty else { return nil }

        // 1. Exact lookup via /api/get
        var getItems = [
            URLQueryItem(name: "track_name", value: cleanTitle),
            URLQueryItem(name: "artist_name", value: cleanArtist)
        ]
        if !cleanAlbum.isEmpty {
            getItems.append(URLQueryItem(name: "album_name", value: cleanAlbum))
        }
        if let durationSeconds, durationSeconds > 0 {
            getItems.append(URLQueryItem(name: "duration", value: String(Int(durationSeconds.rounded()))))
        }

        if let url = NetworkClient.buildURL(base: "https://lrclib.net/api/get", queryItems: getItems),
           let record = try? await NetworkClient.shared.fetchJSON(LRCLibRecord.self, from: url, timeout: 10),
           let result = buildResult(from: record) {
            return result
        }

        // 2. Fallback fuzzy search via /api/search
        let searchItems = [
            URLQueryItem(name: "track_name", value: cleanTitle),
            URLQueryItem(name: "artist_name", value: cleanArtist)
        ]
        if let url = NetworkClient.buildURL(base: "https://lrclib.net/api/search", queryItems: searchItems),
           let records = try? await NetworkClient.shared.fetchJSON([LRCLibRecord].self, from: url, timeout: 10) {
            let best = records.first { ($0.syncedLyrics?.isEmpty == false) || ($0.plainLyrics?.isEmpty == false) }
            if let best, let result = buildResult(from: best) {
                return result
            }
        }

        return nil
    }

    public static func parseLRC(_ lrc: String) -> [SyncedLyricLine] {
        let pattern = #"\[(\d{1,2}):(\d{2})(?:[\.:](\d{1,3}))?\](.*)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }

        var lines: [SyncedLyricLine] = []
        for rawLine in lrc.components(separatedBy: .newlines) {
            let ns = rawLine as NSString
            guard let match = regex.firstMatch(in: rawLine, range: NSRange(location: 0, length: ns.length)) else {
                continue
            }
            let minutes = Double(ns.substring(with: match.range(at: 1))) ?? 0
            let seconds = Double(ns.substring(with: match.range(at: 2))) ?? 0
            var frac: Double = 0
            if match.range(at: 3).location != NSNotFound {
                let fracStr = ns.substring(with: match.range(at: 3))
                if fracStr.count == 2 {
                    frac = (Double(fracStr) ?? 0) / 100.0
                } else if fracStr.count == 3 {
                    frac = (Double(fracStr) ?? 0) / 1000.0
                } else {
                    frac = (Double(fracStr) ?? 0) / 10.0
                }
            }
            let text = ns.substring(with: match.range(at: 4)).trimmingCharacters(in: .whitespaces)
            let timestamp = minutes * 60.0 + seconds + frac
            lines.append(SyncedLyricLine(timestamp: timestamp, text: text))
        }
        return lines.sorted { $0.timestamp < $1.timestamp }
    }

    private struct LRCLibRecord: Decodable {
        let plainLyrics: String?
        let syncedLyrics: String?
        let instrumental: Bool?
    }

    private static func buildResult(from record: LRCLibRecord) -> OnlineLyricsResult? {
        if record.instrumental == true {
            return OnlineLyricsResult(plainLyrics: "", syncedLyrics: nil, syncedLines: [], isInstrumental: true)
        }
        let synced = record.syncedLyrics?.trimmingCharacters(in: .whitespacesAndNewlines)
        let syncedLines = synced.map(parseLRC) ?? []
        let plain: String
        if let p = record.plainLyrics?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty {
            plain = p
        } else if !syncedLines.isEmpty {
            plain = syncedLines.map(\.text).joined(separator: "\n")
        } else {
            return nil
        }
        return OnlineLyricsResult(
            plainLyrics: plain,
            syncedLyrics: synced,
            syncedLines: syncedLines,
            isInstrumental: false
        )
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

            if isLyricsKey, let val = try? await item.load(.value) {
                if let s = val as? String, !s.isEmpty { return s }
                if let dict = val as? [String: Any], let s = dict["text"] as? String, !s.isEmpty { return s }
                if let data = val as? Data,
                   let s = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16),
                   !s.isEmpty {
                    return s
                }
            }
        }
        return nil
    }

    // MARK: - MP3 / ID3v2.3 USLT Reading & Streaming Writing

    public static func readID3Lyrics(from fileURL: URL) -> String? {
        guard let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe), data.count >= 10 else {
            return nil
        }
        guard data[0] == 0x49 && data[1] == 0x44 && data[2] == 0x33 else {
            return nil
        }

        let majorVersion = data[3]
        let tagSize = Int(AudioTagUtils.synchsafeToInt(data[6], data[7], data[8], data[9]))
        let endOffset = min(10 + tagSize, data.count)

        var offset = 10
        while offset + 10 <= endOffset {
            if data[offset] == 0 { break }
            let frameID = String(decoding: data[offset..<(offset + 4)], as: UTF8.self)
            let frameSize: Int
            if majorVersion == 4 {
                frameSize = Int(AudioTagUtils.synchsafeToInt(data[offset + 4], data[offset + 5], data[offset + 6], data[offset + 7]))
            } else {
                frameSize = Int(data.withUnsafeBytes { ptr in
                    ptr.loadUnaligned(fromByteOffset: offset + 4, as: UInt32.self).bigEndian
                })
            }
            let payloadStart = offset + 10
            let payloadEnd = payloadStart + frameSize
            guard payloadEnd <= endOffset else { break }

            if frameID == "USLT", frameSize >= 5 {
                if let text = parseUSLTPayload(data.subdata(in: payloadStart..<payloadEnd)) {
                    return text
                }
            }
            offset = payloadEnd
        }
        return nil
    }

    private static func parseUSLTPayload(_ payload: Data) -> String? {
        guard payload.count >= 5 else { return nil }
        let encoding = payload[0]
        var cursor = 4 // skip encoding (1) + language (3)

        switch encoding {
        case 0x00:
            while cursor < payload.count && payload[cursor] != 0x00 { cursor += 1 }
            cursor += 1
            guard cursor <= payload.count else { return nil }
            return String(data: payload.subdata(in: cursor..<payload.count), encoding: .isoLatin1)

        case 0x01, 0x02:
            while cursor + 1 < payload.count && !(payload[cursor] == 0x00 && payload[cursor + 1] == 0x00) {
                cursor += 2
            }
            cursor += 2
            guard cursor <= payload.count else { return nil }
            let textData = payload.subdata(in: cursor..<payload.count)
            if encoding == 0x02 {
                return String(data: textData, encoding: .utf16BigEndian)
            }
            return String(data: textData, encoding: .utf16) ?? String(data: textData, encoding: .utf16LittleEndian)

        case 0x03:
            while cursor < payload.count && payload[cursor] != 0x00 { cursor += 1 }
            cursor += 1
            guard cursor <= payload.count else { return nil }
            return String(data: payload.subdata(in: cursor..<payload.count), encoding: .utf8)

        default:
            return nil
        }
    }

    public static func writeID3Lyrics(_ lyrics: String?, to fileURL: URL) throws {
        var newFrame = Data()
        if let lyrics, !lyrics.isEmpty {
            var payload = Data()
            payload.append(0x01) // UTF-16 with BOM
            payload.append(contentsOf: "eng".utf8)
            payload.append(contentsOf: [0xFF, 0xFE, 0x00, 0x00]) // empty description
            payload.append(AudioTagUtils.id3UTF16Text(lyrics))
            newFrame = try AudioTagUtils.id3Frame(id: "USLT", payload: payload)
        }

        try AudioTagUtils.rewriteID3Tag(
            at: fileURL,
            discardingUnsupportedTag: false,
            removingFrames: { $0 == "USLT" },
            appending: newFrame,
            padding: 2048,
            omitTagWhenEmpty: true
        )
    }

    // MARK: - MP4 / M4A ©lyr Reading & Streaming Writing

    public static func readMP4Lyrics(from fileURL: URL) -> String? {
        guard let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe) else { return nil }
        guard let moovPayloadRange = AudioTagUtils.findAtomRange(data: data, range: 0..<data.count, fourCC: "moov") else { return nil }
        let moovPayload = data.subdata(in: moovPayloadRange)
        guard let udtaRange = AudioTagUtils.findChildAtomRange(data: moovPayload, fourCC: "udta") else { return nil }
        let udtaPayload = moovPayload.subdata(in: (udtaRange.lowerBound + 8)..<udtaRange.upperBound)
        guard let metaRange = AudioTagUtils.findChildAtomRange(data: udtaPayload, fourCC: "meta") else { return nil }
        guard metaRange.lowerBound + 12 <= metaRange.upperBound else { return nil }
        let metaPayload = udtaPayload.subdata(in: (metaRange.lowerBound + 12)..<metaRange.upperBound)
        guard let ilstRange = AudioTagUtils.findChildAtomRange(data: metaPayload, fourCC: "ilst") else { return nil }
        let ilstPayload = metaPayload.subdata(in: (ilstRange.lowerBound + 8)..<ilstRange.upperBound)
        guard let lyrRange = AudioTagUtils.findChildAtomRange(data: ilstPayload, fourCC: "©lyr") else { return nil }
        let lyrPayload = ilstPayload.subdata(in: (lyrRange.lowerBound + 8)..<lyrRange.upperBound)
        guard let dataRange = AudioTagUtils.findChildAtomRange(data: lyrPayload, fourCC: "data") else { return nil }
        let dataPayload = lyrPayload.subdata(in: (dataRange.lowerBound + 8)..<dataRange.upperBound)
        guard dataPayload.count > 8 else { return nil }
        return String(data: dataPayload.subdata(in: 8..<dataPayload.count), encoding: .utf8)
    }

    public static func writeMP4Lyrics(_ lyrics: String?, to fileURL: URL) throws {
        try AudioTagUtils.rewriteMP4ItemList(at: fileURL) { ilstPayload in
            var updated = AudioTagUtils.removeChildAtom(from: ilstPayload, fourCC: "©lyr")
            if let lyrics, !lyrics.isEmpty, let utf8 = lyrics.data(using: .utf8) {
                var dataPayload = Data()
                var typeBE = UInt32(1).bigEndian
                withUnsafeBytes(of: &typeBE) { dataPayload.append(contentsOf: $0) }
                dataPayload.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
                dataPayload.append(utf8)
                let dataAtom = AudioTagUtils.buildAtom(fourCC: "data", payload: dataPayload)
                let lyrAtom = AudioTagUtils.buildAtom(fourCC: "©lyr", payload: dataAtom)
                updated.append(lyrAtom)
            }
            ilstPayload = updated
        }
    }
}
