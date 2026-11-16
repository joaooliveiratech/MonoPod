import Foundation

public struct iPodTrack: Identifiable, Sendable, Hashable {
    public var id: UInt32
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
    public var ipodPath: String
    public var fileFormat: String
    public var dateAdded: Date
    public var playCount: Int
    public var rating: Int
    public var artworkID: UInt32
    public var artworkCount: Int
    public var artworkSize: UInt32
    public var hasLyrics: Bool
    public var movieFlag: UInt8
    public var mediaType: UInt32
    public var seasonNumber: Int
    public var episodeNumber: Int
    public var tvShow: String
    public var tvEpisode: String
    public var tvNetwork: String
    public var videoDescription: String
    public var rememberPlaybackPosition: Bool
    public var skipWhenShuffling: Bool
    public var isUnplayed: Bool
    public var podcastEnclosureURL: String
    public var podcastRSSURL: String
    public var bookmarkTimeMs: Int
    /// iTunesDB Sound Check value (mhit offset 0x4C). `X = 1000 * 10^(-gainDB / 10)`; 0 means "not analyzed".
    public var soundCheck: UInt32
    /// Track volume adjustment (-255 to +255, where 0 is 100% normal volume, -255 is -100% / -12dB).
    public var volumeAdjustment: Int
    /// Gapless playback encoder pregap in samples (mhit offset 0xB8).
    public var pregap: UInt32
    /// Total valid audio samples for gapless playback (mhit offset 0xBC).
    public var sampleCount: UInt64
    /// Gapless playback encoder postgap/padding in samples (mhit offset 0xC8).
    public var postgap: UInt32
    /// Gapless audio payload byte size (mhit offset 0xF8).
    public var gaplessData: UInt32
    /// Gapless track flag (mhit offset 0x100: 1 = gapless enabled).
    public var gaplessTrackFlag: UInt16

    public init(
        id: UInt32 = 0,
        title: String = "Unknown Title",
        artist: String = "Unknown Artist",
        album: String = "Unknown Album",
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
        ipodPath: String = "",
        fileFormat: String = "mp3",
        dateAdded: Date = Date(),
        playCount: Int = 0,
        rating: Int = 0,
        artworkID: UInt32 = 0,
        artworkCount: Int = 0,
        artworkSize: UInt32 = 0,
        hasLyrics: Bool = false,
        movieFlag: UInt8 = 0,
        mediaType: UInt32 = 0x01,
        seasonNumber: Int = 0,
        episodeNumber: Int = 0,
        tvShow: String = "",
        tvEpisode: String = "",
        tvNetwork: String = "",
        videoDescription: String = "",
        rememberPlaybackPosition: Bool? = nil,
        skipWhenShuffling: Bool? = nil,
        isUnplayed: Bool = true,
        podcastEnclosureURL: String = "",
        podcastRSSURL: String = "",
        bookmarkTimeMs: Int = 0,
        soundCheck: UInt32 = 0,
        volumeAdjustment: Int = 0,
        pregap: UInt32 = 0,
        sampleCount: UInt64 = 0,
        postgap: UInt32 = 0,
        gaplessData: UInt32 = 0,
        gaplessTrackFlag: UInt16 = 0
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.albumArtist = albumArtist.isEmpty ? artist : albumArtist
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
        self.ipodPath = ipodPath
        self.fileFormat = fileFormat
        self.dateAdded = dateAdded
        self.playCount = playCount
        self.rating = rating
        self.artworkID = artworkID
        self.artworkCount = artworkCount > 0 ? artworkCount : (artworkID > 0 ? 1 : 0)
        self.artworkSize = artworkSize
        self.hasLyrics = hasLyrics
        self.movieFlag = movieFlag
        self.mediaType = mediaType
        self.seasonNumber = seasonNumber
        self.episodeNumber = episodeNumber
        self.tvShow = tvShow
        self.tvEpisode = tvEpisode
        self.tvNetwork = tvNetwork
        self.videoDescription = videoDescription
        let resumesByDefault = Self.isVideo(movieFlag: movieFlag, mediaType: mediaType)
            || Self.isPodcast(mediaType: mediaType)
            || Self.isAudiobook(mediaType: mediaType, fileFormat: fileFormat)
        self.rememberPlaybackPosition = rememberPlaybackPosition ?? resumesByDefault
        self.skipWhenShuffling = skipWhenShuffling ?? resumesByDefault
        self.isUnplayed = isUnplayed
        self.podcastEnclosureURL = podcastEnclosureURL
        self.podcastRSSURL = podcastRSSURL
        self.bookmarkTimeMs = bookmarkTimeMs
        self.soundCheck = soundCheck
        self.volumeAdjustment = volumeAdjustment
        self.pregap = pregap
        self.sampleCount = sampleCount
        self.postgap = postgap
        self.gaplessData = gaplessData
        self.gaplessTrackFlag = gaplessTrackFlag
    }

