import SwiftUI
import UniformTypeIdentifiers

public struct SongListView: View {
    @Bindable var appState: AppState

    private var isConnected: Bool {
        appState.detector.selectedDevice != nil
    }

    public var body: some View {
        VStack(spacing: 0) {
            if isConnected || appState.selectedTab == .settings {
                LibraryHeaderBar(appState: appState)

                Divider()
                    .opacity(0.5)
            }

            if isConnected && !appState.selectedTrackIDs.isEmpty && appState.selectedTab != .settings {
                LibrarySelectionBar(appState: appState)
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
                        Text(appState.loc.english("Loading iPod library...", portuguese: "Carregando biblioteca do iPod..."))
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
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
                                    .foregroundStyle(MonoPodTheme.accentColor)
                                Text(appState.loc.english("Drop to import into iPod", portuguese: "Solte para importar no iPod"))
                                    .font(.system(size: 20, weight: .bold, design: .rounded))
                                    .foregroundStyle(.primary)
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
    private var tabContentView: some View {
        switch appState.selectedTab {
        case .allSongs:
            SongsView(appState: appState)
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
