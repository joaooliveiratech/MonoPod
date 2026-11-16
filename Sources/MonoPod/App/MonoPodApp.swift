import SwiftUI

@main
struct MonoPodApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState.shared

    var body: some Scene {
        WindowGroup {
            MainContentView(appState: appState)
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button(appState.loc.tr(.menuSettings)) {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        appState.selectedTab = .settings
                    }
                }
                .keyboardShortcut(",", modifiers: .command)
            }

            CommandGroup(replacing: .newItem) {
                Button(appState.loc.tr(.menuNewPlaylist)) {
                    appState.openNewPlaylistModal(isVideo: false)
                }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(appState.detector.selectedDevice == nil)

                Button(appState.loc.language == .portuguese ? "Nova Playlist Inteligente..." : "New Smart Playlist...") {
                    appState.openNewSmartPlaylistModal()
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(appState.detector.selectedDevice == nil)

                if let dev = appState.detector.selectedDevice, dev.hardwareProfile.supportsVideo {
                    Button(appState.loc.language == .portuguese ? "Nova Playlist de Vídeo..." : "New Video Playlist...") {
                        appState.openNewVideoPlaylistModal()
                    }
                    .keyboardShortcut("n", modifiers: [.command, .option])
                }

                Button(appState.loc.tr(.menuImportSongs)) {
                    appState.isImportSheetPresented = true
                }
                .keyboardShortcut("o", modifiers: .command)
                .disabled(appState.detector.selectedDevice == nil)

                Divider()

                Button(appState.loc.tr(.menuConvertAudio)) {
                    appState.isConvertModalPresented = true
                }
                .keyboardShortcut("c", modifiers: [.command, .option])
                .disabled(appState.detector.selectedDevice == nil)

                Button(appState.loc.tr(.menuReverseSync)) {
                    appState.isReverseSyncModalPresented = true
                }
                .keyboardShortcut("e", modifiers: [.command, .option])
                .disabled(appState.detector.selectedDevice == nil)

                Button(appState.loc.tr(.menuFindDuplicates)) {
                    appState.openDuplicateCleanerModal()
                }
                .keyboardShortcut("d", modifiers: [.command, .option])
                .disabled(appState.detector.selectedDevice == nil)

                Button(appState.loc.tr(.menuDiskHealth)) {
                    appState.openDiskHealthInspectorModal()
                }
                .keyboardShortcut("s", modifiers: [.command, .option])
                .disabled(appState.detector.selectedDevice == nil)
            }

            CommandGroup(after: .pasteboard) {
                Divider()

                Button(appState.loc.language == .portuguese ? "Selecionar Tudo" : "Select All") {
                    appState.selectAllTracks()
                }
                .keyboardShortcut("a", modifiers: .command)
                .disabled(appState.detector.selectedDevice == nil)

                Button(appState.loc.language == .portuguese ? "Desmarcar Seleção" : "Deselect All") {
                    appState.clearTrackSelection()
                }
                .keyboardShortcut("a", modifiers: [.command, .shift])
                .disabled(appState.selectedTrackIDs.isEmpty)

                Button(appState.loc.tr(.menuGetInfo)) {
                    if appState.selectedTrackIDs.count > 1 {
                        appState.openBatchEditModal()
                    } else if let trackID = appState.selectedTrackID ?? appState.selectedTrackIDs.first,
                       let track = appState.allTracksList.first(where: { $0.id == trackID }) {
                        appState.openEditModal(for: track)
                    }
                }
                .keyboardShortcut("i", modifiers: .command)
                .disabled(appState.selectedTrackID == nil && appState.selectedTrackIDs.isEmpty)
            }

            CommandMenu(appState.loc.tr(.menuView)) {
                Button(appState.loc.tr(.menuShowAsList)) {
                    appState.displayMode = .table
                }
                .keyboardShortcut("1", modifiers: .command)

                Button(appState.loc.tr(.menuShowAsGrid)) {
                    appState.displayMode = .grid
                }
                .keyboardShortcut("2", modifiers: .command)

                Divider()

                Button(appState.loc.tr(.songs)) {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        appState.clearFilters()
                        appState.selectedTab = .allSongs
                    }
                }
                .keyboardShortcut("1", modifiers: [.command, .option])

                Button(appState.loc.tr(.artists)) {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        appState.clearFilters()
                        appState.selectedTab = .artists
                    }
                }
                .keyboardShortcut("2", modifiers: [.command, .option])

                Button(appState.loc.tr(.albums)) {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        appState.clearFilters()
                        appState.selectedTab = .albums
                    }
                }
                .keyboardShortcut("3", modifiers: [.command, .option])

                Button(appState.loc.tr(.audiobooks)) {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        appState.clearFilters()
                        appState.selectedTab = .audiobooks
                    }
                }
                .keyboardShortcut("4", modifiers: [.command, .option])

                Button(appState.loc.tr(.podcasts)) {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        appState.clearFilters()
                        appState.selectedTab = .podcasts
                    }
                }
                .keyboardShortcut("5", modifiers: [.command, .option])

                if let dev = appState.detector.selectedDevice, dev.hardwareProfile.supportsVideo {
                    Button(appState.loc.tr(.videos)) {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            appState.clearFilters()
                            appState.selectedTab = .videos
                        }
                    }
                    .keyboardShortcut("6", modifiers: [.command, .option])
                }

                Divider()

                Button(appState.loc.tr(.menuSearch)) {
                    // Quick focus search
                    appState.searchQuery = ""
                }
                .keyboardShortcut("f", modifiers: .command)

                Button(appState.loc.tr(.menuRefresh)) {
                    appState.detector.scanVolumes()
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(appState.detector.selectedDevice == nil)
            }

            CommandMenu(appState.loc.tr(.menuControls)) {
                Button(appState.loc.tr(.menuPlayPause)) {
                    appState.player.togglePlayPause()
                }
                .keyboardShortcut(.space, modifiers: [])
                .disabled(!appState.player.isVisible)

                Button(appState.loc.tr(.menuNextTrack)) {
                    appState.player.nextTrack()
                }
                .keyboardShortcut("]", modifiers: .command)
                .disabled(!appState.player.isVisible)

                Button(appState.loc.tr(.menuPreviousTrack)) {
                    appState.player.previousTrack()
                }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(!appState.player.isVisible)

                Divider()

                Button(appState.loc.tr(.menuSyncNow)) {
                    appState.syncCurrentDevice()
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(appState.detector.selectedDevice == nil || appState.isSyncing)

                Button(appState.loc.tr(.menuSearchArtwork)) {
                    appState.openArtworkSearchModal(scope: .missingOnly)
                }
                .keyboardShortcut("h", modifiers: [.command, .option])
                .disabled(appState.detector.selectedDevice == nil)

                Divider()

                Button(appState.loc.tr(.menuEject)) {
                    if let dev = appState.detector.selectedDevice {
                        appState.requestEject(device: dev)
                    }
                }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(appState.detector.selectedDevice == nil || appState.isSyncing)
            }
        }
    }
}

