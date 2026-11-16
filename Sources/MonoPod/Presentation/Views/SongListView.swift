import SwiftUI
import UniformTypeIdentifiers

public struct SongListView: View {
    @ObservedObject var appState: AppState

    private var isConnected: Bool {
        appState.detector.selectedDevice != nil
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(headerTitle)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)

                    if appState.selectedTab == .settings {
                        Text("MonoPod v\(MonoPodVersion.appVersion) • \(appState.loc.english("Preferences & Maintenance", portuguese: "Preferências e Manutenção"))")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    } else if !headerSubtitle.isEmpty {
                        HStack(spacing: 8) {
                            Text(headerSubtitle)
                                .font(.system(size: 13, weight: .regular, design: .default))
                                .foregroundColor(.secondary)

                            if (appState.selectedTab == .allSongs || appState.selectedTab == .videos) && !appState.selectedTrackIDs.isEmpty {
                                Text("•")
                                    .foregroundColor(.secondary)

                                HStack(spacing: 4) {
                                    Text("\(appState.selectedTrackIDs.count) \(appState.loc.english("selected", portuguese: "selecionada(s)"))")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(MonoPodTheme.accentColor)

                                    Button {
                                        appState.clearTrackSelection()
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundColor(.secondary)
                                            .font(.system(size: 11))
                                    }
                                    .buttonStyle(.plain)
                                    .help(appState.loc.english("Clear selection", portuguese: "Limpar seleção"))
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(MonoPodTheme.accentColor.opacity(0.12))
                                .clipShape(Capsule())
                            }
                        }
                    }
                }

                Spacer()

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
                            .disabled(!isConnected)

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
                    .opacity(isConnected ? 1.0 : 0.5)

                    if appState.selectedTab != .settings {
                        Picker(appState.loc.language == .portuguese ? "Visualização" : "View", selection: $appState.displayMode) {
                            Image(systemName: "list.bullet")
                                .tag(DisplayMode.table)
                            Image(systemName: "square.grid.2x2")
                                .tag(DisplayMode.grid)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 68)
                        .opacity(isConnected ? 1.0 : 0.5)
                        .disabled(!isConnected)
                    }

