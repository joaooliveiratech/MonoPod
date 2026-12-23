import SwiftUI

public struct SidebarView: View {
    @ObservedObject var appState: AppState

    public var body: some View {
        VStack(spacing: 12) {
            if let device = appState.detector.selectedDevice {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        iPodDeviceIllustrationView(size: .small, modelName: device.modelName)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(device.name)
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .lineLimit(1)

                            Text(device.modelName)
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        SidebarIconButton(
                            systemName: appState.isSyncing ? "arrow.triangle.2.circlepath.circle.fill" : "arrow.triangle.2.circlepath",
                            tooltip: appState.loc.tr(.syncTooltip),
                            isAccent: appState.isSyncing,
                            isRotating: appState.isSyncing,
                            disabled: appState.isSyncing || appState.isImporting,
                            action: {
                                appState.syncCurrentDevice()
                            }
                        )

                        SidebarIconButton(
                            systemName: "eject.circle.fill",
                            tooltip: appState.loc.tr(.ejectTooltip),
                            isAccent: false,
                            isRotating: false,
                            disabled: appState.isSyncing || appState.isImporting,
                            action: {
                                appState.requestEject(device: device)
                            }
                        )
                    }

                    DeviceStorageBar(device: device)
                        .contextMenu {
                            Button {
                                appState.openDiskHealthInspectorModal()
                            } label: {
                                Label(appState.loc.tr(.diskHealthInspectorTitle), systemImage: "heart.text.square")
                            }

                            Divider()

                            Button {
                                appState.openDuplicateCleanerModal()
                            } label: {
                                Label(appState.loc.tr(.duplicateDetectorTitle), systemImage: "doc.on.doc")
                            }
                        }

                    if let report = appState.diskDiagnosticReport {
                        Button {
                            appState.openDiskHealthInspectorModal()
                        } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(report.healthStatus.color)
                                    .frame(width: 7, height: 7)
                                Text(report.healthStatus.localizedTitle(isPortuguese: appState.loc.language == .portuguese))
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(.primary.opacity(0.85))
                                Spacer()
                                Text(report.storageTechnology == .flashMod ? "iFlash / SD" : "1.8\" HDD")
                                    .font(.system(size: 9, weight: .medium, design: .rounded))
                                    .foregroundColor(.secondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.primary.opacity(0.04))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
                .liquidGlassCard(cornerRadius: MonoPodTheme.cardRadius)
                .padding(.horizontal, 12)

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(appState.loc.tr(.library).uppercased())
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 16)

                            ForEach(visibleLibraryTabs) { tab in
                                sidebarItem(for: tab)
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(appState.loc.tr(.playlists).uppercased())
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .foregroundColor(.secondary)

                                Spacer()

                                Menu {
                                    Button {
                                        appState.openNewPlaylistModal(isVideo: false)
                                    } label: {
                                        Label(appState.loc.tr(.newPlaylist), systemImage: "music.note")
                                    }
                                    Button {
                                        appState.openNewSmartPlaylistModal()
                                    } label: {
                                        Label(appState.loc.language == .portuguese ? "Nova Lista Inteligente..." : "New Smart Playlist...", systemImage: "sparkles")
                                    }
                                    if let device = appState.detector.selectedDevice, device.hardwareProfile.supportsVideo {
                                        Button {
                                            appState.openNewVideoPlaylistModal()
                                        } label: {
                                            Label(appState.loc.language == .portuguese ? "Nova Playlist de Vídeo" : "New Video Playlist", systemImage: "film")
                                        }
                                    }
                                } label: {
                                    Image(systemName: "plus")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(.secondary)
                                }
                                .menuStyle(.borderlessButton)
                                .menuIndicator(.hidden)
                                .fixedSize()
                            }
                            .padding(.horizontal, 16)

                            allPlaylistsItem()

                            ForEach(appState.musicPlaylistsList) { playlist in
                                playlistItem(playlist: playlist)
                            }

                            if let device = appState.detector.selectedDevice, device.hardwareProfile.supportsVideo {
                                ForEach(appState.videoPlaylistsList) { playlist in
                                    playlistItem(playlist: playlist)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                disconnectedSidebarCard
                    .padding(.horizontal, 12)

                if appState.selectedTab == .settings {
                    Button {
                        appState.clearFilters()
                        appState.selectedTab = .allSongs
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "ipod")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                                .frame(width: 20)

                            Text(appState.loc.english("Connect iPod", portuguese: "Conectar iPod"))
                                .font(.system(size: 13, weight: .regular))
                                .foregroundColor(.primary)

                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 12)
                }

                Spacer(minLength: 0)
            }

            VStack(spacing: 8) {
                Divider().opacity(0.4)
                sidebarItem(for: .settings)
            }
            .padding(.horizontal, 12)

            HStack {
                Button {
                    appState.detector.scanVolumes()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11))
                        Text(appState.loc.tr(.refresh))
                            .font(.system(size: 11))
                    }
                }
                .buttonStyle(.plain)
                .foregroundColor(.secondary)

