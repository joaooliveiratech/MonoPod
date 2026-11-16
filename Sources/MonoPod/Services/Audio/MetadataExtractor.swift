import AVFoundation
import CoreAudio
import Foundation

public struct ExtractedMetadata: Sendable {
    public var title: String
    public var artist: String
    public var album: String
    public var albumArtist: String
    public var genre: String
    public var composer: String
    public var year: Int
    public var trackNumber: Int
    public var totalTracks: Int
    public var discNumber: Int
    public var totalDiscs: Int
    public var bitrate: Int
    public var sampleRate: Int
    public var durationMs: Int
    public var fileSize: UInt32
    public var artworkData: Data?
    public var fileFormat: String
    public var lyrics: String?
    public var pregap: UInt32
    public var sampleCount: UInt64
    public var postgap: UInt32
    public var gaplessData: UInt32
    public var gaplessTrackFlag: UInt16

    public var hasLyrics: Bool {
        guard let l = lyrics else { return false }
        return !l.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public init(
        title: String = "",
        artist: String = "",
        album: String = "",
        albumArtist: String = "",
        genre: String = "",
        composer: String = "",
        year: Int = 0,
        trackNumber: Int = 0,
        totalTracks: Int = 0,
        discNumber: Int = 1,
        totalDiscs: Int = 1,
        bitrate: Int = 256,
        sampleRate: Int = 44100,
        durationMs: Int = 0,
        fileSize: UInt32 = 0,
        artworkData: Data? = nil,
        fileFormat: String = "mp3",
        lyrics: String? = nil,
        pregap: UInt32 = 0,
        sampleCount: UInt64 = 0,
        postgap: UInt32 = 0,
        gaplessData: UInt32 = 0,
        gaplessTrackFlag: UInt16 = 0
    ) {
        self.title = title
        self.artist = artist
        self.album = album
        self.albumArtist = albumArtist
        self.genre = genre
        self.composer = composer
        self.year = year
        self.trackNumber = trackNumber
        self.totalTracks = totalTracks
        self.discNumber = discNumber
        self.totalDiscs = totalDiscs
        self.bitrate = bitrate
        self.sampleRate = sampleRate
        self.durationMs = durationMs
        self.fileSize = fileSize
        self.artworkData = artworkData
        self.fileFormat = fileFormat
        self.lyrics = lyrics
        self.pregap = pregap
        self.sampleCount = sampleCount
        self.postgap = postgap
        self.gaplessData = gaplessData
        self.gaplessTrackFlag = gaplessTrackFlag
    }
}

public enum MetadataExtractor {
    public static func extract(from url: URL) async throws -> ExtractedMetadata {
        let asset = AVURLAsset(url: url)
        var meta = ExtractedMetadata()

        let ext = url.pathExtension.lowercased()
        meta.fileFormat = ext

        if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           let size = attrs[.size] as? NSNumber {
            meta.fileSize = size.uint32Value
        }

        if let duration = try? await asset.load(.duration) {
            let seconds = duration.seconds
            if seconds.isFinite && seconds > 0 {
                meta.durationMs = Int(seconds * 1000.0)
            }
        }

        if let tracks = try? await asset.loadTracks(withMediaType: .audio), let audioTrack = tracks.first {
            if let formatDescriptions = try? await audioTrack.load(.formatDescriptions) {
                for desc in formatDescriptions {
                    if let basic = CMAudioFormatDescriptionGetStreamBasicDescription(desc) {
                        meta.sampleRate = Int(basic.pointee.mSampleRate)
                        if basic.pointee.mFormatID == kAudioFormatAppleLossless {
                            meta.fileFormat = "alac"
                        }
                    }
                }
            }
            if let estimatedRate = try? await audioTrack.load(.estimatedDataRate) {
                meta.bitrate = max(64, Int(estimatedRate / 1000.0))
            }
        }

        var allItems = (try? await asset.load(.metadata)) ?? []
        if let formats = try? await asset.load(.availableMetadataFormats) {
            for format in formats {
                if let formatItems = try? await asset.loadMetadata(for: format) {
                    allItems.append(contentsOf: formatItems)
                }
            }
        }

        for item in allItems {
            guard let key = item.commonKey?.rawValue ?? item.keyString ?? (item.key as? String) else { continue }
            let value = try? await item.load(.value)

            let isArtwork = item.identifier == .commonIdentifierArtwork ||
                            item.commonKey == .commonKeyArtwork ||
                            (item.commonKey?.rawValue.lowercased() == "artwork") ||
                            ((item.key as? String)?.lowercased() == "artwork") ||
                            ((item.key as? String)?.lowercased() == "covr") ||
                            ((item.key as? String)?.lowercased() == "apic") ||
                            key.lowercased() == "artwork" ||
                            key.lowercased() == "covr" ||
                            key.lowercased() == "apic"

            if isArtwork && meta.artworkData == nil {
                if let data = try? await item.load(.dataValue), !data.isEmpty {
                    meta.artworkData = data
                } else if let data = value as? Data, !data.isEmpty {
                    meta.artworkData = data
                } else if let dict = value as? [String: Any], let data = dict["data"] as? Data, !data.isEmpty {
                    meta.artworkData = data
                }
            }

            switch key.lowercased() {
            case "title", "tit2", "©nam":
                meta.title = value as? String ?? meta.title
            case "artist", "tpe1", "©art":
                meta.artist = value as? String ?? meta.artist
            case "albumartist", "album_artist", "tpe2", "aart":
                meta.albumArtist = value as? String ?? meta.albumArtist
            case "albumname", "album", "talb", "©alb":
                meta.album = value as? String ?? meta.album
            case "type", "genre", "tcon", "©gen":
                meta.genre = value as? String ?? meta.genre
            case "creator", "composer", "tcom", "©wrt":
                meta.composer = value as? String ?? meta.composer
            case "tracknumber", "track", "trck", "trkn":
                if let trackStr = value as? String {
                    let parts = trackStr.split(separator: "/")
                    if let num = Int(parts[0]) {
                        meta.trackNumber = num
                    }
                    if parts.count > 1, let tot = Int(parts[1]) {
                        meta.totalTracks = tot
                    }
                } else if let num = value as? NSNumber {
                    meta.trackNumber = num.intValue
                }
            case "totaltracks", "tracktotal":
                if let str = value as? String, let tot = Int(str) {
                    meta.totalTracks = tot
                } else if let num = value as? NSNumber {
                    meta.totalTracks = num.intValue
                }
            case "discnumber", "disc", "tpos", "disk":
                if let discStr = value as? String {
                    let parts = discStr.split(separator: "/")
                    if let num = Int(parts[0]) {
                        meta.discNumber = num
                    }
                    if parts.count > 1, let tot = Int(parts[1]) {
                        meta.totalDiscs = tot
                    }
                } else if let num = value as? NSNumber {
                    meta.discNumber = num.intValue
                }
            case "totaldiscs", "disctotal":
                if let str = value as? String, let tot = Int(str) {
                    meta.totalDiscs = tot
                } else if let num = value as? NSNumber {
                    meta.totalDiscs = num.intValue
                }
            case "creationdate", "date", "year", "tyer", "©day":
                if let dateStr = value as? String {
                    let digits = dateStr.prefix(4)
                    if let yr = Int(digits) {
                        meta.year = yr
                    }
                } else if let num = value as? NSNumber {
                    meta.year = num.intValue
                }
            case "lyrics", "uslt", "©lyr":
                if let str = value as? String, !str.isEmpty {
                    meta.lyrics = str
                } else if let dict = value as? [String: Any], let str = dict["text"] as? String, !str.isEmpty {
                    meta.lyrics = str
                }
            default:
                if key.lowercased().contains("itunsmpb") || (item.identifier?.rawValue.lowercased().contains("itunsmpb") == true) {
                    if let str = value as? String, let parsed = parseITunSMPB(str) {
                        meta.pregap = parsed.pregap
                        meta.postgap = parsed.postgap
                        meta.sampleCount = parsed.sampleCount
                        meta.gaplessData = parsed.gaplessData
                        meta.gaplessTrackFlag = 1
                    }
                }
            }
        }

        if meta.gaplessTrackFlag == 0 {
            let gapless = extractGaplessInfo(from: url, durationMs: meta.durationMs, sampleRate: meta.sampleRate)
            meta.pregap = gapless.pregap
            meta.postgap = gapless.postgap
            meta.sampleCount = gapless.sampleCount
            meta.gaplessData = gapless.gaplessData
            meta.gaplessTrackFlag = gapless.gaplessTrackFlag
        }

        // Direct binary fallback for MP3 APIC or MP4 covr if AVFoundation didn't extract it
        if meta.artworkData == nil {
            if let directArt = extractArtworkDirect(from: url) {
                meta.artworkData = directArt
            }
        }

        // Fallback for lyrics if not picked up by common keys
        if meta.lyrics == nil {
            if let lyrics = await LyricsService.readLyrics(from: url) {
                meta.lyrics = lyrics
            }
        }

        if meta.title.isEmpty {
            meta.title = url.deletingPathExtension().lastPathComponent
        }
        if meta.artist.isEmpty {
            meta.artist = "Unknown Artist"
        }
        if meta.album.isEmpty {
            meta.album = "Unknown Album"
        }
        if ext == "m4b" && meta.genre.isEmpty {
            meta.genre = "Audiobook"
        }

        return meta
    }