                    if appState.selectedTab == .allSongs || appState.selectedTab == .albums {
                        Button {
                            let scope: ArtworkSearchScope = !appState.selectedTrackIDs.isEmpty ? .selectedOnly : .missingOnly
                            appState.openArtworkSearchModal(scope: scope, category: .music)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "sparkles.rectangle.stack")
                                    .font(.system(size: 11, weight: .semibold))
                                Text(appState.loc.tr(.searchArtworkShort))
                            }
                        }
                        .buttonStyle(MonoPodToolbarButtonStyle(isProminent: false))
                        .disabled(!isConnected)
                        .opacity(isConnected ? 1.0 : 0.5)
                        .help(appState.loc.tr(.searchArtworkModalSubtitle))
                    }

                    if appState.selectedTab == .allSongs {
                        Button {
                            appState.openConvertModal()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 11, weight: .semibold))
                                Text(appState.loc.tr(.convertAudio))
                            }
                        }
                        .buttonStyle(MonoPodToolbarButtonStyle(isProminent: false))
                        .disabled(!isConnected)
                        .opacity(isConnected ? 1.0 : 0.5)

                        Button {
                            if !appState.selectedTrackIDs.isEmpty {
                                let selected = appState.currentDisplayedTracks.filter { appState.selectedTrackIDs.contains($0.id) }
                                appState.openReverseSyncModal(for: selected)
                            } else {
                                appState.openReverseSyncModal(for: appState.currentDisplayedTracks)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.down.to.line.compact")
                                    .font(.system(size: 11, weight: .semibold))
                                Text(appState.loc.tr(.reverseSync))
                            }
                        }
                        .buttonStyle(MonoPodToolbarButtonStyle(isProminent: false))
                        .disabled(!isConnected)
                        .opacity(isConnected ? 1.0 : 0.5)
                        .help(appState.loc.tr(.reverseSyncSubtitle))

                        Button {
                            appState.openDuplicateCleanerModal()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 11, weight: .semibold))
                                Text(appState.loc.tr(.duplicateDetector))
                            }
                        }
                        .buttonStyle(MonoPodToolbarButtonStyle(isProminent: false))
                        .disabled(!isConnected)
                        .opacity(isConnected ? 1.0 : 0.5)
                        .help(appState.loc.tr(.scanDuplicatesTooltip))
                    }

                    if appState.selectedTab == .podcasts {
                        Button {
                            appState.openAddPodcastModal()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "plus")
                                    .font(.system(size: 11, weight: .bold))
                                Text(appState.loc.tr(.addPodcast))
                            }
                        }
                        .buttonStyle(MonoPodToolbarButtonStyle(isProminent: true))
                        .disabled(!isConnected)
                        .opacity(isConnected ? 1.0 : 0.5)
                    } else if appState.selectedTab == .videos {
                        Button {
                            appState.openAddVideoModal()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "plus")
                                    .font(.system(size: 11, weight: .bold))
                                Text(appState.loc.tr(.addVideos))
                            }
                        }
                        .buttonStyle(MonoPodToolbarButtonStyle(isProminent: true))
                        .disabled(!isConnected)
                        .opacity(isConnected ? 1.0 : 0.5)
                    } else if appState.selectedTab == .audiobooks {
                        Button {
                            appState.isImportSheetPresented = true
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "plus")
                                    .font(.system(size: 11, weight: .bold))
                                Text(appState.loc.tr(.addAudiobooks))
                            }
                        }
                        .buttonStyle(MonoPodToolbarButtonStyle(isProminent: true))
                        .disabled(!isConnected)
                        .opacity(isConnected ? 1.0 : 0.5)
                    } else if appState.selectedTab == .playlists {
                        if let playlist = appState.selectedPlaylist {
                            Button {
                                appState.playlistToAddSongs = playlist
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "plus")
                                        .font(.system(size: 11, weight: .bold))
                                    Text(playlist.isVideo ? (appState.loc.language == .portuguese ? "Adicionar Vídeos" : "Add Videos") : appState.loc.tr(.addSongs))
                                }
                            }
                            .buttonStyle(MonoPodToolbarButtonStyle(isProminent: true))
                            .disabled(!isConnected)
                            .opacity(isConnected ? 1.0 : 0.5)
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
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 8, weight: .bold))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(MonoPodTheme.accentColor)
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous))
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .disabled(!isConnected)
                            .opacity(isConnected ? 1.0 : 0.5)
                        }
                    } else {
                        Button {
                            appState.isImportSheetPresented = true
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "plus")
                                    .font(.system(size: 11, weight: .bold))
                                Text(appState.loc.tr(.addSongs))
                            }
                        }
                        .buttonStyle(MonoPodToolbarButtonStyle(isProminent: true))
                        .disabled(!isConnected)
                        .opacity(isConnected ? 1.0 : 0.5)
                    }
                }
            }

            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .background(.ultraThinMaterial)

            Divider()
                .opacity(0.5)

            if appState.selectedTab == .settings {
                SettingsView(appState: appState)
            } else if !isConnected {
                VStack(spacing: 16) {
                    Spacer()
                    Image(systemName: "cable.connector")
                        .font(.system(size: 48))
                        .foregroundColor(.secondary.opacity(0.8))
                    Text(appState.loc.tr(.noDeviceConnected))
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                    Text(appState.loc.tr(.connectIPodPrompt))
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.primary.opacity(0.02))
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
                        .animation(Animation.easeInOut(duration: 1.0).repeatForever(autoreverses: true), value: appState.isTargetedForDrop)
                }
            }
        )
        .onDrop(of: [UTType.fileURL.identifier], isTargeted: $appState.isTargetedForDrop) { providers in
            guard isConnected else { return false }
            return handleDrop(providers: providers)
        }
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
        VStack(spacing: 16) {
            Spacer()
            ZStack {
                Circle()
                    .fill(MonoPodTheme.accentColor.opacity(0.1))
                    .frame(width: 80, height: 80)

                Image(systemName: "music.note.list")
                    .font(.system(size: 36))
                    .foregroundColor(MonoPodTheme.accentColor)
            }

            Text(appState.searchQuery.isEmpty ? appState.loc.tr(.noSongsFound) : (appState.loc.language == .portuguese ? "Nenhum resultado encontrado" : "No results found"))
                .font(.system(size: 18, weight: .semibold, design: .rounded))

            Text(appState.loc.tr(.noSongsDetail))
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)

            Button {
                appState.isImportSheetPresented = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus.circle.fill")
                    Text(appState.loc.tr(.addSongs))
                        .font(.system(size: 14, weight: .medium))
                }
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
            .padding(.top, 16)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.primary.opacity(0.02))
    }


    @ViewBuilder
    private var songTableView: some View {
        let tracks = appState.currentDisplayedTracks
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                sortableHeader(title: appState.loc.tr(.colIndex), field: .trackNumber, width: 32, alignment: .trailing)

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
            .padding(.horizontal, 24)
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
                            onSelect: {
                                let isCmd = NSEvent.modifierFlags.contains(.command)
                                appState.selectTrack(track.id, toggle: isCmd)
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
                        onSelect: {
                            let isCmd = NSEvent.modifierFlags.contains(.command)
                            appState.selectTrack(track.id, toggle: isCmd)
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
        let isCurrent = appState.sortField == field
        Button {
            appState.toggleSort(by: field)
        } label: {
            HStack(spacing: 4) {
                if alignment == .trailing {
                    if isCurrent {
                        Image(systemName: appState.sortAscending ? "chevron.up" : "chevron.down")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(MonoPodTheme.accentColor)
                    }
                    Text(title)
                        .lineLimit(1)
                } else {
                    Text(title)
                        .lineLimit(1)
                    if isCurrent {
                        Image(systemName: appState.sortAscending ? "chevron.up" : "chevron.down")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(MonoPodTheme.accentColor)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundColor(isCurrent ? MonoPodTheme.accentColor : .secondary)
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
