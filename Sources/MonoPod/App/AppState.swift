import Foundation
import Combine
import SwiftUI
import AVFoundation

@MainActor
public final class AppState: ObservableObject {
    public let detector = iPodDetector()
    public static let shared = AppState()

    public let artworkCache = ArtworkCache()
    public let loc = LocalizationManager.shared
    public let player = AudioPlayerService.shared
    @Published public var videoPlayer = AVPlayer()

    @Published public var selectedVideoFilter: VideoFilter = .all
    @Published public var isAddVideoModalPresented: Bool = false
    @Published public var isEditVideoModalPresented: Bool = false
    @Published public var videoTrackToEdit: iPodTrack? = nil
    @Published public var previewVideoTrack: iPodTrack? = nil
    @Published public var isAddPodcastModalPresented: Bool = false
    @Published public var pendingPodcastFeedURL: String? = nil
    @Published public var podcastSubscriptions: [PodcastSubscription] = []
    @Published public var selectedPodcastShow: String? = nil

    @Published public var autoFetchArtworkOnImport: Bool = {
        if UserDefaults.standard.object(forKey: "autoFetchArtworkOnImport") == nil { return true }
        return UserDefaults.standard.bool(forKey: "autoFetchArtworkOnImport")
    }() {
        didSet { UserDefaults.standard.set(autoFetchArtworkOnImport, forKey: "autoFetchArtworkOnImport") }
    }

    @Published public var showMenuBarIcon: Bool = {
        if UserDefaults.standard.object(forKey: "showMenuBarIcon") == nil { return true }
        return UserDefaults.standard.bool(forKey: "showMenuBarIcon")
    }() {
        didSet {
            UserDefaults.standard.set(showMenuBarIcon, forKey: "showMenuBarIcon")
            AppDelegate.shared?.updateMenuBarIconVisibility(showMenuBarIcon)
        }
    }

    @Published public var selectedTab: LibraryTab = .allSongs
    @Published public var displayMode: DisplayMode = .table
    @Published public var sortField: TrackSortField = .title {
        didSet { cachedDisplayedTracks = nil }
    }
    @Published public var sortAscending: Bool = true {
        didSet { cachedDisplayedTracks = nil }
    }
    @Published public var searchQuery: String = "" {
        didSet { invalidateTrackCache() }
    }

    @Published public var selectedArtist: String? {
        didSet { cachedDisplayedTracks = nil }
    }
    @Published public var selectedAlbum: String? {
        didSet { cachedDisplayedTracks = nil }
    }
    @Published public var selectedPlaylist: iPodPlaylist? {
        didSet { cachedDisplayedTracks = nil }
    }
    @Published public var selectedPlaylistTypeFilter: PlaylistTypeFilter = .music
    @Published public var newPlaylistDefaultIsVideo: Bool = false
    @Published public var selectedTrackID: UInt32? = nil
    @Published public var selectedTrackIDs: Set<UInt32> = []

    public private(set) var libraryVersion: Int = 0 {
        didSet { invalidateTrackCache() }
    }

    public func invalidateTrackCache() {
        cachedActiveTracks = nil
        cachedDisplayedTracks = nil
        cachedAlbumsList = nil
        cachedArtistsList = nil
        cachedPodcastShows = nil
    }

    private var cachedActiveTracks: (version: Int, query: String, tracks: [iPodTrack])?
    private var cachedDisplayedTracks: (
        version: Int,
        query: String,
        playlistID: UInt32?,
        artist: String?,
        album: String?,
        sortField: TrackSortField,
        sortAscending: Bool,
        tracks: [iPodTrack]
    )?
    private var cachedAlbumsList: (version: Int, query: String, albums: [AlbumInfo])?
    private var cachedArtistsList: (version: Int, query: String, artists: [ArtistInfo])?
    private var cachedPodcastShows: (version: Int, query: String, shows: [PodcastShowInfo])?

    @Published public var isTargetedForDrop: Bool = false
    @Published public var selectedFilesToImport: [URL] = []
    @Published public var selectedSettingsTab: SettingsTab = .general
    @Published public var isArtworkCacheClearedNotice: Bool = false

    @Published public var isImportSheetPresented: Bool = false
    @Published public var isConfirmImportPresented: Bool = false
    @Published public var isConfirmRestorePresented: Bool = false
    @Published public var pendingImportURLs: [URL] = []
    @Published public var duplicateCountInPending: Int = 0
    @Published public var isImporting: Bool = false
    @Published public var importProgress: Double = 0.0
    @Published public var importStatusText: String = ""
    @Published public var isSyncing: Bool = false

    @Published public var isReverseSyncModalPresented: Bool = false
    @Published public var reverseSyncScope: ReverseSyncScope? = nil
    @Published public var isReverseSyncing: Bool = false
    @Published public var reverseSyncProgress: Double = 0.0
    @Published public var reverseSyncStatusText: String = ""
    @Published public var reverseSyncResult: ReverseSyncResult? = nil
    @Published public var reverseSyncError: String? = nil
    private var reverseSyncTask: Task<Void, Never>?

    // Duplicate Cleaner
    @Published public var isDuplicateCleanerModalPresented: Bool = false
    @Published public var isScanningDuplicates: Bool = false
    @Published public var duplicateScanProgress: Double = 0.0
    @Published public var duplicateScanStatusText: String = ""
    @Published public var duplicateGroups: [DuplicateGroup] = []
    @Published public var isConfirmDeleteDuplicatesPresented: Bool = false
    @Published public var isRemovingDuplicates: Bool = false
    @Published public var duplicateRemovalProgress: Double = 0.0
    @Published public var duplicateRemovalStatusText: String = ""
    @Published public var duplicateRemovalResult: DuplicateRemovalResult? = nil
    private var duplicateScanTask: Task<Void, Never>?

    // S.M.A.R.T. HDD / Flash Inspector
    @Published public var isDiskHealthModalPresented: Bool = false
    @Published public var diskDiagnosticReport: DiskDiagnosticReport? = nil
    @Published public var isAnalyzingDiskHealth: Bool = false
    @Published public var isSurfaceScanning: Bool = false
    @Published public var surfaceScanProgress: Double = 0.0
    @Published public var surfaceScanStatusText: String = ""
    private var surfaceScanTask: Task<Void, Never>?

    // Orphaned Files Scanner & Recovery
    @Published public var isOrphanedFilesModalPresented: Bool = false
    @Published public var isScanningOrphanedFiles: Bool = false
    @Published public var isProcessingOrphanedFiles: Bool = false
    @Published public var orphanedFilesProgress: Double = 0.0
    @Published public var orphanedFilesStatusText: String = ""
    @Published public var orphanedFiles: [OrphanedFileItem] = []
    @Published public var isConfirmDeleteOrphanedFilesPresented: Bool = false
    private var orphanedFilesTask: Task<Void, Never>?

    @Published public var activeBackgroundTask: BackgroundSyncTask?
    @Published public var isBackgroundSyncModalPresented: Bool = false
    private var importTask: Task<Void, Never>?
    private var importPreparationTask: Task<Void, Never>?

    private enum BackgroundActivityKind: String {
        case deviceSync = "MonoPod iPod Sync"
        case libraryImport = "MonoPod Library Import"
        case artworkSync = "MonoPod Artwork Sync"
        case reverseSync = "MonoPod Reverse Sync"
        case audioConversion = "MonoPod Audio Conversion"
        case duplicateClean = "MonoPod Duplicate Clean"
        case diskScan = "MonoPod Disk Surface Scan"
    }

    private var backgroundActivities: [BackgroundActivityKind: NSObjectProtocol] = [:]