    public static func extractArtworkDirect(from url: URL) -> Data? {
        guard let fileData = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        let ext = url.pathExtension.lowercased()
        if ext == "mp3" {
            return extractID3Artwork(from: fileData)
        } else if ext == "m4a" || ext == "alac" || ext == "aac" || ext == "mp4" || ext == "m4v" || ext == "mov" || ext == "m4b" {
            return extractMP4Artwork(from: fileData)
        }
        return nil
    }

    private static func extractID3Artwork(from fileData: Data) -> Data? {
        guard fileData.count >= 10,
              fileData[0] == 0x49, fileData[1] == 0x44, fileData[2] == 0x33 else { return nil }

        let majorVersion = fileData[3]
        let rawTagSize = AudioTagUtils.synchsafeToInt(fileData[6], fileData[7], fileData[8], fileData[9])
        let existingTagSize = min(fileData.count, 10 + Int(rawTagSize))

        var offset = 10
        while offset + 10 <= existingTagSize {
            if fileData[offset] == 0 { break }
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

            if frameID == "APIC" {
                let payload = fileData.subdata(in: (offset + 10)..<(offset + fullFrameSize))
                if payload.count > 4 {
                    var pOffset = 1 // skip encoding
                    while pOffset < payload.count && payload[pOffset] != 0 {
                        pOffset += 1
                    }
                    pOffset += 1 // skip null
                    if pOffset < payload.count { pOffset += 1 } // skip picture type
                    while pOffset < payload.count && payload[pOffset] != 0 {
                        pOffset += 1
                    }
                    pOffset += 1 // skip null
                    if pOffset < payload.count {
                        return payload.subdata(in: pOffset..<payload.count)
                    }
                }
            }
            offset += fullFrameSize
        }
        return nil
    }

