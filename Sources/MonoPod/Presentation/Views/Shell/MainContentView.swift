import SwiftUI

enum ActiveModal: Identifiable, Equatable {
    case importMusic
    case convertAudio
    case reverseSync
    case artworkSearch
    case confirmImport
    case backgroundSync
    case editTrack(iPodTrack)
    case addPodcast
    case addVideo
    case editVideo(iPodTrack)
    case lyrics(iPodTrack)
    case confirmDeleteTrack(iPodTrack)
    case confirmDeleteTracks([iPodTrack])
    case confirmRestore
    case folderSync
    case libraryStats
    case newPlaylist
    case newSmartPlaylist
    case editPlaylist(iPodPlaylist)
    case addSongs(iPodPlaylist)
    case confirmDeletePlaylist(iPodPlaylist)
    case duplicateCleaner
    case confirmDeleteDuplicates
    case diskHealth
    case orphanedFiles
    case confirmDeleteOrphanedFiles
    case batchEditTracks([iPodTrack])

    var id: String {
        switch self {
        case .diskHealth: return "diskHealth"
        case .orphanedFiles: return "orphanedFiles"
        case .confirmDeleteOrphanedFiles: return "confirmDeleteOrphanedFiles"
        case .batchEditTracks(let tracks): return "batchEditTracks-\(tracks.count)"
        case .duplicateCleaner: return "duplicateCleaner"
        case .confirmDeleteDuplicates: return "confirmDeleteDuplicates"
        case .importMusic: return "importMusic"
        case .convertAudio: return "convertAudio"
        case .reverseSync: return "reverseSync"
        case .artworkSearch: return "artworkSearch"
        case .confirmImport: return "confirmImport"
        case .backgroundSync: return "backgroundSync"
        case .editTrack(let track): return "editTrack-\(track.id)"
        case .addPodcast: return "addPodcast"
        case .addVideo: return "addVideo"
        case .editVideo(let track): return "editVideo-\(track.id)"
        case .lyrics(let track): return "lyrics-\(track.id)"
        case .confirmDeleteTrack(let track): return "confirmDeleteTrack-\(track.id)"
        case .confirmDeleteTracks(let tracks): return "confirmDeleteTracks-\(tracks.count)"
        case .confirmRestore: return "confirmRestore"
        case .folderSync: return "folderSync"
        case .libraryStats: return "libraryStats"
        case .newPlaylist: return "newPlaylist"
        case .newSmartPlaylist: return "newSmartPlaylist"
        case .editPlaylist(let playlist): return "editPlaylist-\(playlist.id)"
        case .addSongs(let playlist): return "addSongs-\(playlist.id)"
        case .confirmDeletePlaylist(let playlist): return "confirmDeletePlaylist-\(playlist.id)"
        }
    }

    static func == (lhs: ActiveModal, rhs: ActiveModal) -> Bool {
        lhs.id == rhs.id
    }
}

public struct MainContentView: View {
    @ObservedObject var appState: AppState
    @State private var isSidebarVisible: Bool = true

    public init(appState: AppState = .shared) {
        self.appState = appState
    }

