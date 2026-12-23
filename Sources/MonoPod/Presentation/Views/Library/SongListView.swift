import SwiftUI
import UniformTypeIdentifiers

public struct SongListView: View {
    @ObservedObject var appState: AppState

    private var isConnected: Bool {
        appState.detector.selectedDevice != nil
    }

    private var supportsDisplayModeToggle: Bool {
        switch appState.selectedTab {
        case .allSongs, .albums, .audiobooks, .videos, .playlists:
            return true
        case .artists, .podcasts, .settings:
            return false
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            if isConnected || appState.selectedTab == .settings {
                headerBar

                Divider()
                    .opacity(0.5)
            }

            if isConnected && !appState.selectedTrackIDs.isEmpty && appState.selectedTab != .settings {
                selectionActionBar
                Divider().opacity(0.5)
            }

            ZStack {
                if appState.selectedTab == .settings {
                    SettingsView(appState: appState)
                } else if !isConnected {
                    DisconnectedWelcomeView(appState: appState)
                } else if appState.detector.isLoadingLibrary {
                    VStack(spacing: 24) {
                        Spacer()
                        ProgressView()
                            .controlSize(.large)
                        Text(appState.loc.language == .portuguese ? "Carregando biblioteca do iPod..." : "Loading iPod library...")
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundColor(.secondary)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.primary.opacity(0.02))
                } else {
                    tabContentView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(
            Group {
                if appState.isTargetedForDrop {
                    RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
                        .strokeBorder(MonoPodTheme.accentColor, lineWidth: 2)
                        .background(MonoPodTheme.accentColor.opacity(0.1))
                        .overlay(
                            VStack(spacing: 16) {
                                Image(systemName: "arrow.down.circle.fill")
                                    .font(.system(size: 56))
                                    .foregroundColor(MonoPodTheme.accentColor)
                                Text(appState.loc.language == .portuguese ? "Solte para importar no iPod" : "Drop to import into iPod")
                                    .font(.system(size: 20, weight: .bold, design: .rounded))
                                    .foregroundColor(.primary)
                            }
                        )
                        .padding(16)
                        .transition(.opacity)
                }
            }
            .animation(MonoPodTheme.Motion.standard, value: appState.isTargetedForDrop)
        )
        .onDrop(of: [UTType.fileURL.identifier], isTargeted: $appState.isTargetedForDrop) { providers in
            guard isConnected else { return false }
            return handleDrop(providers: providers)
        }
    }

    @ViewBuilder
    private var headerBar: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(headerTitle)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                    .lineLimit(1)

                if appState.selectedTab == .settings {
                    Text("MonoPod v\(MonoPodVersion.appVersion) • \(appState.loc.english("Preferences & Maintenance", portuguese: "Preferências e Manutenção"))")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                } else if !headerSubtitle.isEmpty {
                    Text(headerSubtitle)
                        .font(.system(size: 12.5, weight: .regular, design: .default))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: 8)

            if appState.selectedTab == .settings {
                HStack(spacing: 3) {
                    ForEach(SettingsTab.allCases) { tab in
                        let isSelected = appState.selectedSettingsTab == tab
                        Button {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                appState.selectedSettingsTab = tab
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: tab.iconName)
                                    .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                                Text(tab.title(loc: appState.loc))
                                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium, design: .rounded))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .foregroundColor(isSelected ? .primary : .secondary)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(isSelected ? Color.primary.opacity(0.12) : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(Color.primary.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .fixedSize(horizontal: true, vertical: false)
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                        .font(.system(size: 13))

                    TextField(
                        appState.loc.tr(appState.selectedTab == .videos ? .searchVideosPlaceholder : .searchPlaceholder),
                        text: $appState.searchQuery
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))

                    if !appState.searchQuery.isEmpty {
                        Button {
                            appState.searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.secondary)
                                .font(.system(size: 12))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.regularMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.primary.opacity(0.05), lineWidth: 1)
                )
                .frame(minWidth: 150, idealWidth: 190, maxWidth: 220)

                if supportsDisplayModeToggle {
                    Picker(appState.loc.language == .portuguese ? "Visualização" : "View", selection: $appState.displayMode) {
                        Image(systemName: "list.bullet")
                            .tag(DisplayMode.table)
                        Image(systemName: "square.grid.2x2")
                            .tag(DisplayMode.grid)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 68)
                }

                if appState.selectedTab == .allSongs || appState.selectedTab == .albums {
                    Button {
                        appState.openConvertModal()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 11, weight: .semibold))
                            Text(appState.loc.tr(.convertAudio))
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(MonoPodToolbarButtonStyle(isProminent: false))
                    .fixedSize()

                    Menu {
                        Button {
                            appState.isFolderSyncModalPresented = true
                        } label: {
                            Label(appState.loc.english("Smart Folder Sync…", portuguese: "Sincronizar Pasta (Diff)…"), systemImage: "folder.badge.gearshape")
                        }

                        Button {
                            appState.importM3UPlaylistFromMac()
                        } label: {
                            Label(appState.loc.english("Import M3U Playlist…", portuguese: "Importar Playlist M3U…"), systemImage: "text.badge.plus")
                        }

                        Divider()

                        Button {
                            let scope: ArtworkSearchScope = !appState.selectedTrackIDs.isEmpty ? .selectedOnly : .missingOnly
                            appState.openArtworkSearchModal(scope: scope, category: .music)
                        } label: {
                            Label(appState.loc.tr(.searchArtworkShort), systemImage: "sparkles.rectangle.stack")
                        }

                        Button {
                            appState.fetchMissingLyricsInBatch()
                        } label: {
                            Label(appState.loc.english("Fetch Missing Lyrics (LRCLIB)", portuguese: "Buscar Letras Ausentes (LRCLIB)"), systemImage: "quote.bubble")
                        }

                        Button {
                            if !appState.selectedTrackIDs.isEmpty {
                                let selected = appState.currentDisplayedTracks.filter { appState.selectedTrackIDs.contains($0.id) }
                                appState.openReverseSyncModal(for: selected)
                            } else {
                                appState.openReverseSyncModal(for: appState.currentDisplayedTracks)
                            }
                        } label: {
                            Label(appState.loc.tr(.reverseSync), systemImage: "arrow.down.to.line.compact")
                        }

                        Button {
                            appState.openDuplicateCleanerModal()
                        } label: {
                            Label(appState.loc.tr(.duplicateDetector), systemImage: "doc.on.doc")
                        }

                        Divider()

                        Button {
                            appState.isLibraryStatsModalPresented = true
                        } label: {
                            Label(appState.loc.english("Library Stats & Wrapped…", portuguese: "Estatísticas & Wrapped…"), systemImage: "chart.bar.xaxis")
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "ellipsis.circle")
                                .font(.system(size: 12, weight: .semibold))
                            Text(appState.loc.english("Tools", portuguese: "Ferramentas"))
                                .lineLimit(1)
                        }
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .foregroundStyle(.primary)
                        .glassEffect(.regular.interactive(), in: Capsule(style: .continuous))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }

                if appState.selectedTab == .podcasts {
                    Button {
                        appState.openAddPodcastModal()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .bold))
                            Text(appState.loc.tr(.addPodcast))
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(MonoPodToolbarButtonStyle(isProminent: true))
                    .fixedSize()
                } else if appState.selectedTab == .videos {
                    Button {
                        appState.openAddVideoModal()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .bold))
                            Text(appState.loc.tr(.addVideos))
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(MonoPodToolbarButtonStyle(isProminent: true))
                    .fixedSize()
                } else if appState.selectedTab == .audiobooks {
                    Button {
                        appState.isImportSheetPresented = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .bold))
                            Text(appState.loc.tr(.addAudiobooks))
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(MonoPodToolbarButtonStyle(isProminent: true))
                    .fixedSize()
                } else if appState.selectedTab == .playlists {
                    if let playlist = appState.selectedPlaylist {
                        Button {
                            appState.playlistToAddSongs = playlist
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "plus")
                                    .font(.system(size: 11, weight: .bold))
                                Text(playlist.isVideo ? (appState.loc.language == .portuguese ? "Adicionar Vídeos" : "Add Videos") : appState.loc.tr(.addSongs))
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(MonoPodToolbarButtonStyle(isProminent: true))
                        .fixedSize()
                    } else {
                        Menu {
                            Button {
                                appState.openNewPlaylistModal(isVideo: appState.selectedPlaylistTypeFilter == .videos)
                            } label: {
                                Label(appState.selectedPlaylistTypeFilter == .videos ? (appState.loc.language == .portuguese ? "Nova Playlist de Vídeo" : "New Video Playlist") : appState.loc.tr(.newPlaylist), systemImage: "music.note.list")
                            }
                            Button {
                                appState.openNewSmartPlaylistModal()
                            } label: {
                                Label(appState.loc.language == .portuguese ? "Nova Lista Inteligente" : "New Smart Playlist", systemImage: "sparkles")
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "plus")
                                    .font(.system(size: 11, weight: .bold))
                                Text(appState.selectedPlaylistTypeFilter == .videos ? (appState.loc.language == .portuguese ? "Nova Playlist de Vídeo" : "New Video Playlist") : appState.loc.tr(.newPlaylist))
                                    .lineLimit(1)
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 8, weight: .bold))
                            }
                            .font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .foregroundStyle(.white)
                            .glassEffect(.regular.tint(MonoPodTheme.accentColor).interactive(), in: Capsule(style: .continuous))
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
                    }
                } else {
                    Button {
                        appState.isImportSheetPresented = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .bold))
                            Text(appState.loc.tr(.addSongs))
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(MonoPodToolbarButtonStyle(isProminent: true))
                    .fixedSize()
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .frame(minHeight: 68)
        .background(.ultraThinMaterial, ignoresSafeAreaEdges: [])
    }


    @ViewBuilder
    private var tabContentView: some View {
        switch appState.selectedTab {
        case .allSongs:
            if appState.currentDisplayedTracks.isEmpty {
                emptySongsView
            } else if appState.displayMode == .table {
                songTableView
            } else {
                songGridView
            }
        case .artists:
            ArtistsView(appState: appState)
        case .albums:
            AlbumsView(appState: appState)
        case .audiobooks:
            AudiobooksView(appState: appState)
        case .playlists:
            PlaylistsView(appState: appState)
        case .podcasts:
            PodcastsView(appState: appState)
        case .videos:
            VideosView(appState: appState)
        case .settings:
            SettingsView(appState: appState)
        }
    }


    @ViewBuilder
    private var emptySongsView: some View {
        let loc = appState.loc
        let query = appState.searchQuery.trimmingCharacters(in: .whitespaces)
        if query.isEmpty {
            MonoPodEmptyState(
                systemImage: "music.note.list",
                title: loc.tr(.noSongsFound),
                message: loc.tr(.noSongsDetail)
            ) {
                Button {
                    appState.isImportSheetPresented = true
                } label: {
                    Label(loc.tr(.addSongs), systemImage: "plus")
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
            }
        } else {
            MonoPodEmptyState(
                systemImage: "magnifyingglass",
                title: loc.english("No Results", portuguese: "Nenhum Resultado"),
                message: loc.english("No songs match “\(query)”.", portuguese: "Nenhuma música corresponde a “\(query)”.")
            ) {
                Button(loc.english("Clear Search", portuguese: "Limpar Busca")) {
                    appState.searchQuery = ""
                }
                .buttonStyle(LiquidGlassButton(isProminent: false))
            }
        }
    }


    @ViewBuilder
    private var songTableView: some View {
        let tracks = appState.currentDisplayedTracks
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                let allVisibleSelected = !tracks.isEmpty && tracks.allSatisfy { appState.selectedTrackIDs.contains($0.id) }
                let someVisibleSelected = !allVisibleSelected && tracks.contains { appState.selectedTrackIDs.contains($0.id) }
                Button {
                    withAnimation(MonoPodTheme.Motion.quick) {
                        if allVisibleSelected || someVisibleSelected {
                            appState.clearTrackSelection()
                        } else {
                            appState.selectAllTracks()
                        }
                    }
                } label: {
                    Image(systemName: allVisibleSelected ? "checkmark.circle.fill" : (someVisibleSelected ? "minus.circle.fill" : "circle"))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle((allVisibleSelected || someVisibleSelected) ? MonoPodTheme.accentColor : .secondary.opacity(0.75))
                }
                .buttonStyle(.plain)
                .frame(width: 32, alignment: .trailing)
                .help(allVisibleSelected || someVisibleSelected
                    ? appState.loc.english("Deselect all", portuguese: "Desmarcar todas")
                    : appState.loc.english("Select all visible songs", portuguese: "Selecionar todas as músicas visíveis"))

                HStack(spacing: 0) {
                    Spacer().frame(width: 52)
                    sortableHeader(title: appState.loc.tr(.colTitle), field: .title, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                sortableHeader(title: appState.loc.tr(.colAlbum), field: .album, width: 180, alignment: .leading)

                sortableHeader(title: appState.loc.tr(.colFormat), field: .fileFormat, width: 130, alignment: .trailing)

                sortableHeader(title: appState.loc.tr(.colDuration), field: .duration, width: 64, alignment: .trailing)

                Spacer().frame(width: 28)
            }
            .font(.system(size: 12, weight: .medium, design: .default))
            .foregroundColor(.secondary)
            .padding(.horizontal, 34)
            .padding(.vertical, 10)
            .background(Color.primary.opacity(0.03))

            Divider()
                .opacity(0.5)

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(tracks.enumerated()), id: \.element.id) { idx, track in
                        TrackRowView(
                            track: track,
                            index: idx + 1,
                            mountPath: appState.detector.selectedDevice?.mountPath,
                            artworkCache: appState.artworkCache,
                            isSelected: appState.selectedTrackIDs.contains(track.id) || appState.selectedTrackID == track.id,
                            isCurrentTrack: appState.player.currentTrack?.id == track.id,
                            isPlaying: appState.player.isPlaying,
                            onSelect: {
                                let flags = NSEvent.modifierFlags
                                appState.selectTrack(
                                    track.id,
                                    toggle: flags.contains(.command),
                                    range: flags.contains(.shift),
                                    in: tracks
                                )
                            },
                            onEdit: {
                                appState.openEditModal(for: track)
                            },
                            onDelete: {
                                appState.confirmDeleteTrack(track: track)
                            },
                            onPlay: {
                                appState.playTrackPreview(track, inQueue: tracks)
                            }
                        )
                        .padding(.horizontal, 24)
                        .background(idx % 2 == 0 ? Color.clear : Color.primary.opacity(0.02))

                        Divider()
                            .opacity(0.3)
                    }
                }
            }
        }
    }


    @ViewBuilder
    private var songGridView: some View {
        let tracks = appState.currentDisplayedTracks
        let gridColumns = [
            GridItem(.adaptive(minimum: 180, maximum: 220), spacing: 24)
        ]

        ScrollView {
            LazyVGrid(columns: gridColumns, spacing: 32) {
                ForEach(tracks) { track in
                    TrackCardView(
                        track: track,
                        mountPath: appState.detector.selectedDevice?.mountPath,
                        artworkCache: appState.artworkCache,
                        isSelected: appState.selectedTrackIDs.contains(track.id) || appState.selectedTrackID == track.id,
                        isCurrentTrack: appState.player.currentTrack?.id == track.id,
                        isPlaying: appState.player.isPlaying,
                        onSelect: {
                            let flags = NSEvent.modifierFlags
                            appState.selectTrack(
                                track.id,
                                toggle: flags.contains(.command),
                                range: flags.contains(.shift),
                                in: tracks
                            )
                        },
                        onEdit: {
                            appState.openEditModal(for: track)
                        },
                        onDelete: {
                            appState.confirmDeleteTrack(track: track)
                        },
                        onPlay: {
                            appState.playTrackPreview(track, inQueue: tracks)
                        }
                    )
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 24)
        }
    }


    @ViewBuilder
    private func sortableHeader(
        title: String,
        field: TrackSortField,
        minWidth: CGFloat? = nil,
        width: CGFloat? = nil,
        alignment: Alignment = .leading
    ) -> some View {
        MonoPodSortableColumnHeader(
            title,
            isActive: appState.sortField == field,
            isAscending: appState.sortAscending,
            alignment: alignment
        ) {
            appState.toggleSort(by: field)
        }
        .frame(minWidth: minWidth, alignment: alignment)
        .frame(width: width, alignment: alignment)
    }


    private var headerTitle: String {
        if appState.selectedTab == .settings {
            return appState.loc.tr(.settingsTitle)
        }
        guard isConnected else { return appState.loc.tr(.songs) }

        if let playlist = appState.selectedPlaylist {
            return playlist.name
        }
        if let artist = appState.selectedArtist {
            return artist
        }
        if let album = appState.selectedAlbum {
            return album
        }

        switch appState.selectedTab {
        case .allSongs: return appState.loc.tr(.songs)
        case .artists: return appState.loc.tr(.artists)
        case .albums: return appState.loc.tr(.albums)
        case .audiobooks: return appState.loc.tr(.audiobooks)
        case .podcasts: return appState.selectedPodcastShow ?? appState.loc.tr(.podcasts)
        case .playlists: return appState.loc.tr(.playlists)
        case .videos: return appState.loc.tr(.videos)
        case .settings: return appState.loc.tr(.settingsTitle)
        }
    }

    private var headerSubtitle: String {
        if appState.selectedTab == .settings {
            return ""
        }
        guard isConnected else { return appState.loc.tr(.noDeviceConnected) }

        if appState.selectedPlaylist != nil || appState.selectedArtist != nil || appState.selectedAlbum != nil {
            let count = appState.currentDisplayedTracks.count
            return appState.loc.tr(.trackPlural(count))
        }

        switch appState.selectedTab {
        case .allSongs:
            let count = appState.currentDisplayedTracks.count
            return appState.loc.tr(.trackPlural(count))
        case .artists:
            let count = appState.artistsList.count
            return appState.loc.english(count == 1 ? "1 artist" : "\(count) artists", portuguese: count == 1 ? "1 artista" : "\(count) artistas")
        case .albums:
            let count = appState.albumsList.count
            return appState.loc.tr(.albumPlural(count))
        case .audiobooks:
            let count = appState.filteredAudiobooksList.count
            return appState.loc.english(count == 1 ? "1 audiobook" : "\(count) audiobooks", portuguese: count == 1 ? "1 livro" : "\(count) livros")
        case .podcasts:
            if let show = appState.podcastShows.first(where: { $0.name == appState.selectedPodcastShow }) {
                return "\(show.totalEpisodes) \(appState.loc.tr(.podcastEpisodes).lowercased())"
            }
            let showsCount = appState.podcastShows.count
            let epsCount = appState.allPodcastsList.count
            let showsStr = "\(showsCount) \(appState.loc.tr(.podcastShows).lowercased())"
            let epsStr = "\(epsCount) \(appState.loc.tr(.podcastEpisodes).lowercased())"
            return "\(showsStr) • \(epsStr)"
        case .playlists:
            let count = appState.playlistsList.count
            return appState.loc.english(count == 1 ? "1 playlist" : "\(count) playlists", portuguese: count == 1 ? "1 playlist" : "\(count) playlists")
        case .videos:
            let count = appState.filteredVideosList.count
            return appState.loc.english(count == 1 ? "1 video" : "\(count) videos", portuguese: count == 1 ? "1 vídeo" : "\(count) vídeos")
        case .settings:
            return ""
        }
    }

    @ViewBuilder
    private var selectionActionBar: some View {
        let isPT = appState.loc.language == .portuguese
        let visibleTracks = appState.currentDisplayedTracks
        let selectedCount = appState.selectedTrackIDs.count
        let allSelected = !visibleTracks.isEmpty && visibleTracks.allSatisfy { appState.selectedTrackIDs.contains($0.id) }

        HStack(spacing: 8) {
            // Single toggle pill: click to deselect all (when selected) or select all
            Button {
                withAnimation(MonoPodTheme.Motion.quick) {
                    appState.clearTrackSelection()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: allSelected ? "checkmark.circle.fill" : "minus.circle.fill")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(MonoPodTheme.accentColor)
                    Text(isPT ? "\(selectedCount) selecionada(s)" : "\(selectedCount) selected")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(MonoPodTheme.accentColor.opacity(0.14), in: Capsule(style: .continuous))
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(MonoPodTheme.accentColor.opacity(0.28), lineWidth: 0.75)
                )
            }
            .buttonStyle(.plain)
            .help(isPT ? "Clique para desmarcar seleção" : "Click to clear selection")

            if !allSelected && visibleTracks.count > selectedCount {
                Button {
                    withAnimation(MonoPodTheme.Motion.quick) {
                        appState.selectAllTracks()
                    }
                } label: {
                    Text(isPT ? "Selecionar todas (\(visibleTracks.count))" : "Select all (\(visibleTracks.count))")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(MonoPodTheme.accentColor)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .padding(.leading, 4)
            }

            Spacer(minLength: 8)

            selectionBarPillButton(
                title: isPT ? "Editar" : "Edit",
                systemImage: "pencil"
            ) {
                let selected = visibleTracks.filter { appState.selectedTrackIDs.contains($0.id) }
                if selected.count == 1, let first = selected.first {
                    appState.openEditModal(for: first)
                } else if !selected.isEmpty {
                    appState.openBatchEditModal(for: selected)
                }
            }

            selectionBarPillButton(
                title: isPT ? "Converter" : "Convert",
                systemImage: "arrow.triangle.2.circlepath"
            ) {
                appState.openConvertModal()
            }

            selectionBarPillButton(
                title: isPT ? "Exportar" : "Export",
                systemImage: "arrow.down.to.line.compact"
            ) {
                let selected = visibleTracks.filter { appState.selectedTrackIDs.contains($0.id) }
                appState.openReverseSyncModal(for: selected)
            }

            Button(role: .destructive) {
                appState.confirmDeleteSelectedTracks()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "trash")
                        .font(.system(size: 11, weight: .semibold))
                    Text(isPT ? "Apagar (\(selectedCount))" : "Delete (\(selectedCount))")
                        .font(.system(size: 11.5, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(Color(nsColor: .systemRed), in: Capsule(style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }

    @ViewBuilder
    private func selectionBarPillButton(title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .medium))
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(0.07), in: Capsule(style: .continuous))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        Task { @MainActor in
            let collected = await ImportFileCollector.fileURLs(from: providers)
            if !collected.isEmpty {
                appState.prepareImport(urls: collected)
            }
        }
        return true
    }
}
