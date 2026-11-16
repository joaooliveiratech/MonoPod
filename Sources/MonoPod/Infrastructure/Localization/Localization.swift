import Foundation
import Combine

public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case english = "en"
    case portuguese = "pt"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .english:
            return "English"
        case .portuguese:
            return "Português"
        }
    }
}

public enum L10nKey: Sendable {
    case library
    case songs
    case artists
    case albums
    case playlists
    case allPlaylists
    case videos
    case podcasts
    case addPodcast
    case podcastShows
    case podcastEpisodes
    case noPodcastsFound
    case noPodcastsDetail
    case enterPodcastRSS
    case pasteRSSOrAppleLink
    case loadFeed
    case downloadToIPod
    case downloadingEpisode(String)
    case episodeAlreadyOnIPod
    case markAsPlayed
    case markAsUnplayed
    case unplayedBadge(Int)
    case movies
    case tvShows
    case musicVideos
    case allVideos
    case addVideos
    case convertVideo
    case seasonNumber
    case episodeNumber
    case showTitle
    case episodeTitle
    case videoPreview
    case captureVideoFrame
    case searchTVMazePoster
    case noVideosFound
    case noVideosDetail
    case videoQualityProfile
    case hardwareConversionProgress(String)
    case videoUnsupportedDevice
    case colDescription
    case searchVideosPlaceholder
    case poster
    case settings
    case storage
    case used
    case freeOf(String)
    case refresh
    case eject
    case ejectTooltip
    case ejectSuccess
    case ejectFailed(String)
    case syncInProgressWarning
    case sync
    case syncTooltip
    case syncSuccess
    case browseFolder
    case noDeviceConnected
    case connectIPodPrompt
    case version(String)

    case searchPlaceholder
    case addSongs
    case convertAudio
    case viewModeList
    case viewModeGrid

    case colIndex
    case colTitle
    case colArtist
    case colAlbum
    case colFormat
    case colDuration

    case noSongsFound
    case noSongsDetail
    case noArtistsFound
    case noArtistsDetail
    case noAlbumsFound
    case noPlaylistsFound
    case noPlaylistsDetail
    case playlistEmpty

    case backToAlbums
    case backToArtists
    case backToPlaylists
    case albumPlural(Int)
    case trackPlural(Int)
    case minPlural(Int)
    case playlistLabel
    case unknownArtist
    case unknownAlbum

    case confirmImportTitle
    case confirmImportSubtitle(Int)
    case filesToRecord
    case cancel
    case confirm
    case syncToIPod
    case unsupportedAudioFormat
    case duplicatesSkipped(Int)
    case allDuplicatesAlert
    case confirmImportWithDuplicates(Int, Int)
    case songsAddedSuccess(Int)
    case songsImportPartial(Int, Int)
    case errorSavingIPod(String)

    case editSongTitle
    case editSongSubtitle
    case trackTitle
    case trackArtist
    case trackAlbum
    case trackAlbumArtist
    case trackGenre
    case trackComposer
    case trackYear
    case trackNumberLabel
    case discNumberLabel
    case trackRating
    case artworkSection
    case changeArtwork
    case removeArtwork
    case searchArtworkHD
    case searchArtworkModalTitle
    case searchArtworkModalSubtitle
    case searchArtworkScopeMissing
    case searchArtworkScopeSelected
    case searchArtworkScopeAll
    case searchArtworkProviders
    case searchArtworkStart
    case searchArtworkSearching(String)
    case searchArtworkProgress(Int, Int, Int)
    case searchArtworkFoundSuccess(Int)
    case searchArtworkNoneFound
    case searchArtworkCancel
    case searchArtworkDone
    case searchArtworkOnlineSingle
    case searchArtworkOnlineSearching
    case searchArtworkOnlineFound
    case searchArtworkOnlineNotFound
    case searchArtworkShort
    case autoFetchArtworkOnImportTitle
    case autoFetchArtworkOnImportSubtitle
    case missingArtworkBannerTitle(Int)
    case missingArtworkBannerSubtitle
    case saveChanges
    case deleteTrack
    case deleteTrackConfirmTitle
    case deleteTrackConfirmMessage(String)
    case deleteConfirmButton
    case trackUpdatedSuccess
    case trackDeletedSuccess
    case playPreview
    case pausePreview
    case playingViaMacSpeakers
    case closePreview

    case lyrics
    case lyricsViewerTitle
    case lyricsTabMetadata
    case lyricsTabLyrics
    case lyricsPlaceholder
    case lyricsCount(Int, Int)
    case pasteLyrics
    case clearLyrics
    case noLyricsAvailable
    case addLyrics
    case editLyrics
    case viewLyrics
    case ipodLyricsTip
    case lyricsLoading
    case lyricsSavedSuccess

    case settingsTitle
    case languageSection
    case languageLabel
    case deviceInfoSection
    case hardwareModel
    case modelIdentifier
    case deviceGeneration
    case totalCapacity
    case availableSpace
    case usedSpace
    case filesystemFormat
    case serialNumber
    case firewireGUID
    case firmwareBuild
    case songsInLibrary
    case deviceToolsSection
    case restoreBackupButton
    case restoreBackupDescription
    case exportBackupButton
    case exportBackupSuccess
    case restoreFromFileButton
    case restoreFromFileSuccess
    case backupSectionSubtitle
    case restoreConfirmTitle
    case restoreConfirmMessage
    case restoreSuccessTitle
    case restoreSuccessMessage
    case restoreFailedTitle
    case restoreFailedMessage
    case noBackupFound
    case appInfoSection

    case goToAlbum
    case goToArtist

    case newPlaylist
    case newPlaylistTitle
    case newPlaylistPrompt
    case playlistNamePlaceholder
    case createPlaylistButton
    case renamePlaylist
    case renamePlaylistTitle
    case editPlaylist
    case editPlaylistTitle
    case editPlaylistSubtitle
    case playlistDescriptionPlaceholder
    case playlistSortOrder
    case sortOrderManual
    case sortOrderTitle
    case sortOrderAlbum
    case sortOrderArtist
    case playlistArtworkSection
    case playlistUpdatedSuccess
    case chooseArtwork
    case deletePlaylist
    case deletePlaylistConfirmTitle
    case deletePlaylistConfirmMessage(String)
    case addToPlaylist
    case removeFromPlaylist
    case addSongsToPlaylist
    case addSongsToPlaylistTitle(String)
    case searchSongsPlaceholder
    case selectSongsToAdd
    case playlistCreatedSuccess(String)
    case playlistRenamedSuccess
    case playlistDeletedSuccess
    case songsAddedToPlaylistSuccess(Int)
    case songRemovedFromPlaylistSuccess

    case playAll
    case shuffle
    case syncError(String)
    case saveChangesError(String)
    case deleteSongError(String)
    case createPlaylistError(String)
    case updatePlaylistError(String)
    case deletePlaylistError(String)
    case addTracksError(String)
    case removeTrackError(String)

    case menuFile
    case menuControls
    case menuView
    case menuNewPlaylist
    case menuImportSongs
    case menuSettings
    case menuEject
    case menuRefresh
    case menuShowAsList
    case menuShowAsGrid
    case menuSearch
    case menuPlayPause
    case menuNextTrack
    case menuPreviousTrack
    case menuConvertAudio
    case menuReverseSync
    case menuSearchArtwork
    case menuSyncNow
    case menuGetInfo