    private static func extractMP4Artwork(from fileData: Data) -> Data? {
        guard let covrRange = fileData.range(of: Data("covr".utf8)) else { return nil }
        let covrStart = covrRange.startIndex
        guard covrStart + 8 <= fileData.count else { return nil }
        let searchEnd = min(fileData.count, covrStart + 16384)
        let sub = fileData.subdata(in: covrStart..<searchEnd)
        guard let dataRange = sub.range(of: Data("data".utf8)) else { return nil }
        let dataAtomStart = covrStart + dataRange.startIndex - 4
        guard dataAtomStart + 16 <= fileData.count else { return nil }
        let dataAtomSize = Int(fileData.withUnsafeBytes { ptr in
            ptr.loadUnaligned(fromByteOffset: dataAtomStart, as: UInt32.self).bigEndian
        })
        guard dataAtomSize > 16, dataAtomStart + dataAtomSize <= fileData.count else { return nil }
        return fileData.subdata(in: (dataAtomStart + 16)..<(dataAtomStart + dataAtomSize))
    }

    public struct GaplessInfo: Sendable {
        public let pregap: UInt32
        public let postgap: UInt32
        public let sampleCount: UInt64
        public let gaplessData: UInt32
        public let gaplessTrackFlag: UInt16
    }

    public static func parseITunSMPB(_ raw: String) -> GaplessInfo? {
        let tokens = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
        guard tokens.count >= 4,
              let pregap = UInt32(tokens[1], radix: 16),
              let postgap = UInt32(tokens[2], radix: 16),
              let sampleCount = UInt64(tokens[3], radix: 16),
              sampleCount > 0 else {
            return nil
        }
        let gaplessData = tokens.count >= 6 ? (UInt32(tokens[5], radix: 16) ?? 0) : 0
        return GaplessInfo(
            pregap: pregap,
            postgap: postgap,
            sampleCount: sampleCount,
            gaplessData: gaplessData,
            gaplessTrackFlag: 1
        )
    }

    public static func extractGaplessInfo(from url: URL, durationMs: Int, sampleRate: Int) -> GaplessInfo {
        if let fileData = try? Data(contentsOf: url, options: .mappedIfSafe),
           let markerRange = fileData.range(of: Data("iTunSMPB".utf8), in: 0..<min(fileData.count, 262_144)) {
            let searchStart = markerRange.upperBound
            let searchEnd = min(fileData.count, searchStart + 512)
            if searchStart < searchEnd {
                let slice = fileData.subdata(in: searchStart..<searchEnd)
                let ascii = String(decoding: slice.map { ($0 >= 0x20 && $0 <= 0x7E) ? $0 : 0x20 }, as: UTF8.self)
                if let range = ascii.range(of: #"00000000\s+[0-9A-Fa-f]{8}\s+[0-9A-Fa-f]{8}\s+[0-9A-Fa-f]{16}(?:\s+[0-9A-Fa-f]{8}){0,4}"#, options: .regularExpression),
                   let parsed = parseITunSMPB(String(ascii[range])) {
                    return parsed
                }
            }
        }

        if let audioFile = try? AVAudioFile(forReading: url), audioFile.length > 0 {
            return GaplessInfo(
                pregap: 0,
                postgap: 0,
                sampleCount: UInt64(audioFile.length),
                gaplessData: 0,
                gaplessTrackFlag: 1
            )
        }

        if durationMs > 0 && sampleRate > 0 {
            let estimatedSamples = (UInt64(durationMs) * UInt64(sampleRate)) / 1000
            return GaplessInfo(
                pregap: 0,
                postgap: 0,
                sampleCount: estimatedSamples,
                gaplessData: 0,
                gaplessTrackFlag: 1
            )
        }

        return GaplessInfo(pregap: 0, postgap: 0, sampleCount: 0, gaplessData: 0, gaplessTrackFlag: 0)
    }
}

private extension AVMetadataItem {
    var keyString: String? {
        if let key = key as? String {
            return key
        }
        return nil
    }
}