    private func beginBackgroundActivity(_ kind: BackgroundActivityKind) {
        endBackgroundActivity(kind)
        backgroundActivities[kind] = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleSystemSleepDisabled, .latencyCritical],
            reason: kind.rawValue
        )
    }

    private func endBackgroundActivity(_ kind: BackgroundActivityKind) {
        if let activity = backgroundActivities.removeValue(forKey: kind) {
            ProcessInfo.processInfo.endActivity(activity)
        }
    }

    private func updateActiveBackgroundTask(progress: Double, detail: String) {
        guard var task = activeBackgroundTask else { return }
        task.progress = progress
        task.detail = detail
        activeBackgroundTask = task
    }

    public func openBackgroundSyncModal() {
        if isSearchingArtwork {
            isArtworkSearchModalPresented = true
        } else if isConvertingAudio {
            isConvertModalPresented = true
        } else if isReverseSyncing {
            isReverseSyncModalPresented = true
        } else {
            isBackgroundSyncModalPresented = true
        }
    }

    public func closeBackgroundSyncModal() {
        isBackgroundSyncModalPresented = false
    }

    public func cancelActiveBackgroundTask() {
        importTask?.cancel()
        importTask = nil
        artworkSearchTask?.cancel()
        artworkSearchTask = nil
        reverseSyncTask?.cancel()
        reverseSyncTask = nil
        conversionTask?.cancel()
        conversionTask = nil
        activeBackgroundTask = nil
        isImporting = false
        isSyncing = false
        isSearchingArtwork = false
        isReverseSyncing = false
        isConvertingAudio = false
        isBackgroundSyncModalPresented = false
        endBackgroundActivity(.libraryImport)
        endBackgroundActivity(.artworkSync)
        endBackgroundActivity(.reverseSync)
        endBackgroundActivity(.audioConversion)
    }

    @Published public var isConvertModalPresented: Bool = false
    @Published public var isConvertingAudio: Bool = false
    @Published public var convertAudioProgress: Double = 0.0
    @Published public var convertAudioStatusText: String = ""
    private var conversionTask: Task<Void, Never>?

    @Published public var isArtworkSearchModalPresented: Bool = false
    @Published public var artworkSearchScope: ArtworkSearchScope = .missingOnly
    @Published public var artworkSearchCategory: ArtworkSearchMediaCategory = .music
    @Published public var isSearchingArtwork: Bool = false
    @Published public var artworkSearchProgress: Double = 0.0
    @Published public var artworkSearchStatusText: String = ""
    @Published public var artworkSearchStats: (found: Int, total: Int) = (0, 0)
    @Published public var artworkSearchResultsPreview: [ArtworkSearchResult] = []
    @Published public private(set) var artworkDBImageIDs: Set<UInt32> = []
    private var artworkSearchTask: Task<Void, Never>?
    private var artworkDBLoadTask: Task<Void, Never>?

    private var isDeviceBusy: Bool {
        isImporting || isSyncing || isSearchingArtwork || isReverseSyncing ||
        isConvertingAudio || isRemovingDuplicates || isProcessingOrphanedFiles || isSurfaceScanning
    }

    public func requestEject(device: iPodDevice) {
        if isDeviceBusy {
            alertMessage = loc.tr(.syncInProgressWarning)
            return
        }
        player.stop()
        stopVideoPreview()
        isSyncing = true

        Task { [weak self] in
            await Task.detached(priority: .userInitiated) {
                Darwin.sync()
            }.value
            try? await Task.sleep(for: .milliseconds(200))
            guard let self else { return }
            let success = await self.detector.ejectAsync(device: device)
            self.isSyncing = false
            if success {
                self.alertMessage = self.loc.tr(.ejectSuccess)
            } else if let err = self.detector.lastError {
                self.alertMessage = self.loc.tr(.ejectFailed(err))
            }
        }
    }

    private var dismissAlertTask: Task<Void, Never>?
    @Published public var alertMessage: String? {
        didSet {
            dismissAlertTask?.cancel()
            guard alertMessage != nil else {
                dismissAlertTask = nil
                return
            }
            dismissAlertTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(3500))
                guard !Task.isCancelled, let self else { return }
                withAnimation(.easeInOut(duration: 0.3)) {
                    self.alertMessage = nil
                }
            }
        }
    }

    @Published public var trackToEdit: iPodTrack? = nil
    @Published public var isEditTrackModalPresented: Bool = false
    @Published public var tracksToBatchEdit: [iPodTrack] = []
    @Published public var isBatchEditModalPresented: Bool = false
    @Published public var trackToDelete: iPodTrack? = nil
    @Published public var isConfirmDeleteTrackPresented: Bool = false
    @Published public var tracksToDelete: [iPodTrack] = []
    @Published public var isConfirmDeleteTracksPresented: Bool = false
    @Published public var isFolderSyncModalPresented: Bool = false
    @Published public var isLibraryStatsModalPresented: Bool = false

    @Published public var isLyricsViewerPresented: Bool = false
    @Published public var trackForLyricsViewer: iPodTrack? = nil
    @Published public var currentViewerLyrics: String? = nil
    @Published public var isViewerLyricsLoading: Bool = false
    @Published public var editModalDefaultTab: Int = 0
    private var lyricsLoadTask: Task<Void, Never>?

    @Published public var isNewPlaylistModalPresented: Bool = false
    @Published public var isNewSmartPlaylistModalPresented: Bool = false
    @Published public var playlistToEdit: iPodPlaylist? = nil
    @Published public var playlistToAddSongs: iPodPlaylist? = nil
    @Published public var playlistToDelete: iPodPlaylist? = nil
    @Published public var isConfirmDeletePlaylistPresented: Bool = false

    public let smartPlaylistService = SmartPlaylistService()
    public var smartPlaylistDefinitions: [UInt32: SmartPlaylistDefinition] = [:]

    private var cancellables = Set<AnyCancellable>()
    private var libraryWriteTask: Task<Result<iPodDevice, Error>, Never>?
    private var pendingIndicatorCommits = 0
    private var subscriptionsLoadTask: Task<Void, Never>?
    private var subscriptionsWriteTask: Task<Void, Never>?

    public init() {
        detector.$selectedDevice
            .combineLatest(detector.$isLoadingLibrary, detector.$lastError)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        loc.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        player.$currentTrack
            .combineLatest(player.$isPlaying)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        player.onBookmarkUpdated = { [weak self] trackID, positionMs in
            self?.updateBookmark(trackID: trackID, positionMs: positionMs)
        }

        detector.$isLoadingLibrary
            .filter { !$0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.mergePlayCountsIfAvailable()
            }
            .store(in: &cancellables)

        detector.$selectedDevice
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.libraryVersion &+= 1
            }
            .store(in: &cancellables)

        detector.$selectedDevice
            .map { $0?.mountPath }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] mountPath in
                self?.handleDeviceChange(mountPath: mountPath)
            }
            .store(in: &cancellables)
    }

    private func handleDeviceChange(mountPath: URL?) {
        artworkDBLoadTask?.cancel()
        artworkDBImageIDs = []
        if mountPath == nil {
            player.stop()
            stopVideoPreview()
            subscriptionsLoadTask?.cancel()
            subscriptionsLoadTask = nil
            podcastSubscriptions = []
            smartPlaylistDefinitions = [:]
        } else {
            loadPodcastSubscriptions()
            artworkCache.clearPodcastArtwork()
            loadSmartPlaylists(from: mountPath)
        }
    }

    private func loadSmartPlaylists(from mountPath: URL?) {
        guard let mountPath else { return }
        let service = smartPlaylistService
        Task { [weak self] in
            let loaded = await Task.detached(priority: .utility) {
                service.loadDefinitions(from: mountPath)
            }.value
            guard let self, self.detector.selectedDevice?.mountPath == mountPath else { return }
            self.smartPlaylistDefinitions = loaded
            if var device = self.detector.selectedDevice, var library = device.library {
                self.smartPlaylistService.updateAllSmartPlaylists(in: &library, definitions: &self.smartPlaylistDefinitions)
                device.library = library
                self.detector.selectedDevice = device
            }
        }
    }

    private func enqueueLibraryWrite(
        _ snapshot: iPodDevice,
        operation: @escaping @Sendable (inout iPodDevice) throws -> Void
    ) -> Task<Result<iPodDevice, Error>, Never> {
        let previousWrite = libraryWriteTask
        let write = Task.detached(priority: .userInitiated) { () -> Result<iPodDevice, Error> in
            _ = await previousWrite?.value
            var device = snapshot
            do {
                try operation(&device)
                return .success(device)
            } catch {
                return .failure(error)
            }
        }
        libraryWriteTask = write
        return write
    }

    private func commitLibrary(
        _ snapshot: iPodDevice,
        showsSyncIndicator: Bool = true,
        reconciledTrackIDs: Set<UInt32> = [],
        success: L10nKey? = nil,
        failure: (@Sendable (String) -> L10nKey)? = nil,
        operation: @escaping @Sendable (inout iPodDevice) throws -> Void = { try TrackImporter.syncLibrary(device: &$0, onProgress: nil) }
    ) {
        var updatedSnapshot = snapshot
        if var lib = updatedSnapshot.library {
            smartPlaylistService.updateAllSmartPlaylists(in: &lib, definitions: &smartPlaylistDefinitions)
            updatedSnapshot.library = lib
            let definitionsToSave = Array(smartPlaylistDefinitions.values)
            let mountPath = updatedSnapshot.mountPath
            let service = smartPlaylistService
            Task.detached(priority: .utility) {
                service.saveDefinitions(definitionsToSave, to: mountPath)
            }
        }
        if showsSyncIndicator {
            pendingIndicatorCommits += 1
            isSyncing = true
        }
        let write = enqueueLibraryWrite(updatedSnapshot, operation: operation)
        Task { [weak self] in
            let outcome = await write.value
            guard let self else { return }
            if showsSyncIndicator {
                self.pendingIndicatorCommits -= 1
                if self.pendingIndicatorCommits == 0 && !self.isImporting && !self.isConvertingAudio {
                    self.isSyncing = false
                }
            }
            switch outcome {
            case .success(let committed):
                self.reconcileLibrary(with: committed, trackIDs: reconciledTrackIDs)
                if let success {
                    self.alertMessage = self.loc.tr(success)
                }
            case .failure(let error):
                if let failure {
                    self.alertMessage = self.loc.tr(failure(error.localizedDescription))
                }
            }
        }
    }

    private func reconcileLibrary(with committed: iPodDevice, trackIDs: Set<UInt32>) {
        guard var device = detector.selectedDevice,
              device.mountPath == committed.mountPath,
              var library = device.library,
              let committedLibrary = committed.library else { return }

        var changed = false
        if committed.totalSpaceBytes > 0 && device.totalSpaceBytes != committed.totalSpaceBytes {
            device.totalSpaceBytes = committed.totalSpaceBytes
            changed = true
        }
        if device.freeSpaceBytes != committed.freeSpaceBytes {
            device.freeSpaceBytes = committed.freeSpaceBytes
            changed = true
        }
        if device.firewireGUID.isEmpty && !committed.firewireGUID.isEmpty {
            device.firewireGUID = committed.firewireGUID
            changed = true
        }
        if library.referenceInfo == nil, let referenceInfo = committedLibrary.referenceInfo {
            library.referenceInfo = referenceInfo
            changed = true
        }
        if library.playlists != committedLibrary.playlists {
            library.playlists = committedLibrary.playlists
            changed = true
        }
        if !trackIDs.isEmpty {
            let committedTracks = Self.tracksByID(committedLibrary.tracks)
            for index in library.tracks.indices where trackIDs.contains(library.tracks[index].id) {
                if let committedTrack = committedTracks[library.tracks[index].id] {
                    library.tracks[index] = committedTrack
                    changed = true
                }
            }
        }
        guard changed else { return }
        device.library = library
        detector.selectedDevice = device
    }

    private nonisolated static func tracksByID(_ tracks: [iPodTrack]) -> [UInt32: iPodTrack] {
        Dictionary(tracks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private func libraryCountsMessage(for device: iPodDevice, portuguesePrefix: String, englishPrefix: String) -> String {
        let trackCount = device.library?.tracks.count ?? 0
        let playlistCount = device.library?.playlists.filter({ !$0.isMaster }).count ?? 0
        return loc.language == .portuguese
            ? "\(portuguesePrefix) (\(trackCount) músicas, \(playlistCount) playlists)"
            : "\(englishPrefix) (\(trackCount) songs, \(playlistCount) playlists)"
    }

    public func restoreDeviceBackup() {
        isConfirmRestorePresented = false
        guard let device = detector.selectedDevice, !isDeviceBusy else { return }
        isSyncing = true

        let write = enqueueLibraryWrite(device) { device in
            guard try TrackImporter.restoreDatabaseBackup(for: &device) else {
                throw BackupRestoreError.noBackupFound
            }
        }
        Task { [weak self] in
            let outcome = await write.value
            guard let self else { return }
            self.isSyncing = false
            switch outcome {
            case .success(let restored):
                self.detector.selectedDevice = restored
                self.clearFilters()
                self.alertMessage = self.libraryCountsMessage(
                    for: restored,
                    portuguesePrefix: "Biblioteca restaurada com sucesso!",
                    englishPrefix: "Library restored successfully!"
                )
            case .failure(BackupRestoreError.noBackupFound):
                self.alertMessage = self.loc.tr(.noBackupFound)
            case .failure(let error):
                self.alertMessage = "\(self.loc.tr(.restoreFailedMessage)): \(error.localizedDescription)"
            }
        }
    }

    private enum BackupRestoreError: Error {
        case noBackupFound
    }

    private static let backupTimestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HHmm"
        return formatter
    }()

    public func exportDatabaseBackupToMac() {
        guard let device = detector.selectedDevice else { return }
        let savePanel = NSSavePanel()
        savePanel.canCreateDirectories = true
        let safeName = device.name.components(separatedBy: CharacterSet(charactersIn: "/:\\")).joined(separator: "_")
        let timestamp = Self.backupTimestampFormatter.string(from: Date())
        savePanel.nameFieldStringValue = "iTunesDB_\(safeName)_\(timestamp).bak"
        savePanel.prompt = loc.language == .portuguese ? "Salvar Backup" : "Save Backup"
        savePanel.title = loc.tr(.exportBackupButton)

        guard savePanel.runModal() == .OK, let destinationURL = savePanel.url else { return }

        Task { [weak self] in
            let outcome = await Task.detached(priority: .userInitiated) { () -> Result<Void, Error> in
                Result { try TrackImporter.exportDatabaseBackup(from: device, to: destinationURL) }
            }.value
            guard let self else { return }
            switch outcome {
            case .success:
                self.alertMessage = self.loc.tr(.exportBackupSuccess)
            case .failure(let error):
                self.alertMessage = self.loc.language == .portuguese
                    ? "Erro ao exportar backup: \(error.localizedDescription)"
                    : "Error exporting backup: \(error.localizedDescription)"
            }
        }
    }

    public func restoreDatabaseBackupFromMacFile() {
        guard let device = detector.selectedDevice, !isDeviceBusy else { return }
        let openPanel = NSOpenPanel()
        openPanel.canChooseFiles = true
        openPanel.canChooseDirectories = false
        openPanel.allowsMultipleSelection = false
        openPanel.prompt = loc.language == .portuguese ? "Restaurar" : "Restore"
        openPanel.title = loc.tr(.restoreFromFileButton)

        guard openPanel.runModal() == .OK, let fileURL = openPanel.url else { return }

        isSyncing = true
        let write = enqueueLibraryWrite(device) { device in
            try TrackImporter.restoreDatabaseBackup(from: fileURL, for: &device)
        }
        Task { [weak self] in
            let outcome = await write.value
            guard let self else { return }
            self.isSyncing = false
            switch outcome {
            case .success(let restored):
                self.detector.selectedDevice = restored
                self.clearFilters()
                self.alertMessage = self.libraryCountsMessage(
                    for: restored,
                    portuguesePrefix: "Backup restaurado com sucesso!",
                    englishPrefix: "Backup restored successfully!"
                )
            case .failure(let error):
                self.alertMessage = "\(self.loc.tr(.restoreFailedMessage)): \(error.localizedDescription)"
            }
        }
    }

    public func syncCurrentDevice() {
        guard let device = detector.selectedDevice, !isSyncing, !isImporting else { return }
        isSyncing = true
        beginBackgroundActivity(.deviceSync)

        activeBackgroundTask = BackgroundSyncTask(
            title: loc.language == .portuguese ? "Sincronizando com o iPod..." : "Syncing with iPod...",
            detail: loc.language == .portuguese ? "Iniciando sincronização..." : "Starting sync...",
            progress: 0.0,
            mediaDomain: .general,
            isCancellable: false
        )

        let onArtworkProgress: @Sendable (Double, String) -> Void = { [weak self] progress, status in
            Task { @MainActor [weak self] in
                self?.updateActiveBackgroundTask(progress: progress * 0.5, detail: status)
            }
        }
        let onSyncProgress: @Sendable (Double, String) -> Void = { [weak self] progress, status in
            Task { @MainActor [weak self] in
                self?.updateActiveBackgroundTask(progress: 0.5 + progress * 0.5, detail: status)
            }
        }

        let previousWrite = libraryWriteTask
        let write = Task.detached(priority: .userInitiated) { () -> Result<iPodDevice, Error> in
            _ = await previousWrite?.value
            var workingDevice = device
            _ = await ArtworkDBWriter.syncMissingArtwork(for: &workingDevice, onProgress: onArtworkProgress)
            do {
                try TrackImporter.syncLibrary(device: &workingDevice, onProgress: onSyncProgress)
                return .success(workingDevice)
            } catch {
                return .failure(error)
            }
        }
        libraryWriteTask = write

        Task { [weak self] in
            let outcome = await write.value
            guard let self else { return }
            self.isSyncing = false
            self.activeBackgroundTask = nil
            self.endBackgroundActivity(.deviceSync)
            switch outcome {
            case .success(let synced):
                self.detector.selectedDevice = synced
                self.alertMessage = self.loc.tr(.syncSuccess)
            case .failure(let error):
                self.alertMessage = self.loc.tr(.syncError(error.localizedDescription))
            }
        }
    }

    private func normalized(_ str: String) -> String {
        str.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }

    private var normalizedSearchQuery: String {
        normalized(searchQuery.trimmingCharacters(in: .whitespaces))
    }

    private func filter(_ tracks: [iPodTrack], matching query: String, fields: [KeyPath<iPodTrack, String>]) -> [iPodTrack] {
        guard !query.isEmpty else { return tracks }
        return tracks.filter { track in
            fields.contains { normalized(track[keyPath: $0]).contains(query) }
        }
    }

    private func displayArtist(of track: iPodTrack, unknown: String) -> String {
        track.artist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? unknown : track.artist
    }

    private func displayAlbum(of track: iPodTrack, unknown: String) -> String {
        track.album.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? unknown : track.album
    }

    public var activeTracks: [iPodTrack] {
        guard let library = detector.selectedDevice?.library else {
            return []
        }

        let query = normalizedSearchQuery
        if let cached = cachedActiveTracks, cached.version == libraryVersion, cached.query == query {
            return cached.tracks
        }

        let musicTracks = library.tracks.filter { !$0.isVideo && !$0.isPodcast && !$0.isAudiobook }
        let result = filter(musicTracks, matching: query, fields: [\.title, \.artist, \.album, \.genre, \.composer])

        cachedActiveTracks = (version: libraryVersion, query: query, tracks: result)
        return result
    }

    public var currentDisplayedTracks: [iPodTrack] {
        let currentPlaylistID = selectedPlaylist?.id
        if let cached = cachedDisplayedTracks,
           cached.version == libraryVersion,
           cached.query == searchQuery,
           cached.playlistID == currentPlaylistID,
           cached.artist == selectedArtist,
           cached.album == selectedAlbum,
           cached.sortField == sortField,
           cached.sortAscending == sortAscending {
            return cached.tracks
        }

        let filtered: [iPodTrack]

        if let selectedPlaylist {
            let trackMap = Self.tracksByID(detector.selectedDevice?.library?.tracks ?? [])
            let inOrderTracks = selectedPlaylist.trackIDs.compactMap { trackMap[$0] }
            filtered = filter(inOrderTracks, matching: normalizedSearchQuery, fields: [\.title, \.artist, \.album, \.genre])
        } else if let selectedArtist {
            let unknownArtist = loc.tr(.unknownArtist)
            filtered = activeTracks.filter {
                $0.artist == selectedArtist || displayArtist(of: $0, unknown: unknownArtist) == selectedArtist
            }
        } else if let selectedAlbum {
            let unknownAlbum = loc.tr(.unknownAlbum)
            filtered = activeTracks.filter {
                $0.album == selectedAlbum || displayAlbum(of: $0, unknown: unknownAlbum) == selectedAlbum
            }
        } else {
            filtered = activeTracks
        }

        let sorted = filtered.sorted { a, b in
            let comparison = Self.compare(a, b, by: sortField)
            if comparison == .orderedSame {
                return a.id < b.id
            }
            return sortAscending ? (comparison == .orderedAscending) : (comparison == .orderedDescending)
        }

        cachedDisplayedTracks = (
            version: libraryVersion,
            query: searchQuery,
            playlistID: currentPlaylistID,
            artist: selectedArtist,
            album: selectedAlbum,
            sortField: sortField,
            sortAscending: sortAscending,
            tracks: sorted
        )
        return sorted
    }

    private static func compareValues<T: Comparable>(_ lhs: T, _ rhs: T) -> ComparisonResult {
        if lhs == rhs { return .orderedSame }
        return lhs < rhs ? .orderedAscending : .orderedDescending
    }

    private static func compare(_ a: iPodTrack, _ b: iPodTrack, by field: TrackSortField) -> ComparisonResult {
        switch field {
        case .trackNumber:
            if a.discNumber != b.discNumber {
                return compareValues(a.discNumber, b.discNumber)
            }
            if a.trackNumber != b.trackNumber {
                return compareValues(a.trackNumber, b.trackNumber)
            }
            return a.title.localizedCaseInsensitiveCompare(b.title)
        case .title:
            return a.title.localizedCaseInsensitiveCompare(b.title)
        case .artist:
            return a.artist.localizedCaseInsensitiveCompare(b.artist)
        case .album:
            return a.album.localizedCaseInsensitiveCompare(b.album)
        case .fileFormat:
            return a.fileFormat.localizedCaseInsensitiveCompare(b.fileFormat)
        case .duration:
            return compareValues(a.durationMs, b.durationMs)
        }
    }

    public func toggleSort(by field: TrackSortField) {
        if sortField == field {
            sortAscending.toggle()
        } else {
            sortField = field
            sortAscending = true
        }
    }

    public var artistsList: [ArtistInfo] {
        if let cached = cachedArtistsList, cached.version == libraryVersion, cached.query == searchQuery {
            return cached.artists
        }

        let unknownArtist = loc.tr(.unknownArtist)
        var artistTracks: [String: [iPodTrack]] = [:]
        for track in activeTracks {
            artistTracks[displayArtist(of: track, unknown: unknownArtist), default: []].append(track)
        }

        let result = artistTracks.map { artist, tracks in
            ArtistInfo(name: artist, trackCount: tracks.count, albumCount: Set(tracks.map(\.album)).count)
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        cachedArtistsList = (version: libraryVersion, query: searchQuery, artists: result)
        return result
    }

    public var albumsList: [AlbumInfo] {
        if let cached = cachedAlbumsList, cached.version == libraryVersion, cached.query == searchQuery {
            return cached.albums
        }

        let unknownAlbum = loc.tr(.unknownAlbum)
        let unknownArtist = loc.tr(.unknownArtist)

        var albumTracks: [String: (title: String, artist: String, tracks: [iPodTrack])] = [:]
        for track in activeTracks {
            let album = displayAlbum(of: track, unknown: unknownAlbum)
            let artist = displayArtist(of: track, unknown: unknownArtist)
            let key = "\(album.lowercased())|\(artist.lowercased())"
            albumTracks[key, default: (title: album, artist: artist, tracks: [])].tracks.append(track)
        }

        let result = albumTracks.values.map { entry in
            AlbumInfo(
                title: entry.title,
                artist: entry.artist,
                year: entry.tracks.map(\.year).filter { $0 > 0 }.min() ?? 0,
                trackCount: entry.tracks.count,
                representativeTrack: entry.tracks.first
            )
        }.sorted {
            let titleComparison = $0.title.localizedCaseInsensitiveCompare($1.title)
            if titleComparison == .orderedSame {
                return $0.artist.localizedCaseInsensitiveCompare($1.artist) == .orderedAscending
            }
            return titleComparison == .orderedAscending
        }

        cachedAlbumsList = (version: libraryVersion, query: searchQuery, albums: result)
        return result
    }

    public var missingArtworkAlbumsCount: Int {
        albumsList.filter { album in
            guard let track = album.representativeTrack else { return false }
            return artworkCache.artwork(for: track) == nil
        }.count
    }

    private static let audiobookPlaylistNames: Set<String> = ["audiobooks", "livros em áudio"]

    public var musicPlaylistsList: [iPodPlaylist] {
        guard let playlists = detector.selectedDevice?.library?.playlists else { return [] }
        return playlists.filter { playlist in
            !(playlist.isMaster || playlist.isPodcast || playlist.isFolder || playlist.isVideo || playlist.isAudiobook
              || Self.audiobookPlaylistNames.contains(playlist.name.lowercased()))
        }
    }

    public var videoPlaylistsList: [iPodPlaylist] {
        guard let playlists = detector.selectedDevice?.library?.playlists else { return [] }
        return playlists.filter { playlist in
            playlist.isVideo && !(playlist.isMaster || playlist.isPodcast || playlist.isFolder || playlist.isAudiobook)
        }
    }

    public var playlistsList: [iPodPlaylist] {
        musicPlaylistsList
    }

    public struct LibraryDomainStats: Equatable {
        public let musicCount: Int
        public let audiobookCount: Int
        public let podcastCount: Int
        public let unplayedPodcastCount: Int
        public let videoCount: Int
        public let tracksByID: [UInt32: iPodTrack]
    }

    private var cachedDomainStats: (version: Int, stats: LibraryDomainStats)?

    public var libraryDomainStats: LibraryDomainStats {
        if let cached = cachedDomainStats, cached.version == libraryVersion {
            return cached.stats
        }
        let tracks = detector.selectedDevice?.library?.tracks ?? []
        var musicCount = 0
        var audiobookCount = 0
        var podcastCount = 0
        var unplayedPodcastCount = 0
        var videoCount = 0
        var byID: [UInt32: iPodTrack] = [:]
        byID.reserveCapacity(tracks.count)
        for track in tracks {
            byID[track.id] = track
            if track.isVideo {
                videoCount += 1
            } else if track.isPodcast {
                podcastCount += 1
                if track.isUnplayed { unplayedPodcastCount += 1 }
            } else if track.isAudiobook {
                audiobookCount += 1
            } else {
                musicCount += 1
            }
        }
        let stats = LibraryDomainStats(
            musicCount: musicCount,
            audiobookCount: audiobookCount,
            podcastCount: podcastCount,
            unplayedPodcastCount: unplayedPodcastCount,
            videoCount: videoCount,
            tracksByID: byID
        )
        cachedDomainStats = (version: libraryVersion, stats: stats)
        return stats
    }

    public var allTracksList: [iPodTrack] {
        detector.selectedDevice?.library?.tracks ?? []
    }

    public var allVideosList: [iPodTrack] {
        detector.selectedDevice?.library?.tracks.filter { $0.isVideo } ?? []
    }

    public var filteredVideosList: [iPodTrack] {
        let videos = allVideosList
        let byKind: [iPodTrack]
        switch selectedVideoFilter {
        case .all:
            byKind = videos
        case .movies:
            byKind = videos.filter { $0.videoKind == .movie }
        case .tvShows:
            byKind = videos.filter { $0.videoKind == .tvShow }
        case .musicVideos:
            byKind = videos.filter { $0.videoKind == .musicVideo }
        }
        return filter(byKind, matching: normalizedSearchQuery, fields: [\.title, \.artist, \.tvShow, \.tvEpisode, \.videoDescription])
    }

    public var allAudiobooksList: [iPodTrack] {
        detector.selectedDevice?.library?.tracks.filter { $0.isAudiobook } ?? []
    }

    public var filteredAudiobooksList: [iPodTrack] {
        filter(allAudiobooksList, matching: normalizedSearchQuery, fields: [\.title, \.artist, \.album, \.composer])
    }

    public func updateBookmark(trackID: UInt32, positionMs: Int) {
        guard var device = detector.selectedDevice, var library = device.library else { return }
        guard let idx = library.tracks.firstIndex(where: { $0.id == trackID }) else { return }
        guard library.tracks[idx].bookmarkTimeMs != positionMs else { return }

        library.tracks[idx].bookmarkTimeMs = positionMs
        device.library = library
        detector.selectedDevice = device
        libraryVersion += 1
    }

    public func resetBookmark(track: iPodTrack) {
        updateBookmark(trackID: track.id, positionMs: 0)
    }

    public func mergePlayCountsIfAvailable() {
        guard let mountPath = detector.selectedDevice?.mountPath else { return }
        let playCountsURL = mountPath
            .appendingPathComponent("iPod_Control", isDirectory: true)
            .appendingPathComponent("iTunes", isDirectory: true)
            .appendingPathComponent("Play Counts")

        Task { [weak self] in
            let (entries, otgFiles) = await Task.detached(priority: .utility) { () -> ([PlayCountEntry], [OTGPlaylistFile]) in
                let parsedEntries = FileManager.default.fileExists(atPath: playCountsURL.path)
                    ? PlayCountsParser.parseFile(at: playCountsURL)
                    : []
                let parsedOTG = OTGPlaylistParser.discoverOTGPlaylists(mountPath: mountPath)
                return (parsedEntries, parsedOTG)
            }.value
            guard !entries.isEmpty || !otgFiles.isEmpty else { return }
            self?.applyDeviceSyncDeltas(playCounts: entries, otgFiles: otgFiles, mountPath: mountPath)
        }
    }

    private func applyDeviceSyncDeltas(playCounts entries: [PlayCountEntry], otgFiles: [OTGPlaylistFile], mountPath: URL) {
        guard var device = detector.selectedDevice, device.mountPath == mountPath, var library = device.library else { return }

        var modified = false
        for entry in entries where library.tracks.indices.contains(entry.index) {
            if entry.bookmarkTimeMs > 0 && entry.bookmarkTimeMs != library.tracks[entry.index].bookmarkTimeMs {
                library.tracks[entry.index].bookmarkTimeMs = entry.bookmarkTimeMs
                modified = true
            }
            if entry.playCount > 0 {
                let updatedCount = library.tracks[entry.index].playCount + entry.playCount
                if updatedCount != library.tracks[entry.index].playCount {
                    library.tracks[entry.index].playCount = updatedCount
                    modified = true
                }
            }
            if entry.rating > 0 && entry.rating <= 100 && entry.rating != library.tracks[entry.index].rating {
                library.tracks[entry.index].rating = entry.rating
                modified = true
            }
        }

        var importedOTGCount = 0
        var consumedOTGURLs: [URL] = []
        if !otgFiles.isEmpty {
            let existingNames = Set(library.playlists.map { $0.name.lowercased() })
            var nextOTGNumber = 1
            for otg in otgFiles {
                let trackIDs = otg.trackIndices.compactMap { index -> UInt32? in
                    guard library.tracks.indices.contains(index) else { return nil }
                    return library.tracks[index].id
                }
                guard !trackIDs.isEmpty else { continue }

                // Avoid re-importing an identical OTG playlist if already present
                let alreadyExists = library.playlists.contains {
                    !$0.isMaster && $0.name.lowercased().hasPrefix("on-the-go") && $0.trackIDs == trackIDs
                }
                if alreadyExists {
                    consumedOTGURLs.append(otg.fileURL)
                    continue
                }

                while existingNames.contains("on-the-go \(nextOTGNumber)") {
                    nextOTGNumber += 1
                }
                let playlistName = "On-The-Go \(nextOTGNumber)"
                nextOTGNumber += 1

                let newPlaylist = iPodPlaylist(
                    id: Self.nextPlaylistID(in: library.playlists),
                    name: playlistName,
                    isMaster: false,
                    trackIDs: trackIDs,
                    playlistDescription: loc.language == .portuguese
                        ? "Criada no iPod (On-The-Go)"
                        : "Created on iPod (On-The-Go)"
                )
                library.playlists.append(newPlaylist)
                consumedOTGURLs.append(otg.fileURL)
                importedOTGCount += 1
                modified = true
            }
        }

        guard modified else { return }
        device.library = library
        detector.selectedDevice = device
        libraryVersion += 1

        if importedOTGCount > 0 {
            let urlsToCleanup = consumedOTGURLs
            let isPT = loc.language == .portuguese
            commitLibrary(device, showsSyncIndicator: false, operation: { updatedDevice in
                try TrackImporter.syncLibrary(device: &updatedDevice, onProgress: nil)
                for url in urlsToCleanup {
                    try? FileManager.default.removeItem(at: url)
                }
            })
            alertMessage = isPT
                ? "\(importedOTGCount) playlist(s) On-The-Go importada(s) do iPod!"
                : "\(importedOTGCount) On-The-Go playlist(s) imported from iPod!"
        }
    }

    public var allPodcastsList: [iPodTrack] {
        detector.selectedDevice?.library?.tracks.filter { $0.isPodcast } ?? []
    }

    public var filteredPodcastsList: [iPodTrack] {
        filter(allPodcastsList, matching: normalizedSearchQuery, fields: [\.title, \.artist, \.album, \.podcastShow, \.videoDescription])
    }

    public var podcastShows: [PodcastShowInfo] {
        if let cached = cachedPodcastShows, cached.version == libraryVersion, cached.query == searchQuery {
            return cached.shows
        }

        var grouped: [String: [iPodTrack]] = [:]
        var authorMap: [String: String] = [:]

        for track in filteredPodcastsList {
            let showName = track.podcastShow
            grouped[showName, default: []].append(track)
            if authorMap[showName] == nil && !track.artist.isEmpty && track.artist != "Unknown Artist" {
                authorMap[showName] = track.artist
            }
        }

        let shows = grouped.map { name, tracks in
            let sortedTracks = tracks.sorted { a, b in
                if a.year != b.year && a.year > 0 && b.year > 0 {
                    return a.year > b.year
                }
                if a.dateAdded != b.dateAdded {
                    return a.dateAdded > b.dateAdded
                }
                return a.id > b.id
            }
            return PodcastShowInfo(
                name: name,
                author: authorMap[name] ?? (sortedTracks.first?.artist ?? "Podcast"),
                tracks: sortedTracks
            )
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        cachedPodcastShows = (version: libraryVersion, query: searchQuery, shows: shows)
        return shows
    }

    public func openAddPodcastModal(withURL url: String? = nil) {
        pendingPodcastFeedURL = url
        isAddPodcastModalPresented = true
    }

    public func closeAddPodcastModal() {
        pendingPodcastFeedURL = nil
        isAddPodcastModalPresented = false
    }

    private nonisolated static func subscriptionsFileURL(mountPath: URL) -> URL {
        mountPath
            .appendingPathComponent("iPod_Control/MonoPod/Podcasts", isDirectory: true)
            .appendingPathComponent("subscriptions.json")
    }

    private nonisolated static func readSubscriptions(mountPath: URL) -> [PodcastSubscription] {
        let fileURL = subscriptionsFileURL(mountPath: mountPath)
        guard let data = try? Data(contentsOf: fileURL),
              let list = try? JSONDecoder().decode([PodcastSubscription].self, from: data) else {
            return []
        }
        return list
    }

    private nonisolated static func writeSubscriptions(_ list: [PodcastSubscription], mountPath: URL) {
        let fileURL = subscriptionsFileURL(mountPath: mountPath)
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(list) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    public func loadPodcastSubscriptions() {
        subscriptionsLoadTask?.cancel()
        guard let mountPath = detector.selectedDevice?.mountPath else {
            subscriptionsLoadTask = nil
            podcastSubscriptions = []
            return
        }
        subscriptionsLoadTask = Task { [weak self] in
            let list = await Task.detached(priority: .utility) {
                Self.readSubscriptions(mountPath: mountPath)
            }.value
            guard !Task.isCancelled, let self else { return }
            self.subscriptionsLoadTask = nil
            guard self.detector.selectedDevice?.mountPath == mountPath else { return }
            self.podcastSubscriptions = list
        }
    }

    private func mutateSubscriptions(_ mutation: @escaping @MainActor (inout [PodcastSubscription]) -> Void) {
        guard let mountPath = detector.selectedDevice?.mountPath else { return }
        guard let pendingLoad = subscriptionsLoadTask else {
            applySubscriptionMutation(mutation, mountPath: mountPath)
            return
        }
        Task { [weak self] in
            await pendingLoad.value
            self?.applySubscriptionMutation(mutation, mountPath: mountPath)
        }
    }

    private func applySubscriptionMutation(_ mutation: @MainActor (inout [PodcastSubscription]) -> Void, mountPath: URL) {
        guard detector.selectedDevice?.mountPath == mountPath else { return }
        var list = podcastSubscriptions
        mutation(&list)
        podcastSubscriptions = list

        let previousWrite = subscriptionsWriteTask
        subscriptionsWriteTask = Task.detached(priority: .utility) {
            await previousWrite?.value
            Self.writeSubscriptions(list, mountPath: mountPath)
        }
    }

    public func savePodcastSubscription(_ sub: PodcastSubscription) {
        mutateSubscriptions { list in
            if let idx = list.firstIndex(where: { $0.id == sub.id || $0.feedURL == sub.feedURL }) {
                list[idx] = sub
            } else {
                list.append(sub)
            }
        }
    }

    public func removePodcastSubscription(id: UUID) {
        mutateSubscriptions { list in
            list.removeAll(where: { $0.id == id })
        }
    }

    public func togglePodcastPlayedStatus(track: iPodTrack) {
        guard var device = detector.selectedDevice, var library = device.library else { return }
        guard let idx = library.tracks.firstIndex(where: { $0.id == track.id }) else { return }

        library.tracks[idx].isUnplayed.toggle()
        device.library = library
        detector.selectedDevice = device
        invalidateTrackCache()

        commitLibrary(device, showsSyncIndicator: false, failure: { .saveChangesError($0) })
    }

    public func markAllEpisodes(in showName: String, unplayed: Bool) {
        guard var device = detector.selectedDevice, var library = device.library else { return }

        var modified = false
        for idx in library.tracks.indices where library.tracks[idx].isPodcast && library.tracks[idx].podcastShow == showName {
            library.tracks[idx].isUnplayed = unplayed
            modified = true
        }

        guard modified else { return }
        device.library = library
        detector.selectedDevice = device
        invalidateTrackCache()

        commitLibrary(device, showsSyncIndicator: false, failure: { .saveChangesError($0) })
    }

    public func playVideoPreview(track: iPodTrack) {
        guard let device = detector.selectedDevice,
              let fileURL = AudioPlayerService.resolveFilePath(ipodPath: track.ipodPath, mountPath: device.mountPath) else {
            return
        }
        player.pause()
        previewVideoTrack = track
        videoPlayer.replaceCurrentItem(with: AVPlayerItem(url: fileURL))
        videoPlayer.play()
    }

    public func stopVideoPreview() {
        videoPlayer.pause()
        videoPlayer.currentItem?.asset.cancelLoading()
        videoPlayer.replaceCurrentItem(with: nil)
        videoPlayer = AVPlayer()
        previewVideoTrack = nil
    }

    public func openAddVideoModal() {
        isAddVideoModalPresented = true
    }

    public func closeAddVideoModal() {
        isAddVideoModalPresented = false
    }

    public func openEditVideoModal(for track: iPodTrack) {
        videoTrackToEdit = track
        isEditVideoModalPresented = true
    }

    public func closeEditVideoModal() {
        videoTrackToEdit = nil
        isEditVideoModalPresented = false
    }

    public func saveEditedVideo(
        original: iPodTrack,
        updated: iPodTrack,
        newPosterImage: NSImage? = nil,
        removePoster: Bool = false
    ) {
        saveEditedTrack(
            original: original,
            updated: updated,
            newArtworkImage: newPosterImage,
            removeArtwork: removePoster,
            newLyrics: nil
        )
    }

    public func clearFilters() {
        selectedArtist = nil
        selectedAlbum = nil
        selectedPlaylist = nil
        selectedPodcastShow = nil
    }

    private nonisolated static let importableAudioExtensions: Set<String> = TrackImporter.supportedAudioExtensions.union(["cue"])

    private nonisolated static func isImportableAudio(_ url: URL) -> Bool {
        importableAudioExtensions.contains(url.pathExtension.lowercased())
    }

    public func prepareImport(urls: [URL]) {
        importPreparationTask?.cancel()
        importPreparationTask = nil

        let existingTitles = Set(allTracksList.map { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        guard urls.contains(where: { !Self.isImportableAudio($0) }) else {
            presentImportConfirmation(for: urls, existingTitles: existingTitles)
            return
        }

        importPreparationTask = Task { [weak self] in
            let expanded = await Task.detached(priority: .userInitiated) {
                Self.expandDirectories(urls)
            }.value
            guard !Task.isCancelled, let self else { return }
            self.importPreparationTask = nil
            self.presentImportConfirmation(for: expanded, existingTitles: existingTitles)
        }
    }

    private func presentImportConfirmation(for urls: [URL], existingTitles: Set<String>) {
        let supported = urls.filter(Self.isImportableAudio)
        guard !supported.isEmpty else {
            alertMessage = loc.tr(.unsupportedAudioFormat)
            return
        }

        let unique = supported.filter { !existingTitles.contains($0.deletingPathExtension().lastPathComponent.lowercased()) }
        guard !unique.isEmpty else {
            alertMessage = loc.tr(.allDuplicatesAlert)
            return
        }

        pendingImportURLs = unique
        duplicateCountInPending = supported.count - unique.count
        isConfirmImportPresented = true
    }

    private nonisolated static func expandDirectories(_ urls: [URL]) -> [URL] {
        let fileManager = FileManager.default
        var result: [URL] = []
        for url in urls {
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
                result.append(url)
                continue
            }
            guard let enumerator = fileManager.enumerator(
                at: url,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }
            for case let fileURL as URL in enumerator where isImportableAudio(fileURL) {
                result.append(fileURL)
            }
        }
        let cueFiles = result.filter { $0.pathExtension.lowercased() == "cue" }
        guard !cueFiles.isEmpty else { return result }
        var referencedAudio = Set<URL>()
        for cueURL in cueFiles {
            if let doc = CueSheetParser.parseFile(at: cueURL),
               let refURL = CueSheetParser.resolveAudioFile(for: cueURL, document: doc) {
                referencedAudio.insert(refURL.standardizedFileURL)
            }
        }
        return result.filter { !referencedAudio.contains($0.standardizedFileURL) }
    }

    public func performConfirmedImport() {
        isConfirmImportPresented = false
        guard let device = detector.selectedDevice, !pendingImportURLs.isEmpty, !isImporting else { return }

        isImporting = true
        isSyncing = true
        importProgress = 0.0
        importStatusText = loc.language == .portuguese ? "Iniciando importação..." : "Starting import..."

        let urlsToImport = pendingImportURLs
        let isAudiobookOnly = urlsToImport.allSatisfy { $0.pathExtension.lowercased() == "m4b" }
        let title: String
        if isAudiobookOnly {
            title = loc.language == .portuguese ? "Importando audiolivros..." : "Importing audiobooks..."
        } else {
            title = loc.language == .portuguese ? "Importando músicas..." : "Importing music..."
        }

        activeBackgroundTask = BackgroundSyncTask(
            title: title,
            detail: importStatusText,
            progress: 0.0,
            mediaDomain: isAudiobookOnly ? .audiobook : .music,
            isCancellable: true
        )

        beginBackgroundActivity(.libraryImport)

        let onProgress: @Sendable (Double, String) -> Void = { [weak self] progress, status in
            Task { @MainActor [weak self] in
                guard let self, self.isImporting else { return }
                self.importProgress = progress
                self.importStatusText = status
                self.updateActiveBackgroundTask(progress: progress, detail: status)
            }
        }

        let autoFetch = autoFetchArtworkOnImport
        importTask = Task.detached(priority: .userInitiated) { [weak self] in
            var workingDevice = device
            do {
                let result = try await TrackImporter.importFiles(
                    urls: urlsToImport,
                    to: &workingDevice,
                    autoFetchArtwork: autoFetch,
                    onProgress: onProgress
                )
                let importedDevice = workingDevice
                let wasCancelled = Task.isCancelled
                await self?.finishImport(result: result, device: importedDevice, wasCancelled: wasCancelled)
            } catch {
                let wasCancelled = Task.isCancelled
                await self?.failImport(error: error, wasCancelled: wasCancelled)
            }
        }
    }

    private func finishImport(result: ImportResult, device: iPodDevice, wasCancelled: Bool) {
        if detector.selectedDevice?.mountPath == device.mountPath {
            detector.selectedDevice = device
        }
        pendingImportURLs = []
        selectedFilesToImport = []
        duplicateCountInPending = 0
        guard !wasCancelled else { return }

        resetImportState()
        if !result.failedFiles.isEmpty {
            alertMessage = loc.tr(.songsImportPartial(result.importedTracks.count, result.failedFiles.count))
        } else {
            var message = loc.tr(.songsAddedSuccess(result.importedTracks.count))
            if result.skippedDuplicatesCount > 0 {
                message += " (\(loc.tr(.duplicatesSkipped(result.skippedDuplicatesCount))))"
            }
            alertMessage = message
        }
    }

    private func failImport(error: Error, wasCancelled: Bool) {
        guard !wasCancelled else { return }
        resetImportState()
        alertMessage = loc.tr(.errorSavingIPod(error.localizedDescription))
    }

    private func resetImportState() {
        isImporting = false
        isSyncing = false
        activeBackgroundTask = nil
        importTask = nil
        endBackgroundActivity(.libraryImport)
    }

    public func cancelPendingImport() {
        importPreparationTask?.cancel()
        importPreparationTask = nil
        pendingImportURLs = []
        duplicateCountInPending = 0
        isConfirmImportPresented = false
    }

    public func openEditModal(for track: iPodTrack, tab: Int = 0) {
        trackToEdit = track
        editModalDefaultTab = tab
        isEditTrackModalPresented = true
    }

    public func closeEditModal() {
        trackToEdit = nil
        editModalDefaultTab = 0
        isEditTrackModalPresented = false
    }

    public func openBatchEditModal(for tracks: [iPodTrack]? = nil) {
        let targets: [iPodTrack]
        if let tracks, !tracks.isEmpty {
            targets = tracks
        } else {
            let selectedIDs = selectedTrackIDs
            targets = allTracksList.filter { selectedIDs.contains($0.id) && !$0.isVideo }
        }
        guard !targets.isEmpty else { return }
        if targets.count == 1, let single = targets.first {
            openEditModal(for: single)
            return
        }
        tracksToBatchEdit = targets
        isBatchEditModalPresented = true
    }

    public func closeBatchEditModal() {
        tracksToBatchEdit = []
        isBatchEditModalPresented = false
    }

    public func saveBatchEditedTracks(
        tracks: [iPodTrack],
        changes: BatchTrackEditChanges,
        newArtworkImage: NSImage? = nil,
        removeArtwork: Bool = false
    ) {
        guard var device = detector.selectedDevice, var library = device.library, !tracks.isEmpty else { return }
        let targetIDs = Set(tracks.map(\.id))

        let newArtworkData = newArtworkImage.flatMap { ImageProcessing.encodeJPEG(nsImage: $0, maxPixelSize: 1200, quality: 0.90) }

        var updatedMap: [UInt32: (original: iPodTrack, updated: iPodTrack)] = [:]
        for index in library.tracks.indices where targetIDs.contains(library.tracks[index].id) {
            let original = library.tracks[index]
            var updated = removeArtwork ? original.clearingArtwork() : original
            if let artist = changes.artist { updated.artist = artist }
            if let album = changes.album { updated.album = album }
            if let albumArtist = changes.albumArtist { updated.albumArtist = albumArtist }
            if let genre = changes.genre { updated.genre = genre }
            if let composer = changes.composer { updated.composer = composer }
            if let year = changes.year { updated.year = year }
            if let rating = changes.rating { updated.rating = rating }
            if let rem = changes.rememberPlaybackPosition { updated.rememberPlaybackPosition = rem }
            if let skip = changes.skipWhenShuffling { updated.skipWhenShuffling = skip }

            library.tracks[index] = updated
            updatedMap[original.id] = (original, updated)

            if let newArtworkImage {
                artworkCache.saveImage(newArtworkImage, for: updated)
            } else if removeArtwork {
                artworkCache.removeImage(for: updated)
            }
            if player.currentTrack?.id == original.id {
                player.currentTrack = updated
            }
        }

        device.library = library
        detector.selectedDevice = device
        closeBatchEditModal()

        let entriesToPersist = Array(updatedMap.values)
        commitLibrary(
            device,
            reconciledTrackIDs: targetIDs,
            success: .trackUpdatedSuccess,
            failure: { .saveChangesError($0) }
        ) { workingDevice in
            guard var workingLibrary = workingDevice.library else { return }
            let indexByID = Dictionary(uniqueKeysWithValues: workingLibrary.tracks.enumerated().map { ($1.id, $0) })
            let artworkDBWriter = ArtworkDBWriter(mountPath: workingDevice.mountPath)
            var sharedArtID: UInt32 = 0

            for pair in entriesToPersist {
                guard let idx = indexByID[pair.original.id] else { continue }
                var finalTrack = pair.updated
                let fileURL = AudioPlayerService.resolveFilePath(ipodPath: pair.original.ipodPath, mountPath: workingDevice.mountPath)

                if let newArtworkData {
                    if let fileURL {
                        try? ArtworkWriter.writeArtwork(newArtworkData, to: fileURL)
                    }
                    if sharedArtID == 0,
                       let createdID = try? artworkDBWriter.addArtwork(imageData: newArtworkData, trackDBID: UInt64(finalTrack.id)) {
                        sharedArtID = createdID
                    }
                    if sharedArtID > 0 {
                        finalTrack.artworkID = sharedArtID
                        finalTrack.artworkCount = 1
                        finalTrack.artworkSize = 204_800
                    }
                } else if removeArtwork {
                    if let fileURL {
                        try? ArtworkWriter.writeArtwork(nil, to: fileURL)
                    }
                    finalTrack.artworkID = 0
                    finalTrack.artworkCount = 0
                    finalTrack.artworkSize = 0
                }

                if (newArtworkData != nil || removeArtwork),
                   let fileURL,
                   let newSize = BufferedFileCopier.fileSize(at: fileURL) {
                    finalTrack.fileSize = newSize
                }
                workingLibrary.tracks[idx] = finalTrack
            }

            workingDevice.library = workingLibrary
            try TrackImporter.syncLibrary(device: &workingDevice, onProgress: nil)
        }
    }

    public func openLyricsViewer(for track: iPodTrack) {
        trackForLyricsViewer = track
        currentViewerLyrics = nil
        isViewerLyricsLoading = true
        isLyricsViewerPresented = true

        lyricsLoadTask?.cancel()
        lyricsLoadTask = Task { [weak self] in
            guard let self else { return }
            let lyrics = await self.loadLyrics(for: track)
            guard !Task.isCancelled, self.trackForLyricsViewer?.id == track.id else { return }
            self.currentViewerLyrics = lyrics
            self.isViewerLyricsLoading = false
        }
    }

    public func closeLyricsViewer() {
        lyricsLoadTask?.cancel()
        lyricsLoadTask = nil
        isLyricsViewerPresented = false
        trackForLyricsViewer = nil
        currentViewerLyrics = nil
        isViewerLyricsLoading = false
    }

    public func loadLyrics(for track: iPodTrack) async -> String? {
        guard let device = detector.selectedDevice,
              let fileURL = AudioPlayerService.resolveFilePath(ipodPath: track.ipodPath, mountPath: device.mountPath) else {
            return nil
        }
        return await LyricsService.readLyrics(from: fileURL)
    }

    public func saveEditedTrack(
        original: iPodTrack,
        updated: iPodTrack,
        newArtworkImage: NSImage? = nil,
        removeArtwork: Bool = false,
        newLyrics: String? = nil
    ) {
        guard var device = detector.selectedDevice, var library = device.library else { return }

        let newArtworkData: Data?
        if let newArtworkImage {
            artworkCache.saveImage(newArtworkImage, for: updated)
            newArtworkData = ImageProcessing.encodeJPEG(nsImage: newArtworkImage, maxPixelSize: 1200, quality: 0.90)
        } else {
            newArtworkData = nil
            if removeArtwork {
                artworkCache.removeImage(for: updated)
            }
        }

        if let idx = library.tracks.firstIndex(where: { $0.id == original.id }) {
            library.tracks[idx] = updated
            device.library = library
            detector.selectedDevice = device
        }

        if player.currentTrack?.id == original.id {
            player.currentTrack = updated
        }
        if trackForLyricsViewer?.id == original.id {
            trackForLyricsViewer = updated
            currentViewerLyrics = newLyrics
        }
        closeEditModal()
        closeEditVideoModal()

        commitLibrary(
            device,
            reconciledTrackIDs: [original.id],
            success: .trackUpdatedSuccess,
            failure: { .saveChangesError($0) }
        ) { device in
            try TrackImporter.updateTrack(
                original: original,
                updated: updated,
                in: &device,
                newLyrics: newLyrics,
                newArtworkData: newArtworkData,
                removeArtwork: removeArtwork
            )
        }
    }

    public func openArtworkSearchModal(
        scope: ArtworkSearchScope = .missingOnly,
        category: ArtworkSearchMediaCategory? = nil
    ) {
        artworkSearchScope = scope
        if let category {
            artworkSearchCategory = category
        } else {
            switch selectedTab {
            case .allSongs, .artists, .albums, .playlists:
                artworkSearchCategory = .music
            case .audiobooks:
                artworkSearchCategory = .audiobooks
            case .podcasts:
                artworkSearchCategory = .podcasts
            case .videos:
                artworkSearchCategory = .videos
            case .settings:
                artworkSearchCategory = .all
            }
        }
        if !isSearchingArtwork {
            artworkSearchProgress = 0.0
            artworkSearchStatusText = ""
            artworkSearchStats = (0, 0)
            artworkSearchResultsPreview = []
        }
        isArtworkSearchModalPresented = true
        refreshArtworkDBImageIDs()
    }

    public func refreshArtworkDBImageIDs() {
        artworkDBLoadTask?.cancel()
        guard let mountPath = detector.selectedDevice?.mountPath else {
            artworkDBImageIDs = []
            return
        }
        artworkDBLoadTask = Task { [weak self] in
            let ids = await Self.loadArtworkDBImageIDs(mountPath: mountPath)
            guard !Task.isCancelled, let self, self.detector.selectedDevice?.mountPath == mountPath else { return }
            self.artworkDBImageIDs = ids
        }
    }

    private nonisolated static func loadArtworkDBImageIDs(mountPath: URL) async -> Set<UInt32> {
        await Task.detached(priority: .userInitiated) {
            Set(ArtworkDBParser(mountPath: mountPath).allEntries().map(\.imageID))
        }.value
    }

    public func targetTracksForArtworkSearch() -> [iPodTrack] {
        guard let library = detector.selectedDevice?.library else { return [] }

        let domainTracks: [iPodTrack]
        switch artworkSearchCategory {
        case .music:
            domainTracks = library.tracks.filter { !$0.isAudiobook && !$0.isPodcast && !$0.isVideo }
        case .audiobooks:
            domainTracks = library.tracks.filter { $0.isAudiobook }
        case .podcasts:
            domainTracks = library.tracks.filter { $0.isPodcast }
        case .videos:
            domainTracks = library.tracks.filter { $0.isVideo }
        case .all:
            domainTracks = library.tracks
        }

        switch artworkSearchScope {
        case .missingOnly:
            let existingHardwareIDs = artworkDBImageIDs
            return domainTracks.filter { track in
                track.artworkID == 0 || !existingHardwareIDs.contains(track.artworkID) || artworkCache.artwork(for: track) == nil
            }
        case .selectedOnly:
            let selectedIDs = selectedTrackIDs
            return domainTracks.filter { selectedIDs.contains($0.id) }
        case .all:
            return domainTracks
        }
    }

    public func closeArtworkSearchModal() {
        isArtworkSearchModalPresented = false
    }

    public func cancelArtworkSearch() {
        artworkSearchTask?.cancel()
        artworkSearchTask = nil
        isSearchingArtwork = false
        activeBackgroundTask = nil
        endBackgroundActivity(.artworkSync)
    }

    private static func artworkGroupKey(for track: iPodTrack) -> String {
        if track.isAudiobook {
            return "\(track.title.lowercased())|\(track.artist.lowercased())"
        }
        if track.isVideo {
            return "\(track.title.lowercased())|\(track.videoKind.rawValue)"
        }
        let album = track.album.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let artist = track.artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(album)|\(artist)"
    }

    public func startArtworkSearch() {
        guard let mountPath = detector.selectedDevice?.mountPath, detector.selectedDevice?.library != nil, !isSearchingArtwork else { return }

        isSearchingArtwork = true
        artworkSearchProgress = 0.0
        artworkSearchResultsPreview = []
        artworkSearchStatusText = loc.language == .portuguese ? "Iniciando busca e sincronização de capas..." : "Starting artwork search & sync..."

        artworkSearchTask = Task { [weak self] in
            let ids = await Self.loadArtworkDBImageIDs(mountPath: mountPath)
            guard !Task.isCancelled, let self else { return }
            self.artworkDBImageIDs = ids
            self.runArtworkSearch()
        }
    }

    private func runArtworkSearch() {
        guard let device = detector.selectedDevice else {
            isSearchingArtwork = false
            return
        }

        let targetTracks = targetTracksForArtworkSearch()
        guard !targetTracks.isEmpty else {
            isSearchingArtwork = false
            artworkSearchTask = nil
            alertMessage = loc.tr(.searchArtworkNoneFound)
            return
        }

        var albumGroups: [String: [iPodTrack]] = [:]
        for track in targetTracks {
            albumGroups[Self.artworkGroupKey(for: track), default: []].append(track)
        }
        let uniqueAlbums = Array(albumGroups.values)
        let totalAlbums = uniqueAlbums.count
        artworkSearchStats = (0, totalAlbums)

        let domain: BackgroundMediaDomain
        switch artworkSearchCategory {
        case .music: domain = .music
        case .audiobooks: domain = .audiobook
        case .podcasts: domain = .podcast
        case .videos: domain = .video
        case .all:
            if targetTracks.allSatisfy(\.isAudiobook) {
                domain = .audiobook
            } else if targetTracks.allSatisfy(\.isVideo) {
                domain = .video
            } else if targetTracks.allSatisfy(\.isPodcast) {
                domain = .podcast
            } else {
                domain = .music
            }
        }

        activeBackgroundTask = BackgroundSyncTask(
            title: loc.language == .portuguese ? "Sincronizando capas no iPod..." : "Syncing artwork on iPod...",
            detail: artworkSearchStatusText,
            progress: 0.0,
            mediaDomain: domain,
            isCancellable: true
        )

        beginBackgroundActivity(.artworkSync)

        let artworkCache = self.artworkCache
        artworkSearchTask = Task.detached(priority: .userInitiated) { [weak self] in
            var foundCount = 0
            var workingDevice = device
            let mountURL = workingDevice.mountPath
            let artworkDBWriter = ArtworkDBWriter(mountPath: mountURL)
            var trackIndexByID: [UInt32: Int] = [:]
            for (index, track) in (workingDevice.library?.tracks ?? []).enumerated() where trackIndexByID[track.id] == nil {
                trackIndexByID[track.id] = index
            }

            for (idx, tracks) in uniqueAlbums.enumerated() {
                if Task.isCancelled { break }
                guard let rep = tracks.first else { continue }
                let albumTitle = rep.album.isEmpty ? rep.title : rep.album
                let fraction = Double(idx) / Double(totalAlbums)

                await MainActor.run { [weak self] in
                    guard let self else { return }
                    let text = self.loc.tr(.searchArtworkSearching("\(albumTitle) - \(rep.artist)"))
                    self.artworkSearchStatusText = text
                    self.artworkSearchProgress = fraction
                    self.updateActiveBackgroundTask(progress: fraction, detail: text)
                }

                var candidateData: Data? = nil
                for track in tracks {
                    if let fileURL = AudioPlayerService.resolveFilePath(ipodPath: track.ipodPath, mountPath: mountURL),
                       let extracted = try? await MetadataExtractor.extract(from: fileURL),
                       let art = extracted.artworkData, !art.isEmpty {
                        candidateData = art
                        break
                    }
                    if let cached = await artworkCache.artwork(for: track),
                       let jpeg = Self.convertImageToJPEGData(cached) {
                        candidateData = jpeg
                        break
                    }
                }

                let result: ArtworkSearchResult?
                if let candidateData, let img = NSImage(data: candidateData) {
                    result = ArtworkSearchResult(image: img, source: .appleMusic, resolution: img.size, data: candidateData)
                } else {
                    result = await ArtworkSearchService.shared.searchArtwork(
                        album: rep.album,
                        artist: rep.artist,
                        title: rep.title,
                        isAudiobook: rep.isAudiobook,
                        isPodcast: rep.isPodcast,
                        isVideo: rep.isVideo,
                        videoKind: rep.videoKind
                    )
                }

                if let result {
                    foundCount += 1
                    let newHardwareID = (try? artworkDBWriter.addArtwork(imageData: result.data, trackDBID: UInt64(rep.id))) ?? 0

                    for track in tracks {
                        if let fileURL = AudioPlayerService.resolveFilePath(ipodPath: track.ipodPath, mountPath: mountURL) {
                            try? ArtworkWriter.writeArtwork(result.data, to: fileURL)
                        }
                        if newHardwareID > 0, let trackIndex = trackIndexByID[track.id], var library = workingDevice.library,
                           library.tracks.indices.contains(trackIndex) {
                            library.tracks[trackIndex].artworkID = newHardwareID
                            library.tracks[trackIndex].artworkCount = 1
                            library.tracks[trackIndex].artworkSize = 204800
                            workingDevice.library = library
                        }
                    }

                    await MainActor.run { [weak self] in
                        guard let self else { return }
                        for track in tracks {
                            self.artworkCache.saveImage(result.image, for: track)
                        }
                        self.artworkSearchResultsPreview.insert(result, at: 0)
                        if self.artworkSearchResultsPreview.count > 12 {
                            self.artworkSearchResultsPreview.removeLast()
                        }
                    }
                }

                if foundCount > 0 && idx > 0 && idx % 10 == 0 {
                    try? TrackImporter.syncLibrary(device: &workingDevice, onProgress: nil)
                    let checkpoint = workingDevice
                    await MainActor.run { [weak self] in
                        self?.detector.selectedDevice = checkpoint
                    }
                }

                let found = foundCount
                await MainActor.run { [weak self] in
                    self?.artworkSearchStats = (found, totalAlbums)
                }
            }

            if foundCount > 0 {
                try? TrackImporter.syncLibrary(device: &workingDevice, onProgress: nil)
            }
            let finalDevice = workingDevice
            let found = foundCount
            let wasCancelled = Task.isCancelled
            await self?.finishArtworkSearch(device: finalDevice, foundCount: found, wasCancelled: wasCancelled)
        }
    }

    private func finishArtworkSearch(device: iPodDevice, foundCount: Int, wasCancelled: Bool) {
        if foundCount > 0, detector.selectedDevice?.mountPath == device.mountPath {
            detector.selectedDevice = device
        }
        refreshArtworkDBImageIDs()
        guard !wasCancelled else { return }

        artworkSearchTask = nil
        artworkSearchProgress = 1.0
        isSearchingArtwork = false
        activeBackgroundTask = nil
        endBackgroundActivity(.artworkSync)

        if foundCount > 0 {
            alertMessage = loc.tr(.searchArtworkFoundSuccess(foundCount))
            artworkSearchStatusText = loc.tr(.searchArtworkFoundSuccess(foundCount))
        } else {
            artworkSearchStatusText = loc.tr(.searchArtworkNoneFound)
        }
    }

    public func confirmDeleteTrack(track: iPodTrack) {
        trackToDelete = track
        isConfirmDeleteTrackPresented = true
    }

    public func confirmDeleteSelectedTracks() {
        guard let library = detector.selectedDevice?.library else { return }
        let ids = selectedTrackIDs.isEmpty ? (selectedTrackID.map { Set([$0]) } ?? []) : selectedTrackIDs
        let targets = library.tracks.filter { ids.contains($0.id) }
        guard !targets.isEmpty else { return }
        if targets.count == 1, let single = targets.first {
            confirmDeleteTrack(track: single)
        } else {
            tracksToDelete = targets
            isConfirmDeleteTracksPresented = true
        }
    }

    public func executeDeleteSelectedTracks() {
        let pendingTracks = tracksToDelete
        isConfirmDeleteTracksPresented = false
        tracksToDelete = []
        guard !pendingTracks.isEmpty, var device = detector.selectedDevice, var library = device.library else { return }

        let idsToDelete = Set(pendingTracks.map(\.id))
        if let currentID = player.currentTrack?.id, idsToDelete.contains(currentID) {
            player.stop()
        }
        if let previewID = previewVideoTrack?.id, idsToDelete.contains(previewID) {
            stopVideoPreview()
        }
        closeEditModal()
        closeBatchEditModal()

        library.tracks.removeAll(where: { idsToDelete.contains($0.id) })
        for i in library.playlists.indices {
            library.playlists[i].trackIDs.removeAll(where: { idsToDelete.contains($0) })
        }
        device.library = library
        detector.selectedDevice = device
        if let playlistID = selectedPlaylist?.id, let refreshed = library.playlists.first(where: { $0.id == playlistID }) {
            selectedPlaylist = refreshed
        }
        selectedTrackIDs.subtract(idsToDelete)
        if let currentSel = selectedTrackID, idsToDelete.contains(currentSel) {
            selectedTrackID = selectedTrackIDs.first
        }

        let isPT = loc.language == .portuguese
        let count = pendingTracks.count
        let mountPath = device.mountPath
        isSyncing = true
        let outcomeTask = enqueueLibraryWrite(device) { workingDevice in
            for track in pendingTracks {
                if let fileURL = AudioPlayerService.resolveFilePath(ipodPath: track.ipodPath, mountPath: mountPath) {
                    try? FileManager.default.removeItem(at: fileURL)
                }
            }
            try TrackImporter.syncLibrary(device: &workingDevice, onProgress: nil)
        }
        Task { @MainActor [weak self] in
            let result = await outcomeTask.value
            guard let self else { return }
            self.isSyncing = false
            switch result {
            case .success(let synced):
                if self.detector.selectedDevice?.mountPath == synced.mountPath {
                    self.detector.selectedDevice = synced
                }
                self.alertMessage = isPT
                    ? "\(count) faixas removidas do iPod com sucesso."
                    : "\(count) tracks deleted from iPod."
            case .failure(let error):
                self.alertMessage = self.loc.tr(.deleteSongError(error.localizedDescription))
            }
        }
    }

    public func executeDeleteTrack() {
        let pendingTrack = trackToDelete
        isConfirmDeleteTrackPresented = false
        trackToDelete = nil
        guard let track = pendingTrack, var device = detector.selectedDevice, var library = device.library else { return }

        if player.currentTrack?.id == track.id {
            player.stop()
        }
        if previewVideoTrack?.id == track.id {
            stopVideoPreview()
        }
        closeEditModal()

        library.tracks.removeAll(where: { $0.id == track.id })
        for i in library.playlists.indices {
            library.playlists[i].trackIDs.removeAll(where: { $0 == track.id })
        }
        device.library = library
        detector.selectedDevice = device
        if let playlistID = selectedPlaylist?.id, let refreshed = library.playlists.first(where: { $0.id == playlistID }) {
            selectedPlaylist = refreshed
        }
        if selectedTrackIDs.contains(track.id) || selectedTrackID == track.id {
            selectedTrackIDs.remove(track.id)
            if selectedTrackID == track.id {
                selectedTrackID = selectedTrackIDs.first
            }
        }

        commitLibrary(
            device,
            success: track.isAudiobook ? .audiobookDeletedSuccess : .trackDeletedSuccess,
            failure: { .deleteSongError($0) }
        ) { device in
            try TrackImporter.deleteTrack(track: track, from: &device)
        }
    }

    public func openNewPlaylistModal(isVideo: Bool = false) {
        newPlaylistDefaultIsVideo = isVideo
        isNewPlaylistModalPresented = true
    }

    public func openNewVideoPlaylistModal() {
        openNewPlaylistModal(isVideo: true)
    }

    private static func nextPlaylistID(in playlists: [iPodPlaylist]) -> UInt32 {
        let usedIDs = Set(playlists.map(\.id))
        var candidate = (usedIDs.max() ?? 0) &+ 1
        while candidate == 0 || usedIDs.contains(candidate) {
            candidate &+= 1
        }
        return candidate
    }

    public func createPlaylist(name: String, isVideo: Bool = false) {
        guard var device = detector.selectedDevice, var library = device.library else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let newPlaylist = iPodPlaylist(id: Self.nextPlaylistID(in: library.playlists), name: trimmed, isMaster: false, trackIDs: [], isVideo: isVideo)
        library.playlists.append(newPlaylist)
        device.library = library
        detector.selectedDevice = device
        selectedPlaylist = newPlaylist
        selectedPlaylistTypeFilter = isVideo ? .videos : .music
        selectedTab = .playlists
        isNewPlaylistModalPresented = false

        commitLibrary(device, success: .playlistCreatedSuccess(trimmed), failure: { .createPlaylistError($0) })
    }

    // MARK: - Smart Folder Sync & M3U Playlists

    public func executeFolderSync(plan: FolderSyncPlan, removeExtraTracks: Bool) {
        guard var device = detector.selectedDevice, var library = device.library else { return }
        let isPT = loc.language == .portuguese

        // Optionally prune extra tracks not in the folder first
        if removeExtraTracks && !plan.extraTracksOnDevice.isEmpty {
            let removeIDs = Set(plan.extraTracksOnDevice.map(\.id))
            library.tracks.removeAll { removeIDs.contains($0.id) }
            for i in library.playlists.indices {
                library.playlists[i].trackIDs.removeAll { removeIDs.contains($0) }
            }
            device.library = library
            detector.selectedDevice = device

            let mountPath = device.mountPath
            let extraTracks = plan.extraTracksOnDevice
            let pruneOutcome = enqueueLibraryWrite(device) { workingDevice in
                for track in extraTracks {
                    if let fileURL = AudioPlayerService.resolveFilePath(ipodPath: track.ipodPath, mountPath: mountPath) {
                        try? FileManager.default.removeItem(at: fileURL)
                    }
                }
                try TrackImporter.syncLibrary(device: &workingDevice, onProgress: nil)
            }

            if plan.filesToAdd.isEmpty {
                isSyncing = true
                Task { @MainActor [weak self] in
                    let result = await pruneOutcome.value
                    guard let self else { return }
                    self.isSyncing = false
                    switch result {
                    case .success(let synced):
                        if self.detector.selectedDevice?.mountPath == synced.mountPath {
                            self.detector.selectedDevice = synced
                        }
                        self.alertMessage = isPT
                            ? "Sincronização concluída: \(extraTracks.count) faixas extras removidas."
                            : "Folder sync complete: \(extraTracks.count) extra tracks removed."
                    case .failure(let error):
                        self.alertMessage = error.localizedDescription
                    }
                }
                return
            }
        }

        if !plan.filesToAdd.isEmpty {
            pendingImportURLs = plan.filesToAdd
            duplicateCountInPending = 0
            performConfirmedImport()
        } else {
            alertMessage = isPT
                ? "Tudo já está sincronizado (\(plan.alreadySyncedCount) faixas)."
                : "Everything is already in sync (\(plan.alreadySyncedCount) tracks)."
        }
    }

    public func importM3UPlaylistFromMac() {
        guard let device = detector.selectedDevice, let library = device.library else { return }
        let isPT = loc.language == .portuguese

        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.m3uPlaylist]
        panel.prompt = isPT ? "Importar Playlist" : "Import Playlist"

        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let parsed = try PlaylistM3UService.parseM3U(from: url)
            let result = PlaylistM3UService.matchEntries(parsed.entries, against: library.tracks)

            guard !result.matchedIDs.isEmpty else {
                alertMessage = isPT
                    ? "Nenhuma faixa da playlist '\(parsed.name)' foi encontrada no iPod."
                    : "No tracks from playlist '\(parsed.name)' were found on the iPod."
                return
            }

            var updatedDevice = device
            var updatedLibrary = library
            let newPlaylist = iPodPlaylist(
                id: Self.nextPlaylistID(in: updatedLibrary.playlists),
                name: parsed.name,
                isMaster: false,
                trackIDs: result.matchedIDs,
                isVideo: false
            )
            updatedLibrary.playlists.append(newPlaylist)
            updatedDevice.library = updatedLibrary
            detector.selectedDevice = updatedDevice
            selectedPlaylist = newPlaylist
            selectedPlaylistTypeFilter = .music
            selectedTab = .playlists

            commitLibrary(updatedDevice, success: .playlistCreatedSuccess(parsed.name), failure: { .createPlaylistError($0) })
            if result.unmatchedCount > 0 {
                alertMessage = isPT
                    ? "Playlist '\(parsed.name)' importada com \(result.matchedIDs.count) faixas (\(result.unmatchedCount) não encontradas no iPod)."
                    : "Imported '\(parsed.name)' with \(result.matchedIDs.count) tracks (\(result.unmatchedCount) not found on iPod)."
            }
        } catch {
            alertMessage = isPT
                ? "Erro ao ler arquivo M3U: \(error.localizedDescription)"
                : "Failed to read M3U file: \(error.localizedDescription)"
        }
    }

    public func exportPlaylistToM3U(playlist: iPodPlaylist) {
        guard let tracks = detector.selectedDevice?.library?.tracks else { return }
        let isPT = loc.language == .portuguese

        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(playlist.name).m3u8"
        panel.prompt = isPT ? "Exportar M3U8" : "Export M3U8"

        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            try PlaylistM3UService.exportM3U8(playlist: playlist, tracks: tracks, to: url)
            alertMessage = isPT
                ? "Playlist '\(playlist.name)' exportada para \(url.lastPathComponent)!"
                : "Playlist '\(playlist.name)' exported to \(url.lastPathComponent)!"
        } catch {
            alertMessage = isPT
                ? "Falha ao exportar M3U8: \(error.localizedDescription)"
                : "Failed to export M3U8: \(error.localizedDescription)"
        }
    }

    // MARK: - Batch Online Lyrics Lookup (LRCLIB)

    public func fetchMissingLyricsInBatch() {
        guard let device = detector.selectedDevice,
              let library = device.library,
              !isSyncing,
              !isConvertingAudio else {
            return
        }

        let isPT = loc.language == .portuguese
        let targets = library.tracks.filter { !$0.isVideo && !$0.isPodcast && !$0.isAudiobook && !$0.hasLyrics }
        guard !targets.isEmpty else {
            alertMessage = isPT ? "Todas as músicas já possuem letras!" : "All songs already have lyrics!"
            return
        }

        let mountPath = device.mountPath
        isSyncing = true
        beginBackgroundActivity(.deviceSync)
        activeBackgroundTask = BackgroundSyncTask(
            title: isPT ? "Buscando Letras (LRCLIB)…" : "Fetching Lyrics (LRCLIB)…",
            detail: isPT ? "Consultando letras ausentes…" : "Looking up missing lyrics…",
            progress: 0.0,
            mediaDomain: .music,
            isCancellable: true
        )

        let onProgress: @Sendable (Double, String) -> Void = { [weak self] progress, detail in
            Task { @MainActor [weak self] in
                self?.updateActiveBackgroundTask(progress: progress, detail: detail)
            }
        }

        let lyricsTask = Task.detached(priority: .utility) { () -> Set<UInt32> in
            var updatedIDs = Set<UInt32>()
            let total = targets.count
            for (idx, track) in targets.enumerated() {
                if Task.isCancelled { break }
                onProgress(Double(idx) / Double(total) * 0.92, "(\(idx + 1)/\(total)) \(track.title)")
                if let lyrics = await OnlineLyricsService.fetchLyrics(
                    title: track.title,
                    artist: track.artist,
                    album: track.album,
                    durationSeconds: track.durationMs / 1000
                ),
                   let fileURL = AudioPlayerService.resolveFilePath(ipodPath: track.ipodPath, mountPath: mountPath) {
                    if (try? LyricsService.writeLyrics(lyrics, to: fileURL)) != nil {
                        updatedIDs.insert(track.id)
                    }
                }
            }
            return updatedIDs
        }

        conversionTask = Task { @MainActor [weak self] in
            let updatedIDs = await withTaskCancellationHandler {
                await lyricsTask.value
            } onCancel: {
                lyricsTask.cancel()
            }

            let wasCancelled = Task.isCancelled
            guard let self else { return }

            if !updatedIDs.isEmpty,
               var workingDevice = self.detector.selectedDevice,
               workingDevice.mountPath == mountPath,
               var currentLibrary = workingDevice.library {
                for idx in currentLibrary.tracks.indices {
                    if updatedIDs.contains(currentLibrary.tracks[idx].id) {
                        currentLibrary.tracks[idx].hasLyrics = true
                    }
                }
                workingDevice.library = currentLibrary
                let outcome = await self.enqueueLibraryWrite(workingDevice) {
                    try TrackImporter.syncLibrary(device: &$0, onProgress: nil)
                }.value
                if case .success(let synced) = outcome, self.detector.selectedDevice?.mountPath == synced.mountPath {
                    self.detector.selectedDevice = synced
                }
            }

            self.conversionTask = nil
            self.isSyncing = false
            self.activeBackgroundTask = nil
            self.endBackgroundActivity(.deviceSync)

            if wasCancelled {
                self.alertMessage = isPT ? "Busca de letras cancelada." : "Lyrics lookup cancelled."
            } else {
                self.alertMessage = isPT
                    ? "Letras embutidas em \(updatedIDs.count) de \(targets.count) músicas!"
                    : "Embedded lyrics into \(updatedIDs.count) of \(targets.count) songs!"
            }
        }
    }

    public func savePlaylistEdit(
        playlist: iPodPlaylist,
        name: String,
        description: String,
        sortOrder: UInt32,
        artworkImage: NSImage?,
        artworkRemoved: Bool
    ) {
        guard var device = detector.selectedDevice, var library = device.library else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let idx = library.playlists.firstIndex(where: { $0.id == playlist.id }) else { return }

        library.playlists[idx].name = trimmed
        library.playlists[idx].playlistDescription = description.trimmingCharacters(in: .whitespacesAndNewlines)
        library.playlists[idx].sortOrder = sortOrder

        if artworkRemoved {
            artworkCache.setPlaylistArtwork(nil, for: playlist.id, mountPath: device.mountPath)
        } else if let artworkImage {
            artworkCache.setPlaylistArtwork(artworkImage, for: playlist.id, mountPath: device.mountPath)
        }

        device.library = library
        detector.selectedDevice = device
        if selectedPlaylist?.id == playlist.id {
            selectedPlaylist = library.playlists[idx]
        }
        playlistToEdit = nil

        commitLibrary(device, success: .playlistUpdatedSuccess, failure: { .updatePlaylistError($0) })
    }

    public func confirmDeletePlaylist(playlist: iPodPlaylist) {
        playlistToDelete = playlist
        isConfirmDeletePlaylistPresented = true
    }

    public func executeDeletePlaylist() {
        let pendingPlaylist = playlistToDelete
        isConfirmDeletePlaylistPresented = false
        playlistToDelete = nil
        guard let playlist = pendingPlaylist, var device = detector.selectedDevice, var library = device.library else { return }

        library.playlists.removeAll(where: { $0.id == playlist.id })
        smartPlaylistDefinitions.removeValue(forKey: playlist.id)
        artworkCache.setPlaylistArtwork(nil, for: playlist.id, mountPath: device.mountPath)
        device.library = library
        detector.selectedDevice = device

        if selectedPlaylist?.id == playlist.id {
            selectedPlaylist = nil
        }

        commitLibrary(device, success: .playlistDeletedSuccess, failure: { .deletePlaylistError($0) })
    }

    // MARK: - Smart Playlist Management

    public func openNewSmartPlaylistModal() {
        isNewSmartPlaylistModalPresented = true
    }

    public func createSmartPlaylist(
        preset: SmartPlaylistPreset,
        name: String,
        days: Int = 30,
        limit: Int = 50,
        startYear: Int = 1980,
        endYear: Int = 1999,
        customDefinition: SmartPlaylistDefinition? = nil
    ) {
        guard var device = detector.selectedDevice, var library = device.library else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let newID = Self.nextPlaylistID(in: library.playlists)
        let definition: SmartPlaylistDefinition
        switch preset {
        case .recentlyAdded:
            definition = .recentlyAdded(id: newID, days: days, limit: limit > 0 ? limit : nil)
        case .mostPlayed:
            definition = .mostPlayed(id: newID, limit: limit)
        case .fiveStars:
            definition = .fiveStars(id: newID)
        case .eightiesNineties:
            definition = .eightiesNineties(id: newID, startYear: startYear, endYear: endYear)
        case .custom:
            if var custom = customDefinition {
                custom.id = newID
                definition = custom
            } else {
                definition = SmartPlaylistDefinition(id: newID, preset: .custom)
            }
        }

        let matchingIDs = definition.evaluate(against: library.tracks)
        let defaultDesc = preset.defaultDescription(isPortuguese: loc.language == .portuguese)

        let newPlaylist = iPodPlaylist(
            id: newID,
            name: trimmed,
            isMaster: false,
            trackIDs: matchingIDs,
            playlistDescription: defaultDesc,
            sortOrder: 0,
            isPodcast: false,
            isFolder: false,
            isSmart: true,
            isVideo: false,
            isAudiobook: false,
            smartDefinition: definition
        )

        smartPlaylistDefinitions[newID] = definition
        library.playlists.append(newPlaylist)
        device.library = library
        detector.selectedDevice = device
        selectedPlaylist = newPlaylist
        selectedPlaylistTypeFilter = .music
        selectedTab = .playlists
        isNewSmartPlaylistModalPresented = false

        commitLibrary(device, success: .playlistCreatedSuccess(trimmed), failure: { .createPlaylistError($0) })
    }

    public func recalculateSmartPlaylist(playlist: iPodPlaylist) {
        guard var device = detector.selectedDevice, var library = device.library else { return }
        guard let idx = library.playlists.firstIndex(where: { $0.id == playlist.id }) else { return }

        let def = smartPlaylistDefinitions[playlist.id] ?? smartPlaylistService.inferDefinition(for: playlist)
        guard let def else { return }

        smartPlaylistDefinitions[playlist.id] = def
        let matchingIDs = def.evaluate(against: library.tracks)
        library.playlists[idx].trackIDs = matchingIDs
        library.playlists[idx].isSmart = true
        library.playlists[idx].smartDefinition = def

        device.library = library
        detector.selectedDevice = device
        if selectedPlaylist?.id == playlist.id {
            selectedPlaylist = library.playlists[idx]
        }

        commitLibrary(device, success: .playlistUpdatedSuccess, failure: { .updatePlaylistError($0) })
    }

    public func recalculateAllSmartPlaylists() {
        guard var device = detector.selectedDevice, var library = device.library else { return }
        smartPlaylistService.updateAllSmartPlaylists(in: &library, definitions: &smartPlaylistDefinitions)
        device.library = library
        detector.selectedDevice = device
        if let current = selectedPlaylist, let updated = library.playlists.first(where: { $0.id == current.id }) {
            selectedPlaylist = updated
        }
        commitLibrary(device, success: .playlistUpdatedSuccess, failure: { .updatePlaylistError($0) })
    }

    public func addTracksToPlaylist(trackIDs: [UInt32], playlist: iPodPlaylist) {
        guard var device = detector.selectedDevice, var library = device.library else { return }
        guard let idx = library.playlists.firstIndex(where: { $0.id == playlist.id }) else { return }

        var updatedIDs = library.playlists[idx].trackIDs
        var memberIDs = Set(updatedIDs)
        for trackID in trackIDs where memberIDs.insert(trackID).inserted {
            updatedIDs.append(trackID)
        }
        let addedCount = updatedIDs.count - library.playlists[idx].trackIDs.count
        playlistToAddSongs = nil

        guard addedCount > 0 else { return }

        library.playlists[idx].trackIDs = updatedIDs
        device.library = library
        detector.selectedDevice = device
        if selectedPlaylist?.id == playlist.id {
            selectedPlaylist = library.playlists[idx]
        }

        commitLibrary(device, success: .songsAddedToPlaylistSuccess(addedCount), failure: { .addTracksError($0) })
    }

    public func removeTrackFromPlaylist(trackID: UInt32, playlist: iPodPlaylist) {
        guard var device = detector.selectedDevice, var library = device.library else { return }
        guard let idx = library.playlists.firstIndex(where: { $0.id == playlist.id }) else { return }

        library.playlists[idx].trackIDs.removeAll(where: { $0 == trackID })
        device.library = library
        detector.selectedDevice = device
        if selectedPlaylist?.id == playlist.id {
            selectedPlaylist = library.playlists[idx]
        }

        commitLibrary(device, success: .songRemovedFromPlaylistSuccess, failure: { .removeTrackError($0) })
    }

    public func openConvertModal() {
        isConvertModalPresented = true
    }

    public func cancelAudioConversion() {
        conversionTask?.cancel()
        conversionTask = nil
        isConvertingAudio = false
        isSyncing = false
        activeBackgroundTask = nil
        endBackgroundActivity(.audioConversion)
        convertAudioStatusText = loc.language == .portuguese ? "Conversão cancelada." : "Conversion cancelled."
    }

    public func selectTrack(_ id: UInt32, toggle: Bool = false, range: Bool = false, in orderedTracks: [iPodTrack] = []) {
        if range, let anchor = selectedTrackID, !orderedTracks.isEmpty,
           let startIdx = orderedTracks.firstIndex(where: { $0.id == anchor }),
           let endIdx = orderedTracks.firstIndex(where: { $0.id == id }) {
            let lower = min(startIdx, endIdx)
            let upper = max(startIdx, endIdx)
            for idx in lower...upper {
                selectedTrackIDs.insert(orderedTracks[idx].id)
            }
            selectedTrackID = id
        } else if toggle {
            toggleTrackSelection(id)
        } else if selectedTrackIDs.count == 1 && selectedTrackIDs.contains(id) {
            clearTrackSelection()
        } else {
            selectedTrackIDs = [id]
            selectedTrackID = id
        }
    }

    public func toggleTrackSelection(_ id: UInt32) {
        if selectedTrackIDs.contains(id) {
            selectedTrackIDs.remove(id)
            if selectedTrackID == id {
                selectedTrackID = selectedTrackIDs.first
            }
        } else {
            selectedTrackIDs.insert(id)
            selectedTrackID = id
        }
    }

    public func selectAllTracks() {
        let visible = currentDisplayedTracks
        let all = (visible.isEmpty ? allTracksList : visible).map(\.id)
        selectedTrackIDs = Set(all)
        selectedTrackID = all.first
    }

    public func clearTrackSelection() {
        selectedTrackIDs.removeAll()
        selectedTrackID = nil
    }

    public func playTrackPreview(_ track: iPodTrack, inQueue: [iPodTrack] = []) {
        guard let mountPath = detector.selectedDevice?.mountPath else { return }
        player.play(track: track, inQueue: inQueue.isEmpty ? currentDisplayedTracks : inQueue, mountPath: mountPath)
    }

    public func startAudioConversion(
        scope: ConvertScope,
        profile: AudioProfile,
        targetIDs: Set<UInt32>? = nil,
        skipAlreadyCompatible: Bool = true
    ) {
        guard let device = detector.selectedDevice,
              let library = device.library,
              !library.tracks.isEmpty,
              !isConvertingAudio else {
            return
        }

        let candidates: [iPodTrack]
        switch scope {
        case .selected:
            let ids = targetIDs ?? (selectedTrackIDs.isEmpty ? (selectedTrackID.map { Set([$0]) } ?? []) : selectedTrackIDs)
            candidates = library.tracks.filter { ids.contains($0.id) && !$0.isVideo }
        case .incompatibleOnly:
            candidates = library.tracks.filter { !$0.isVideo && AudioConverterService.needsConversion(track: $0, for: device) }
        case .all:
            candidates = library.tracks.filter { !$0.isVideo }
        }

        let targets: [iPodTrack]
        let skippedCount: Int
        if skipAlreadyCompatible && scope != .incompatibleOnly {
            targets = candidates.filter {
                !AudioConverterService.isAlreadyMatchingProfile(track: $0, targetProfile: profile, for: device)
            }
            skippedCount = candidates.count - targets.count
        } else {
            targets = candidates
            skippedCount = 0
        }

        guard !targets.isEmpty else {
            if skippedCount > 0 {
                alertMessage = loc.language == .portuguese
                    ? "Todas as \(skippedCount) músicas já estão no formato \(profile.name)!"
                    : "All \(skippedCount) songs already match \(profile.name)!"
            } else {
                alertMessage = loc.language == .portuguese ? "Nenhuma música selecionada para conversão." : "No songs selected for conversion."
            }
            return
        }

        let isPT = loc.language == .portuguese
        let mountPath = device.mountPath
        isConvertingAudio = true
        isSyncing = true
        convertAudioProgress = 0.0
        let initialStatus = isPT ? "Preparando conversão..." : "Preparing conversion..."
        convertAudioStatusText = initialStatus
        beginBackgroundActivity(.audioConversion)
        activeBackgroundTask = BackgroundSyncTask(
            title: isPT ? "Convertendo áudio (\(profile.name))..." : "Converting audio (\(profile.name))...",
            detail: initialStatus,
            progress: 0.0,
            mediaDomain: .music,
            isCancellable: true
        )

        let onProgress: @Sendable (Double, String) -> Void = { [weak self] progress, detail in
            Task { @MainActor [weak self] in
                guard let self, self.isConvertingAudio else { return }
                self.convertAudioProgress = progress
                self.convertAudioStatusText = detail
                self.updateActiveBackgroundTask(progress: progress, detail: detail)
            }
        }

        let batchTask = Task.detached(priority: .userInitiated) { () -> (updated: [UInt32: iPodTrack], failedCount: Int) in
            let total = targets.count
            let maxConcurrency = min(max(2, ProcessInfo.processInfo.activeProcessorCount / 2), 4)

            return await withTaskGroup(of: (UInt32, String, iPodTrack?).self) { group in
                var updatedByID: [UInt32: iPodTrack] = [:]
                updatedByID.reserveCapacity(total)
                var failedCount = 0
                var nextIndex = 0
                var completedCount = 0

                func enqueueNext() {
                    guard nextIndex < total, !Task.isCancelled else { return }
                    let track = targets[nextIndex]
                    let displayIndex = nextIndex + 1
                    nextIndex += 1
                    group.addTask {
                        guard !Task.isCancelled else { return (track.id, track.title, nil) }
                        onProgress(
                            Double(max(0, displayIndex - 1)) / Double(total) * 0.94,
                            "(\(displayIndex)/\(total)) \(track.title)..."
                        )
                        let transcoded = try? await AudioConverterService.transcodeTrackFile(
                            track: track,
                            targetProfile: profile,
                            mountPath: mountPath
                        )
                        return (track.id, track.title, transcoded)
                    }
                }

                for _ in 0..<min(maxConcurrency, total) {
                    enqueueNext()
                }

                while let (trackID, title, updatedTrack) = await group.next() {
                    if Task.isCancelled {
                        group.cancelAll()
                        break
                    }
                    completedCount += 1
                    if let updatedTrack {
                        updatedByID[trackID] = updatedTrack
                    } else {
                        failedCount += 1
                    }
                    onProgress(
                        Double(completedCount) / Double(total) * 0.94,
                        "(\(completedCount)/\(total)) \(title)"
                    )
                    enqueueNext()
                }

                return (updatedByID, failedCount)
            }
        }

        conversionTask = Task { @MainActor [weak self] in
            let (updatedByID, failedCount) = await withTaskCancellationHandler {
                await batchTask.value
            } onCancel: {
                batchTask.cancel()
            }

            let wasCancelled = Task.isCancelled
            guard let self else { return }

            var syncError: Error?
            let convertedCount = updatedByID.count
            if convertedCount > 0,
               var workingDevice = self.detector.selectedDevice,
               workingDevice.mountPath == mountPath,
               var currentLibrary = workingDevice.library {
                for idx in currentLibrary.tracks.indices {
                    if let updated = updatedByID[currentLibrary.tracks[idx].id] {
                        currentLibrary.tracks[idx] = updated
                    }
                }
                workingDevice.library = currentLibrary

                if !wasCancelled {
                    let syncMsg = isPT ? "Sincronizando banco de dados do iPod..." : "Syncing iPod database..."
                    self.convertAudioProgress = 0.96
                    self.convertAudioStatusText = syncMsg
                    self.updateActiveBackgroundTask(progress: 0.96, detail: syncMsg)
                }

                let outcome = await self.enqueueLibraryWrite(workingDevice) {
                    try TrackImporter.syncLibrary(device: &$0, onProgress: nil)
                }.value
                switch outcome {
                case .success(let synced):
                    if self.detector.selectedDevice?.mountPath == synced.mountPath {
                        self.detector.selectedDevice = synced
                    }
                case .failure(let error):
                    syncError = error
                }
            }

            self.conversionTask = nil
            self.isConvertingAudio = false
            self.isSyncing = false
            self.activeBackgroundTask = nil
            self.endBackgroundActivity(.audioConversion)

            guard !wasCancelled else {
                self.alertMessage = isPT ? "Conversão cancelada." : "Conversion cancelled."
                return
            }

            self.convertAudioProgress = 1.0
            self.isConvertModalPresented = false

            if let syncError {
                self.alertMessage = isPT
                    ? "Conversão concluída, mas falhou ao salvar iTunesDB: \(syncError.localizedDescription)"
                    : "Conversion finished, but failed to save iTunesDB: \(syncError.localizedDescription)"
            } else if failedCount > 0 {
                self.alertMessage = isPT
                    ? "\(convertedCount) músicas convertidas para \(profile.name) (\(failedCount) falhas)."
                    : "\(convertedCount) songs converted to \(profile.name) (\(failedCount) failed)."
            } else if skippedCount > 0 {
                self.alertMessage = isPT
                    ? "\(convertedCount) músicas convertidas para \(profile.name) (\(skippedCount) já compatíveis puladas)."
                    : "\(convertedCount) songs converted to \(profile.name) (\(skippedCount) already compatible skipped)."
            } else {
                self.alertMessage = isPT
                    ? "\(convertedCount) músicas convertidas com sucesso para \(profile.name)!"
                    : "\(convertedCount) songs converted to \(profile.name)!"
            }
        }
    }

    /// Resets `volumeAdjustment` to neutral (0%) and recalculates standard Apple Sound Check (-16 LUFS)
    /// across all audio tracks on the connected iPod (either Track Gain or Album Gain) without modifying any audio files.
    public func recalibrateLibraryVolume(mode: LoudnessAnalyzer.NormalizationMode = .trackGain) {
        guard let device = detector.selectedDevice,
              let library = device.library,
              !isSyncing,
              !isConvertingAudio else {
            return
        }

        let audioTracks = library.tracks.filter { !$0.isVideo }
        guard !audioTracks.isEmpty else { return }

        let isPT = loc.language == .portuguese
        let modeLabel = mode == .albumGain
            ? (isPT ? "Album Gain" : "Album Gain")
            : (isPT ? "Track Gain" : "Track Gain")
        let mountPath = device.mountPath
        isSyncing = true
        beginBackgroundActivity(.deviceSync)
        activeBackgroundTask = BackgroundSyncTask(
            title: isPT ? "Recalibrando Volume (\(modeLabel))…" : "Recalibrating Volume (\(modeLabel))…",
            detail: isPT ? "Analisando loudness das faixas…" : "Analyzing track loudness…",
            progress: 0.0,
            mediaDomain: .music,
            isCancellable: true
        )

        let onProgress: @Sendable (Double, String) -> Void = { [weak self] progress, detail in
            Task { @MainActor [weak self] in
                self?.updateActiveBackgroundTask(progress: progress, detail: detail)
            }
        }

        let recalibrationTask = Task.detached(priority: .userInitiated) { () -> [UInt32: (soundCheck: UInt32, volumeAdjustment: Int)] in
            let total = audioTracks.count
            let maxConcurrency = min(max(2, ProcessInfo.processInfo.activeProcessorCount / 2), 4)

            let measurementsByID: [UInt32: LoudnessAnalyzer.Measurement] = await withTaskGroup(of: (UInt32, String, LoudnessAnalyzer.Measurement?).self) { group in
                var measured: [UInt32: LoudnessAnalyzer.Measurement] = [:]
                measured.reserveCapacity(total)
                var nextIndex = 0
                var completed = 0

                func enqueueNext() {
                    guard nextIndex < total, !Task.isCancelled else { return }
                    let track = audioTracks[nextIndex]
                    nextIndex += 1
                    group.addTask {
                        if let fileURL = AudioPlayerService.resolveFilePath(ipodPath: track.ipodPath, mountPath: mountPath),
                           let m = try? LoudnessAnalyzer.measure(fileAt: fileURL) {
                            return (track.id, track.title, m)
                        }
                        return (track.id, track.title, nil)
                    }
                }

                for _ in 0..<min(maxConcurrency, total) {
                    enqueueNext()
                }

                while let (trackID, title, measurement) = await group.next() {
                    if Task.isCancelled {
                        group.cancelAll()
                        break
                    }
                    completed += 1
                    if let measurement {
                        measured[trackID] = measurement
                    }
                    onProgress(
                        Double(completed) / Double(total) * 0.90,
                        "(\(completed)/\(total)) \(title)"
                    )
                    enqueueNext()
                }

                return measured
            }

            var results: [UInt32: (soundCheck: UInt32, volumeAdjustment: Int)] = [:]
            results.reserveCapacity(total)

            if mode == .albumGain {
                var albumGroups: [String: [iPodTrack]] = [:]
                for track in audioTracks {
                    let albumName = track.album.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    let artistName = (track.albumArtist.isEmpty ? track.artist : track.albumArtist)
                        .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    let key = albumName.isEmpty ? "single_\(track.id)" : "\(albumName)|\(artistName)"
                    albumGroups[key, default: []].append(track)
                }

                for (_, tracksInAlbum) in albumGroups {
                    let albumMeasurements = tracksInAlbum.compactMap { measurementsByID[$0.id] }
                    let albumSC = albumMeasurements.isEmpty ? 1000 : LoudnessAnalyzer.albumSoundCheck(for: albumMeasurements)
                    for track in tracksInAlbum {
                        results[track.id] = (albumSC, LoudnessAnalyzer.defaultVolumeAdjustment)
                    }
                }
            } else {
                for track in audioTracks {
                    if let m = measurementsByID[track.id] {
                        results[track.id] = (LoudnessAnalyzer.soundCheck(for: m), LoudnessAnalyzer.defaultVolumeAdjustment)
                    } else {
                        results[track.id] = (track.soundCheck > 0 ? 1000 : 0, LoudnessAnalyzer.defaultVolumeAdjustment)
                    }
                }
            }

            return results
        }

        conversionTask = Task { @MainActor [weak self] in
            let calibratedByID = await withTaskCancellationHandler {
                await recalibrationTask.value
            } onCancel: {
                recalibrationTask.cancel()
            }

            let wasCancelled = Task.isCancelled
            guard let self else { return }

            var syncError: Error?
            if !wasCancelled,
               !calibratedByID.isEmpty,
               var workingDevice = self.detector.selectedDevice,
               workingDevice.mountPath == mountPath,
               var currentLibrary = workingDevice.library {
                for idx in currentLibrary.tracks.indices {
                    if let cal = calibratedByID[currentLibrary.tracks[idx].id] {
                        currentLibrary.tracks[idx].soundCheck = cal.soundCheck
                        currentLibrary.tracks[idx].volumeAdjustment = cal.volumeAdjustment
                    }
                }
                workingDevice.library = currentLibrary

                self.updateActiveBackgroundTask(
                    progress: 0.95,
                    detail: isPT ? "Salvando iTunesDB…" : "Saving iTunesDB…"
                )

                let outcome = await self.enqueueLibraryWrite(workingDevice) {
                    try TrackImporter.syncLibrary(device: &$0, onProgress: nil)
                }.value
                switch outcome {
                case .success(let synced):
                    if self.detector.selectedDevice?.mountPath == synced.mountPath {
                        self.detector.selectedDevice = synced
                    }
                case .failure(let error):
                    syncError = error
                }
            }

            self.conversionTask = nil
            self.isSyncing = false
            self.activeBackgroundTask = nil
            self.endBackgroundActivity(.deviceSync)

            if wasCancelled {
                self.alertMessage = isPT ? "Recalibração de volume cancelada." : "Volume recalibration cancelled."
            } else if let syncError {
                self.alertMessage = isPT
                    ? "Falha ao salvar iTunesDB: \(syncError.localizedDescription)"
                    : "Failed to save iTunesDB: \(syncError.localizedDescription)"
            } else {
                self.alertMessage = isPT
                    ? "Volume normalizado (0%) e Sound Check recalculado em \(calibratedByID.count) faixas!"
                    : "Volume reset to 0% and Sound Check recalibrated for \(calibratedByID.count) tracks!"
            }
        }
    }

    public func openReverseSyncModal(for scope: ReverseSyncScope) {
        guard !scope.tracks.isEmpty else {
            alertMessage = loc.tr(.noTracksToExport)
            return
        }
        reverseSyncScope = scope
        if !isReverseSyncing {
            reverseSyncProgress = 0.0
            reverseSyncStatusText = ""
            reverseSyncResult = nil
            reverseSyncError = nil
        }
        isReverseSyncModalPresented = true
    }

    public func openReverseSyncModal(for tracks: [iPodTrack]) {
        openReverseSyncModal(for: .selected(tracks))
    }

    public func openReverseSyncModal(for album: AlbumInfo) {
        guard let library = detector.selectedDevice?.library else { return }
        let unknownAlbum = loc.tr(.unknownAlbum)
        let unknownArtist = loc.tr(.unknownArtist)
        let tracks = library.tracks.filter { track in
            guard !track.isVideo && !track.isPodcast else { return false }
            let albumMatches = track.album == album.title || displayAlbum(of: track, unknown: unknownAlbum) == album.title
            let artistMatches = album.artist.isEmpty || track.artist == album.artist || displayArtist(of: track, unknown: unknownArtist) == album.artist
            return albumMatches && artistMatches
        }
        openReverseSyncModal(for: .album(name: album.title, tracks: tracks))
    }

    public func openReverseSyncModal(for playlist: iPodPlaylist) {
        guard let library = detector.selectedDevice?.library else { return }
        let trackMap = Self.tracksByID(library.tracks)
        openReverseSyncModal(for: .playlist(name: playlist.name, tracks: playlist.trackIDs.compactMap { trackMap[$0] }))
    }

    public func closeReverseSyncModal() {
        isReverseSyncModalPresented = false
    }

    public func cancelReverseSync() {
        reverseSyncTask?.cancel()
        reverseSyncTask = nil
        isReverseSyncing = false
        activeBackgroundTask = nil
        endBackgroundActivity(.reverseSync)
    }

    private func updateReverseSyncProgress(_ progress: ReverseSyncProgress) {
        guard isReverseSyncing else { return }
        reverseSyncProgress = progress.fractionCompleted
        if progress.isImportingToAppleMusic {
            reverseSyncStatusText = loc.language == .portuguese ? "Importando para o Apple Music..." : "Importing into Apple Music..."
        } else {
            reverseSyncStatusText = loc.tr(.exportingProgress(progress.currentTrackIndex, progress.totalTracks))
        }
        updateActiveBackgroundTask(progress: progress.fractionCompleted, detail: reverseSyncStatusText)
    }

    public func startReverseSync(config: ReverseSyncConfiguration) {
        guard let device = detector.selectedDevice, !isReverseSyncing else { return }

        isReverseSyncing = true
        reverseSyncProgress = 0.0
        reverseSyncStatusText = loc.tr(.exportingProgress(1, config.scope.count))
        reverseSyncResult = nil
        reverseSyncError = nil

        beginBackgroundActivity(.reverseSync)

        activeBackgroundTask = BackgroundSyncTask(
            title: loc.tr(.reverseSync),
            detail: reverseSyncStatusText,
            progress: 0.0,
            mediaDomain: .music,
            isCancellable: true
        )

        let mountPath = device.mountPath
        let artworkCache = self.artworkCache
        let onProgress: @Sendable (ReverseSyncProgress) -> Void = { [weak self] progress in
            Task { @MainActor [weak self] in
                self?.updateReverseSyncProgress(progress)
            }
        }

        reverseSyncTask = Task.detached(priority: .userInitiated) { [weak self] in
            let artworkProvider = config.embedArtworkAndLyrics
                ? Self.makeReverseSyncArtworkProvider(mountPath: mountPath, artworkCache: artworkCache)
                : nil
            let outcome: Result<ReverseSyncResult, Error>
            do {
                outcome = .success(try await ReverseSyncService.shared.export(
                    configuration: config,
                    mountPath: mountPath,
                    artworkProvider: artworkProvider,
                    progressHandler: onProgress
                ))
            } catch {
                outcome = .failure(error)
            }
            let wasCancelled = Task.isCancelled
            await self?.finishReverseSync(outcome, wasCancelled: wasCancelled)
        }
    }

    private func finishReverseSync(_ outcome: Result<ReverseSyncResult, Error>, wasCancelled: Bool) {
        guard !wasCancelled else { return }
        reverseSyncTask = nil
        isReverseSyncing = false
        activeBackgroundTask = nil
        endBackgroundActivity(.reverseSync)
        switch outcome {
        case .success(let result):
            reverseSyncResult = result
        case .failure(let error):
            if !(error is CancellationError) {
                reverseSyncError = error.localizedDescription
            }
        }
    }

    private nonisolated static func makeReverseSyncArtworkProvider(
        mountPath: URL,
        artworkCache: ArtworkCache
    ) -> @Sendable (iPodTrack) async -> Data? {
        let artworkParser = ArtworkDBParser(mountPath: mountPath)
        return { track in
            let sourceURL = AudioPlayerService.resolveFilePath(ipodPath: track.ipodPath, mountPath: mountPath)
            if let sourceURL, let data = AudioMetadataWriter.extractArtworkData(from: sourceURL), !data.isEmpty {
                return data
            }
            if let image = await artworkCache.artwork(for: track), let data = convertImageToJPEGData(image) {
                return data
            }
            if let image = await artworkCache.loadArtwork(for: track, mountPath: mountPath), let data = convertImageToJPEGData(image) {
                return data
            }
            if track.artworkID > 0, let decoded = artworkParser.decodeArtwork(for: track.artworkID), let data = convertImageToJPEGData(decoded) {
                return data
            }
            if let sourceURL, let extracted = try? await MetadataExtractor.extract(from: sourceURL),
               let art = extracted.artworkData, !art.isEmpty {
                return art
            }
            return nil
        }
    }

    private nonisolated static func jpegData(fromImageData data: Data) -> Data? {
        NSBitmapImageRep(data: data)?.representation(using: .jpeg, properties: [.compressionFactor: 0.90])
    }

    public nonisolated static func convertImageToJPEGData(_ image: NSImage) -> Data? {
        if let tiff = image.tiffRepresentation, let data = jpegData(fromImageData: tiff) {
            return data
        }
        for rep in image.representations {
            if let bitmap = rep as? NSBitmapImageRep,
               let data = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.90]) {
                return data
            }
        }
        return nil
    }

    // MARK: - Duplicate Tracks Detection & Cleaning

    public var totalDuplicatesSelectedCount: Int {
        duplicateGroups.reduce(0) { $0 + $1.duplicatesMarkedForRemoval.count }
    }

    public var totalDuplicatesSelectedSpaceBytes: Int64 {
        duplicateGroups.reduce(Int64(0)) { $0 + $1.reclaimableBytes }
    }

    public var formattedTotalDuplicatesSelectedSpace: String {
        ByteCountFormatter.string(fromByteCount: totalDuplicatesSelectedSpaceBytes, countStyle: .file)
    }

    public func openDuplicateCleanerModal() {
        isDuplicateCleanerModalPresented = true
        duplicateRemovalResult = nil
        if duplicateGroups.isEmpty && !isScanningDuplicates {
            startDuplicateScan()
        }
    }

    public func closeDuplicateCleanerModal() {
        isDuplicateCleanerModalPresented = false
        isConfirmDeleteDuplicatesPresented = false
    }

    public func startDuplicateScan() {
        guard let device = detector.selectedDevice, !isScanningDuplicates else { return }
        duplicateScanTask?.cancel()

        isScanningDuplicates = true
        duplicateScanProgress = 0.0
        duplicateScanStatusText = loc.tr(.scanningDuplicates)
        duplicateRemovalResult = nil

        duplicateScanTask = Task { [weak self] in
            guard let self else { return }
            let groups = await DuplicateDetectorService.shared.scanDuplicates(device: device) { [weak self] progress, status in
                Task { @MainActor [weak self] in
                    guard let self, self.isScanningDuplicates else { return }
                    self.duplicateScanProgress = progress
                    self.duplicateScanStatusText = status
                }
            }

            guard !Task.isCancelled else { return }
            self.duplicateGroups = groups
            self.isScanningDuplicates = false
            self.duplicateScanProgress = 1.0
        }
    }

    public func cancelDuplicateScan() {
        duplicateScanTask?.cancel()
        duplicateScanTask = nil
        isScanningDuplicates = false
    }

    public func toggleDuplicateSelection(groupID: UUID, trackID: UInt32) {
        guard let groupIndex = duplicateGroups.firstIndex(where: { $0.id == groupID }),
              let itemIndex = duplicateGroups[groupIndex].items.firstIndex(where: { $0.id == trackID }) else { return }

        // Cannot mark keeper for removal
        guard !duplicateGroups[groupIndex].items[itemIndex].isKeeper else { return }

        duplicateGroups[groupIndex].items[itemIndex].isSelectedForRemoval.toggle()
    }

    public func setKeeperTrack(groupID: UUID, trackID: UInt32) {
        guard let groupIndex = duplicateGroups.firstIndex(where: { $0.id == groupID }) else { return }

        for itemIndex in duplicateGroups[groupIndex].items.indices {
            if duplicateGroups[groupIndex].items[itemIndex].id == trackID {
                duplicateGroups[groupIndex].items[itemIndex].isKeeper = true
                duplicateGroups[groupIndex].items[itemIndex].isSelectedForRemoval = false
            } else {
                duplicateGroups[groupIndex].items[itemIndex].isKeeper = false
                duplicateGroups[groupIndex].items[itemIndex].isSelectedForRemoval = true
            }
        }
    }

    public func selectAllDuplicates(select: Bool) {
        var updated = duplicateGroups
        for groupIndex in updated.indices {
            for itemIndex in updated[groupIndex].items.indices {
                if !updated[groupIndex].items[itemIndex].isKeeper {
                    updated[groupIndex].items[itemIndex].isSelectedForRemoval = select
                }
            }
        }
        duplicateGroups = updated
    }

    public func confirmExecuteDuplicateRemoval() {
        guard totalDuplicatesSelectedCount > 0 else { return }
        isConfirmDeleteDuplicatesPresented = true
    }

    public func executeDuplicateRemoval() {
        isConfirmDeleteDuplicatesPresented = false
        guard let device = detector.selectedDevice, totalDuplicatesSelectedCount > 0, !isRemovingDuplicates else { return }

        isRemovingDuplicates = true
        isSyncing = true
        duplicateRemovalProgress = 0.0
        duplicateRemovalStatusText = loc.tr(.cleaningDuplicates)
        beginBackgroundActivity(.duplicateClean)

        let deviceSnapshot = device
        let groupsToClean = duplicateGroups

        var tracksToRemove: [iPodTrack] = []
        for group in groupsToClean {
            for item in group.duplicatesMarkedForRemoval {
                tracksToRemove.append(item.track)
            }
        }
        let trackIDsToRemove = Set(tracksToRemove.map(\.id))

        if let current = player.currentTrack, trackIDsToRemove.contains(current.id) {
            player.stop()
        }

        let totalCount = tracksToRemove.count
        let totalFreed = tracksToRemove.reduce(Int64(0)) { $0 + Int64($1.fileSize) }
        let freedFormatted = ByteCountFormatter.string(fromByteCount: totalFreed, countStyle: .file)

        let write = enqueueLibraryWrite(deviceSnapshot) { dev in
            _ = try DuplicateDetectorService.removeDuplicates(groups: groupsToClean, device: &dev)
        }

        Task { @MainActor [weak self] in
            let outcome = await write.value
            guard let self else { return }
            self.isRemovingDuplicates = false
            if self.pendingIndicatorCommits == 0 && !self.isImporting && !self.isConvertingAudio {
                self.isSyncing = false
            }
            self.endBackgroundActivity(.duplicateClean)

            switch outcome {
            case .success(let committed):
                if self.detector.selectedDevice?.mountPath == committed.mountPath {
                    self.detector.selectedDevice = committed
                    if let playlistID = self.selectedPlaylist?.id,
                       let refreshed = committed.library?.playlists.first(where: { $0.id == playlistID }) {
                        self.selectedPlaylist = refreshed
                    }
                }
                self.selectedTrackIDs.subtract(trackIDsToRemove)
                if let selID = self.selectedTrackID, trackIDsToRemove.contains(selID) {
                    self.selectedTrackID = self.selectedTrackIDs.first
                }
                self.duplicateRemovalResult = DuplicateRemovalResult(
                    removedTrackCount: totalCount,
                    freedBytes: totalFreed,
                    failedTracks: []
                )
                self.duplicateGroups.removeAll(where: { group in
                    group.duplicatesMarkedForRemoval.isEmpty || group.items.allSatisfy { trackIDsToRemove.contains($0.id) || $0.isKeeper }
                })
                self.alertMessage = self.loc.tr(.cleaningDuplicatesSuccess(totalCount, freedFormatted))
            case .failure(let error):
                self.alertMessage = self.loc.tr(.deleteSongError(error.localizedDescription))
            }
        }
    }

    // MARK: - S.M.A.R.T. HDD / Flash Inspector

    public func openDiskHealthInspectorModal() {
        isDiskHealthModalPresented = true
        if let device = detector.selectedDevice {
            refreshDiskHealth(device: device) { [weak self] in
                guard let self else { return }
                if self.diskDiagnosticReport?.surfaceScanResult == nil && !self.isSurfaceScanning {
                    self.startDiskSurfaceScan()
                }
            }
        }
    }

    public func closeDiskHealthInspectorModal() {
        isDiskHealthModalPresented = false
        cancelDiskSurfaceScan()
    }

    public func refreshDiskHealth(device: iPodDevice? = nil, completion: (@MainActor () -> Void)? = nil) {
        guard let targetDevice = device ?? detector.selectedDevice, !isAnalyzingDiskHealth else {
            completion?()
            return
        }
        isAnalyzingDiskHealth = true

        Task { [weak self] in
            guard let self else { return }
            let report = await Task.detached(priority: .userInitiated) {
                await DiskHealthService.shared.queryDiskHealth(for: targetDevice)
            }.value

            guard !Task.isCancelled else { return }
            self.diskDiagnosticReport = report
            self.isAnalyzingDiskHealth = false
            completion?()
        }
    }

    public func startDiskSurfaceScan() {
        guard let device = detector.selectedDevice, !isSurfaceScanning else { return }
        surfaceScanTask?.cancel()

        isSurfaceScanning = true
        surfaceScanProgress = 0.0
        surfaceScanStatusText = loc.tr(.scanningSurface)
        beginBackgroundActivity(.diskScan)

        surfaceScanTask = Task { [weak self] in
            guard let self else { return }
            let mountURL = device.mountPath

            do {
                let scanResult = try await Task.detached(priority: .userInitiated) {
                    try await DiskHealthService.shared.performSurfaceScan(mountPath: mountURL, sampleBlocks: 30) { [weak self] progress, status in
                        Task { @MainActor [weak self] in
                            guard let self, self.isSurfaceScanning else { return }
                            self.surfaceScanProgress = progress
                            self.surfaceScanStatusText = status
                        }
                    }
                }.value

                guard !Task.isCancelled else { return }
                self.isSurfaceScanning = false
                self.surfaceScanProgress = 1.0
                self.endBackgroundActivity(.diskScan)

                // Update diagnostic report with scan result
                if var report = self.diskDiagnosticReport {
                    report.surfaceScanResult = scanResult
                    let updatedHealth = DiskHealthService.shared.evaluateHealthStatus(
                        smart: report.smartAttributes,
                        systemSMARTStatus: "Verified",
                        surfaceScan: scanResult,
                        ioStats: report.ioStorageStatistics
                    )
                    report.healthStatus = updatedHealth
                    self.diskDiagnosticReport = report
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.isSurfaceScanning = false
                self.endBackgroundActivity(.diskScan)
                self.surfaceScanStatusText = self.loc.language == .portuguese
                    ? "Erro durante teste: \(error.localizedDescription)"
                    : "Scan error: \(error.localizedDescription)"
            }
        }
    }

    public func cancelDiskSurfaceScan() {
        surfaceScanTask?.cancel()
        surfaceScanTask = nil
        isSurfaceScanning = false
        endBackgroundActivity(.diskScan)
    }

    public func saveManualSmartData(
        reallocatedSectors: Int,
        pendingSectors: Int,
        powerOnHours: Int,
        temperatureCelsius: Int?,
        temperatureMinCelsius: Int?,
        temperatureMaxCelsius: Int?,
        retractsCount: Int,
        startStopCycles: Int
    ) {
        guard let device = detector.selectedDevice else { return }

        let attributes = DiskSmartAttributes(
            reallocatedSectors: reallocatedSectors,
            pendingSectors: pendingSectors,
            powerOnHours: powerOnHours,
            temperatureCelsius: temperatureCelsius,
            temperatureMinCelsius: temperatureMinCelsius,
            temperatureMaxCelsius: temperatureMaxCelsius,
            retractsCount: retractsCount,
            startStopCycles: startStopCycles,
            readErrorsCount: 0,
            timestamp: Date(),
            source: .manualDiagnosticEntry
        )

        let tech = diskDiagnosticReport?.storageTechnology ?? .unknown
        let health = DiskHealthService.shared.evaluateHealthStatus(
            smart: attributes,
            systemSMARTStatus: "Verified",
            surfaceScan: diskDiagnosticReport?.surfaceScanResult,
            ioStats: diskDiagnosticReport?.ioStorageStatistics
        )

        Task { [weak self] in
            guard let self else { return }
            do {
                try await Task.detached(priority: .userInitiated) {
                    try DiskHealthService.shared.saveDeviceDiagnosticFile(
                        attributes: attributes,
                        technology: tech,
                        health: health,
                        mountPath: device.mountPath
                    )
                }.value

                if var currentReport = self.diskDiagnosticReport {
                    currentReport.smartAttributes = attributes
                    currentReport.healthStatus = health
                    self.diskDiagnosticReport = currentReport
                } else {
                    self.refreshDiskHealth(device: device)
                }

                self.alertMessage = self.loc.language == .portuguese
                    ? "Valores de diagnóstico salvos com sucesso no iPod (HDSMARTData.txt)!"
                    : "Diagnostic values successfully saved to iPod (HDSMARTData.txt)!"
            } catch {
                self.alertMessage = self.loc.language == .portuguese
                    ? "Erro ao salvar diagnóstico: \(error.localizedDescription)"
                    : "Error saving diagnostics: \(error.localizedDescription)"
            }
        }
    }

    // MARK: - Orphaned Files Scanner & Recovery

    public func openOrphanedFilesModal() {
        isOrphanedFilesModalPresented = true
        if orphanedFiles.isEmpty && !isScanningOrphanedFiles {
            startOrphanedFilesScan()
        }
    }

    public func closeOrphanedFilesModal() {
        orphanedFilesTask?.cancel()
        orphanedFilesTask = nil
        isScanningOrphanedFiles = false
        isProcessingOrphanedFiles = false
        isConfirmDeleteOrphanedFilesPresented = false
        isOrphanedFilesModalPresented = false
    }

    public func startOrphanedFilesScan() {
        guard let device = detector.selectedDevice, !isScanningOrphanedFiles else { return }
        orphanedFilesTask?.cancel()
        isScanningOrphanedFiles = true
        orphanedFilesProgress = 0.0
        orphanedFilesStatusText = loc.language == .portuguese ? "Procurando arquivos não indexados..." : "Searching for unindexed files..."

        orphanedFilesTask = Task { [weak self] in
            let items = await OrphanedFilesService.scanOrphanedFiles(device: device) { [weak self] progress, status in
                Task { @MainActor [weak self] in
                    guard let self, self.isScanningOrphanedFiles else { return }
                    self.orphanedFilesProgress = progress
                    if !status.isEmpty {
                        self.orphanedFilesStatusText = status
                    }
                }
            }
            guard !Task.isCancelled, let self else { return }
            self.orphanedFiles = items
            self.isScanningOrphanedFiles = false
            self.orphanedFilesProgress = 1.0
        }
    }

    public func toggleOrphanedFileSelection(id: UUID) {
        guard let idx = orphanedFiles.firstIndex(where: { $0.id == id }) else { return }
        orphanedFiles[idx].isSelected.toggle()
    }

    public func setAllOrphanedFilesSelected(_ selected: Bool) {
        for idx in orphanedFiles.indices {
            orphanedFiles[idx].isSelected = selected
        }
    }

    public func recoverSelectedOrphanedFiles() {
        let selected = orphanedFiles.filter(\.isSelected)
        guard let device = detector.selectedDevice, !selected.isEmpty, !isProcessingOrphanedFiles else { return }

        let isPT = loc.language == .portuguese
        let mountPath = device.mountPath
        isProcessingOrphanedFiles = true
        isSyncing = true
        orphanedFilesProgress = 0.0
        orphanedFilesStatusText = isPT ? "Recuperando faixas para a biblioteca..." : "Recovering tracks into library..."

        orphanedFilesTask = Task { [weak self] in
            var workingDevice = device
            do {
                let recoveredCount = try await OrphanedFilesService.recoverOrphanedFiles(
                    selected,
                    in: &workingDevice,
                    onProgress: { [weak self] progress, status in
                        Task { @MainActor [weak self] in
                            guard let self, self.isProcessingOrphanedFiles else { return }
                            self.orphanedFilesProgress = progress
                            self.orphanedFilesStatusText = status
                        }
                    }
                )
                guard !Task.isCancelled, let self else { return }
                let recoveredPaths = Set(selected.map(\.ipodPath))
                self.orphanedFiles.removeAll { recoveredPaths.contains($0.ipodPath) }
                if self.detector.selectedDevice?.mountPath == mountPath {
                    self.detector.selectedDevice = workingDevice
                }
                self.isProcessingOrphanedFiles = false
                self.isSyncing = false
                if self.orphanedFiles.isEmpty {
                    self.isOrphanedFilesModalPresented = false
                }
                self.alertMessage = isPT
                    ? "\(recoveredCount) arquivo(s) órfão(s) recuperado(s) para a biblioteca!"
                    : "\(recoveredCount) orphaned file(s) recovered into the library!"
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.isProcessingOrphanedFiles = false
                self.isSyncing = false
                self.alertMessage = self.loc.tr(.errorSavingIPod(error.localizedDescription))
            }
        }
    }

    public func confirmDeleteOrphanedFiles() {
        guard orphanedFiles.contains(where: \.isSelected) else { return }
        isConfirmDeleteOrphanedFilesPresented = true
    }

    public func executeDeleteOrphanedFiles() {
        isConfirmDeleteOrphanedFilesPresented = false
        let selected = orphanedFiles.filter(\.isSelected)
        guard let device = detector.selectedDevice, !selected.isEmpty, !isProcessingOrphanedFiles else { return }
        let isPT = loc.language == .portuguese
        isProcessingOrphanedFiles = true

        Task { [weak self] in
            let (updatedDevice, result) = await Task.detached(priority: .userInitiated) {
                var workingDevice = device
                let res = OrphanedFilesService.deleteOrphanedFiles(selected, from: &workingDevice)
                return (workingDevice, res)
            }.value
            guard let self else { return }
            self.isProcessingOrphanedFiles = false
            let deletedIDs = Set(selected.map(\.id))
            self.orphanedFiles.removeAll { deletedIDs.contains($0.id) }
            self.detector.selectedDevice = updatedDevice
            if self.orphanedFiles.isEmpty {
                self.isOrphanedFilesModalPresented = false
            }
            let formattedSpace = ByteCountFormatter.string(fromByteCount: result.freedBytes, countStyle: .file)
            self.alertMessage = isPT
                ? "\(result.deletedCount) arquivo(s) órfão(s) removido(s) (\(formattedSpace) liberados)!"
                : "\(result.deletedCount) orphaned file(s) deleted (\(formattedSpace) freed)!"
        }
    }
}

public enum PlaylistTypeFilter: String, CaseIterable, Identifiable, Sendable {
    case music
    case videos

    public var id: String { rawValue }
    @MainActor public func title(loc: LocalizationManager) -> String {
        switch self {
        case .music: return loc.language == .portuguese ? "Músicas" : "Music"
        case .videos: return loc.language == .portuguese ? "Vídeos" : "Videos"
        }
    }
}