    private static func isVideo(movieFlag: UInt8, mediaType: UInt32) -> Bool {
        movieFlag == 1 || mediaType == 0x02 || mediaType == 0x20 || mediaType == 0x40 || mediaType == 0x06
    }

    private static func isPodcast(mediaType: UInt32) -> Bool {
        mediaType == 0x04 || mediaType == 0x06
    }

    private static func isAudiobook(mediaType: UInt32, fileFormat: String) -> Bool {
        mediaType == 0x08 || fileFormat.lowercased() == "m4b"
    }

    public static func formatClock(milliseconds: Int) -> String {
        let totalSeconds = max(0, milliseconds / 1000)
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }

    public static func formatClock(seconds: Double) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "0:00" }
        return formatClock(milliseconds: Int(seconds * 1000))
    }

    public var isVideo: Bool {
        Self.isVideo(movieFlag: movieFlag, mediaType: mediaType)
    }

    public var isPodcast: Bool {
        Self.isPodcast(mediaType: mediaType)
    }

    public var isAudioPodcast: Bool {
        mediaType == 0x04
    }

    public var hasArtwork: Bool {
        artworkID > 0 || artworkCount > 0
    }

    public var isVideoPodcast: Bool {
        mediaType == 0x06
    }

    public var isAudiobook: Bool {
        Self.isAudiobook(mediaType: mediaType, fileFormat: fileFormat)
    }

    public var podcastShow: String {
        if !album.isEmpty && album != "Unknown Album" {
            return album
        }
        return artist.isEmpty ? "Podcast" : artist
    }

    public var videoKind: VideoKind {
        if mediaType == 0x40 { return .tvShow }
        if mediaType == 0x20 { return .musicVideo }
        if mediaType == 0x02 || movieFlag == 1 || mediaType == 0x06 { return .movie }
        return .none
    }

    public var formattedDuration: String {
        Self.formatClock(milliseconds: durationMs)
    }

    public var formattedBookmark: String {
        guard bookmarkTimeMs > 0 else { return "0:00" }
        return Self.formatClock(milliseconds: bookmarkTimeMs)
    }

    public var bookmarkProgress: Double {
        guard durationMs > 0, bookmarkTimeMs > 0 else { return 0.0 }
        return min(1.0, max(0.0, Double(bookmarkTimeMs) / Double(durationMs)))
    }

    public var formattedSize: String {
        let mb = Double(fileSize) / (1024.0 * 1024.0)
        return String(format: "%.1f MB", mb)
    }

    public var formattedBitrate: String {
        guard bitrate > 0 else { return "—" }
        return "\(bitrate) kbps"
    }
}

public enum VideoKind: UInt32, CaseIterable, Identifiable, Sendable {
    case none = 0x01
    case movie = 0x02
    case musicVideo = 0x20
    case tvShow = 0x40

    public var id: UInt32 { rawValue }

    @MainActor
    public func title(loc: LocalizationManager) -> String {
        switch self {
        case .none: return loc.tr(.songs)
        case .movie: return loc.tr(.movies)
        case .musicVideo: return loc.tr(.musicVideos)
        case .tvShow: return loc.tr(.tvShows)
        }
    }

    public var titlePT: String {
        switch self {
        case .none: return "Música"
        case .movie: return "Filme"
        case .musicVideo: return "Videoclipe"
        case .tvShow: return "Série"
        }
    }

    public var titleEN: String {
        switch self {
        case .none: return "Music"
        case .movie: return "Movie"
        case .musicVideo: return "Music Video"
        case .tvShow: return "TV Show"
        }
    }

    public var iconName: String {
        switch self {
        case .none: return "music.note"
        case .movie: return "film"
        case .musicVideo: return "music.note.tv"
        case .tvShow: return "tv"
        }
    }
}

