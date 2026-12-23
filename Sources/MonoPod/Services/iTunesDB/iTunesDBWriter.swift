import Foundation

public nonisolated enum iTunesDBWriteError: LocalizedError, Sendable {
    case missingFirewireGUID

    public var errorDescription: String? {
        ServiceLocalization.text(
            "Cannot sign iTunesDB: missing iPod FireWire GUID. Reconnect your iPod via USB and try again.",
            "Não foi possível assinar o iTunesDB: FireWire GUID do iPod ausente. Reconecte o iPod via USB e tente novamente."
        )
    }
}

public nonisolated final class iTunesDBWriter: Sendable {
    public init() {}

    private struct AlbumEntry {
        let id: UInt32
        let name: String
        let artist: String
        let repDBTrackID: UInt64
    }

    private struct ArtistEntry {
        let id: UInt32
        let name: String
    }

    public func write(library: iPodLibrary, firewireID: Data? = nil, requireSignature: Bool = false) throws -> Data {
        let hasValidFirewireID = (firewireID?.count ?? 0) >= 8
        if requireSignature && !hasValidFirewireID {
            throw iTunesDBWriteError.missingFirewireGUID
        }

        let writer = BinaryWriter(capacity: 131072)
        let ref = library.referenceInfo ?? ITunesDBReferenceInfo()
        let id0x24 = ref.id0x24
        let trackIDs = effectiveTrackIDs(for: library.tracks)

        let (albums, albumMap) = buildAlbumIndex(tracks: library.tracks, trackIDs: trackIDs)
        let (artists, artistMap) = buildArtistIndex(tracks: library.tracks)
        let playlists = playlistsWithSpecialLists(library: library, trackIDs: trackIDs)

        let mhbdHeaderSize = 244
        writer.writeFourCC("mhbd")
        writer.writeUInt32(UInt32(mhbdHeaderSize))
        let mhbdTotalLengthOffset = writer.count
        writer.writeUInt32(0)
        writer.writeUInt32(1)
        writer.writeUInt32(max(library.version, ref.version, 0x30))
        writer.writeUInt32(8)
        writer.writeUInt64(library.dbID != 0 ? library.dbID : ref.dbID)
        writer.writeUInt16(ref.platform)
        writer.writeUInt16(ref.unk0x22)
        writer.writeUInt64(id0x24)
        writer.writeUInt32(0)
        let effectiveHashingScheme: UInt16 = hasValidFirewireID
            ? (library.hashingScheme != 0 ? library.hashingScheme : Hash58.hashingScheme)
            : 0
        writer.writeUInt16(effectiveHashingScheme)
        writer.padWithZeros(from: 0, toLength: mhbdHeaderSize)

        if ref.unk0x32.count == 20 {
            for (index, byte) in ref.unk0x32.enumerated() {
                writer.patchUInt8(at: 0x32 + index, value: byte)
            }
        }
        if ref.libPersistentID != 0 {
            writer.patchUInt64(at: 0x48, value: ref.libPersistentID)
        }
        writer.patchUInt32(at: 0x50, value: ref.unk0x50)
        writer.patchUInt32(at: 0x54, value: ref.unk0x54)
        writer.patchUInt32(at: 0x6C, value: UInt32(bitPattern: Int32(TimeZone.current.secondsFromGMT())))

        writeTracksDataset(tracks: library.tracks, trackIDs: trackIDs, albumMap: albumMap, artistMap: artistMap, id0x24: id0x24, writer: writer)
        writePlaylistsDataset(datasetType: 3, playlists: playlists, tracks: library.tracks, trackIDs: trackIDs, writer: writer)
        writePlaylistsDataset(datasetType: 2, playlists: playlists, tracks: library.tracks, trackIDs: trackIDs, writer: writer)
        writeAlbumsDataset(albums: albums, writer: writer)
        writeArtistsDataset(artists: artists, writer: writer)
        writeEmptyListDataset(datasetType: 6, listTag: "mhlt", writer: writer)
        writeEmptyListDataset(datasetType: 10, listTag: "mhlt", writer: writer)
        writeEmptyListDataset(datasetType: 5, listTag: "mhlp", writer: writer)

        writer.patchLength(at: mhbdTotalLengthOffset, since: 0)

        var finalData = writer.data
        if let firewireID, firewireID.count >= 8 {
            try Hash58.writeHash58(itdbData: &finalData, firewireID: firewireID)
        }
        return finalData
    }

    private func effectiveTrackIDs(for tracks: [iPodTrack]) -> [UInt32] {
        tracks.enumerated().map { index, track in
            track.id == 0 ? UInt32(clamping: index + 1) : track.id
        }
    }

    private func playlistsWithSpecialLists(library: iPodLibrary, trackIDs: [UInt32]) -> [iPodPlaylist] {
        var playlists = library.playlists

        if let masterIndex = playlists.firstIndex(where: { $0.isMaster }) {
            playlists[masterIndex].trackIDs = trackIDs
        } else {
            playlists.insert(iPodPlaylist(name: "iPod", isMaster: true, trackIDs: trackIDs), at: 0)
        }

        let podcastTrackIDs = zip(library.tracks, trackIDs).filter { $0.0.isPodcast }.map(\.1)
        if !podcastTrackIDs.isEmpty {
            if let podcastIndex = playlists.firstIndex(where: { $0.isPodcast }) {
                playlists[podcastIndex].trackIDs = podcastTrackIDs
            } else {
                playlists.append(iPodPlaylist(name: "Podcasts", trackIDs: podcastTrackIDs, isPodcast: true))
            }
        }

        let audiobookTrackIDs = zip(library.tracks, trackIDs).filter { $0.0.isAudiobook }.map(\.1)
        if !audiobookTrackIDs.isEmpty {
            let audiobookIndex = playlists.firstIndex { playlist in
                let name = playlist.name.lowercased()
                return playlist.isAudiobook || name == "audiobooks" || name == "livros em áudio"
            }
            if let audiobookIndex {
                playlists[audiobookIndex].trackIDs = audiobookTrackIDs
                playlists[audiobookIndex].isAudiobook = true
            } else {
                playlists.append(iPodPlaylist(name: "Audiobooks", trackIDs: audiobookTrackIDs, isAudiobook: true))
            }
        }

        return playlists
    }

    private func albumKey(for track: iPodTrack) -> String {
        let albumName = track.album.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(albumName)__#__\(albumArtistName(for: track).lowercased())"
    }

    private func albumArtistName(for track: iPodTrack) -> String {
        (track.albumArtist.isEmpty ? track.artist : track.albumArtist).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func artistKey(for track: iPodTrack) -> String {
        track.artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func buildAlbumIndex(tracks: [iPodTrack], trackIDs: [UInt32]) -> ([AlbumEntry], [String: UInt32]) {
        var albumsByKey: [String: (name: String, artist: String, representativeTrackID: UInt64)] = [:]

        for (track, trackID) in zip(tracks, trackIDs) {
            let key = albumKey(for: track)
            guard albumsByKey[key] == nil else { continue }
            let albumName = track.album.trimmingCharacters(in: .whitespacesAndNewlines)
            let albumArtist = albumArtistName(for: track)
            albumsByKey[key] = (
                name: albumName.isEmpty ? "Unknown Album" : albumName,
                artist: albumArtist.isEmpty ? "Unknown Artist" : albumArtist,
                representativeTrackID: UInt64(trackID)
            )
        }

        var entries: [AlbumEntry] = []
        var map: [String: UInt32] = [:]
        for (offset, key) in albumsByKey.keys.sorted().enumerated() {
            guard let info = albumsByKey[key] else { continue }
            let albumID = UInt32(clamping: offset + 1)
            entries.append(AlbumEntry(id: albumID, name: info.name, artist: info.artist, repDBTrackID: info.representativeTrackID))
            map[key] = albumID
        }
        return (entries, map)
    }

    private func buildArtistIndex(tracks: [iPodTrack]) -> ([ArtistEntry], [String: UInt32]) {
        var artistNamesByKey: [String: String] = [:]
        for track in tracks {
            let key = artistKey(for: track)
            guard !key.isEmpty, artistNamesByKey[key] == nil else { continue }
            artistNamesByKey[key] = track.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        var entries: [ArtistEntry] = []
        var map: [String: UInt32] = [:]
        for (offset, key) in artistNamesByKey.keys.sorted().enumerated() {
            guard let name = artistNamesByKey[key] else { continue }
            let artistID = UInt32(clamping: offset + 1)
            entries.append(ArtistEntry(id: artistID, name: name))
            map[key] = artistID
        }
        return (entries, map)
    }

    private func startMHSD(datasetType: UInt32, writer: BinaryWriter) -> (start: Int, totalLengthOffset: Int) {
        let start = writer.count
        let headerSize = 96
        writer.writeFourCC("mhsd")
        writer.writeUInt32(UInt32(headerSize))
        let totalLengthOffset = writer.count
        writer.writeUInt32(0)
        writer.writeUInt32(datasetType)
        writer.padWithZeros(from: start, toLength: headerSize)
        return (start, totalLengthOffset)
    }

    private func writeListHeader(tag: String, count: Int, writer: BinaryWriter) {
        let start = writer.count
        let headerSize = 92
        writer.writeFourCC(tag)
        writer.writeUInt32(UInt32(headerSize))
        writer.writeUInt32(UInt32(clamping: count))
        writer.padWithZeros(from: start, toLength: headerSize)
    }

    private func writeDataset(type: UInt32, listTag: String, count: Int, writer: BinaryWriter, items: () -> Void) {
        let (start, totalLengthOffset) = startMHSD(datasetType: type, writer: writer)
        writeListHeader(tag: listTag, count: count, writer: writer)
        items()
        writer.patchLength(at: totalLengthOffset, since: start)
    }

    private func writeTracksDataset(
        tracks: [iPodTrack],
        trackIDs: [UInt32],
        albumMap: [String: UInt32],
        artistMap: [String: UInt32],
        id0x24: UInt64,
        writer: BinaryWriter
    ) {
        writeDataset(type: 1, listTag: "mhlt", count: tracks.count, writer: writer) {
            for (track, trackID) in zip(tracks, trackIDs) {
                writeTrackItem(
                    track: track,
                    trackID: trackID,
                    albumID: albumMap[albumKey(for: track)] ?? 0,
                    artistID: artistMap[artistKey(for: track)] ?? 0,
                    id0x24: id0x24,
                    writer: writer
                )
            }
        }
    }

    private func writeTrackItem(
        track: iPodTrack,
        trackID: UInt32,
        albumID: UInt32,
        artistID: UInt32,
        id0x24: UInt64,
        writer: BinaryWriter
    ) {
        let mhitStart = writer.count
        let mhitHeaderSize = 584

        let format = track.fileFormat.lowercased()
        let isVideo = track.isVideo || format == "m4v" || format == "mp4"
        let isM4A = isVideo || ["m4a", "m4b", "aac", "alac"].contains(format)
        let isWAV = format == "wav"
        let isAIFF = format == "aif" || format == "aiff"
        let isMP3 = !isM4A && !isWAV && !isAIFF
        let fileTypeCode = isM4A ? "mp4 " : (isWAV ? "wav " : (isAIFF ? "aif " : "mp3 "))

        let dateAddedTimestamp = MacEpoch.timestamp(from: track.dateAdded)
        let sampleRate = UInt32(clamping: track.sampleRate > 0 ? track.sampleRate : 44100)
        let hasArtwork = track.artworkID > 0
        let artworkSize: UInt32 = track.artworkSize > 0 ? track.artworkSize : (hasArtwork ? 204800 : 0)
        let playedMark: UInt8 = track.isPodcast && track.isUnplayed ? 2 : 1
        let mediaType: UInt32 = track.isAudiobook ? 0x08 : track.mediaType

        writer.writeFourCC("mhit")
        writer.writeUInt32(UInt32(mhitHeaderSize))
        let mhitTotalLengthOffset = writer.count
        writer.writeUInt32(0)
        let mhodCountOffset = writer.count
        writer.writeUInt32(0)

        writer.writeUInt32(trackID)
        writer.writeUInt32(1)
        writer.writeFourCC(fileTypeCode)
        writer.writeUInt8(0)
        writer.writeUInt8(isMP3 ? 1 : 0)
        writer.writeUInt8(0)
        writer.writeUInt8(UInt8(min(100, max(0, track.rating))))

        writer.writeUInt32(dateAddedTimestamp)
        writer.writeUInt32(track.fileSize)
        writer.writeUInt32(clampedUInt32(track.durationMs))
        writer.writeUInt32(clampedUInt32(track.trackNumber))
        writer.writeUInt32(clampedUInt32(track.totalTracks))
        writer.writeUInt32(clampedUInt32(track.year))
        writer.writeUInt32(clampedUInt32(track.bitrate))
        writer.writeUInt32(sampleRate << 16)

        // 0x40 volume adjustment (-255 to +255), 0x44 start time, 0x48 stop time
        writer.writeInt32(Int32(clamping: min(255, max(-255, track.volumeAdjustment))))
        writer.writeUInt32(0)
        writer.writeUInt32(0)
        // 0x4C Sound Check (applied by the iPod when Settings ▸ Sound Check is on)
        writer.writeUInt32(track.soundCheck)

        writer.writeUInt32(clampedUInt32(track.playCount))
        writer.writeUInt32(clampedUInt32(track.playCount))
        writer.writeUInt32(0)
        writer.writeUInt32(clampedUInt32(max(1, track.discNumber)))
        writer.writeUInt32(clampedUInt32(max(1, track.totalDiscs)))
        writer.writeUInt32(0)
        writer.writeUInt32(dateAddedTimestamp)
        writer.writeUInt32(clampedUInt32(track.bookmarkTimeMs))

        writer.writeUInt64(UInt64(trackID))
        writer.writeUInt8(1)
        writer.writeUInt8(0)
        writer.writeUInt16(0)
        writer.writeUInt16(hasArtwork ? 1 : 0)
        writer.writeUInt16(0xFFFF)
        writer.writeUInt32(artworkSize)
        writer.writeUInt32(0)
        writer.writeUInt32(Float(sampleRate).bitPattern)
        writer.writeUInt32(dateAddedTimestamp)

        writer.writeUInt16(isMP3 ? 0x000C : 0x0033)
        writer.writeZeros(count: 18)
        writer.writeUInt8(hasArtwork ? 1 : 2)
        writer.writeUInt8(track.skipWhenShuffling || track.isAudiobook ? 1 : 0)
        writer.writeUInt8(track.rememberPlaybackPosition || track.isAudiobook ? 1 : 0)
        writer.writeUInt8(track.isPodcast ? 1 : 0)
        writer.writeUInt64(UInt64(trackID))

        writer.writeUInt8(track.hasLyrics ? 1 : 0)
        writer.writeUInt8(track.movieFlag > 0 || track.isVideo ? 1 : 0)
        writer.writeUInt8(playedMark)
        writer.writeZeros(count: 5) // 0xB3..0xB7 (unk21 + unk22)

        // Gapless playback fields (0xB8..0xCC)
        let effectiveSampleCount: UInt64 = track.sampleCount > 0
            ? track.sampleCount
            : (!track.isVideo && track.durationMs > 0 ? (UInt64(track.durationMs) * UInt64(sampleRate)) / 1000 : 0)
        let effectiveGaplessFlag: UInt16 = track.gaplessTrackFlag > 0
            ? track.gaplessTrackFlag
            : (effectiveSampleCount > 0 && !track.isVideo ? 1 : 0)

        writer.writeUInt32(track.pregap)              // 0xB8: pregap
        writer.writeUInt64(effectiveSampleCount)      // 0xBC: sampleCount
        writer.writeUInt32(0)                         // 0xC4: unk25
        writer.writeUInt32(track.postgap)             // 0xC8: postgap
        writer.writeUInt32(1)                         // 0xCC: unk27 (hardware audio/encoding flag)

        writer.writeUInt32(mediaType)                 // 0xD0
        writer.writeUInt32(clampedUInt32(track.seasonNumber)) // 0xD4
        writer.writeUInt32(clampedUInt32(track.episodeNumber)) // 0xD8
        writer.writeZeros(count: 28)                  // 0xDC..0xF7
        writer.writeUInt32(track.gaplessData)         // 0xF8: gaplessData
        writer.writeUInt32(0)                         // 0xFC: unk38
        writer.writeUInt16(effectiveGaplessFlag)      // 0x100: gaplessTrackFlag
        writer.writeUInt16(effectiveGaplessFlag)      // 0x102: gaplessAlbumFlag
        writer.writeZeros(count: 28)                  // 0x104..0x11F

        writer.writeUInt32(albumID)
        writer.writeUInt64(id0x24)
        writer.writeUInt32(track.fileSize)
        writer.writeUInt32(0)
        writer.writeUInt64(0x0000808080808080)
        writer.writeZeros(count: 36)

        writer.writeUInt32(track.artworkID)
        writer.writeUInt32(0)
        writer.writeUInt32(1)
        writer.writeZeros(count: 116)

        writer.writeUInt32(artistID)
        writer.writeZeros(count: 16)
        writer.writeUInt32(artistID)
        writer.padWithZeros(from: mhitStart, toLength: mhitHeaderSize)

        let fileTypeDescription: String
        if track.isVideo {
            fileTypeDescription = "MPEG-4 video file"
        } else if format == "alac" {
            fileTypeDescription = "Apple Lossless audio file"
        } else if isM4A {
            fileTypeDescription = "AAC audio file"
        } else if isWAV {
            fileTypeDescription = "WAV audio file"
        } else if isAIFF {
            fileTypeDescription = "AIFF audio file"
        } else {
            fileTypeDescription = "MPEG audio file"
        }
        var stringFields: [(type: UInt32, text: String)] = [
            (1, track.title),
            (2, track.ipodPath),
            (3, track.album),
            (4, track.artist),
            (5, track.genre),
            (6, fileTypeDescription),
            (12, track.composer),
            (14, track.videoDescription),
            (19, track.tvShow),
            (31, track.tvShow),
            (20, track.tvEpisode),
            (21, track.tvNetwork)
        ]
        if track.albumArtist != track.artist {
            stringFields.append((22, track.albumArtist))
        }
        stringFields.append((15, track.podcastEnclosureURL))
        stringFields.append((16, track.podcastRSSURL))

        var mhodCount: UInt32 = 0
        for field in stringFields where !field.text.isEmpty {
            writeStringMhod(type: field.type, string: field.text, writer: writer)
            mhodCount += 1
        }

        writer.patchLength(at: mhitTotalLengthOffset, since: mhitStart)
        writer.patchUInt32(at: mhodCountOffset, value: mhodCount)
    }

    private func clampedUInt32(_ value: Int) -> UInt32 {
        UInt32(clamping: max(0, value))
    }

    private func writePlaylistsDataset(
        datasetType: UInt32,
        playlists: [iPodPlaylist],
        tracks: [iPodTrack],
        trackIDs: [UInt32],
        writer: BinaryWriter
    ) {
        writeDataset(type: datasetType, listTag: "mhlp", count: playlists.count, writer: writer) {
            for (index, playlist) in playlists.enumerated() {
                if playlist.isPodcast {
                    writePodcastPlaylist(playlist: playlist, tracks: tracks, trackIDs: trackIDs, index: index, writer: writer)
                } else {
                    writePlaylist(playlist: playlist, index: index, writer: writer)
                }
            }
        }
    }

    private func writePlaylistHeader(
        playlist: iPodPlaylist,
        index: Int,
        itemCount: Int,
        isPodcast: Bool,
        timestamp: UInt32,
        writer: BinaryWriter
    ) -> (start: Int, totalLengthOffset: Int) {
        let start = writer.count
        let headerSize = 108
        let playlistID = playlist.id == 0 ? UInt64(index + 1) : UInt64(playlist.id)

        writer.writeFourCC("mhyp")
        writer.writeUInt32(UInt32(headerSize))
        let totalLengthOffset = writer.count
        writer.writeUInt32(0)
        let numChildrenOffset = writer.count
        writer.writeUInt32(1)
        writer.writeUInt32(UInt32(clamping: itemCount))
        writer.writeUInt8(!isPodcast && playlist.isMaster ? 1 : 0)
        writer.writeZeros(count: 3)
        writer.writeUInt32(timestamp)
        writer.writeUInt64(playlistID)
        writer.writeUInt32(0)
        writer.writeUInt16(1)
        var kindFlags: UInt16 = isPodcast ? 1 : 0
        if playlist.isSmart {
            kindFlags |= 0x0002
        }
        writer.writeUInt16(kindFlags)
        writer.writeUInt32(isPodcast && playlist.sortOrder == 0 ? 24 : playlist.sortOrder)
        writer.padWithZeros(from: start, toLength: 0x50)
        writer.writeUInt16(!isPodcast && playlist.isVideo ? 2 : 0)
        writer.padWithZeros(from: start, toLength: headerSize)

        var childCount: UInt32 = 1
        writeStringMhod(type: 1, string: playlist.name, writer: writer)
        if !playlist.playlistDescription.isEmpty {
            childCount += 1
            writeStringMhod(type: 3, string: playlist.playlistDescription, writer: writer)
        }
        if playlist.isSmart {
            childCount += 2
            writeSmartPlaylistPrefsMhod(definition: playlist.smartDefinition, writer: writer)
            writeSmartPlaylistRulesMhod(definition: playlist.smartDefinition, writer: writer)
        }
        if childCount > 1 {
            writer.patchUInt32(at: numChildrenOffset, value: childCount)
        }
        return (start, totalLengthOffset)
    }

    private func writeSmartPlaylistPrefsMhod(definition: SmartPlaylistDefinition?, writer: BinaryWriter) {
        let start = writer.count
        let headerSize = 24
        let totalSize = 96 // 24-byte mhod header + 72-byte smart playlist preferences payload
        writer.writeFourCC("mhod")
        writer.writeUInt32(UInt32(headerSize))
        writer.writeUInt32(UInt32(totalSize))
        writer.writeUInt32(50)
        writer.writeZeros(count: 8)

        let hasRules = !(definition?.rules.isEmpty ?? true)
        let limitVal = definition?.limit ?? 0
        let hasLimits = limitVal > 0

        let (limitSort, reverseSort): (UInt8, UInt8) = {
            guard let sort = definition?.sortBy else { return (0x03, 0) }
            switch sort {
            case .random:        return (0x02, 0)
            case .title:         return (0x03, 0)
            case .artist:        return (0x05, 0)
            case .year:          return (0x09, 0)
            case .recentlyAdded: return (0x10, 1)
            case .mostPlayed:    return (0x14, 1)
            case .rating:        return (0x17, 1)
            }
        }()

        writer.writeUInt8(1)                      // 0x18: liveUpdate = 1
        writer.writeUInt8(hasRules ? 1 : 0)       // 0x19: checkRules
        writer.writeUInt8(hasLimits ? 1 : 0)      // 0x1A: checkLimits
        writer.writeUInt8(0x03)                   // 0x1B: limitType = songs (0x03)
        writer.writeUInt8(limitSort)              // 0x1C: limitSort
        writer.writeZeros(count: 3)               // 0x1D..0x1F
        writer.writeUInt32(UInt32(clamping: max(0, limitVal))) // 0x20: limitValue
        writer.writeUInt8(0)                      // 0x24: matchCheckedOnly
        writer.writeUInt8(reverseSort)            // 0x25: reverseLimitSort
        writer.padWithZeros(from: start, toLength: totalSize)
    }

    private func writeSmartPlaylistRulesMhod(definition: SmartPlaylistDefinition?, writer: BinaryWriter) {
        let start = writer.count
        let headerSize = 24
        writer.writeFourCC("mhod")
        writer.writeUInt32(UInt32(headerSize))
        let totalLengthOffset = writer.count
        writer.writeUInt32(0)
        writer.writeUInt32(51)
        writer.writeZeros(count: 8)

        let rules = definition?.rules ?? []
        let matchAll = definition?.matchAllRules ?? true

        // SLst header (136 bytes, big-endian integers)
        writer.writeFourCC("SLst")
        writer.writeUInt32(UInt32(0x00010001).bigEndian)
        writer.writeUInt32(UInt32(clamping: rules.count).bigEndian)
        writer.writeUInt32(UInt32(matchAll ? 0 : 1).bigEndian)
        writer.writeZeros(count: 120)

        for rule in rules {
            writeSmartRuleRecord(rule, writer: writer)
        }

        writer.patchLength(at: totalLengthOffset, since: start)
    }

    private func writeSmartRuleRecord(_ rule: SmartRule, writer: BinaryWriter) {
        let isStringField: Bool
        let fieldID: UInt32
        switch rule.field {
        case .title:         fieldID = 0x02; isStringField = true
        case .album:         fieldID = 0x03; isStringField = true
        case .artist:        fieldID = 0x04; isStringField = true
        case .genre:         fieldID = 0x08; isStringField = true
        case .year:          fieldID = 0x07; isStringField = false
        case .dateAddedDays: fieldID = 0x10; isStringField = false
        case .playCount:     fieldID = 0x16; isStringField = false
        case .rating:        fieldID = 0x19; isStringField = false
        }

        let action: UInt32
        if isStringField {
            action = (rule.op == .equals) ? 0x01000001 : 0x01000002
        } else if rule.field == .dateAddedDays {
            action = 0x00000200 // in the last
        } else {
            switch rule.op {
            case .equals:             action = 0x00000001
            case .greaterThanOrEqual: action = 0x00000010
            case .lessThanOrEqual:    action = 0x00000040
            case .inRange:            action = 0x00000100
            case .contains:           action = 0x00000001
            }
        }

        writer.writeUInt32(fieldID.bigEndian)
        writer.writeUInt32(action.bigEndian)
        writer.writeZeros(count: 44)

        if isStringField {
            let utf16BE = rule.stringValue.data(using: .utf16BigEndian) ?? Data()
            writer.writeUInt32(UInt32(clamping: utf16BE.count).bigEndian)
            writer.writeBytes(utf16BE)
        } else {
            writer.writeUInt32(UInt32(0x44).bigEndian) // 68-byte numeric/date rule payload
            if rule.field == .dateAddedDays {
                let seconds = Int64(max(1, rule.intValue)) * 86_400
                writer.writeUInt64(UInt64(0x2DAE2DAE2DAE2DAE).bigEndian)
                writer.writeUInt64(UInt64(bitPattern: -seconds).bigEndian)
                writer.writeUInt64(UInt64(86_400).bigEndian)
                writer.writeUInt64(UInt64(0x2DAE2DAE2DAE2DAE).bigEndian)
                writer.writeUInt64(0)
                writer.writeUInt64(UInt64(1).bigEndian)
                writer.writeZeros(count: 20)
            } else {
                let fromVal = UInt64(clamping: max(0, rule.intValue))
                let toVal = UInt64(clamping: max(rule.intValue, rule.op == .inRange ? rule.intValueSecondary : rule.intValue))
                writer.writeUInt64(fromVal.bigEndian)
                writer.writeUInt64(0)
                writer.writeUInt64(UInt64(1).bigEndian)
                writer.writeUInt64(toVal.bigEndian)
                writer.writeUInt64(0)
                writer.writeUInt64(UInt64(1).bigEndian)
                writer.writeZeros(count: 20)
            }
        }
    }

    private func writePlaylist(playlist: iPodPlaylist, index: Int, writer: BinaryWriter) {
        let timestamp = MacEpoch.timestamp(from: Date())
        let (start, totalLengthOffset) = writePlaylistHeader(
            playlist: playlist,
            index: index,
            itemCount: playlist.trackIDs.count,
            isPodcast: false,
            timestamp: timestamp,
            writer: writer
        )

        for (position, trackID) in playlist.trackIDs.enumerated() {
            writePlaylistItem(groupID: 0, trackID: trackID, timestamp: timestamp, parentGroupID: 0, position: position, writer: writer)
        }

        writer.patchLength(at: totalLengthOffset, since: start)
    }

    private func writePodcastPlaylist(
        playlist: iPodPlaylist,
        tracks: [iPodTrack],
        trackIDs: [UInt32],
        index: Int,
        writer: BinaryWriter
    ) {
        let timestamp = MacEpoch.timestamp(from: Date())
        let tracksByID = Dictionary(zip(trackIDs, tracks), uniquingKeysWith: { first, _ in first })

        var episodesByShow: [String: [(trackID: UInt32, track: iPodTrack)]] = [:]
        var showOrder: [String] = []
        for trackID in playlist.trackIDs {
            guard let track = tracksByID[trackID] else { continue }
            let show = track.podcastShow.isEmpty ? "Podcast" : track.podcastShow
            if episodesByShow[show] == nil {
                showOrder.append(show)
            }
            episodesByShow[show, default: []].append((trackID, track))
        }
        let episodeCount = episodesByShow.values.reduce(0) { $0 + $1.count }

        let (start, totalLengthOffset) = writePlaylistHeader(
            playlist: playlist,
            index: index,
            itemCount: showOrder.count + episodeCount,
            isPodcast: true,
            timestamp: timestamp,
            writer: writer
        )

        var nextGroupID: UInt32 = 8000
        for showName in showOrder {
            nextGroupID += 1
            let showGroupID = nextGroupID

            let showItemStart = writer.count
            let showItemLengthOffset = writeMhipHeader(
                totalLength: 0,
                groupFlag: 256,
                groupID: showGroupID,
                trackID: 0,
                timestamp: 0,
                parentGroupID: 0,
                writer: writer
            )
            writeStringMhod(type: 1, string: showName, writer: writer)
            writer.patchLength(at: showItemLengthOffset, since: showItemStart)

            for (position, episode) in (episodesByShow[showName] ?? []).enumerated() {
                nextGroupID += 1
                writePlaylistItem(
                    groupID: nextGroupID,
                    trackID: episode.trackID,
                    timestamp: timestamp,
                    parentGroupID: showGroupID,
                    position: position,
                    writer: writer
                )
            }
        }

        writer.patchLength(at: totalLengthOffset, since: start)
    }

    private static let mhipHeaderSize: UInt32 = 76
    private static let positionMhodSize: UInt32 = 44

    @discardableResult
    private func writeMhipHeader(
        totalLength: UInt32,
        groupFlag: UInt16,
        groupID: UInt32,
        trackID: UInt32,
        timestamp: UInt32,
        parentGroupID: UInt32,
        writer: BinaryWriter
    ) -> Int {
        let start = writer.count
        writer.writeFourCC("mhip")
        writer.writeUInt32(Self.mhipHeaderSize)
        let totalLengthOffset = writer.count
        writer.writeUInt32(totalLength)
        writer.writeUInt32(1)
        writer.writeUInt16(groupFlag)
        writer.writeUInt16(0)
        writer.writeUInt32(groupID)
        writer.writeUInt32(trackID)
        writer.writeUInt32(timestamp)
        writer.writeUInt32(parentGroupID)
        writer.padWithZeros(from: start, toLength: Int(Self.mhipHeaderSize))
        return totalLengthOffset
    }

    private func writePlaylistItem(
        groupID: UInt32,
        trackID: UInt32,
        timestamp: UInt32,
        parentGroupID: UInt32,
        position: Int,
        writer: BinaryWriter
    ) {
        writeMhipHeader(
            totalLength: Self.mhipHeaderSize + Self.positionMhodSize,
            groupFlag: 0,
            groupID: groupID,
            trackID: trackID,
            timestamp: timestamp,
            parentGroupID: parentGroupID,
            writer: writer
        )
        writePositionMhod(position: UInt32(clamping: position + 1), writer: writer)
    }

    private func writePositionMhod(position: UInt32, writer: BinaryWriter) {
        let start = writer.count
        writer.writeFourCC("mhod")
        writer.writeUInt32(24)
        writer.writeUInt32(Self.positionMhodSize)
        writer.writeUInt32(100)
        writer.writeZeros(count: 8)
        writer.writeUInt32(position)
        writer.padWithZeros(from: start, toLength: Int(Self.positionMhodSize))
    }

    private func writeAlbumsDataset(albums: [AlbumEntry], writer: BinaryWriter) {
        writeDataset(type: 4, listTag: "mhla", count: albums.count, writer: writer) {
            for album in albums {
                let start = writer.count
                writer.writeFourCC("mhia")
                writer.writeUInt32(88)
                let totalLengthOffset = writer.count
                writer.writeUInt32(0)
                let childCountOffset = writer.count
                writer.writeUInt32(0)
                writer.writeUInt32(album.id)
                writer.writeUInt64(album.repDBTrackID)
                writer.writeUInt32(2)
                writer.padWithZeros(from: start, toLength: 88)

                var childCount: UInt32 = 0
                for (type, text) in [(UInt32(200), album.name), (201, album.artist)] where !text.isEmpty {
                    writeStringMhod(type: type, string: text, writer: writer)
                    childCount += 1
                }

                writer.patchLength(at: totalLengthOffset, since: start)
                writer.patchUInt32(at: childCountOffset, value: childCount)
            }
        }
    }

    private func writeArtistsDataset(artists: [ArtistEntry], writer: BinaryWriter) {
        writeDataset(type: 8, listTag: "mhli", count: artists.count, writer: writer) {
            for artist in artists {
                let start = writer.count
                writer.writeFourCC("mhii")
                writer.writeUInt32(80)
                let totalLengthOffset = writer.count
                writer.writeUInt32(0)
                writer.writeUInt32(1)
                writer.writeUInt32(artist.id)
                writer.writeUInt64(UInt64(artist.id))
                writer.writeUInt32(2)
                writer.padWithZeros(from: start, toLength: 80)

                writeStringMhod(type: 300, string: artist.name, writer: writer)
                writer.patchLength(at: totalLengthOffset, since: start)
            }
        }
    }

    private func writeEmptyListDataset(datasetType: UInt32, listTag: String, writer: BinaryWriter) {
        writeDataset(type: datasetType, listTag: listTag, count: 0, writer: writer) {}
    }

    private func writeStringMhod(type: UInt32, string: String, writer: BinaryWriter) {
        guard let utf16Data = string.data(using: .utf16LittleEndian) else { return }
        let headerSize = 24

        writer.writeFourCC("mhod")
        writer.writeUInt32(UInt32(headerSize))
        writer.writeUInt32(UInt32(clamping: headerSize + 16 + utf16Data.count))
        writer.writeUInt32(type)
        writer.writeZeros(count: 8)
        writer.writeUInt32(1)
        writer.writeUInt32(UInt32(clamping: utf16Data.count))
        writer.writeUInt32(1)
        writer.writeUInt32(0)
        writer.writeBytes(utf16Data)
    }
}
