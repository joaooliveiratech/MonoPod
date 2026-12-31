import SwiftUI

struct LibraryHeaderBar: View {
    @Bindable var appState: AppState
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if appState.selectedTab == .settings {
                Picker("", selection: $appState.selectedSettingsTab) {
                    ForEach(SettingsTab.allCases) { tab in
                        Text(tab.title(loc: appState.loc)).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            } else {
                searchField

                if supportsDisplayModeToggle {
                    displayModePicker
                }

                if appState.selectedTab == .allSongs || appState.selectedTab == .albums {
                    toolsMenu
                }

                primaryAction
            }
        }
        .padding(.horizontal, LibraryLayout.pagePadding)
        .frame(height: 68)
        .background(.ultraThinMaterial, ignoresSafeAreaEdges: [])
        .onChange(of: appState.searchFocusRequest) {
            isSearchFocused = true
        }
    }

    private var supportsDisplayModeToggle: Bool {
        switch appState.selectedTab {
        case .allSongs, .albums, .audiobooks, .videos, .playlists: true
        case .artists, .podcasts, .settings: false
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            TextField(
                appState.loc.tr(appState.selectedTab == .videos ? .searchVideosPlaceholder : .searchPlaceholder),
                text: $appState.searchQuery
            )
            .textFieldStyle(.plain)
            .font(.system(size: 12))
            .focused($isSearchFocused)

            if !appState.searchQuery.isEmpty {
                let clearTitle = appState.loc.english("Clear Search", portuguese: "Limpar Busca")
                Button {
                    appState.searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(clearTitle)
                .accessibilityLabel(clearTitle)
            }
        }
        .padding(.horizontal, 11)
        .frame(height: 28)
        .glassEffect(.regular, in: Capsule(style: .continuous))
        .frame(minWidth: 150, idealWidth: 190, maxWidth: 220)
    }

    private var displayModePicker: some View {
        Picker(appState.loc.english("View", portuguese: "Visualização"), selection: $appState.displayMode) {
            Image(systemName: "list.bullet")
                .accessibilityLabel(appState.loc.english("List", portuguese: "Lista"))
                .tag(DisplayMode.table)
            Image(systemName: "square.grid.2x2")
                .accessibilityLabel(appState.loc.english("Grid", portuguese: "Grade"))
                .tag(DisplayMode.grid)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }

    private var toolsMenu: some View {
        Menu {
            Button {
                appState.openConvertModal()
            } label: {
                Label(appState.loc.tr(.convertAudio), systemImage: "arrow.triangle.2.circlepath")
            }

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
            MonoPodToolbarMenuLabel(title: appState.loc.english("Tools", portuguese: "Ferramentas"), systemImage: "ellipsis.circle")
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    @ViewBuilder
    private var primaryAction: some View {
        let loc = appState.loc
        switch appState.selectedTab {
        case .podcasts:
            addButton(loc.tr(.addPodcast)) { appState.openAddPodcastModal() }
        case .videos:
            addButton(loc.tr(.addVideos)) { appState.openAddVideoModal() }
        case .audiobooks:
            addButton(loc.tr(.addAudiobooks)) { appState.isImportSheetPresented = true }
        case .playlists:
            if let playlist = appState.selectedPlaylist {
                addButton(playlist.addItemsTitle(loc: loc)) { appState.playlistToAddSongs = playlist }
            } else {
                newPlaylistMenu
            }
        case .allSongs, .artists, .albums, .settings:
            addButton(loc.tr(.addSongs)) { appState.isImportSheetPresented = true }
        }
    }

    private func addButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: "plus")
        }
        .buttonStyle(MonoPodToolbarButtonStyle(isProminent: true))
        .fixedSize()
    }

    private var newPlaylistMenu: some View {
        let loc = appState.loc
        let isVideo = appState.selectedPlaylistTypeFilter == .videos
        let title = isVideo ? loc.english("New Video Playlist", portuguese: "Nova Playlist de Vídeo") : loc.tr(.newPlaylist)
        return Menu {
            Button {
                appState.openNewPlaylistModal(isVideo: isVideo)
            } label: {
                Label(title, systemImage: isVideo ? "film.stack" : "music.note.list")
            }

            Button {
                appState.openNewSmartPlaylistModal()
            } label: {
                Label(loc.english("New Smart Playlist", portuguese: "Nova Lista Inteligente"), systemImage: "sparkles")
            }
        } label: {
            MonoPodToolbarMenuLabel(title: title, systemImage: "plus", isProminent: true)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private var isConnected: Bool {
        appState.detector.selectedDevice != nil
    }

    private var title: String {
        guard appState.selectedTab != .settings else { return appState.loc.tr(.settingsTitle) }
        guard isConnected else { return appState.loc.tr(.songs) }
        return appState.selectedPlaylist?.name
            ?? appState.selectedArtist
            ?? appState.selectedAlbum
            ?? appState.selectedPodcastShow
            ?? appState.selectedTab.title(loc: appState.loc)
    }

    private var subtitle: String {
        let loc = appState.loc
        if appState.selectedTab == .settings {
            return loc.english("Preferences & Maintenance", portuguese: "Preferências e Manutenção")
        }
        guard isConnected else { return loc.tr(.noDeviceConnected) }
        if let playlist = appState.selectedPlaylist {
            return playlist.countLabel(appState.currentDisplayedTracks.count, loc: loc)
        }
        if appState.selectedArtist != nil || appState.selectedAlbum != nil {
            return loc.tr(.trackPlural(appState.currentDisplayedTracks.count))
        }

        switch appState.selectedTab {
        case .allSongs:
            return loc.tr(.trackPlural(appState.currentDisplayedTracks.count))
        case .artists:
            return loc.count(appState.artistsList.count, english: ("artist", "artists"), portuguese: ("artista", "artistas"))
        case .albums:
            return loc.tr(.albumPlural(appState.albumsList.count))
        case .audiobooks:
            return loc.count(
                appState.filteredAudiobooksList.count,
                english: ("audiobook", "audiobooks"),
                portuguese: ("audiolivro", "audiolivros")
            )
        case .podcasts:
            return podcastSubtitle
        case .playlists:
            let isVideo = appState.selectedPlaylistTypeFilter == .videos
            return loc.count(
                appState.filteredPlaylists(videos: isVideo).count,
                english: ("playlist", "playlists"),
                portuguese: ("playlist", "playlists")
            )
        case .videos:
            return loc.videoCount(appState.filteredVideosList.count)
        case .settings:
            return ""
        }
    }

    private var podcastSubtitle: String {
        let loc = appState.loc
        let shows = appState.podcastShows
        let selectedShow = shows.first { $0.name == appState.selectedPodcastShow }
        let episodes = loc.count(
            selectedShow?.totalEpisodes ?? shows.reduce(0) { $0 + $1.totalEpisodes },
            english: ("episode", "episodes"),
            portuguese: ("episódio", "episódios")
        )
        guard selectedShow == nil else { return episodes }
        return "\(loc.count(shows.count, english: ("show", "shows"), portuguese: ("programa", "programas"))) · \(episodes)"
    }
}
