import Foundation

public enum LibraryTab: String, CaseIterable, Identifiable, Sendable {
    case allSongs = "songs"
    case artists = "artists"
    case albums = "albums"
    case audiobooks = "audiobooks"
    case podcasts = "podcasts"
    case playlists = "playlists"
    case videos = "videos"
    case settings = "settings"

    public var id: String { rawValue }

    @MainActor
    public func title(loc: LocalizationManager) -> String {
        switch self {
        case .allSongs: return loc.tr(.songs)
        case .artists: return loc.tr(.artists)
        case .albums: return loc.tr(.albums)
        case .audiobooks: return loc.tr(.audiobooks)
        case .podcasts: return loc.tr(.podcasts)
        case .playlists: return loc.tr(.playlists)
        case .videos: return loc.tr(.videos)
        case .settings: return loc.tr(.settings)
        }
    }

    public var iconName: String {
        switch self {
        case .allSongs: return "music.note"
        case .artists: return "music.mic"
        case .albums: return "square.stack"
        case .audiobooks: return "books.vertical"
        case .podcasts: return "antenna.radiowaves.left.and.right"
        case .playlists: return "list.bullet.rectangle"
        case .videos: return "film.stack"
        case .settings: return "gearshape"
        }
    }
}

public enum VideoFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "all"
    case movies = "movies"
    case tvShows = "tvShows"
    case musicVideos = "musicVideos"

    public var id: String { rawValue }

    @MainActor
    public func title(loc: LocalizationManager) -> String {
        switch self {
        case .all: return loc.tr(.allVideos)
        case .movies: return loc.tr(.movies)
        case .tvShows: return loc.tr(.tvShows)
        case .musicVideos: return loc.tr(.musicVideos)
        }
    }

    public var iconName: String {
        switch self {
        case .all: return "film"
        case .movies: return "popcorn"
        case .tvShows: return "tv"
        case .musicVideos: return "music.note.tv"
        }
    }
}

public enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
    case general = "general"
    case hardware = "hardware"
    case maintenance = "maintenance"

    public var id: String { rawValue }

    @MainActor
    public func title(loc: LocalizationManager) -> String {
        switch self {
        case .general:
            return loc.language == .portuguese ? "Geral" : "General"
        case .hardware:
            return loc.language == .portuguese ? "Hardware & Specs" : "Hardware & Specs"
        case .maintenance:
            return loc.language == .portuguese ? "Manutenção" : "Maintenance"
        }
    }

    public var iconName: String {
        switch self {
        case .general: return "gearshape"
        case .hardware: return "ipod"
        case .maintenance: return "wrench.and.screwdriver"
        }
    }
}

public struct ArtistInfo: Identifiable, Hashable, Sendable {
    public var id: String { name }
    public let name: String
    public let trackCount: Int
    public let albumCount: Int

    public init(name: String, trackCount: Int, albumCount: Int) {
        self.name = name
        self.trackCount = trackCount
        self.albumCount = albumCount
    }
}

public enum TrackSortField: String, CaseIterable, Identifiable, Sendable {
    case trackNumber = "trackNumber"
    case title = "title"
    case artist = "artist"
    case album = "album"
    case fileFormat = "fileFormat"
    case duration = "duration"

    public var id: String { rawValue }

    @MainActor
    public func title(loc: LocalizationManager) -> String {
        switch self {
        case .trackNumber: return loc.tr(.colIndex)
        case .title: return loc.tr(.colTitle)
        case .artist: return loc.tr(.colArtist)
        case .album: return loc.tr(.colAlbum)
        case .fileFormat: return loc.tr(.colFormat)
        case .duration: return loc.tr(.colDuration)
        }
    }
}

public enum DisplayMode: String, CaseIterable, Identifiable, Sendable {
    case table = "Lista"
    case grid = "Grade"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .table: return "list.bullet"
        case .grid: return "square.grid.2x2"
        }
    }
}

public struct AlbumInfo: Identifiable, Hashable, Sendable {
    public var id: String { "\(title)|\(artist)" }
    public let title: String
    public let artist: String
    public let year: Int
    public let trackCount: Int
    public let representativeTrack: iPodTrack?

    public init(title: String, artist: String, year: Int, trackCount: Int, representativeTrack: iPodTrack? = nil) {
        self.title = title
        self.artist = artist
        self.year = year
        self.trackCount = trackCount
        self.representativeTrack = representativeTrack
    }
}

public enum ArtworkSearchScope: String, CaseIterable, Identifiable, Sendable {
    case missingOnly
    case selectedOnly
    case all

    public var id: String { rawValue }

    @MainActor
    public func title(loc: LocalizationManager) -> String {
        switch self {
        case .missingOnly: return loc.tr(.searchArtworkScopeMissing)
        case .selectedOnly: return loc.tr(.searchArtworkScopeSelected)
        case .all: return loc.tr(.searchArtworkScopeAll)
        }
    }
}

public enum ArtworkSearchMediaCategory: String, CaseIterable, Identifiable, Sendable {
    case music
    case audiobooks
    case podcasts
    case videos
    case all

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .music: return "music.note"
        case .audiobooks: return "book.fill"
        case .podcasts: return "antenna.radiowaves.left.and.right"
        case .videos: return "film"
        case .all: return "square.stack.3d.up.fill"
        }
    }

    public func localizedLabel(isPortuguese: Bool) -> String {
        switch self {
        case .music: return isPortuguese ? "Músicas" : "Music"
        case .audiobooks: return isPortuguese ? "Audiolivros" : "Audiobooks"
        case .podcasts: return isPortuguese ? "Podcasts" : "Podcasts"
        case .videos: return isPortuguese ? "Vídeos" : "Videos"
        case .all: return isPortuguese ? "Todas as Mídias" : "All Media"
        }
    }
}

public enum BackgroundMediaDomain: String, Sendable {
    case music
    case audiobook
    case podcast
    case video
    case general

    public var iconName: String {
        switch self {
        case .music: return "music.note"
        case .audiobook: return "book.fill"
        case .podcast: return "antenna.radiowaves.left.and.right"
        case .video: return "film"
        case .general: return "arrow.triangle.2.circlepath"
        }
    }

    @MainActor
    public func localizedLabel(isPortuguese: Bool) -> String {
        switch self {
        case .music: return isPortuguese ? "Música" : "Music"
        case .audiobook: return isPortuguese ? "Audiolivro" : "Audiobook"
        case .podcast: return isPortuguese ? "Podcast" : "Podcast"
        case .video: return isPortuguese ? "Vídeo" : "Video"
        case .general: return isPortuguese ? "Geral" : "General"
        }
    }
}

public struct BackgroundSyncTask: Identifiable, Sendable {
    public let id: UUID
    public var title: String
    public var detail: String
    public var progress: Double // 0.0 to 1.0, or negative for indeterminate
    public var mediaDomain: BackgroundMediaDomain
    public var isCancellable: Bool

    public init(
        id: UUID = UUID(),
        title: String,
        detail: String = "",
        progress: Double = 0.0,
        mediaDomain: BackgroundMediaDomain = .general,
        isCancellable: Bool = true
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.progress = progress
        self.mediaDomain = mediaDomain
        self.isCancellable = isCancellable
    }
}

