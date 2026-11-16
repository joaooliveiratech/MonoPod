import Foundation

public enum ReverseSyncScope: Sendable, Equatable {
    case selected([iPodTrack])
    case album(name: String, tracks: [iPodTrack])
    case playlist(name: String, tracks: [iPodTrack])
    case allTracks([iPodTrack])

    public var tracks: [iPodTrack] {
        switch self {
        case .selected(let tracks): return tracks
        case .album(_, let tracks): return tracks
        case .playlist(_, let tracks): return tracks
        case .allTracks(let tracks): return tracks
        }
    }

    public var count: Int {
        tracks.count
    }

    public func localizedTitle(isPortuguese: Bool) -> String {
        switch self {
        case .selected(let tracks):
            return "\(tracks.count) \(isPortuguese ? "faixa(s) selecionada(s)" : "selected track(s)")"
        case .album(let name, let tracks):
            return "\(name) (\(tracks.count) \(isPortuguese ? "faixas" : "tracks"))"
        case .playlist(let name, let tracks):
            return "\(name) (\(tracks.count) \(isPortuguese ? "faixas" : "tracks"))"
        case .allTracks(let tracks):
            return "\(tracks.count) \(isPortuguese ? "músicas (Biblioteca completa)" : "tracks (Full library)")"
        }
    }

    @MainActor
    public var title: String {
        localizedTitle(isPortuguese: LocalizationManager.shared.language == .portuguese)
    }

    public var suggestedPlaylistName: String? {
        switch self {
        case .album(let name, _): return name
        case .playlist(let name, _): return name
        default: return nil
        }
    }
}

public enum ReverseSyncFolderFormat: String, CaseIterable, Identifiable, Sendable {
    case artistAlbum = "artist_album"
    case artistAlbumFlat = "artist_album_flat"
    case artistOnly = "artist_only"
    case flat = "flat"

    public var id: String { rawValue }

    public func localizedLabel(isPortuguese: Bool) -> String {
        switch self {
        case .artistAlbum:
            return isPortuguese ? "Artista / Álbum / Faixa - Título" : "Artist / Album / Track - Title"
        case .artistAlbumFlat:
            return isPortuguese ? "Artista - Álbum / Faixa - Título" : "Artist - Album / Track - Title"
        case .artistOnly:
            return isPortuguese ? "Artista / Faixa - Título" : "Artist / Track - Title"
        case .flat:
            return isPortuguese ? "Pasta única (Artista - Título)" : "Single folder (Artist - Title)"
        }
    }

    public func previewPath(for track: iPodTrack) -> String {
        let artist = track.artist.isEmpty ? "Unknown Artist" : track.artist
        let album = track.album.isEmpty ? "Unknown Album" : track.album
        let title = track.title.isEmpty ? "Track" : track.title
        let ext = track.fileFormat.isEmpty ? "mp3" : track.fileFormat
        let numPrefix = track.trackNumber > 0 ? String(format: "%02d - ", track.trackNumber) : ""

        switch self {
        case .artistAlbum:
            return "\(artist)/\(album)/\(numPrefix)\(title).\(ext)"
        case .artistAlbumFlat:
            return "\(artist) - \(album)/\(numPrefix)\(title).\(ext)"
        case .artistOnly:
            return "\(artist)/\(numPrefix)\(title).\(ext)"
        case .flat:
            return "\(artist) - \(title).\(ext)"
        }
    }
}

public enum ReverseSyncDestinationMode: String, CaseIterable, Identifiable, Sendable {
    case folderOnly = "folder_only"
    case folderAndAppleMusic = "folder_and_apple_music"

    public var id: String { rawValue }

    public func localizedLabel(isPortuguese: Bool) -> String {
        switch self {
        case .folderOnly:
            return isPortuguese ? "Apenas pasta no Mac" : "Mac Folder Only"
        case .folderAndAppleMusic:
            return isPortuguese ? "Pasta no Mac + Apple Music" : "Mac Folder + Apple Music"
        }
    }
}

public struct ReverseSyncConfiguration: Sendable {
    public var scope: ReverseSyncScope
    public var destinationFolder: URL
    public var destinationMode: ReverseSyncDestinationMode
    public var folderFormat: ReverseSyncFolderFormat
    public var createPlaylistInAppleMusic: Bool
    public var appleMusicPlaylistName: String?
    public var embedArtworkAndLyrics: Bool

    public init(
        scope: ReverseSyncScope,
        destinationFolder: URL,
        destinationMode: ReverseSyncDestinationMode = .folderOnly,
        folderFormat: ReverseSyncFolderFormat = .artistAlbum,
        createPlaylistInAppleMusic: Bool = false,
        appleMusicPlaylistName: String? = nil,
        embedArtworkAndLyrics: Bool = true
    ) {
        self.scope = scope
        self.destinationFolder = destinationFolder
        self.destinationMode = destinationMode
        self.folderFormat = folderFormat
        self.createPlaylistInAppleMusic = createPlaylistInAppleMusic
        self.appleMusicPlaylistName = appleMusicPlaylistName
        self.embedArtworkAndLyrics = embedArtworkAndLyrics
    }
}

public struct ReverseSyncProgress: Sendable {
    public let currentTrackIndex: Int
    public let totalTracks: Int
    public let currentTrackTitle: String
    public let currentTrackArtist: String
    public let fractionCompleted: Double
    public let isImportingToAppleMusic: Bool

    public init(
        currentTrackIndex: Int,
        totalTracks: Int,
        currentTrackTitle: String,
        currentTrackArtist: String,
        fractionCompleted: Double,
        isImportingToAppleMusic: Bool = false
    ) {
        self.currentTrackIndex = currentTrackIndex
        self.totalTracks = totalTracks
        self.currentTrackTitle = currentTrackTitle
        self.currentTrackArtist = currentTrackArtist
        self.fractionCompleted = fractionCompleted
        self.isImportingToAppleMusic = isImportingToAppleMusic
    }
}

public struct ReverseSyncResult: Sendable {
    public let totalRequested: Int
    public let successfullyExported: Int
    public let failedCount: Int
    public let importedToAppleMusic: Int
    public let destinationFolder: URL
    public let exportedFiles: [URL]
    public let errorMessages: [String]

    public init(
        totalRequested: Int,
        successfullyExported: Int,
        failedCount: Int,
        importedToAppleMusic: Int,
        destinationFolder: URL,
        exportedFiles: [URL],
        errorMessages: [String] = []
    ) {
        self.totalRequested = totalRequested
        self.successfullyExported = successfullyExported
        self.failedCount = failedCount
        self.importedToAppleMusic = importedToAppleMusic
        self.destinationFolder = destinationFolder
        self.exportedFiles = exportedFiles
        self.errorMessages = errorMessages
    }
}
