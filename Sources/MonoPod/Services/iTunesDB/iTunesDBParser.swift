import Foundation

public nonisolated final class iTunesDBParser: Sendable {
    private static let minimumChunkLength = 12
    private static let defaultMhitHeaderLength: UInt32 = 584
    private static let reversedFileTypeCodes = ["a4m": "m4a", "3pm": "mp3", "caa": "aac", "vaw": "wav"]

    private struct ChunkHeader {
        let tag: String
        let start: Int
        let headerLength: Int
        let end: Int

        var bodyStart: Int { start + headerLength }
    }

    public init() {}

    public func parse(data: Data) throws -> iPodLibrary {
        let reader = BinaryReader(data: data)

        let magic = try reader.readFourCC()
        guard magic == "mhbd" else {
            throw BinaryReadError.invalidHeader(expected: "mhbd", got: magic)
        }

        let headerLength = Int(try reader.readUInt32())
        _ = try reader.readUInt32()
        _ = try reader.readUInt32()
        let version = try reader.readUInt32()
        let childCount = Int(try reader.readUInt32())
        let dbID = try reader.readUInt64()

        reader.seek(to: 0x20)
        let platform = (try? reader.readUInt16()) ?? 1
        let unk0x22 = (try? reader.readUInt16()) ?? 611
        let id0x24 = (try? reader.readUInt64()) ?? 0

        reader.seek(to: 0x30)
        let hashingScheme = try reader.readUInt16()
        let unk0x32 = (try? reader.readBytes(20)) ?? Data(repeating: 0, count: 20)

        reader.seek(to: 0x48)
        let libPersistentID = (try? reader.readUInt64()) ?? 0
        let unk0x50 = (try? reader.readUInt32()) ?? 1
        let unk0x54 = (try? reader.readUInt32()) ?? 15

        reader.seek(to: headerLength)

        var tracks: [iPodTrack] = []
        var playlists: [iPodPlaylist] = []
        var detectedMhitHeaderLength = Self.defaultMhitHeaderLength

        for _ in 0..<childCount {
            guard let dataset = readChunkHeader(reader), dataset.tag == "mhsd",
                  let datasetType = try? reader.readUInt32() else { break }

            reader.seek(to: dataset.bodyStart)
            switch datasetType {
            case 1:
                (tracks, detectedMhitHeaderLength) = try parseTrackList(reader: reader, end: dataset.end)
            case 2:
                playlists = try parsePlaylistList(reader: reader, end: dataset.end)
            case 3 where playlists.isEmpty:
                playlists = try parsePlaylistList(reader: reader, end: dataset.end)
            default:
                break
            }

            reader.seek(to: dataset.end)
        }

        let referenceInfo = ITunesDBReferenceInfo(
            version: version,
            dbID: dbID,
            platform: platform != 0 ? platform : 2,
            unk0x22: unk0x22,
            id0x24: id0x24 != 0 ? id0x24 : UInt64.random(in: 1...UInt64.max),
            unk0x32: unk0x32,
            libPersistentID: libPersistentID,
            unk0x50: unk0x50,
            unk0x54: unk0x54,
            mhitHeaderSize: detectedMhitHeaderLength
        )

        return iPodLibrary(
            tracks: tracks,
            playlists: playlists,
            dbID: dbID,
            version: version,
            hashingScheme: hashingScheme,
            referenceInfo: referenceInfo
        )
    }

    private func readChunkHeader(_ reader: BinaryReader) -> ChunkHeader? {
        let start = reader.offset
        guard reader.remainingBytes >= Self.minimumChunkLength,
              let tag = try? reader.readFourCC(),
              let headerLength = try? reader.readUInt32(),
              let totalLength = try? reader.readUInt32(),
              Int(headerLength) >= Self.minimumChunkLength,
              totalLength >= headerLength else {
            return nil
        }
        return ChunkHeader(
            tag: tag,
            start: start,
            headerLength: Int(headerLength),
            end: min(start + Int(totalLength), reader.data.count)
        )
    }

    private func readListHeader(_ reader: BinaryReader, tag expectedTag: String) throws -> Int {
        let start = reader.offset
        let magic = try reader.readFourCC()
        guard magic == expectedTag else {
            throw BinaryReadError.invalidHeader(expected: expectedTag, got: magic)
        }
        let headerLength = Int(try reader.readUInt32())
        let itemCount = Int(try reader.readUInt32())
        reader.seek(to: start + headerLength)
        return itemCount
    }

    private func hasChunk(_ reader: BinaryReader, before end: Int) -> Bool {
        reader.remainingBytes >= Self.minimumChunkLength && reader.offset + Self.minimumChunkLength <= end
    }

    private func readStringMhod(_ reader: BinaryReader, chunk: ChunkHeader) -> String? {
        guard chunk.end - chunk.start > 24 else { return nil }
        reader.seek(to: chunk.start + 0x18)
        guard let encoding = try? reader.readUInt32(), let declaredLength = try? reader.readUInt32() else {
            return nil
        }
        let stringStart = chunk.start + 0x28
        let byteCount = min(Int(declaredLength), max(0, chunk.end - stringStart))
        reader.seek(to: stringStart)
        return try? reader.readSmartString(byteCount: byteCount, encoding: encoding)
    }

    private func parseTrackList(reader: BinaryReader, end: Int) throws -> (tracks: [iPodTrack], headerLength: UInt32) {
        let trackCount = try readListHeader(reader, tag: "mhlt")

        var tracks: [iPodTrack] = []
        tracks.reserveCapacity(min(trackCount, reader.remainingBytes / Self.minimumChunkLength))
        var detectedHeaderLength = Self.defaultMhitHeaderLength

        for _ in 0..<trackCount {
            guard hasChunk(reader, before: end),
                  let chunk = readChunkHeader(reader), chunk.tag == "mhit" else { break }
            detectedHeaderLength = UInt32(chunk.headerLength)
            tracks.append(try parseTrack(reader: reader, chunk: chunk))
            reader.seek(to: chunk.end)
        }

        return (tracks, detectedHeaderLength)
    }

    private func parseTrack(reader: BinaryReader, chunk: ChunkHeader) throws -> iPodTrack {
        let mhitOffset = chunk.start
        let mhitHeaderLength = chunk.headerLength

        let mhodCount = Int(try reader.readUInt32())
        let trackID = try reader.readUInt32()
        _ = try reader.readUInt32()
        let fileTypeCode = String(decoding: try reader.readBytes(4), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        reader.seek(to: mhitOffset + 0x1F)
        let rating = Int(try reader.readUInt8())

        reader.seek(to: mhitOffset + 0x24)
        let fileSize = try reader.readUInt32()
        let durationMs = Int(try reader.readUInt32())
        let trackNumber = Int(try reader.readUInt32())
        let totalTracks = Int(try reader.readUInt32())
        let year = Int(try reader.readUInt32())
        let bitrate = Int(try reader.readUInt32())
        let rawSampleRate = try reader.readUInt32()
        let sampleRate = Int(rawSampleRate >> 16 > 0 ? rawSampleRate >> 16 : rawSampleRate)

        reader.seek(to: mhitOffset + 0x40)
        let volumeAdjustment = Int(try reader.readInt32())

        reader.seek(to: mhitOffset + 0x4C)
        let soundCheck = try reader.readUInt32()

        reader.seek(to: mhitOffset + 0x50)
        let playCount = Int(try reader.readUInt32())

        reader.seek(to: mhitOffset + 0x5C)
        let discNumber = Int(try reader.readUInt32())
        let totalDiscs = Int(try reader.readUInt32())

        reader.seek(to: mhitOffset + 0x68)
        let dateAdded = MacEpoch.date(fromTimestamp: try reader.readUInt32()) ?? Date()

        var bookmarkTimeMs = 0
        if mhitHeaderLength >= 0x70 {
            bookmarkTimeMs = Int((try? reader.readUInt32()) ?? 0)
        }

        var artworkCount = 0
        var artworkSize: UInt32 = 0
        if mhitHeaderLength >= 0x84 {
            reader.seek(to: mhitOffset + 0x7C)
            artworkCount = Int((try? reader.readUInt16()) ?? 0)
            _ = try? reader.readUInt16()
            artworkSize = (try? reader.readUInt32()) ?? 0
        }

        var artworkID: UInt32 = 0
        if mhitHeaderLength >= 0x164 {
            reader.seek(to: mhitOffset + 0x160)
            artworkID = (try? reader.readUInt32()) ?? 0
        }

        var hasLyrics = false
        var movieFlag: UInt8 = 0
        var playedMark: UInt8 = 1
        if mhitHeaderLength >= 178 {
            reader.seek(to: mhitOffset + 176)
            hasLyrics = ((try? reader.readUInt8()) ?? 0) == 1
            movieFlag = (try? reader.readUInt8()) ?? 0
            if mhitHeaderLength >= 179 {
                playedMark = (try? reader.readUInt8()) ?? 1
            }
        }

        var pregap: UInt32 = 0
        var sampleCount: UInt64 = 0
        var postgap: UInt32 = 0
        if mhitHeaderLength >= 0xCC {
            reader.seek(to: mhitOffset + 0xB8)
            pregap = (try? reader.readUInt32()) ?? 0
            sampleCount = (try? reader.readUInt64()) ?? 0
            _ = try? reader.readUInt32() // unk25
            postgap = (try? reader.readUInt32()) ?? 0
        }

        var mediaType: UInt32 = 0x01
        var seasonNumber = 0
        var episodeNumber = 0
        if mhitHeaderLength >= 220 {
            reader.seek(to: mhitOffset + 208)
            mediaType = (try? reader.readUInt32()) ?? 0x01
            seasonNumber = Int((try? reader.readUInt32()) ?? 0)
            episodeNumber = Int((try? reader.readUInt32()) ?? 0)
        }

        var gaplessData: UInt32 = 0
        var gaplessTrackFlag: UInt16 = 0
        if mhitHeaderLength >= 0x104 {
            reader.seek(to: mhitOffset + 0xF8)
            gaplessData = (try? reader.readUInt32()) ?? 0
            _ = try? reader.readUInt32()
            gaplessTrackFlag = (try? reader.readUInt16()) ?? 0
        }

        var rememberPlaybackPosition = false
        var skipWhenShuffling = false
        if mhitHeaderLength >= 168 {
            reader.seek(to: mhitOffset + 165)
            skipWhenShuffling = ((try? reader.readUInt8()) ?? 0) == 1
            rememberPlaybackPosition = ((try? reader.readUInt8()) ?? 0) == 1
        } else if mhitHeaderLength >= 0x7C {
            reader.seek(to: mhitOffset + 0x79)
            rememberPlaybackPosition = ((try? reader.readUInt8()) ?? 0) == 1
            skipWhenShuffling = ((try? reader.readUInt16()) ?? 0) == 1
        }

        reader.seek(to: chunk.bodyStart)
        var descriptors: [Int: String] = [:]
        for _ in 0..<mhodCount {
            guard hasChunk(reader, before: chunk.end),
                  let mhod = readChunkHeader(reader), mhod.tag == "mhod",
                  let mhodType = try? reader.readUInt32() else { break }
            if let value = readStringMhod(reader, chunk: mhod) {
                descriptors[Int(mhodType)] = value
            }
            reader.seek(to: mhod.end)
        }

        let ipodPath = descriptors[2] ?? ""

        return iPodTrack(
            id: trackID,
            title: descriptors[1] ?? "Unknown Title",
            artist: descriptors[4] ?? "Unknown Artist",
            album: descriptors[3] ?? "Unknown Album",
            albumArtist: descriptors[22] ?? descriptors[17] ?? "",
            genre: descriptors[5] ?? "",
            composer: descriptors[12] ?? "",
            year: year,
            trackNumber: trackNumber,
            totalTracks: totalTracks,
            discNumber: max(1, discNumber),
            totalDiscs: max(1, totalDiscs),
            bitrate: bitrate,
            sampleRate: sampleRate > 0 ? sampleRate : 44100,
            durationMs: durationMs,
            fileSize: fileSize,
            ipodPath: ipodPath,
            fileFormat: resolveFileFormat(fileTypeCode: fileTypeCode, ipodPath: ipodPath),
            dateAdded: dateAdded,
            playCount: playCount,
            rating: rating,
            artworkID: artworkID,
            artworkCount: artworkCount,
            artworkSize: artworkSize,
            hasLyrics: hasLyrics,
            movieFlag: movieFlag,
            mediaType: mediaType,
            seasonNumber: seasonNumber,
            episodeNumber: episodeNumber,
            tvShow: descriptors[19] ?? "",
            tvEpisode: descriptors[20] ?? "",
            tvNetwork: descriptors[21] ?? "",
            videoDescription: descriptors[14] ?? descriptors[18] ?? "",
            rememberPlaybackPosition: rememberPlaybackPosition,
            skipWhenShuffling: skipWhenShuffling,
            isUnplayed: playedMark == 2,
            podcastEnclosureURL: descriptors[15] ?? "",
            podcastRSSURL: descriptors[16] ?? "",
            bookmarkTimeMs: bookmarkTimeMs,
            soundCheck: soundCheck,
            volumeAdjustment: volumeAdjustment,
            pregap: pregap,
            sampleCount: sampleCount,
            postgap: postgap,
            gaplessData: gaplessData,
            gaplessTrackFlag: gaplessTrackFlag
        )
    }

    private func resolveFileFormat(fileTypeCode: String, ipodPath: String) -> String {
        let code = fileTypeCode.lowercased()
        if let format = Self.reversedFileTypeCodes[code] {
            return format
        }
        if let dotIndex = ipodPath.lastIndex(of: ".") {
            let pathExtension = ipodPath[ipodPath.index(after: dotIndex)...]
            if !pathExtension.isEmpty, !pathExtension.contains(":") {
                return pathExtension.lowercased()
            }
        }
        return code.isEmpty ? "mp3" : code
    }

    private func parsePlaylistList(reader: BinaryReader, end: Int) throws -> [iPodPlaylist] {
        let playlistCount = try readListHeader(reader, tag: "mhlp")

        var playlists: [iPodPlaylist] = []
        playlists.reserveCapacity(min(playlistCount, reader.remainingBytes / Self.minimumChunkLength))

        for index in 0..<playlistCount {
            guard hasChunk(reader, before: end),
                  let chunk = readChunkHeader(reader), chunk.tag == "mhyp" else { break }
            if let playlist = parsePlaylist(reader: reader, chunk: chunk, index: index) {
                playlists.append(playlist)
            }
            reader.seek(to: chunk.end)
        }

        return playlists
    }

    private func parsePlaylist(reader: BinaryReader, chunk: ChunkHeader, index: Int) -> iPodPlaylist? {
        let mhypOffset = chunk.start
        let mhypHeaderLength = chunk.headerLength

        reader.seek(to: mhypOffset + 0x14)
        let isMaster = ((try? reader.readUInt8()) ?? 0) != 0 || index == 0

        var isPodcast = false
        var isFolder = false
        var isSmart = false
        if mhypHeaderLength >= 0x2C {
            reader.seek(to: mhypOffset + 0x2A)
            let kindFlags = (try? reader.readUInt16()) ?? 0
            isPodcast = kindFlags & 0x0001 != 0
            if kindFlags & 0x0002 != 0 {
                isSmart = true
            }
            isFolder = kindFlags & 0x0100 != 0
        }

        var sortOrder: UInt32 = 0
        if mhypHeaderLength >= 0x30 {
            reader.seek(to: mhypOffset + 0x2C)
            sortOrder = (try? reader.readUInt32()) ?? 0
        }

        var isVideo = false
        if mhypHeaderLength >= 0x52 {
            reader.seek(to: mhypOffset + 0x50)
            let playlistKind = (try? reader.readUInt16()) ?? 0
            isVideo = playlistKind == 2 || playlistKind == 3
        }

        reader.seek(to: chunk.bodyStart)

        var playlistName = isMaster ? "Master" : "Playlist \(index + 1)"
        var playlistDescription = ""
        var trackIDs: [UInt32] = []

        childLoop: while hasChunk(reader, before: chunk.end), let child = readChunkHeader(reader) {
            switch child.tag {
            case "mhod":
                guard let mhodType = try? reader.readUInt32() else { break }
                switch mhodType {
                case 1:
                    if let name = readStringMhod(reader, chunk: child), !name.isEmpty {
                        playlistName = name
                    }
                case 3:
                    if let description = readStringMhod(reader, chunk: child), !description.isEmpty {
                        playlistDescription = description
                    }
                case 50, 51:
                    isSmart = true
                default:
                    break
                }
            case "mhip":
                let childLength = child.end - child.start
                var trackIDOffset: Int?
                if childLength >= 28 {
                    trackIDOffset = 0x18
                } else if childLength >= 24 {
                    trackIDOffset = 0x14
                }
                if let trackIDOffset {
                    reader.seek(to: child.start + trackIDOffset)
                    if let trackID = try? reader.readUInt32(), trackID > 0 {
                        trackIDs.append(trackID)
                    }
                }
            default:
                break childLoop
            }
            reader.seek(to: child.end)
        }

        let normalizedName = playlistName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalizedName == "videos" || normalizedName == "filmes" {
            isVideo = true
        } else if normalizedName == "podcasts" {
            isPodcast = true
        }

        if !isMaster && isFolder {
            return nil
        }

        return iPodPlaylist(
            id: UInt32(clamping: index + 1),
            name: playlistName,
            isMaster: isMaster,
            trackIDs: trackIDs,
            playlistDescription: playlistDescription,
            sortOrder: sortOrder,
            isPodcast: isPodcast,
            isFolder: isFolder,
            isSmart: isSmart,
            isVideo: isVideo
        )
    }
}
