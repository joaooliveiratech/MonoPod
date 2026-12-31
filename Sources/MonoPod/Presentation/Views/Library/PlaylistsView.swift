import SwiftUI

struct PlaylistsView: View {
    @Bindable var appState: AppState

    private var supportsVideo: Bool {
        appState.detector.selectedDevice?.hardwareProfile.supportsVideo == true
    }

    var body: some View {
        if let playlist = appState.selectedPlaylist {
            PlaylistDetailView(playlist: playlist, appState: appState)
        } else {
            let showsVideos = appState.selectedPlaylistTypeFilter == .videos && supportsVideo
            let playlists = appState.filteredPlaylists(videos: showsVideos)
            VStack(spacing: 0) {
                if supportsVideo {
                    LibrarySummaryBar {
                        Picker("", selection: $appState.selectedPlaylistTypeFilter) {
                            ForEach(PlaylistTypeFilter.allCases) { filter in
                                Text(filter.title(loc: appState.loc)).tag(filter)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                    } trailing: {}
                }

                if playlists.isEmpty {
                    emptyState(showsVideos: showsVideos)
                } else if appState.displayMode == .grid {
                    playlistGrid(playlists)
                } else {
                    playlistTable(playlists)
                }
            }
        }
    }

    private func emptyState(showsVideos: Bool) -> some View {
        let loc = appState.loc
        return LibraryEmptyState(
            appState: appState,
            systemImage: showsVideos ? "film.stack" : "music.note.list",
            title: showsVideos
                ? loc.english("No Video Playlists Found", portuguese: "Nenhuma Playlist de Vídeo")
                : loc.tr(.noPlaylistsFound),
            message: showsVideos
                ? loc.english(
                    "Create playlists to organize your favorite movies, TV shows, and clips on your iPod.",
                    portuguese: "Crie playlists para organizar seus filmes, séries e clipes favoritos no iPod."
                )
                : loc.tr(.noPlaylistsDetail),
            noMatches: ("No playlists match", "Nenhuma playlist corresponde a")
        ) {
            HStack(spacing: 10) {
                if !showsVideos {
                    Button {
                        appState.openNewSmartPlaylistModal()
                    } label: {
                        Label(loc.english("New Smart Playlist", portuguese: "Nova Lista Inteligente"), systemImage: "sparkles")
                    }
                    .buttonStyle(LiquidGlassButton())
                }

                Button {
                    appState.openNewPlaylistModal(isVideo: showsVideos)
                } label: {
                    Label(
                        showsVideos ? loc.english("New Video Playlist", portuguese: "Nova Playlist de Vídeo") : loc.tr(.newPlaylist),
                        systemImage: "plus"
                    )
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
            }
        }
    }

    private func playlistGrid(_ playlists: [iPodPlaylist]) -> some View {
        ScrollView {
            LazyVGrid(columns: LibraryLayout.gridColumns, alignment: .leading, spacing: LibraryLayout.gridSpacing) {
                ForEach(playlists) { playlist in
                    Button {
                        open(playlist)
                    } label: {
                        LibraryCard(
                            title: playlist.name,
                            subtitle: playlist.countLabel(playlist.trackIDs.count, loc: appState.loc),
                            titleSymbol: playlist.isSmart ? "sparkles" : nil
                        ) {
                            PlaylistArtwork(playlist: playlist, appState: appState)
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu { PlaylistMenuItems(playlist: playlist, appState: appState) }
                }
            }
            .padding(.horizontal, LibraryLayout.pagePadding)
            .padding(.top, supportsVideo ? 4 : LibraryLayout.gridSpacing)
            .padding(.bottom, LibraryLayout.pagePadding)
        }
    }

    private func playlistTable(_ playlists: [iPodPlaylist]) -> some View {
        let loc = appState.loc
        return LibraryTable {
            HStack(spacing: 12) {
                Color.clear.frame(width: LibraryLayout.rowArtworkSize, height: 1)
                Text(loc.english("Name", portuguese: "Nome"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(loc.english("Description", portuguese: "Descrição"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(loc.english("Items", portuguese: "Itens"))
                    .frame(width: 64, alignment: .trailing)
                Color.clear.frame(width: 12, height: 1)
            }
            .libraryTableHeader()
        } rows: {
            LazyVStack(spacing: 0) {
                ForEach(playlists) { playlist in
                    Button {
                        open(playlist)
                    } label: {
                        LibraryCollectionRow(
                            title: playlist.name,
                            badge: playlist.isSmart ? (loc.english("Smart", portuguese: "Inteligente"), "sparkles") : nil,
                            detail: playlist.playlistDescription.isEmpty ? "—" : playlist.playlistDescription,
                            count: playlist.trackIDs.count
                        ) {
                            PlaylistArtwork(playlist: playlist, appState: appState, cornerRadius: MonoPodTheme.badgeRadius)
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu { PlaylistMenuItems(playlist: playlist, appState: appState) }
                }
            }
            .padding(.horizontal, LibraryLayout.rowInset)
            .padding(.vertical, 8)
        }
    }

    private func open(_ playlist: iPodPlaylist) {
        withAnimation(MonoPodTheme.Motion.standard) {
            appState.selectedPlaylist = playlist
        }
    }
}

struct PlaylistMenuItems: View {
    let playlist: iPodPlaylist
    let appState: AppState

    var body: some View {
        let loc = appState.loc
        Button {
            appState.playlistToAddSongs = playlist
        } label: {
            Label(playlist.addItemsTitle(loc: loc), systemImage: "plus")
        }

        Button {
            appState.playlistToEdit = playlist
        } label: {
            Label(loc.tr(.editPlaylist), systemImage: "pencil")
        }

        Divider()

        Button {
            appState.openReverseSyncModal(for: playlist)
        } label: {
            Label(loc.tr(.exportPlaylist), systemImage: "arrow.down.to.line.compact")
        }

        Button {
            appState.exportPlaylistToM3U(playlist: playlist)
        } label: {
            Label(loc.english("Export as M3U8…", portuguese: "Exportar como M3U8…"), systemImage: "square.and.arrow.up")
        }

        Divider()

        Button(role: .destructive) {
            appState.confirmDeletePlaylist(playlist: playlist)
        } label: {
            Label(loc.tr(.deletePlaylist), systemImage: "trash")
        }
    }
}

private struct PlaylistDetailView: View {
    let playlist: iPodPlaylist
    let appState: AppState

    var body: some View {
        let loc = appState.loc
        let tracks = appState.currentDisplayedTracks

        VStack(spacing: 0) {
            LibraryDetailBar(backTitle: loc.tr(.playlists)) {
                withAnimation(MonoPodTheme.Motion.standard) { appState.selectedPlaylist = nil }
            } actions: {
                barActions
            }

            ScrollView {
                VStack(alignment: .leading, spacing: LibraryLayout.sectionSpacing) {
                    LibraryDetailHeader(
                        eyebrow: playlist.isVideo
                            ? loc.english("Video Playlist", portuguese: "Playlist de Vídeo")
                            : loc.tr(.playlistLabel),
                        badge: playlist.isSmart ? (loc.english("Smart", portuguese: "Inteligente"), "sparkles") : nil,
                        title: playlist.name,
                        description: playlist.playlistDescription,
                        metadata: [playlist.countLabel(tracks.count, loc: loc), tracks.totalMinutesLabel(loc: loc)]
                    ) {
                        PlaylistArtwork(playlist: playlist, appState: appState, cornerRadius: MonoPodTheme.heroRadius)
                    } actions: {
                        headerActions(tracks)
                    }

                    content(tracks)
                }
                .padding(.bottom, LibraryLayout.pagePadding)
            }
        }
    }

    @ViewBuilder
    private var barActions: some View {
        let loc = appState.loc
        if playlist.isSmart {
            Button {
                appState.recalculateSmartPlaylist(playlist: playlist)
            } label: {
                Label(loc.english("Refresh Rules", portuguese: "Recalcular Regras"), systemImage: "arrow.clockwise")
            }
        }

        Button {
            appState.playlistToEdit = playlist
        } label: {
            Label(loc.tr(.editPlaylist), systemImage: "pencil")
        }

        Button {
            appState.confirmDeletePlaylist(playlist: playlist)
        } label: {
            Label(loc.tr(.deletePlaylist), systemImage: "trash")
        }
        .buttonStyle(MonoPodToolbarButtonStyle(isDestructive: true))
    }

    @ViewBuilder
    private func headerActions(_ tracks: [iPodTrack]) -> some View {
        let loc = appState.loc
        if !tracks.isEmpty {
            if playlist.isVideo {
                Button {
                    appState.playVideoPreview(track: tracks[0])
                } label: {
                    Label(loc.tr(.playAll), systemImage: "play.fill")
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
            } else {
                PlaybackActions(tracks: tracks, appState: appState)
            }

            Button {
                appState.openReverseSyncModal(for: playlist)
            } label: {
                Label(loc.tr(.exportPlaylist), systemImage: "arrow.down.to.line.compact")
            }
            .buttonStyle(LiquidGlassButton())
        }
    }

    @ViewBuilder
    private func content(_ tracks: [iPodTrack]) -> some View {
        let loc = appState.loc
        if tracks.isEmpty {
            LibraryEmptyState(
                appState: appState,
                systemImage: playlist.symbolName,
                title: playlist.isVideo
                    ? loc.english("No videos in this playlist", portuguese: "Nenhum vídeo nesta playlist")
                    : loc.tr(.playlistEmpty),
                message: "",
                noMatches: playlist.isVideo
                    ? ("No videos match", "Nenhum vídeo corresponde a")
                    : ("No songs match", "Nenhuma música corresponde a")
            ) {
                Button {
                    appState.playlistToAddSongs = playlist
                } label: {
                    Label(playlist.addItemsTitle(loc: loc), systemImage: "plus")
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
            }
        } else if playlist.isVideo {
            if appState.displayMode == .grid {
                VideoGrid(videos: tracks, appState: appState, playlist: playlist)
            } else {
                VideoRows(videos: tracks, appState: appState, playlist: playlist)
            }
        } else if appState.displayMode == .grid {
            TrackGrid(tracks: tracks, appState: appState, playlist: playlist)
        } else {
            VStack(spacing: 0) {
                TrackTableHeader(tracks: tracks, appState: appState)
                Divider().opacity(0.5)
                TrackRows(tracks: tracks, appState: appState, playlist: playlist)
            }
        }
    }
}

extension iPodPlaylist {
    @MainActor
    func countLabel(_ count: Int, loc: LocalizationManager) -> String {
        isVideo ? loc.videoCount(count) : loc.tr(.trackPlural(count))
    }

    @MainActor
    func addItemsTitle(loc: LocalizationManager) -> String {
        isVideo ? loc.english("Add Videos", portuguese: "Adicionar Vídeos") : loc.tr(.addSongsToPlaylist)
    }
}