struct MonoPodMenuBarCompanionView: View {
    @ObservedObject var appState: AppState

    private var isPortuguese: Bool { appState.loc.language == .portuguese }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let device = appState.detector.selectedDevice {
                HStack(spacing: 10) {
                    iPodDeviceIllustrationView(size: .small, modelName: device.modelName)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(device.name)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .lineLimit(1)
                        Text("\(device.modelName) • \(device.formattedFreeSpace) \(isPortuguese ? "livres" : "free")")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text("\(device.library?.tracks.count ?? 0)")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(MonoPodTheme.accentColor.opacity(0.15))
                        .foregroundStyle(MonoPodTheme.accentColor)
                        .clipShape(Capsule())
                }

                DeviceStorageBar(device: device)

                if let task = appState.activeBackgroundTask {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(task.title)
                                .font(.system(size: 11, weight: .medium))
                                .lineLimit(1)
                            Spacer()
                            Text(min(1.0, max(0.0, task.progress)), format: .percent.precision(.fractionLength(0)))
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        ProgressView(value: min(1.0, max(0.0, task.progress)))
                            .progressViewStyle(.linear)
                            .tint(MonoPodTheme.accentColor)
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.quinary))
                }

                if appState.player.isVisible, let track = appState.player.currentTrack {
                    HStack(spacing: 8) {
                        Button {
                            appState.player.togglePlayPause()
                        } label: {
                            Image(systemName: appState.player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(MonoPodTheme.accentColor)
                        }
                        .buttonStyle(.plain)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(track.title)
                                .font(.system(size: 11, weight: .semibold))
                                .lineLimit(1)
                            Text(track.artist)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Button {
                            appState.player.nextTrack()
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 11))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.quinary))
                }

                Divider()

                HStack(spacing: 8) {
                    Button {
                        appState.syncCurrentDevice()
                    } label: {
                        Label(appState.loc.tr(.menuSyncNow), systemImage: "arrow.triangle.2.circlepath")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LiquidGlassButton())
                    .disabled(appState.isSyncing)

                    Button {
                        appState.requestEject(device: device)
                    } label: {
                        Label(appState.loc.tr(.menuEject), systemImage: "eject.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LiquidGlassButton(isDestructive: true))
                    .disabled(appState.isSyncing)
                }
            } else {
                HStack(spacing: 10) {
                    Image(systemName: "ipod")
                        .font(.system(size: 22))
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(appState.loc.tr(.noDeviceConnected))
                            .font(.system(size: 12, weight: .semibold))
                        Text(appState.loc.tr(.connectIPodPrompt))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                .padding(.vertical, 6)
            }

            Divider()

            HStack {
                Button(isPortuguese ? "Abrir MonoPod" : "Open MonoPod") {
                    NSApp.activate(ignoringOtherApps: true)
                    for window in NSApp.windows where window.canBecomeMain {
                        window.makeKeyAndOrderFront(nil)
                    }
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))

                Spacer()

                Button(isPortuguese ? "Sair" : "Quit") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(LiquidGlassButton())
            }
        }
        .padding(14)
        .frame(width: 300)
    }
}
