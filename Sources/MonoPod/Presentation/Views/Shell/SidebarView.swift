import SwiftUI

public struct SidebarView: View {
    @Bindable var appState: AppState

    public var body: some View {
        VStack(spacing: 12) {
            if let device = appState.detector.selectedDevice {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        iPodDeviceIllustrationView(size: .small, modelName: device.modelName)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(device.name)
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .lineLimit(1)

                            Text(device.modelName)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .layoutPriority(1)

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
                                    .foregroundStyle(.primary.opacity(0.85))
                                Spacer()
                                Text(report.storageTechnology == .flashMod ? "iFlash / SD" : "1.8\" HDD")
                                    .font(.system(size: 9, weight: .medium, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.primary.opacity(0.04))
                            .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.badgeRadius, style: .continuous))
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
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 16)

                            ForEach(visibleLibraryTabs) { tab in
                                sidebarItem(for: tab)
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(appState.loc.tr(.playlists).uppercased())
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.secondary)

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
                                        Label(appState.loc.english("New Smart Playlist...", portuguese: "Nova Lista Inteligente..."), systemImage: "sparkles")
                                    }
                                    if let device = appState.detector.selectedDevice, device.hardwareProfile.supportsVideo {
                                        Button {
                                            appState.openNewVideoPlaylistModal()
                                        } label: {
                                            Label(appState.loc.english("New Video Playlist", portuguese: "Nova Playlist de Vídeo"), systemImage: "film")
                                        }
                                    }
                                } label: {
                                    Image(systemName: "plus")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(.secondary)
                                }
                                .menuStyle(.borderlessButton)
                                .menuIndicator(.hidden)
                                .fixedSize()
                            }
                            .padding(.horizontal, 16)

                            allPlaylistsItem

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
                    SidebarRow(
                        title: appState.loc.english("Connect iPod", portuguese: "Conectar iPod"),
                        systemImage: "ipod",
                        isSelected: false
                    ) {
                        appState.clearFilters()
                        appState.selectedTab = .allSongs
                    }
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
                .foregroundStyle(.secondary)

                Spacer()

                Text(MonoPodVersion.displayString)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary.opacity(0.8))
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
                    RoundedRectangle(cornerRadius: MonoPodTheme.groupRadius, style: .continuous)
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

    private func sidebarItem(for tab: LibraryTab) -> some View {
        SidebarRow(
            title: tab.title(loc: appState.loc),
            systemImage: tab.iconName,
            count: count(for: tab),
            showsUnplayedDot: tab == .podcasts && appState.libraryDomainStats.unplayedPodcastCount > 0,
            isLoading: tab == .allSongs && appState.detector.isLoadingLibrary,
            isSelected: appState.selectedTab == tab && appState.selectedPlaylist == nil
        ) {
            appState.clearFilters()
            appState.selectedTab = tab
        }
    }

    private func count(for tab: LibraryTab) -> Int {
        let stats = appState.libraryDomainStats
        switch tab {
        case .allSongs: return stats.musicCount
        case .artists: return appState.artistsList.count
        case .albums: return appState.albumsList.count
        case .audiobooks: return stats.audiobookCount
        case .podcasts: return stats.unplayedPodcastCount > 0 ? stats.unplayedPodcastCount : stats.podcastCount
        case .videos: return stats.videoCount
        case .playlists, .settings: return 0
        }
    }

    private var allPlaylistsItem: some View {
        let supportsVideo = appState.detector.selectedDevice?.hardwareProfile.supportsVideo == true
        return SidebarRow(
            title: appState.loc.tr(.allPlaylists),
            systemImage: "square.grid.2x2",
            count: appState.musicPlaylistsList.count + (supportsVideo ? appState.videoPlaylistsList.count : 0),
            isSelected: appState.selectedTab == .playlists && appState.selectedPlaylist == nil
        ) {
            appState.clearFilters()
            appState.selectedTab = .playlists
        }
    }

    private func playlistItem(playlist: iPodPlaylist) -> some View {
        SidebarRow(
            title: playlist.name,
            systemImage: playlist.symbolName,
            count: playlist.trackIDs.count,
            isSelected: appState.selectedTab == .playlists && appState.selectedPlaylist?.id == playlist.id
        ) {
            appState.clearFilters()
            appState.selectedPlaylistTypeFilter = playlist.isVideo ? .videos : .music
            appState.selectedTab = .playlists
            appState.selectedPlaylist = playlist
        }
        .contextMenu { PlaylistMenuItems(playlist: playlist, appState: appState) }
    }
}

private struct SidebarRow: View {
    let title: String
    let systemImage: String
    var count = 0
    var showsUnplayedDot = false
    var isLoading = false
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isSelected ? MonoPodTheme.accentColor : Color.secondary)
                    .frame(width: 20)

                Text(title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? MonoPodTheme.accentColor : Color.primary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                } else if count > 0 {
                    if showsUnplayedDot {
                        Circle()
                            .fill(MonoPodTheme.secondaryAccent)
                            .frame(width: 7, height: 7)
                    }
                    Text("\(count)")
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(isSelected ? MonoPodTheme.accentColor : Color.secondary)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous)
                    .fill(isSelected ? MonoPodTheme.accentColor.opacity(0.14) : (isHovered ? Color.primary.opacity(0.05) : Color.clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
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
            .foregroundStyle(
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