    public var body: some View {
        HStack(spacing: 0) {
            if isSidebarVisible {
                SidebarView(appState: appState)
                    .frame(width: 268)
                    .frame(maxHeight: .infinity)
                    .background(.ultraThinMaterial)

                Divider()
                    .opacity(0.5)
            }

            VStack(spacing: 0) {
                SongListView(appState: appState)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                BackgroundSyncBarView(appState: appState)
                AudioPreviewPlayerBar(appState: appState)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("")
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button {
                    withAnimation(MonoPodTheme.Motion.quick) {
                        isSidebarVisible.toggle()
                    }
                } label: {
                    Image(systemName: "sidebar.left")
                }
                .help(appState.loc.english("Toggle Sidebar", portuguese: "Mostrar/Ocultar Barra Lateral"))
            }
        }
        .sheet(item: activeModalBinding) { modal in
            modalContent(for: modal)
        }
        .overlay(alignment: .bottom) {
            if let alert = appState.alertMessage {
                let bottomOffset: CGFloat = (appState.activeBackgroundTask != nil ? 62 : 0)
                    + (appState.player.currentTrack != nil ? 68 : 0)
                    + 20
                ToastView(message: alert) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        appState.alertMessage = nil
                    }
                }
                .padding(.bottom, bottomOffset)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: appState.alertMessage)
        .frame(minWidth: 840, minHeight: 520)
    }

    private var activeModal: ActiveModal? {
        if appState.isConfirmDeleteDuplicatesPresented { return .confirmDeleteDuplicates }
        if appState.isConfirmDeleteOrphanedFilesPresented { return .confirmDeleteOrphanedFiles }
        if appState.isConfirmImportPresented { return .confirmImport }
        if appState.isConfirmRestorePresented { return .confirmRestore }
        if appState.isConfirmDeleteTrackPresented, let track = appState.trackToDelete { return .confirmDeleteTrack(track) }
        if appState.isConfirmDeleteTracksPresented, !appState.tracksToDelete.isEmpty { return .confirmDeleteTracks(appState.tracksToDelete) }
        if appState.isConfirmDeletePlaylistPresented, let playlist = appState.playlistToDelete { return .confirmDeletePlaylist(playlist) }
        if appState.isFolderSyncModalPresented { return .folderSync }
        if appState.isLibraryStatsModalPresented { return .libraryStats }
        if appState.isDiskHealthModalPresented { return .diskHealth }
        if appState.isOrphanedFilesModalPresented { return .orphanedFiles }
        if appState.isDuplicateCleanerModalPresented { return .duplicateCleaner }
        if appState.isImportSheetPresented { return .importMusic }
        if appState.isConvertModalPresented { return .convertAudio }
        if appState.isReverseSyncModalPresented { return .reverseSync }
        if appState.isArtworkSearchModalPresented { return .artworkSearch }
        if appState.isBackgroundSyncModalPresented, appState.activeBackgroundTask != nil { return .backgroundSync }
        if appState.isBatchEditModalPresented, !appState.tracksToBatchEdit.isEmpty { return .batchEditTracks(appState.tracksToBatchEdit) }
        if appState.isEditTrackModalPresented, let track = appState.trackToEdit { return .editTrack(track) }
        if appState.isAddPodcastModalPresented { return .addPodcast }
        if appState.isAddVideoModalPresented { return .addVideo }
        if appState.isEditVideoModalPresented, let video = appState.videoTrackToEdit { return .editVideo(video) }
        if appState.isLyricsViewerPresented, let track = appState.trackForLyricsViewer { return .lyrics(track) }
        if appState.isNewPlaylistModalPresented { return .newPlaylist }
        if appState.isNewSmartPlaylistModalPresented { return .newSmartPlaylist }
        if let playlist = appState.playlistToEdit { return .editPlaylist(playlist) }
        if let playlist = appState.playlistToAddSongs { return .addSongs(playlist) }
        return nil
    }

    private var activeModalBinding: Binding<ActiveModal?> {
        Binding(
            get: { activeModal },
            set: { newValue in
                guard newValue == nil, let current = activeModal else { return }
                dismiss(current)
            }
        )
    }

    private func dismiss(_ modal: ActiveModal) {
        switch modal {
        case .importMusic: appState.isImportSheetPresented = false
        case .convertAudio: appState.isConvertModalPresented = false
        case .reverseSync: appState.isReverseSyncModalPresented = false
        case .artworkSearch: appState.closeArtworkSearchModal()
        case .confirmImport: appState.cancelPendingImport()
        case .backgroundSync: appState.closeBackgroundSyncModal()
        case .editTrack: appState.closeEditModal()
        case .addPodcast: appState.closeAddPodcastModal()
        case .addVideo: appState.closeAddVideoModal()
        case .editVideo: appState.closeEditVideoModal()
        case .lyrics: appState.closeLyricsViewer()
        case .confirmDeleteTrack:
            appState.isConfirmDeleteTrackPresented = false
            appState.trackToDelete = nil
        case .confirmDeleteTracks:
            appState.isConfirmDeleteTracksPresented = false
            appState.tracksToDelete = []
        case .confirmRestore: appState.isConfirmRestorePresented = false
        case .folderSync: appState.isFolderSyncModalPresented = false
        case .libraryStats: appState.isLibraryStatsModalPresented = false
        case .newPlaylist: appState.isNewPlaylistModalPresented = false
        case .newSmartPlaylist: appState.isNewSmartPlaylistModalPresented = false
        case .editPlaylist: appState.playlistToEdit = nil
        case .addSongs: appState.playlistToAddSongs = nil
        case .confirmDeletePlaylist:
            appState.isConfirmDeletePlaylistPresented = false
            appState.playlistToDelete = nil
        case .duplicateCleaner:
            appState.closeDuplicateCleanerModal()
        case .confirmDeleteDuplicates:
            appState.isConfirmDeleteDuplicatesPresented = false
        case .diskHealth:
            appState.closeDiskHealthInspectorModal()
        case .orphanedFiles:
            appState.closeOrphanedFilesModal()
        case .confirmDeleteOrphanedFiles:
            appState.isConfirmDeleteOrphanedFilesPresented = false
        case .batchEditTracks:
            appState.closeBatchEditModal()
        }
    }

    @ViewBuilder
    private func modalContent(for modal: ActiveModal) -> some View {
        switch modal {
        case .importMusic:
            AddMusicView(appState: appState)
        case .convertAudio:
            AudioConvertModalView(appState: appState)
        case .reverseSync:
            ReverseSyncModalView(appState: appState)
        case .artworkSearch:
            ArtworkSearchModalView(appState: appState)
        case .confirmImport:
            ConfirmImportView(appState: appState)
        case .backgroundSync:
            BackgroundSyncModalView(appState: appState)
        case .editTrack(let track):
            if track.isAudiobook {
                AudiobookEditModalView(track: track, appState: appState)
            } else {
                TrackEditModalView(track: track, appState: appState)
            }
        case .addPodcast:
            AddPodcastFeedModalView(appState: appState)
        case .addVideo:
            AddVideoModalView(appState: appState)
        case .editVideo(let video):
            VideoEditModalView(video: video, appState: appState)
        case .lyrics(let track):
            LyricsViewerView(track: track, appState: appState)
        case .confirmDeleteTrack(let track):
            ConfirmationModal(
                title: appState.loc.tr(.deleteTrackConfirmTitle),
                message: appState.loc.tr(.deleteTrackConfirmMessage(track.title)),
                confirmTitle: appState.loc.tr(.deleteConfirmButton),
                cancelTitle: appState.loc.tr(.cancel),
                isDestructive: true,
                onConfirm: { appState.executeDeleteTrack() },
                onCancel: { dismiss(modal) }
            )
        case .confirmDeleteTracks(let tracks):
            let isPT = appState.loc.language == .portuguese
            ConfirmationModal(
                title: isPT ? "Apagar \(tracks.count) músicas do iPod?" : "Delete \(tracks.count) songs from iPod?",
                message: isPT
                    ? "Tem certeza que deseja excluir permanentemente \(tracks.count) músicas selecionadas do iPod? Os arquivos originais do seu Mac não serão afetados."
                    : "Are you sure you want to permanently remove \(tracks.count) selected songs from your iPod? Original files on your Mac will not be affected.",
                confirmTitle: isPT ? "Apagar \(tracks.count) Músicas" : "Delete \(tracks.count) Songs",
                cancelTitle: appState.loc.tr(.cancel),
                isDestructive: true,
                onConfirm: { appState.executeDeleteSelectedTracks() },
                onCancel: { dismiss(modal) }
            )
        case .folderSync:
            FolderSyncModalView(appState: appState)
        case .libraryStats:
            LibraryStatsModalView(appState: appState)
        case .confirmRestore:
            ConfirmationModal(
                title: appState.loc.tr(.restoreConfirmTitle),
                message: appState.loc.tr(.restoreConfirmMessage),
                confirmTitle: appState.loc.tr(.restoreBackupButton),
                cancelTitle: appState.loc.tr(.cancel),
                isDestructive: true,
                onConfirm: {
                    appState.isConfirmRestorePresented = false
                    appState.restoreDeviceBackup()
                },
                onCancel: { dismiss(modal) }
            )
        case .newPlaylist:
            NewPlaylistModalView(appState: appState)
        case .newSmartPlaylist:
            NewSmartPlaylistModalView(appState: appState)
        case .editPlaylist(let playlist):
            EditPlaylistModalView(playlist: playlist, appState: appState)
        case .addSongs(let playlist):
            AddSongsToPlaylistModalView(playlist: playlist, appState: appState)
        case .confirmDeletePlaylist(let playlist):
            ConfirmationModal(
                title: appState.loc.tr(.deletePlaylistConfirmTitle),
                message: appState.loc.tr(.deletePlaylistConfirmMessage(playlist.name)),
                confirmTitle: appState.loc.tr(.deleteConfirmButton),
                cancelTitle: appState.loc.tr(.cancel),
                isDestructive: true,
                onConfirm: { appState.executeDeletePlaylist() },
                onCancel: { dismiss(modal) }
            )
        case .duplicateCleaner:
            DuplicateCleanerModalView(appState: appState)
        case .confirmDeleteDuplicates:
            let count = appState.totalDuplicatesSelectedCount
            let space = appState.formattedTotalDuplicatesSelectedSpace
            ConfirmationModal(
                title: appState.loc.tr(.confirmDeleteDuplicatesTitle),
                message: appState.loc.tr(.confirmDeleteDuplicatesMessage(count, space)),
                confirmTitle: appState.loc.language == .portuguese ? "Remover e Liberar Espaço" : "Remove & Free Space",
                cancelTitle: appState.loc.tr(.cancel),
                isDestructive: true,
                onConfirm: { appState.executeDuplicateRemoval() },
                onCancel: { dismiss(modal) }
            )
        case .diskHealth:
            DiskHealthInspectorModalView(appState: appState)
        case .orphanedFiles:
            OrphanedFilesModalView(appState: appState)
        case .confirmDeleteOrphanedFiles:
            let selected = appState.orphanedFiles.filter(\.isSelected)
            let totalBytes = selected.reduce(Int64(0)) { $0 + Int64($1.fileSize) }
            let space = ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
            let isPT = appState.loc.language == .portuguese
            ConfirmationModal(
                title: isPT ? "Apagar arquivos órfãos?" : "Delete orphaned files?",
                message: isPT
                    ? "Tem certeza que deseja excluir permanentemente \(selected.count) arquivo(s) órfão(s) do disco do iPod para liberar \(space)?"
                    : "Are you sure you want to permanently delete \(selected.count) orphaned file(s) from the iPod disk to free \(space)?",
                confirmTitle: isPT ? "Apagar Arquivos" : "Delete Files",
                cancelTitle: appState.loc.tr(.cancel),
                isDestructive: true,
                onConfirm: { appState.executeDeleteOrphanedFiles() },
                onCancel: { dismiss(modal) }
            )
        case .batchEditTracks(let tracks):
            BatchTrackEditModalView(tracks: tracks, appState: appState)
        }
    }
}