public struct iPodPlaylist: Identifiable, Sendable, Hashable {
    public var id: UInt32
    public var name: String
    public var isMaster: Bool
    public var trackIDs: [UInt32]
    public var playlistDescription: String
    public var sortOrder: UInt32
    public var isPodcast: Bool
    public var isFolder: Bool
    public var isSmart: Bool
    public var isVideo: Bool
    public var isAudiobook: Bool
    public var smartDefinition: SmartPlaylistDefinition?

    public init(
        id: UInt32 = 0,
        name: String,
        isMaster: Bool = false,
        trackIDs: [UInt32] = [],
        playlistDescription: String = "",
        sortOrder: UInt32 = 0,
        isPodcast: Bool = false,
        isFolder: Bool = false,
        isSmart: Bool = false,
        isVideo: Bool = false,
        isAudiobook: Bool = false,
        smartDefinition: SmartPlaylistDefinition? = nil
    ) {
        self.id = id
        self.name = name
        self.isMaster = isMaster
        self.trackIDs = trackIDs
        self.playlistDescription = playlistDescription
        self.sortOrder = sortOrder
        self.isPodcast = isPodcast
        self.isFolder = isFolder
        self.isSmart = isSmart
        self.isVideo = isVideo
        self.isAudiobook = isAudiobook
        self.smartDefinition = smartDefinition
    }
}

public struct ITunesDBReferenceInfo: Sendable {
    public var version: UInt32
    public var dbID: UInt64
    public var platform: UInt16
    public var unk0x22: UInt16
    public var id0x24: UInt64
    public var unk0x32: Data
    public var libPersistentID: UInt64
    public var unk0x50: UInt32
    public var unk0x54: UInt32
    public var mhitHeaderSize: UInt32

    public init(
        version: UInt32 = 0x30,
        dbID: UInt64 = 0x0123456789ABCDEF,
        platform: UInt16 = 1,
        unk0x22: UInt16 = 611,
        id0x24: UInt64 = UInt64.random(in: 1...UInt64.max),
        unk0x32: Data = Data(repeating: 0, count: 20),
        libPersistentID: UInt64 = 0,
        unk0x50: UInt32 = 1,
        unk0x54: UInt32 = 15,
        mhitHeaderSize: UInt32 = 584
    ) {
        self.version = version
        self.dbID = dbID
        self.platform = platform
        self.unk0x22 = unk0x22
        self.id0x24 = id0x24
        self.unk0x32 = unk0x32
        self.libPersistentID = libPersistentID
        self.unk0x50 = unk0x50
        self.unk0x54 = unk0x54
        self.mhitHeaderSize = mhitHeaderSize
    }
}

public struct iPodLibrary: Sendable {
    public var tracks: [iPodTrack]
    public var playlists: [iPodPlaylist]
    public var dbID: UInt64
    public var version: UInt32
    public var hashingScheme: UInt16
    public var referenceInfo: ITunesDBReferenceInfo?

    public init(
        tracks: [iPodTrack] = [],
        playlists: [iPodPlaylist] = [],
        dbID: UInt64 = 0x0123456789ABCDEF,
        version: UInt32 = 0x30,
        hashingScheme: UInt16 = 1,
        referenceInfo: ITunesDBReferenceInfo? = nil
    ) {
        self.tracks = tracks
        self.playlists = playlists
        self.dbID = dbID
        self.version = version
        self.hashingScheme = hashingScheme
        self.referenceInfo = referenceInfo
    }

    public var masterPlaylist: iPodPlaylist? {
        playlists.first(where: { $0.isMaster })
    }
}

nonisolated enum MacEpoch {
    private static let secondsFrom1904To1970: TimeInterval = 2_082_844_800

    static func date(fromTimestamp timestamp: UInt32) -> Date? {
        let unixTime = TimeInterval(timestamp) - secondsFrom1904To1970
        return unixTime > 0 ? Date(timeIntervalSince1970: unixTime) : nil
    }

    static func timestamp(from date: Date) -> UInt32 {
        let seconds = date.timeIntervalSince1970 + secondsFrom1904To1970
        guard seconds.isFinite else { return 0 }
        return UInt32(clamping: Int64(max(0, min(seconds, TimeInterval(UInt32.max)))))
    }
}