    case audiobooks
    case noAudiobooksFound
    case noAudiobooksDetail
    case addAudiobooks
    case playbackSpeed
    case bookmarkPosition
    case resumeFromBookmark
    case resetBookmark
    case markAsCompleted
    case bookmarkedAt(String)
    case editAudiobookTitle
    case editAudiobookSubtitle
    case bookTitle
    case author
    case narrator
    case seriesOrCollection
    case deleteAudiobook
    case audiobookDeletedSuccess
    case audiobookFeaturesNote

    // Reverse Sync
    case reverseSync
    case exportToMac
    case exportToAppleMusic
    case exportSelectedSongs
    case exportAllSongs
    case exportAlbum
    case exportPlaylist
    case reverseSyncTitle
    case reverseSyncSubtitle
    case destinationMode
    case destinationFolder
    case chooseFolder
    case folderStructure
    case importToAppleMusicToggle
    case createAppleMusicPlaylistToggle
    case appleMusicPlaylistName
    case embedArtworkLyricsToggle
    case startExport
    case exportingProgress(Int, Int)
    case exportSuccessTitle
    case exportSuccessMessage(Int, String)
    case exportSuccessAppleMusic(Int)
    case showInFinder
    case openAppleMusic
    case runInBackground
    case exportFailed(String)
    case noTracksToExport
    case done

    // Duplicate Tracks Detector & Cleaner
    case duplicateDetector
    case duplicateDetectorTitle
    case duplicateDetectorSubtitle
    case scanDuplicates
    case scanningDuplicates
    case scanningFiles
    case noDuplicatesFoundTitle
    case noDuplicatesFoundSubtitle
    case identicalFileMatch
    case sameTitleAndDurationMatch
    case keeperBadge
    case duplicateBadge
    case swapKeeperTooltip
    case confirmDeleteDuplicatesTitle
    case confirmDeleteDuplicatesMessage(Int, String)
    case cleaningDuplicates
    case cleaningDuplicatesSuccess(Int, String)
    case selectAll
    case deselectAll
    case filterAll
    case filterIdenticalOnly
    case filterMetadataOnly
    case menuFindDuplicates
    case scanDuplicatesTooltip
    case cleanDuplicatesButton(Int, String)
    case keepBestQuality

    // S.M.A.R.T. HDD / Flash Inspector
    case diskHealthInspector
    case diskHealthInspectorTitle
    case diskHealthInspectorSubtitle
    case reallocatedSectorsTitle
    case pendingSectorsTitle
    case powerOnHoursTitle
    case temperatureTitle
    case retractsTitle
    case startStopsTitle
    case surfaceScanTitle
    case startSurfaceScan
    case stopSurfaceScan
    case scanningSurface
    case diagnosticAssistantTitle
    case logManualDiagnostics
    case refreshDiagnostics
    case backupRecommended
    case storageTechnologyLabel
    case healthStatusLabel
    case menuDiskHealth
}

@MainActor
public final class LocalizationManager: ObservableObject {
    public static let shared = LocalizationManager()

    private let userDefaultsKey = "monopod_language_preference"