private struct ConfirmImportView: View {
    @ObservedObject var appState: AppState

    private static let previewLimit = 5

    var body: some View {
        ConfirmationModal(
            title: appState.loc.tr(.confirmImportTitle),
            message: appState.duplicateCountInPending > 0
                ? appState.loc.tr(.confirmImportWithDuplicates(appState.pendingImportURLs.count, appState.duplicateCountInPending))
                : appState.loc.tr(.confirmImportSubtitle(appState.pendingImportURLs.count)),
            confirmTitle: appState.loc.tr(.syncToIPod),
            cancelTitle: appState.loc.tr(.cancel),
            onConfirm: { appState.performConfirmedImport() },
            onCancel: { appState.cancelPendingImport() }
        ) {
            MonoPodSection(appState.loc.tr(.filesToRecord)) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(appState.pendingImportURLs.prefix(Self.previewLimit), id: \.self) { url in
                        Label(url.lastPathComponent, systemImage: "music.note")
                            .font(.system(size: 12))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    if appState.pendingImportURLs.count > Self.previewLimit {
                        Text("+ \(appState.pendingImportURLs.count - Self.previewLimit)")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
            }
        }
    }
}

private struct BackgroundSyncModalView: View {
    @ObservedObject var appState: AppState

    private var isPortuguese: Bool { appState.loc.language == .portuguese }