                Spacer()

                Text(MonoPodVersion.displayString)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.secondary.opacity(0.8))
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
        }
        .padding(.top, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var disconnectedSidebarCard: some View {
        let isPT = appState.loc.language == .portuguese
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                        .frame(width: 36, height: 36)

                    Image(systemName: "ipod")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(appState.loc.tr(.noDeviceConnected))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    HStack(spacing: 5) {
                        Circle()
                            .fill(Color.secondary.opacity(0.45))
                            .frame(width: 6, height: 6)
                        Text(isPT ? "Aguardando USB…" : "Waiting for USB…")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)
            }

            Button {
                let panel = NSOpenPanel()
                panel.canChooseDirectories = true
                panel.canChooseFiles = false
                panel.allowsMultipleSelection = false
                panel.prompt = appState.loc.tr(.browseFolder)
                if panel.runModal() == .OK, let url = panel.url {
                    appState.detector.selectCustomFolder(url: url)
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "folder")
                        .font(.system(size: 11, weight: .medium))
                    Text(appState.loc.tr(.browseFolder))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(MonoPodToolbarButtonStyle(isProminent: false))
        }
        .padding(14)
        .liquidGlassCard(cornerRadius: MonoPodTheme.cardRadius)
    }


    private var visibleLibraryTabs: [LibraryTab] {
        if let device = appState.detector.selectedDevice, device.hardwareProfile.supportsVideo {
            return [.allSongs, .artists, .albums, .audiobooks, .podcasts, .videos]
        }
        return [.allSongs, .artists, .albums, .audiobooks, .podcasts]
    }

    @ViewBuilder
    private func sidebarItem(for tab: LibraryTab) -> some View {
        let isSelected = appState.selectedTab == tab && appState.selectedPlaylist == nil

        Button {
            appState.clearFilters()
            appState.selectedTab = tab
        } label: {
            HStack(spacing: 10) {
                Image(systemName: tab.iconName)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(isSelected ? MonoPodTheme.accentColor : .secondary)
                    .frame(width: 20)

                Text(tab.title(loc: appState.loc))
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .foregroundColor(isSelected ? MonoPodTheme.accentColor : .primary)

                Spacer()

                if tab == .allSongs {
                    if appState.detector.isLoadingLibrary {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        let count = appState.libraryDomainStats.musicCount
                        if count > 0 {
                            Text("\(count)")
                                .font(.system(size: 12, weight: .regular, design: .rounded))
                                .foregroundColor(isSelected ? MonoPodTheme.accentColor : .secondary)
                        }
                    }
                } else if tab == .artists {
                    let count = appState.artistsList.count
                    if count > 0 {
                        Text("\(count)")
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .foregroundColor(isSelected ? MonoPodTheme.accentColor : .secondary)
                    }
                } else if tab == .albums {
                    let count = appState.albumsList.count
                    if count > 0 {
                        Text("\(count)")
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .foregroundColor(isSelected ? MonoPodTheme.accentColor : .secondary)
                    }
                } else if tab == .audiobooks {
                    let total = appState.libraryDomainStats.audiobookCount
                    if total > 0 {
                        Text("\(total)")
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .foregroundColor(isSelected ? MonoPodTheme.accentColor : .secondary)
                    }
                } else if tab == .podcasts {
                    let unplayed = appState.libraryDomainStats.unplayedPodcastCount
                    let total = appState.libraryDomainStats.podcastCount
                    if unplayed > 0 {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(Color.blue)
                                .frame(width: 7, height: 7)
                            Text("\(unplayed)")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundColor(isSelected ? MonoPodTheme.accentColor : .secondary)
                        }
                    } else if total > 0 {
                        Text("\(total)")
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .foregroundColor(isSelected ? MonoPodTheme.accentColor : .secondary)
                    }
                } else if tab == .videos {
                    let count = appState.libraryDomainStats.videoCount
                    if count > 0 {
                        Text("\(count)")
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .foregroundColor(isSelected ? MonoPodTheme.accentColor : .secondary)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? MonoPodTheme.accentColor.opacity(0.16) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func allPlaylistsItem() -> some View {
        let isSelected = appState.selectedTab == .playlists && appState.selectedPlaylist == nil

        Button {
            appState.clearFilters()
            appState.selectedPlaylist = nil
            appState.selectedTab = .playlists
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(isSelected ? MonoPodTheme.accentColor : .secondary)
                    .frame(width: 20)

                Text(appState.loc.tr(.allPlaylists))
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .foregroundColor(isSelected ? MonoPodTheme.accentColor : .primary)

                Spacer()

                let count = appState.musicPlaylistsList.count + (appState.detector.selectedDevice?.hardwareProfile.supportsVideo == true ? appState.videoPlaylistsList.count : 0)
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 12, weight: .regular, design: .rounded))
                        .foregroundColor(isSelected ? MonoPodTheme.accentColor : .secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? MonoPodTheme.accentColor.opacity(0.16) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func playlistItem(playlist: iPodPlaylist) -> some View {
        let isSelected = appState.selectedTab == .playlists && appState.selectedPlaylist?.id == playlist.id

        Button {
            appState.selectedPlaylistTypeFilter = playlist.isVideo ? .videos : .music
            appState.selectedTab = .playlists
            appState.selectedPlaylist = playlist
        } label: {
            HStack(spacing: 10) {
                Image(systemName: playlist.isVideo ? "film" : (playlist.isSmart ? "sparkles" : "music.note"))
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(isSelected ? MonoPodTheme.accentColor : (playlist.isSmart ? MonoPodTheme.accentColor.opacity(0.8) : .secondary))
                    .frame(width: 20)

                Text(playlist.name)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .foregroundColor(isSelected ? MonoPodTheme.accentColor : .primary)
                    .lineLimit(1)

                Spacer()

                if playlist.isVideo {
                    MonoPodBadge(
                        appState.loc.english("VIDEO", portuguese: "VÍDEO"),
                        tint: isSelected ? MonoPodTheme.accentColor : .secondary
                    )
                } else if playlist.isSmart {
                    MonoPodBadge(
                        appState.loc.english("SMART", portuguese: "INTELIGENTE"),
                        tint: isSelected ? MonoPodTheme.accentColor : MonoPodTheme.accentColor.opacity(0.85)
                    )
                } else {
                    MonoPodBadge(
                        appState.loc.english("MUSIC", portuguese: "MÚSICA"),
                        tint: isSelected ? MonoPodTheme.accentColor : .secondary.opacity(0.8)
                    )
                }

                Text("\(playlist.trackIDs.count)")
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .foregroundColor(isSelected ? MonoPodTheme.accentColor : .secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? MonoPodTheme.accentColor.opacity(0.16) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                appState.playlistToAddSongs = playlist
            } label: {
                Label(playlist.isVideo ? (appState.loc.language == .portuguese ? "Adicionar Vídeos" : "Add Videos") : appState.loc.tr(.addSongsToPlaylist), systemImage: "plus")
            }

            Button {
                appState.playlistToEdit = playlist
            } label: {
                Label(appState.loc.tr(.editPlaylist), systemImage: "pencil")
            }

            Button {
                appState.exportPlaylistToM3U(playlist: playlist)
            } label: {
                Label(appState.loc.english("Export as M3U8…", portuguese: "Exportar como M3U8…"), systemImage: "square.and.arrow.up")
            }

            Divider()

            Button(role: .destructive) {
                appState.confirmDeletePlaylist(playlist: playlist)
            } label: {
                Label(appState.loc.tr(.deletePlaylist), systemImage: "trash")
            }
        }
    }
}

private struct SidebarIconButton: View {
    let systemName: String
    let tooltip: String
    var isAccent: Bool = false
    var isRotating: Bool = false
    var disabled: Bool = false
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Group {
                if isRotating {
                    Image(systemName: systemName)
                        .font(.system(size: 15))
                        .modifier(SidebarSpinAnimation())
                } else {
                    Image(systemName: systemName)
                        .font(.system(size: 15))
                }
            }
            .foregroundColor(
                disabled
                    ? Color.secondary.opacity(0.3)
                    : (isAccent ? MonoPodTheme.accentColor : (isHovered ? .primary : .secondary))
            )
            .frame(width: 26, height: 26)
            .background(
                Circle()
                    .fill(isHovered && !disabled ? Color.primary.opacity(0.08) : Color.clear)
            )
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(tooltip)
        .onHover { isHovered = $0 }
    }
}

private struct SidebarSpinAnimation: ViewModifier {
    @State private var angle: Double = 0

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(angle))
            .onAppear {
                withAnimation(.linear(duration: 0.8).repeatForever(autoreverses: false)) {
                    angle = 360
                }
            }
    }
}