    @Published public var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: userDefaultsKey)
        }
    }

    public init() {
        let saved = UserDefaults.standard.string(forKey: userDefaultsKey)
        if let saved, let lang = AppLanguage(rawValue: saved) {
            self.language = lang
        } else {
            self.language = .english
        }
    }

    public func tr(_ key: L10nKey) -> String {
        switch language {
        case .english:
            return translateEN(key)
        case .portuguese:
            return translatePT(key)
        }
    }

    public func english(_ english: String, portuguese: String) -> String {
        language == .portuguese ? portuguese : english
    }

    public func bilingual(_ english: String, _ portuguese: String) -> String {
        language == .portuguese ? portuguese : english
    }

    private func translateEN(_ key: L10nKey) -> String {
        switch key {
        case .library: return "LIBRARY"
        case .songs: return "Songs"
        case .artists: return "Artists"
        case .albums: return "Albums"
        case .playlists: return "Playlists"
        case .allPlaylists: return "All Playlists"
        case .videos: return "Videos"
        case .podcasts: return "Podcasts"
        case .addPodcast: return "Add Podcast"
        case .podcastShows: return "Shows"
        case .podcastEpisodes: return "Episodes"
        case .noPodcastsFound: return "No Podcasts on iPod"
        case .noPodcastsDetail: return "Add an RSS feed or Apple Podcasts link to download episodes directly to your iPod."
        case .enterPodcastRSS: return "Podcast Feed RSS URL"
        case .pasteRSSOrAppleLink: return "Paste RSS URL or Apple Podcasts link (e.g. https://podcasts.apple.com/...)"
        case .loadFeed: return "Load Feed"
        case .downloadToIPod: return "Download to iPod"
        case .downloadingEpisode(let title): return "Downloading \(title)..."
        case .episodeAlreadyOnIPod: return "On iPod"
        case .markAsPlayed: return "Mark as Played"
        case .markAsUnplayed: return "Mark as Unplayed"
        case .unplayedBadge(let count): return "\(count) unplayed"
        case .movies: return "Movies"
        case .tvShows: return "TV Shows"
        case .musicVideos: return "Music Videos"
        case .allVideos: return "All Videos"
        case .addVideos: return "Add Videos"
        case .convertVideo: return "Convert Video"
        case .seasonNumber: return "Season #"
        case .episodeNumber: return "Episode #"
        case .showTitle: return "Show Title"
        case .episodeTitle: return "Episode Title"
        case .videoPreview: return "Video Preview"
        case .captureVideoFrame: return "Capture Frame from Video"
        case .searchTVMazePoster: return "Search Poster on TVMaze"
        case .noVideosFound: return "No Videos Found"
        case .noVideosDetail: return "Videos stored on your iPod will appear here."
        case .videoQualityProfile: return "Video Profile"
        case .hardwareConversionProgress(let status): return "Hardware transcoding: \(status)"
        case .videoUnsupportedDevice: return "Connected iPod does not support video playback."
        case .colDescription: return "Description"
        case .poster: return "Poster"
        case .settings: return "Settings"
        case .storage: return "Storage"
        case .used: return "Used"
        case .freeOf(let total): return "free of \(total)"
        case .refresh: return "Refresh"
        case .eject: return "Eject"
        case .ejectTooltip: return "Safely Eject iPod"
        case .ejectSuccess: return "iPod safely ejected! You may disconnect the cable."
        case .ejectFailed(let err): return "Failed to eject iPod: \(err)"
        case .syncInProgressWarning: return "Sync in progress! Please wait until sync finishes before disconnecting or ejecting the iPod."
        case .sync: return "Sync"
        case .syncTooltip: return "Synchronize changes with iPod"
        case .syncSuccess: return "iPod synchronized successfully!"
        case .browseFolder: return "Browse Folder..."
        case .noDeviceConnected: return "No iPod Connected"
        case .connectIPodPrompt: return "Connect an iPod via USB to manage its library."
        case .version(let v): return "MonoPod v\(v)"

        case .searchPlaceholder: return "Search songs, albums, artists..."
        case .searchVideosPlaceholder: return "Search videos, movies, shows..."
        case .addSongs: return "Add Songs"
        case .convertAudio: return "Convert Audio"
        case .viewModeList: return "List View"
        case .viewModeGrid: return "Grid View"

        case .colIndex: return "#"
        case .colTitle: return "Title"
        case .colArtist: return "Artist"
        case .colAlbum: return "Album"
        case .colFormat: return "Format"
        case .colDuration: return "Duration"

        case .noSongsFound: return "No Songs Found"
        case .noSongsDetail: return "Songs stored on your iPod will appear here."
        case .noArtistsFound: return "No Artists Found"
        case .noArtistsDetail: return "Artists from your iPod library will appear here."
        case .noAlbumsFound: return "No Albums Found"
        case .noPlaylistsFound: return "No Playlists on iPod"
        case .noPlaylistsDetail: return "Playlists synced from iTunes or created on the device will appear here."
        case .playlistEmpty: return "This playlist is empty"

        case .backToAlbums: return "Albums"
        case .backToArtists: return "All Artists"
        case .backToPlaylists: return "Playlists"
        case .albumPlural(let n): return "\(n) \(n == 1 ? "album" : "albums")"
        case .trackPlural(let n): return "\(n) \(n == 1 ? "song" : "songs")"
        case .minPlural(let n): return "\(n) min"
        case .playlistLabel: return "PLAYLIST"
        case .unknownArtist: return "Unknown Artist"
        case .unknownAlbum: return "Unknown Album"

        case .confirmImportTitle: return "Add Music to iPod"
        case .confirmImportSubtitle(let count):
            return "\(count) audio \(count == 1 ? "file is" : "files are") ready to be transferred to your iPod."
        case .filesToRecord: return "Tracks to transfer:"
        case .cancel: return "Cancel"
        case .confirm: return "Confirm"
        case .syncToIPod: return "Transfer to iPod"
        case .unsupportedAudioFormat: return "No supported audio files found (.mp3, .m4a, .m4b, .aac, .wav)."
        case .duplicatesSkipped(let count):
            return "\(count) duplicate \(count == 1 ? "song was" : "songs were") skipped."
        case .allDuplicatesAlert:
            return "All selected audio files already exist in your iPod library."
        case .confirmImportWithDuplicates(let count, let dupes):
            return "\(count) new \(count == 1 ? "track" : "tracks") ready to transfer (\(dupes) duplicate \(dupes == 1 ? "song" : "songs") skipped)."
        case .songsAddedSuccess(let count):
            return count == 1 ? "1 song added successfully!" : "\(count) songs added successfully!"
        case .songsImportPartial(let imported, let failed):
            let impStr = imported == 1 ? "1 song imported." : "\(imported) songs imported."
            let failStr = failed == 1 ? "1 file failed." : "\(failed) files failed."
            return "\(impStr) \(failStr)"
        case .errorSavingIPod(let err):
            return "Error saving to iPod: \(err)"

        case .editSongTitle: return "Edit Track Info..."
        case .editSongSubtitle: return "Modify song details and album artwork stored on your iPod."
        case .trackTitle: return "Title"
        case .trackArtist: return "Artist"
        case .trackAlbum: return "Album"
        case .trackAlbumArtist: return "Album Artist"
        case .trackGenre: return "Genre"
        case .trackComposer: return "Composer"
        case .trackYear: return "Year"
        case .trackNumberLabel: return "Track #"
        case .discNumberLabel: return "Disc #"
        case .trackRating: return "Rating"
        case .artworkSection: return "Album Artwork"
        case .changeArtwork: return "Change Artwork..."
        case .removeArtwork: return "Remove Artwork"
        case .searchArtworkHD: return "Find HD Covers"
        case .searchArtworkModalTitle: return "Automatic HD Artwork Finder"
        case .searchArtworkModalSubtitle: return "Fetch pristine high-resolution artwork from Apple Music & MusicBrainz and link them to your tracks."
        case .searchArtworkScopeMissing: return "Tracks missing artwork only"
        case .searchArtworkScopeSelected: return "Selected tracks"
        case .searchArtworkScopeAll: return "All tracks in library"
        case .searchArtworkProviders: return "Sources: Apple Music (up to 1400x1400) & MusicBrainz / Cover Art Archive"
        case .searchArtworkStart: return "Search & Link Artwork"
        case .searchArtworkSearching(let name): return "Searching artwork for \"\(name)\"..."
        case .searchArtworkProgress(let curr, let total, let found): return "\(curr) of \(total) albums scanned • \(found) covers found"
        case .searchArtworkFoundSuccess(let count): return "\(count) high-resolution album covers found and linked to tracks!"
        case .searchArtworkNoneFound: return "No new artwork found for the selected tracks."
        case .searchArtworkCancel: return "Cancel Search"
        case .searchArtworkDone: return "Done"
        case .searchArtworkOnlineSingle: return "Search HD Cover"
        case .searchArtworkOnlineSearching: return "Searching..."
        case .searchArtworkOnlineFound: return "High-res artwork found!"
        case .searchArtworkOnlineNotFound: return "No artwork found online."
        case .searchArtworkShort: return "HD Covers"
        case .autoFetchArtworkOnImportTitle: return "Auto-Fetch Artwork on Import"
        case .autoFetchArtworkOnImportSubtitle: return "Automatically fetch and embed HD covers for songs missing artwork when importing into iPod"
        case .missingArtworkBannerTitle(let count): return "\(count) albums missing high-resolution artwork"
        case .missingArtworkBannerSubtitle: return "Find pristine covers from Apple Music & MusicBrainz and link them to your tracks with 1 click."
        case .saveChanges: return "Save Changes"
        case .deleteTrack: return "Delete Song from iPod..."
        case .deleteTrackConfirmTitle: return "Delete from iPod?"
        case .deleteTrackConfirmMessage(let title):
            return "Are you sure you want to delete \"\(title)\"? This will permanently remove the song from your iPod and delete the audio file from disk."
        case .deleteConfirmButton: return "Delete Permanently"
        case .trackUpdatedSuccess: return "Track details updated successfully."
        case .trackDeletedSuccess: return "Song deleted from iPod."
        case .playPreview: return "Play Preview"
        case .pausePreview: return "Pause Preview"
        case .playingViaMacSpeakers: return "Playing from iPod via Mac speakers"
        case .closePreview: return "Close Preview"

        case .lyrics: return "Lyrics"
        case .lyricsViewerTitle: return "Lyrics"
        case .lyricsTabMetadata: return "Metadata"
        case .lyricsTabLyrics: return "Lyrics"
        case .lyricsPlaceholder: return "Paste or type song lyrics here..."
        case .lyricsCount(let lines, let chars): return "\(lines) lines • \(chars) characters"
        case .pasteLyrics: return "Paste from Clipboard"
        case .clearLyrics: return "Clear Lyrics"
        case .noLyricsAvailable: return "No lyrics available for this song."
        case .addLyrics: return "Add Lyrics..."
        case .editLyrics: return "Edit Lyrics..."
        case .viewLyrics: return "View Lyrics"
        case .ipodLyricsTip: return "On iPod Classic & Video, press the Center button multiple times on the Now Playing screen to display lyrics."
        case .lyricsLoading: return "Loading lyrics..."
        case .lyricsSavedSuccess: return "Lyrics updated successfully."

        case .settingsTitle: return "Settings"
        case .languageSection: return "Language / Idioma"
        case .languageLabel: return "App Language"
        case .deviceInfoSection: return "iPod Hardware & Specs"
        case .hardwareModel: return "Model"
        case .modelIdentifier: return "Model Identifier"
        case .deviceGeneration: return "Generation"
        case .totalCapacity: return "Total Capacity"
        case .availableSpace: return "Available Space"
        case .usedSpace: return "Used Space"
        case .filesystemFormat: return "Filesystem"
        case .serialNumber: return "Serial Number"
        case .firewireGUID: return "FireWire GUID"
        case .firmwareBuild: return "Firmware Build"
        case .songsInLibrary: return "Songs in Library"

        case .deviceToolsSection: return "iPod Recovery & Maintenance"
        case .restoreBackupButton: return "Restore Device Backup (iTunesDB.bak)"
        case .restoreBackupDescription:
            return "Reverts the iPod library to the authentic backup created before changes were made."
        case .exportBackupButton: return "Export Backup to Mac..."
        case .exportBackupSuccess: return "Backup exported successfully to your Mac!"
        case .restoreFromFileButton: return "Restore Backup from Mac File..."
        case .restoreFromFileSuccess: return "iPod database restored from Mac file and reloaded!"
        case .backupSectionSubtitle:
            return "Save database backups anywhere on your Mac, or restore from local files."
        case .restoreConfirmTitle: return "Restore Database Backup?"
        case .restoreConfirmMessage:
            return "This will restore iTunesDB.bak and overwrite the current database on the connected iPod. All songs from the backup will be recovered."
        case .restoreSuccessTitle: return "Backup Restored Successfully"
        case .restoreSuccessMessage: return "The original iPod database was restored and reloaded."
        case .restoreFailedTitle: return "Restore Failed"
        case .restoreFailedMessage: return "Could not restore the backup database."
        case .noBackupFound: return "No database backup (iTunesDB.bak) found on this iPod."
        case .appInfoSection: return "About MonoPod"

        case .goToAlbum: return "Go to Album"
        case .goToArtist: return "Go to Artist"

        case .newPlaylist: return "New Playlist..."
        case .newPlaylistTitle: return "Create New Playlist"
        case .newPlaylistPrompt: return "Enter a name for the new playlist."
        case .playlistNamePlaceholder: return "Playlist Name"
        case .createPlaylistButton: return "Create Playlist"
        case .renamePlaylist: return "Rename Playlist..."
        case .renamePlaylistTitle: return "Rename Playlist"
        case .editPlaylist: return "Edit Playlist..."
        case .editPlaylistTitle: return "Edit Playlist"
        case .editPlaylistSubtitle: return "Update playlist details, custom cover artwork and track ordering."
        case .playlistDescriptionPlaceholder: return "Description / Notes (optional)"
        case .playlistSortOrder: return "Sort Order"
        case .sortOrderManual: return "Manual / Custom"
        case .sortOrderTitle: return "Title"
        case .sortOrderAlbum: return "Album"
        case .sortOrderArtist: return "Artist"
        case .playlistArtworkSection: return "Playlist Artwork"
        case .playlistUpdatedSuccess: return "Playlist updated successfully."
        case .chooseArtwork: return "Choose Artwork..."
        case .deletePlaylist: return "Delete Playlist..."
        case .deletePlaylistConfirmTitle: return "Delete Playlist?"
        case .deletePlaylistConfirmMessage(let name):
            return "Are you sure you want to delete the playlist \"\(name)\"? The songs will remain in your library and on your iPod."
        case .addToPlaylist: return "Add to Playlist"
        case .removeFromPlaylist: return "Remove from Playlist"
        case .addSongsToPlaylist: return "Add Songs..."
        case .addSongsToPlaylistTitle(let name): return "Add Songs to \"\(name)\""
        case .searchSongsPlaceholder: return "Filter songs..."
        case .selectSongsToAdd: return "Select songs to include in this playlist:"
        case .playlistCreatedSuccess(let name): return "Playlist \"\(name)\" created."
        case .playlistRenamedSuccess: return "Playlist renamed."
        case .playlistDeletedSuccess: return "Playlist deleted."
        case .songsAddedToPlaylistSuccess(let n): return "\(n) \(n == 1 ? "song" : "songs") added to playlist."
        case .songRemovedFromPlaylistSuccess: return "Song removed from playlist."

        case .playAll: return "Play"
        case .shuffle: return "Shuffle"
        case .syncError(let err): return "Error syncing iPod: \(err)"
        case .saveChangesError(let err): return "Error saving changes: \(err)"
        case .deleteSongError(let err): return "Error deleting song: \(err)"
        case .createPlaylistError(let err): return "Error creating playlist: \(err)"
        case .updatePlaylistError(let err): return "Error updating playlist: \(err)"
        case .deletePlaylistError(let err): return "Error deleting playlist: \(err)"
        case .addTracksError(let err): return "Error adding tracks: \(err)"
        case .removeTrackError(let err): return "Error removing track from playlist: \(err)"

        case .menuFile: return "File"
        case .menuControls: return "Controls"
        case .menuView: return "View"
        case .menuNewPlaylist: return "New Playlist..."
        case .menuImportSongs: return "Import Songs..."
        case .menuSettings: return "Settings..."
        case .menuEject: return "Eject iPod"
        case .menuRefresh: return "Refresh Device"
        case .menuShowAsList: return "as List"
        case .menuShowAsGrid: return "as Grid"
        case .menuSearch: return "Search Library"
        case .menuPlayPause: return "Play / Pause"
        case .menuNextTrack: return "Next Track"
        case .menuPreviousTrack: return "Previous Track"
        case .menuConvertAudio: return "Convert Audio for iPod..."
        case .menuReverseSync: return "Export from iPod (Reverse Sync)..."
        case .menuSearchArtwork: return "Search Missing HD Covers..."
        case .menuSyncNow: return "Sync Device Now"
        case .menuGetInfo: return "Get Info..."


        case .audiobooks: return "Audiobooks"
        case .noAudiobooksFound: return "No Audiobooks on iPod"
        case .noAudiobooksDetail: return "Audiobooks (.m4b, audio files) stored on your iPod will appear here."
        case .addAudiobooks: return "Add Audiobooks"
        case .playbackSpeed: return "Speed"
        case .bookmarkPosition: return "Bookmark Position"
        case .resumeFromBookmark: return "Resume"
        case .resetBookmark: return "Reset Bookmark"
        case .markAsCompleted: return "Mark as Finished"
        case .bookmarkedAt(let pos): return "Bookmarked at \(pos)"
        case .editAudiobookTitle: return "Edit Audiobook Info"
        case .editAudiobookSubtitle: return "Modify audiobook details and artwork stored on your iPod."
        case .bookTitle: return "Book Title"
        case .author: return "Author"
        case .narrator: return "Narrator"
        case .seriesOrCollection: return "Series / Collection"
        case .deleteAudiobook: return "Delete Audiobook from iPod..."
        case .audiobookDeletedSuccess: return "Audiobook deleted from iPod."
        case .audiobookFeaturesNote: return "Automatic bookmarking and 1x/2x speed active on iPod."

        // Reverse Sync
        case .reverseSync: return "Reverse Sync"
        case .exportToMac: return "Export to Mac..."
        case .exportToAppleMusic: return "Export to Apple Music..."
        case .exportSelectedSongs: return "Export Selected Songs..."
        case .exportAllSongs: return "Export All Songs..."
        case .exportAlbum: return "Export Album..."
        case .exportPlaylist: return "Export Playlist..."
        case .reverseSyncTitle: return "Reverse Sync: Export from iPod"
        case .reverseSyncSubtitle: return "Export tracks from your iPod organized into folders or directly to Apple Music."
        case .destinationMode: return "Destination Mode"
        case .destinationFolder: return "Destination Folder"
        case .chooseFolder: return "Browse..."
        case .folderStructure: return "Folder Organization"
        case .importToAppleMusicToggle: return "Add exported tracks to Apple Music"
        case .createAppleMusicPlaylistToggle: return "Create playlist in Apple Music"
        case .appleMusicPlaylistName: return "Playlist Name"
        case .embedArtworkLyricsToggle: return "Embed iPod artwork and lyrics into files"
        case .startExport: return "Start Export"
        case .exportingProgress(let cur, let tot): return "Exporting \(cur) of \(tot)..."
        case .exportSuccessTitle: return "Export Complete"
        case .exportSuccessMessage(let n, let path): return "Successfully exported \(n) \(n == 1 ? "track" : "tracks") to \(path)"
        case .exportSuccessAppleMusic(let n): return "Imported \(n) \(n == 1 ? "track" : "tracks") into Apple Music."
        case .showInFinder: return "Show in Finder"
        case .openAppleMusic: return "Open Apple Music"
        case .runInBackground: return "Run in Background"
        case .exportFailed(let err): return "Export failed: \(err)"
        case .noTracksToExport: return "No tracks found to export."
        case .done: return "Done"

        // Duplicate Detector & Cleaner
        case .duplicateDetector: return "Duplicate Tracks"
        case .duplicateDetectorTitle: return "Duplicate Track Cleaner"
        case .duplicateDetectorSubtitle: return "Scan your iPod library for identical files and songs with matching titles to free up disk space."
        case .scanDuplicates: return "Scan Duplicates"
        case .scanningDuplicates: return "Scanning iPod library for duplicates..."
        case .scanningFiles: return "Analyzing audio files in /iPod_Control/Music/..."
        case .noDuplicatesFoundTitle: return "No Duplicates Found"
        case .noDuplicatesFoundSubtitle: return "Your iPod library has no duplicate tracks or identical audio files."
        case .identicalFileMatch: return "Identical File (Byte Match)"
        case .sameTitleAndDurationMatch: return "Same Title & Duration"
        case .keeperBadge: return "Original (Keep)"
        case .duplicateBadge: return "Duplicate (Delete)"
        case .swapKeeperTooltip: return "Set as original to keep"
        case .confirmDeleteDuplicatesTitle: return "Remove Duplicate Copies?"
        case .confirmDeleteDuplicatesMessage(let n, let space):
            return "This will permanently remove \(n) duplicate \(n == 1 ? "track" : "tracks") from your iPod and free up \(space) of storage space. The original songs will be kept."
        case .cleaningDuplicates: return "Removing duplicate tracks and freeing space..."
        case .cleaningDuplicatesSuccess(let n, let space):
            return "Successfully removed \(n) duplicate \(n == 1 ? "track" : "tracks") (\(space) freed)!"
        case .selectAll: return "Select All"
        case .deselectAll: return "Deselect All"
        case .filterAll: return "All"
        case .filterIdenticalOnly: return "Identical Files"
        case .filterMetadataOnly: return "Title & Duration"
        case .menuFindDuplicates: return "Find Duplicate Tracks..."
        case .scanDuplicatesTooltip: return "Scan for duplicate tracks on iPod"
        case .cleanDuplicatesButton(let n, let space):
            return "Clean \(n) \(n == 1 ? "Duplicate" : "Duplicates") (\(space))"
        case .keepBestQuality: return "Best Quality"

        // S.M.A.R.T. HDD / Flash Inspector
        case .diskHealthInspector: return "Disk Health Inspector"
        case .diskHealthInspectorTitle: return "Disk Health (S.M.A.R.T.)"
        case .diskHealthInspectorSubtitle: return "Inspect S.M.A.R.T. attributes, monitor mechanical drive wear, and verify iFlash / SD card integrity."
        case .reallocatedSectorsTitle: return "Reallocated Sectors"
        case .pendingSectorsTitle: return "Pending Sectors"
        case .powerOnHoursTitle: return "Power-On Hours"
        case .temperatureTitle: return "Temperature"
        case .retractsTitle: return "Head Retracts"
        case .startStopsTitle: return "Start/Stop Cycles"
        case .surfaceScanTitle: return "Surface Read Scan"
        case .startSurfaceScan: return "Run Surface Scan"
        case .stopSurfaceScan: return "Stop Scan"
        case .scanningSurface: return "Scanning storage blocks for read integrity..."
        case .diagnosticAssistantTitle: return "iPod Diagnostic Mode Guide"
        case .logManualDiagnostics: return "Log Values from iPod..."
        case .refreshDiagnostics: return "Refresh Diagnostics"
        case .backupRecommended: return "Backup Recommended"
        case .storageTechnologyLabel: return "Storage Technology"
        case .healthStatusLabel: return "Integrity Status"
        case .menuDiskHealth: return "Disk Health & S.M.A.R.T...."
        }
    }

    private func translatePT(_ key: L10nKey) -> String {
        switch key {
        case .library: return "BIBLIOTECA"
        case .songs: return "Músicas"
        case .artists: return "Artistas"
        case .albums: return "Álbuns"
        case .playlists: return "Playlists"
        case .allPlaylists: return "Todas as Playlists"
        case .videos: return "Vídeos"
        case .podcasts: return "Podcasts"
        case .addPodcast: return "Adicionar Podcast"
        case .podcastShows: return "Programas"
        case .podcastEpisodes: return "Episódios"
        case .noPodcastsFound: return "Nenhum Podcast no iPod"
        case .noPodcastsDetail: return "Cole uma URL de feed RSS ou link do Apple Podcasts para baixar episódios diretamente no seu iPod."
        case .enterPodcastRSS: return "URL do Feed RSS do Podcast"
        case .pasteRSSOrAppleLink: return "Cole a URL do feed RSS ou link do Apple Podcasts (ex: https://podcasts.apple.com/...)"
        case .loadFeed: return "Carregar Feed"
        case .downloadToIPod: return "Baixar para o iPod"
        case .downloadingEpisode(let title): return "Baixando \(title)..."
        case .episodeAlreadyOnIPod: return "No iPod"
        case .markAsPlayed: return "Marcar como Ouvido"
        case .markAsUnplayed: return "Marcar como Não Ouvido"
        case .unplayedBadge(let count): return "\(count) não ouvido(s)"
        case .movies: return "Filmes"
        case .tvShows: return "Séries (TV Shows)"
        case .musicVideos: return "Videoclipes"
        case .allVideos: return "Todos os Vídeos"
        case .addVideos: return "Adicionar Vídeos"
        case .convertVideo: return "Converter Vídeo"
        case .seasonNumber: return "Temporada #"
        case .episodeNumber: return "Episódio #"
        case .showTitle: return "Nome da Série"
        case .episodeTitle: return "Título do Episódio"
        case .videoPreview: return "Prévia de Vídeo"
        case .captureVideoFrame: return "Capturar Frame do Vídeo"
        case .searchTVMazePoster: return "Buscar Pôster no TVMaze"
        case .noVideosFound: return "Nenhum Vídeo Encontrado"
        case .noVideosDetail: return "Vídeos armazenados no seu iPod aparecerão aqui."
        case .videoQualityProfile: return "Perfil de Vídeo"
        case .hardwareConversionProgress(let status): return "Conversão via hardware: \(status)"
        case .videoUnsupportedDevice: return "O iPod conectado não suporta reprodução de vídeos."
        case .colDescription: return "Descrição"
        case .poster: return "Pôster"
        case .settings: return "Configurações"
        case .storage: return "Armazenamento"
        case .used: return "Usado"
        case .freeOf(let total): return "livres de \(total)"
        case .refresh: return "Atualizar"
        case .eject: return "Ejetar"
        case .ejectTooltip: return "Ejetar iPod com Segurança"
        case .ejectSuccess: return "iPod ejetado com segurança! Você pode desconectar o cabo."
        case .ejectFailed(let err): return "Falha ao ejetar iPod: \(err)"
        case .syncInProgressWarning: return "Sincronização em andamento! Aguarde o término antes de desconectar ou ejetar o iPod."
        case .sync: return "Sincronizar"
        case .syncTooltip: return "Sincronizar alterações com o iPod"
        case .syncSuccess: return "iPod sincronizado com sucesso!"
        case .browseFolder: return "Procurar Pasta..."
        case .noDeviceConnected: return "Nenhum iPod Conectado"
        case .connectIPodPrompt: return "Conecte um iPod via USB para gerenciar sua biblioteca."
        case .version(let v): return "MonoPod v\(v)"

        case .searchPlaceholder: return "Buscar título, artista, álbum..."
        case .searchVideosPlaceholder: return "Buscar vídeos, filmes, séries..."
        case .addSongs: return "Adicionar Músicas"
        case .convertAudio: return "Converter Áudio"
        case .viewModeList: return "Visualização em Lista"
        case .viewModeGrid: return "Visualização em Grade"

        case .colIndex: return "#"
        case .colTitle: return "Título"
        case .colArtist: return "Artista"
        case .colAlbum: return "Álbum"
        case .colFormat: return "Formato"
        case .colDuration: return "Duração"

        case .noSongsFound: return "Nenhuma Música Encontrada"
        case .noSongsDetail: return "As músicas do seu iPod aparecerão aqui."
        case .noArtistsFound: return "Nenhum Artista Encontrado"
        case .noArtistsDetail: return "Artistas da biblioteca do seu iPod aparecerão aqui."
        case .noAlbumsFound: return "Nenhum Álbum Encontrado"
        case .noPlaylistsFound: return "Nenhuma Playlist no iPod"
        case .noPlaylistsDetail: return "Playlists sincronizadas do iTunes ou criadas no dispositivo aparecerão aqui."
        case .playlistEmpty: return "Esta playlist está vazia"

        case .backToAlbums: return "Álbuns"
        case .backToArtists: return "Todos os Artistas"
        case .backToPlaylists: return "Playlists"
        case .albumPlural(let n): return "\(n) \(n == 1 ? "álbum" : "álbuns")"
        case .trackPlural(let n): return "\(n) \(n == 1 ? "música" : "músicas")"
        case .minPlural(let n): return "\(n) min"
        case .playlistLabel: return "PLAYLIST"
        case .unknownArtist: return "Artista Desconhecido"
        case .unknownAlbum: return "Álbum Desconhecido"

        case .confirmImportTitle: return "Adicionar Músicas ao iPod"
        case .confirmImportSubtitle(let count):
            return "\(count) \(count == 1 ? "arquivo de áudio está pronto" : "arquivos de áudio estão prontos") para transferência."
        case .filesToRecord: return "Músicas a serem transferidas:"
        case .cancel: return "Cancelar"
        case .confirm: return "Confirmar"
        case .syncToIPod: return "Transferir para o iPod"
        case .unsupportedAudioFormat: return "Nenhum arquivo de áudio suportado encontrado (.mp3, .m4a, .m4b, .aac, .wav)."
        case .duplicatesSkipped(let count):
            return "\(count) \(count == 1 ? "música duplicada ignorada" : "músicas duplicadas ignoradas")."
        case .allDuplicatesAlert:
            return "Todos os arquivos selecionados já existem na biblioteca do iPod."
        case .confirmImportWithDuplicates(let count, let dupes):
            return "\(count) nova(s) música(s) para transferir (\(dupes) duplicata(s) ignorada(s))."
        case .songsAddedSuccess(let count):
            return count == 1 ? "1 música adicionada com sucesso!" : "\(count) músicas adicionadas com sucesso!"
        case .songsImportPartial(let imported, let failed):
            let impStr = imported == 1 ? "1 música importada." : "\(imported) músicas importadas."
            let failStr = failed == 1 ? "1 arquivo falhou." : "\(failed) arquivos falharam."
            return "\(impStr) \(failStr)"
        case .errorSavingIPod(let err):
            return "Erro ao gravar no iPod: \(err)"

        case .editSongTitle: return "Editar Informações da Música..."
        case .editSongSubtitle: return "Modifique os detalhes da faixa e a capa gravadas no iPod."
        case .trackTitle: return "Título"
        case .trackArtist: return "Artista"
        case .trackAlbum: return "Álbum"
        case .trackAlbumArtist: return "Artista do Álbum"
        case .trackGenre: return "Gênero"
        case .trackComposer: return "Compositor"
        case .trackYear: return "Ano"
        case .trackNumberLabel: return "Faixa #"
        case .discNumberLabel: return "Disco #"
        case .trackRating: return "Avaliação"
        case .artworkSection: return "Capa do Álbum"
        case .changeArtwork: return "Trocar Capa..."
        case .removeArtwork: return "Remover Capa"
        case .searchArtworkHD: return "Buscar Capas HD"
        case .searchArtworkModalTitle: return "Buscador Automático de Capas em Alta Resolução"
        case .searchArtworkModalSubtitle: return "Busque capas em alta resolução no Apple Music & MusicBrainz e vincule-as diretamente às suas faixas."
        case .searchArtworkScopeMissing: return "Apenas faixas com capa faltando"
        case .searchArtworkScopeSelected: return "Músicas selecionadas"
        case .searchArtworkScopeAll: return "Todas as faixas da biblioteca"
        case .searchArtworkProviders: return "Bancos de Dados: Apple Music (até 1400x1400) e MusicBrainz / Cover Art Archive"
        case .searchArtworkStart: return "Buscar e Vincular Capas"
        case .searchArtworkSearching(let name): return "Buscando capa para \"\(name)\"..."
        case .searchArtworkProgress(let curr, let total, let found): return "\(curr) de \(total) álbuns verificados • \(found) capas encontradas"
        case .searchArtworkFoundSuccess(let count): return "\(count) capas em alta resolução vinculadas com sucesso!"
        case .searchArtworkNoneFound: return "Nenhuma capa nova foi encontrada para as faixas selecionadas."
        case .searchArtworkCancel: return "Cancelar Busca"
        case .searchArtworkDone: return "Concluído"
        case .searchArtworkOnlineSingle: return "Buscar Capa HD"
        case .searchArtworkOnlineSearching: return "Buscando..."
        case .searchArtworkOnlineFound: return "Capa em alta resolução encontrada!"
        case .searchArtworkOnlineNotFound: return "Nenhuma capa encontrada na internet."
        case .searchArtworkShort: return "Capas HD"
        case .autoFetchArtworkOnImportTitle: return "Buscar Capas Automaticamente ao Importar"
        case .autoFetchArtworkOnImportSubtitle: return "Busca e grava capas HD (Apple Music / MusicBrainz) para faixas sem imagem ao adicionar ao iPod"
        case .missingArtworkBannerTitle(let count): return "\(count) álbuns sem capa de alta resolução"
        case .missingArtworkBannerSubtitle: return "Encontre capas perfeitas no Apple Music e MusicBrainz e vincule-as às faixas com 1 clique."
        case .saveChanges: return "Salvar Alterações"
        case .deleteTrack: return "Remover Música do iPod..."
        case .deleteTrackConfirmTitle: return "Remover do iPod?"
        case .deleteTrackConfirmMessage(let title):
            return "Tem certeza de que deseja remover \"\(title)\"? Isso apagará permanentemente a música do iPod e excluirá o arquivo de áudio do disco."
        case .deleteConfirmButton: return "Excluir Permanentemente"
        case .trackUpdatedSuccess: return "Informações da faixa atualizadas com sucesso."
        case .trackDeletedSuccess: return "Música removida do iPod."
        case .playPreview: return "Reproduzir Prévia"
        case .pausePreview: return "Pausar Prévia"
        case .playingViaMacSpeakers: return "Reproduzindo do iPod via alto-falantes do Mac"
        case .closePreview: return "Fechar Prévia"

        case .lyrics: return "Letras"
        case .lyricsViewerTitle: return "Letras da Música"
        case .lyricsTabMetadata: return "Metadados"
        case .lyricsTabLyrics: return "Letras"
        case .lyricsPlaceholder: return "Cole ou digite a letra da música aqui..."
        case .lyricsCount(let lines, let chars): return "\(lines) linhas • \(chars) caracteres"
        case .pasteLyrics: return "Colar da Área de Transferência"
        case .clearLyrics: return "Limpar Letra"
        case .noLyricsAvailable: return "Nenhuma letra disponível para esta música."
        case .addLyrics: return "Adicionar Letra..."
        case .editLyrics: return "Editar Letra..."
        case .viewLyrics: return "Ver Letras"
        case .ipodLyricsTip: return "No iPod Classic e Video, pressione o botão Central 3 a 4 vezes na tela Reproduzindo para ver a letra na tela."
        case .lyricsLoading: return "Carregando letras..."
        case .lyricsSavedSuccess: return "Letras atualizadas com sucesso."

        case .settingsTitle: return "Configurações"
        case .languageSection: return "Idioma / Language"
        case .languageLabel: return "Idioma do Aplicativo"
        case .deviceInfoSection: return "Especificações do iPod"
        case .hardwareModel: return "Modelo"
        case .modelIdentifier: return "Identificador do Modelo"
        case .deviceGeneration: return "Geração"
        case .totalCapacity: return "Capacidade Total"
        case .availableSpace: return "Espaço Livre"
        case .usedSpace: return "Espaço Utilizado"
        case .filesystemFormat: return "Sistema de Arquivos"
        case .serialNumber: return "Número de Série"
        case .firewireGUID: return "FireWire GUID"
        case .firmwareBuild: return "Versão do Firmware"
        case .songsInLibrary: return "Faixas na Biblioteca"

        case .deviceToolsSection: return "Recuperação e Manutenção do iPod"
        case .restoreBackupButton: return "Restaurar Backup do Dispositivo (iTunesDB.bak)"
        case .restoreBackupDescription:
            return "Restaura a biblioteca do iPod para o backup autêntico criado antes das alterações."
        case .exportBackupButton: return "Exportar Backup para o Mac..."
        case .exportBackupSuccess: return "Backup exportado com sucesso para o Mac!"
        case .restoreFromFileButton: return "Restaurar Backup de Arquivo do Mac..."
        case .restoreFromFileSuccess: return "Banco de dados restaurado do arquivo e recarregado no iPod!"
        case .backupSectionSubtitle:
            return "Salve backups do banco de dados onde desejar no seu Mac ou restaure a partir de arquivos locais."
        case .restoreConfirmTitle: return "Restaurar Backup?"
        case .restoreConfirmMessage:
            return "Isso substituirá o iTunesDB atual pelo arquivo iTunesDB.bak no iPod conectado. Todas as músicas do backup anterior serão recuperadas."
        case .restoreSuccessTitle: return "Backup Restaurado com Sucesso"
        case .restoreSuccessMessage: return "O banco de dados original do iPod foi restaurado e recarregado."
        case .restoreFailedTitle: return "Falha na Restauração"
        case .restoreFailedMessage: return "Não foi possível restaurar o banco de dados do backup."
        case .noBackupFound: return "Nenhum arquivo de backup (iTunesDB.bak) foi encontrado neste iPod."
        case .appInfoSection: return "Sobre o MonoPod"

        case .goToAlbum: return "Ir para o Álbum"
        case .goToArtist: return "Ir para o Artista"

        case .newPlaylist: return "Nova Playlist..."
        case .newPlaylistTitle: return "Criar Nova Playlist"
        case .newPlaylistPrompt: return "Digite um nome para a nova playlist."
        case .playlistNamePlaceholder: return "Nome da Playlist"
        case .createPlaylistButton: return "Criar Playlist"
        case .renamePlaylist: return "Renomear Playlist..."
        case .renamePlaylistTitle: return "Renomear Playlist"
        case .editPlaylist: return "Editar Playlist..."
        case .editPlaylistTitle: return "Editar Playlist"
        case .editPlaylistSubtitle: return "Atualize detalhes, capa personalizada e ordenação das faixas."
        case .playlistDescriptionPlaceholder: return "Descrição / Notas (opcional)"
        case .playlistSortOrder: return "Ordenação"
        case .sortOrderManual: return "Manual / Personalizada"
        case .sortOrderTitle: return "Título"
        case .sortOrderAlbum: return "Álbum"
        case .sortOrderArtist: return "Artista"
        case .playlistArtworkSection: return "Capa da Playlist"
        case .playlistUpdatedSuccess: return "Playlist atualizada com sucesso."
        case .chooseArtwork: return "Escolher Capa..."
        case .deletePlaylist: return "Excluir Playlist..."
        case .deletePlaylistConfirmTitle: return "Excluir Playlist?"
        case .deletePlaylistConfirmMessage(let name):
            return "Tem certeza de que deseja excluir a playlist \"\(name)\"? As músicas continuarão na sua biblioteca e no iPod."
        case .addToPlaylist: return "Adicionar à Playlist"
        case .removeFromPlaylist: return "Remover da Playlist"
        case .addSongsToPlaylist: return "Adicionar Músicas..."
        case .addSongsToPlaylistTitle(let name): return "Adicionar Músicas a \"\(name)\""
        case .searchSongsPlaceholder: return "Filtrar músicas..."
        case .selectSongsToAdd: return "Selecione as músicas para incluir nesta playlist:"
        case .playlistCreatedSuccess(let name): return "Playlist \"\(name)\" criada."
        case .playlistRenamedSuccess: return "Playlist renomeada."
        case .playlistDeletedSuccess: return "Playlist excluída."
        case .songsAddedToPlaylistSuccess(let n): return "\(n) \(n == 1 ? "música adicionada" : "músicas adicionadas") à playlist."
        case .songRemovedFromPlaylistSuccess: return "Música removida da playlist."

        case .playAll: return "Reproduzir"
        case .shuffle: return "Aleatório"
        case .syncError(let err): return "Erro ao sincronizar iPod: \(err)"
        case .saveChangesError(let err): return "Erro ao salvar alterações: \(err)"
        case .deleteSongError(let err): return "Erro ao excluir música: \(err)"
        case .createPlaylistError(let err): return "Erro ao criar playlist: \(err)"
        case .updatePlaylistError(let err): return "Erro ao atualizar playlist: \(err)"
        case .deletePlaylistError(let err): return "Erro ao excluir playlist: \(err)"
        case .addTracksError(let err): return "Erro ao adicionar faixas: \(err)"
        case .removeTrackError(let err): return "Erro ao remover faixa da playlist: \(err)"

        case .menuFile: return "Arquivo"
        case .menuControls: return "Controles"
        case .menuView: return "Visualizar"
        case .menuNewPlaylist: return "Nova Playlist..."
        case .menuImportSongs: return "Importar Músicas..."
        case .menuSettings: return "Configurações..."
        case .menuEject: return "Ejetar iPod"
        case .menuRefresh: return "Atualizar Dispositivo"
        case .menuShowAsList: return "como Lista"
        case .menuShowAsGrid: return "como Grade"
        case .menuSearch: return "Buscar na Biblioteca"
        case .menuPlayPause: return "Reproduzir / Pausar"
        case .menuNextTrack: return "Próxima Faixa"
        case .menuPreviousTrack: return "Faixa Anterior"
        case .menuConvertAudio: return "Converter Áudio para iPod..."
        case .menuReverseSync: return "Exportar do iPod (Sincronização Reversa)..."
        case .menuSearchArtwork: return "Buscar Capas em Alta Resolução..."
        case .menuSyncNow: return "Sincronizar iPod Agora"
        case .menuGetInfo: return "Obter Informações..."


        case .audiobooks: return "Livros em Áudio"
        case .noAudiobooksFound: return "Nenhum Livro em Áudio no iPod"
        case .noAudiobooksDetail: return "Livros em áudio (.m4b, arquivos de áudio) armazenados no seu iPod aparecerão aqui."
        case .addAudiobooks: return "Adicionar Livros em Áudio"
        case .playbackSpeed: return "Velocidade"
        case .bookmarkPosition: return "Posição Salva"
        case .resumeFromBookmark: return "Retomar"
        case .resetBookmark: return "Zerar Marcador"
        case .markAsCompleted: return "Marcar como Concluído"
        case .bookmarkedAt(let pos): return "Marcado em \(pos)"
        case .editAudiobookTitle: return "Editar Detalhes do Audiolivro"
        case .editAudiobookSubtitle: return "Modifique os detalhes do audiolivro e capa armazenados no iPod."
        case .bookTitle: return "Título do Livro"
        case .author: return "Autor"
        case .narrator: return "Narrador / Ledor"
        case .seriesOrCollection: return "Série / Coleção"
        case .deleteAudiobook: return "Excluir Audiolivro do iPod..."
        case .audiobookDeletedSuccess: return "Livro em áudio excluído do iPod."
        case .audiobookFeaturesNote: return "Marcador de posição e velocidade 1x/2x automáticos no iPod."

        // Reverse Sync
        case .reverseSync: return "Sincronização Reversa"
        case .exportToMac: return "Exportar para o Mac..."
        case .exportToAppleMusic: return "Exportar para o Apple Music..."
        case .exportSelectedSongs: return "Exportar Músicas Selecionadas..."
        case .exportAllSongs: return "Exportar Todas as Músicas..."
        case .exportAlbum: return "Exportar Álbum..."
        case .exportPlaylist: return "Exportar Playlist..."
        case .reverseSyncTitle: return "Sincronização Reversa: Exportar do iPod"
        case .reverseSyncSubtitle: return "Exporte músicas do seu iPod organizadas em pastas para o Mac ou diretamente para o Apple Music."
        case .destinationMode: return "Modo de Destino"
        case .destinationFolder: return "Pasta de Destino"
        case .chooseFolder: return "Procurar..."
        case .folderStructure: return "Organização das Pastas"
        case .importToAppleMusicToggle: return "Adicionar faixas exportadas ao Apple Music"
        case .createAppleMusicPlaylistToggle: return "Criar playlist no Apple Music"
        case .appleMusicPlaylistName: return "Nome da Playlist"
        case .embedArtworkLyricsToggle: return "Embutir capa e letras do iPod nos arquivos"
        case .startExport: return "Iniciar Exportação"
        case .exportingProgress(let cur, let tot): return "Exportando \(cur) de \(tot)..."
        case .exportSuccessTitle: return "Exportação Concluída"
        case .exportSuccessMessage(let n, let path): return "\(n) \(n == 1 ? "música exportada" : "músicas exportadas") com sucesso para \(path)"
        case .exportSuccessAppleMusic(let n): return "\(n) \(n == 1 ? "faixa importada" : "faixas importadas") no Apple Music."
        case .showInFinder: return "Mostrar no Finder"
        case .openAppleMusic: return "Abrir Apple Music"
        case .runInBackground: return "Executar em Segundo Plano"
        case .exportFailed(let err): return "Falha na exportação: \(err)"
        case .noTracksToExport: return "Nenhuma faixa selecionada para exportação."
        case .done: return "Concluído"

        // Duplicate Detector & Cleaner
        case .duplicateDetector: return "Músicas Duplicadas"
        case .duplicateDetectorTitle: return "Detector e Limpador de Duplicadas"
        case .duplicateDetectorSubtitle: return "Busque faixas duplicadas por arquivo idêntico ou mesmo título e duração para liberar espaço no iPod."
        case .scanDuplicates: return "Escanear Duplicadas"
        case .scanningDuplicates: return "Buscando músicas duplicadas no iPod..."
        case .scanningFiles: return "Analisando arquivos de áudio em /iPod_Control/Music/..."
        case .noDuplicatesFoundTitle: return "Nenhuma Duplicada Encontrada"
        case .noDuplicatesFoundSubtitle: return "Sua biblioteca do iPod não possui faixas duplicadas ou arquivos repetidos."
        case .identicalFileMatch: return "Arquivo Idêntico (Conteúdo Idêntico)"
        case .sameTitleAndDurationMatch: return "Mesmo Título & Duração"
        case .keeperBadge: return "Original (Manter)"
        case .duplicateBadge: return "Cópia (Remover)"
        case .swapKeeperTooltip: return "Definir esta como versão a manter"
        case .confirmDeleteDuplicatesTitle: return "Remover Cópias Duplicadas?"
        case .confirmDeleteDuplicatesMessage(let n, let space):
            return "Esta ação removerá permanentemente \(n) \(n == 1 ? "cópia duplicada" : "cópias duplicadas") do iPod e liberará \(space) de espaço. As músicas originais serão preservadas."
        case .cleaningDuplicates: return "Removendo músicas duplicadas e liberando espaço..."
        case .cleaningDuplicatesSuccess(let n, let space):
            return "\(n) \(n == 1 ? "cópia duplicada removida" : "cópias duplicadas removidas") com sucesso (\(space) liberados)!"
        case .selectAll: return "Selecionar Todas"
        case .deselectAll: return "Desmarcar Todas"
        case .filterAll: return "Todas"
        case .filterIdenticalOnly: return "Arquivos Idênticos"
        case .filterMetadataOnly: return "Título & Duração"
        case .menuFindDuplicates: return "Buscar Músicas Duplicadas..."
        case .scanDuplicatesTooltip: return "Escanear faixas duplicadas no iPod"
        case .cleanDuplicatesButton(let n, let space):
            return "Limpar \(n) \(n == 1 ? "Duplicada" : "Duplicadas") (\(space))"
        case .keepBestQuality: return "Melhor Qualidade"

        // S.M.A.R.T. HDD / Flash Inspector
        case .diskHealthInspector: return "Saúde do Disco"
        case .diskHealthInspectorTitle: return "Diagnóstico de Saúde do Disco (S.M.A.R.T.)"
        case .diskHealthInspectorSubtitle: return "Leia os atributos S.M.A.R.T., monitore o desgaste do HD mecânico e verifique a integridade do adaptador iFlash/SD."
        case .reallocatedSectorsTitle: return "Setores Reallocados (Reallocs)"
        case .pendingSectorsTitle: return "Setores Pendentes (Pending)"
        case .powerOnHoursTitle: return "Horas de Uso Acumuladas"
        case .temperatureTitle: return "Temperatura do Disco"
        case .retractsTitle: return "Retrações de Cabeça (Quedas)"
        case .startStopsTitle: return "Ciclos de Inicialização"
        case .surfaceScanTitle: return "Varredura de Superfície de Leitura"
        case .startSurfaceScan: return "Iniciar Teste de Superfície"
        case .stopSurfaceScan: return "Parar Teste"
        case .scanningSurface: return "Verificando blocos do disco contra erros de leitura..."
        case .diagnosticAssistantTitle: return "Guia do Modo de Diagnóstico do iPod"
        case .logManualDiagnostics: return "Registrar Valores do iPod..."
        case .refreshDiagnostics: return "Atualizar Diagnóstico"
        case .backupRecommended: return "Backup Recomendado"
        case .storageTechnologyLabel: return "Tecnologia de Armazenamento"
        case .healthStatusLabel: return "Status de Integridade"
        case .menuDiskHealth: return "Diagnóstico de Saúde do Disco (S.M.A.R.T.)..."
        }
    }
}