    var body: some View {
        if let task = appState.activeBackgroundTask {
            let progress = min(1.0, max(0.0, task.progress))
            MonoPodSheet(
                title: task.title,
                subtitle: task.detail.isEmpty ? appState.importStatusText : task.detail,
                systemImage: "arrow.triangle.2.circlepath",
                size: .compact
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    if task.progress >= 0 {
                        ProgressView(value: progress)
                            .progressViewStyle(.linear)
                            .tint(MonoPodTheme.accentColor)

                        HStack {
                            Text(isPortuguese ? "Não desconecte o iPod." : "Do not disconnect the iPod.")
                            Spacer()
                            Text(progress, format: .percent.precision(.fractionLength(0)))
                                .monospacedDigit()
                        }
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    } else {
                        ProgressView()
                            .progressViewStyle(.linear)
                            .tint(MonoPodTheme.accentColor)
                    }

                    Text(isPortuguese
                         ? "A sincronização continua em segundo plano se você fechar esta janela."
                         : "Sync continues in the background if you close this window.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } footer: {
                if task.isCancellable {
                    Button(isPortuguese ? "Cancelar Sincronização" : "Cancel Sync") {
                        appState.cancelActiveBackgroundTask()
                    }
                    .buttonStyle(LiquidGlassButton(isDestructive: true))
                }

                Spacer()

                Button(isPortuguese ? "Continuar em Segundo Plano" : "Continue in Background") {
                    appState.closeBackgroundSyncModal()
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
                .keyboardShortcut(.defaultAction)
            }
        }
    }
}

private struct ToastView: View {
    let message: String
    let onClose: () -> Void

    private var isError: Bool {
        let lowered = message.lowercased()
        return ["error", "erro", "failed", "falha"].contains { lowered.contains($0) }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isError ? Color(nsColor: .systemRed) : Color(nsColor: .systemGreen))

            Text(message)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(2)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 18, height: 18)
                    .background(Circle().fill(Color.primary.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(LocalizationManager.shared.tr(.cancel))
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule(style: .continuous))
        .overlay(Capsule(style: .continuous).strokeBorder(MonoPodTheme.subtleBorder, lineWidth: 0.5))
        .shadow(color: .black.opacity(0.14), radius: 16, x: 0, y: 8)
        .frame(maxWidth: 520)
    }
}
