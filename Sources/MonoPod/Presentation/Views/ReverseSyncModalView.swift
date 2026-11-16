import SwiftUI
import AppKit

public struct ReverseSyncModalView: View {
    @ObservedObject var appState: AppState

    @State private var destinationFolder: URL
    @State private var destinationMode: ReverseSyncDestinationMode = .folderAndAppleMusic
    @State private var folderFormat: ReverseSyncFolderFormat = .artistAlbum
    @State private var createAppleMusicPlaylist: Bool = true
    @State private var appleMusicPlaylistName: String = ""
    @State private var embedArtworkAndLyrics: Bool = true

    public init(appState: AppState) {
        self.appState = appState
        let defaultMusicDir = FileManager.default.urls(for: .musicDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory())
        let defaultExportDir = defaultMusicDir.appendingPathComponent("MonoPod Export", isDirectory: true)
        _destinationFolder = State(initialValue: defaultExportDir)
    }

    public var body: some View {
        MonoPodSheet(
            title: appState.loc.tr(.reverseSyncTitle),
            subtitle: appState.reverseSyncScope?.title ?? appState.loc.tr(.reverseSyncSubtitle),
            systemImage: "arrow.down.to.line.compact",
            size: .large,
            scrolls: true
        ) {
            if let result = appState.reverseSyncResult {
                completedView(result: result)
            } else if appState.isReverseSyncing {
                progressView
            } else {
                configurationForm
            }
        } footer: {
            if appState.reverseSyncResult != nil {
                Spacer()
                Button(appState.loc.tr(.done)) {
                    appState.closeReverseSyncModal()
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
                .keyboardShortcut(.defaultAction)
            } else if appState.isReverseSyncing {
                Button(appState.loc.tr(.cancel)) {
                    appState.cancelReverseSync()
                }
                .buttonStyle(LiquidGlassButton(isDestructive: true))

                Spacer()

                Button(appState.loc.tr(.runInBackground)) {
                    appState.closeReverseSyncModal()
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
                .keyboardShortcut(.defaultAction)
            } else {
                Button(appState.loc.tr(.cancel)) {
                    appState.closeReverseSyncModal()
                }
                .buttonStyle(LiquidGlassButton())
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button {
                    startExport()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.to.line.compact")
                        Text(appState.loc.tr(.startExport))
                    }
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
                .keyboardShortcut(.defaultAction)
            }
        }
        .onAppear {
            if let scope = appState.reverseSyncScope {
                if let suggested = scope.suggestedPlaylistName {
                    appleMusicPlaylistName = suggested
                    createAppleMusicPlaylist = true
                } else {
                    createAppleMusicPlaylist = false
                }
            }
        }
    }

    @ViewBuilder
    private var configurationForm: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                MonoPodFieldLabel(appState.loc.tr(.destinationMode))

                Picker("", selection: $destinationMode) {
                    ForEach(ReverseSyncDestinationMode.allCases) { mode in
                        Text(mode.localizedLabel(isPortuguese: appState.loc.language == .portuguese)).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 6) {
                MonoPodFieldLabel(appState.loc.tr(.destinationFolder))

                HStack(spacing: 8) {
                    Text(destinationFolder.path)
                        .font(.system(size: 11))
                        .monospaced()
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.primary.opacity(0.04))
                        .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous)
                                .stroke(MonoPodTheme.subtleBorder, lineWidth: 0.5)
                        )

                    Button {
                        pickDestinationFolder()
                    } label: {
                        Text(appState.loc.tr(.chooseFolder))
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(LiquidGlassButton(isProminent: false))
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                MonoPodFieldLabel(appState.loc.tr(.folderStructure))

                Picker("", selection: $folderFormat) {
                    ForEach(ReverseSyncFolderFormat.allCases) { fmt in
                        Text(fmt.localizedLabel(isPortuguese: appState.loc.language == .portuguese)).tag(fmt)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()

                if let sampleTrack = appState.reverseSyncScope?.tracks.first {
                    let prefix = appState.loc.language == .portuguese ? "Exemplo" : "Example"
                    Text("\(prefix): \(folderFormat.previewPath(for: sampleTrack))")
                        .font(.system(size: 11))
                        .monospaced()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            if destinationMode == .folderAndAppleMusic {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(isOn: $createAppleMusicPlaylist) {
                        Text(appState.loc.tr(.createAppleMusicPlaylistToggle))
                            .font(.system(size: 13, weight: .medium))
                    }
                    .toggleStyle(.checkbox)

                    if createAppleMusicPlaylist {
                        HStack(spacing: 10) {
                            Text(appState.loc.tr(.appleMusicPlaylistName) + ":")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.secondary)

                            TextField("Playlist", text: $appleMusicPlaylistName)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12))
                        }
                        .padding(.leading, 20)
                    }
                }
            }

            Toggle(isOn: $embedArtworkAndLyrics) {
                Text(appState.loc.tr(.embedArtworkLyricsToggle))
                    .font(.system(size: 13, weight: .medium))
            }
            .toggleStyle(.checkbox)

            if let err = appState.reverseSyncError {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color(nsColor: .systemRed))
                    Text(err)
                        .font(.system(size: 12))
                        .foregroundStyle(Color(nsColor: .systemRed))
                }
            }
        }
    }

    @ViewBuilder
    private var progressView: some View {
        VStack(spacing: 16) {
            ProgressView(value: appState.reverseSyncProgress)
                .progressViewStyle(.linear)
                .tint(MonoPodTheme.accentColor)

            VStack(spacing: 4) {
                Text(appState.reverseSyncStatusText)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)

                Text("\(Int(appState.reverseSyncProgress * 100))%")
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 24)
    }

    @ViewBuilder
    private func completedView(result: ReverseSyncResult) -> some View {
        VStack(spacing: 16) {
            Image(systemName: result.failedCount == 0 ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 44))
                .foregroundStyle(result.failedCount == 0 ? Color(nsColor: .systemGreen) : Color(nsColor: .systemOrange))

            Text(appState.loc.tr(.exportSuccessTitle))
                .font(.system(size: 17, weight: .bold))

            VStack(spacing: 6) {
                Text(appState.loc.tr(.exportSuccessMessage(result.successfullyExported, result.destinationFolder.path)))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                if result.importedToAppleMusic > 0 {
                    Text(appState.loc.tr(.exportSuccessAppleMusic(result.importedToAppleMusic)))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(MonoPodTheme.accentColor)
                }
            }

            HStack(spacing: 12) {
                Button {
                    NSWorkspace.shared.selectFile(result.exportedFiles.first?.path, inFileViewerRootedAtPath: result.destinationFolder.path)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "folder")
                        Text(appState.loc.tr(.showInFinder))
                    }
                }
                .buttonStyle(LiquidGlassButton(isProminent: false))

                if result.importedToAppleMusic > 0 {
                    Button {
                        if let musicAppURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Music") {
                            NSWorkspace.shared.openApplication(at: musicAppURL, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "music.note")
                            Text(appState.loc.tr(.openAppleMusic))
                        }
                    }
                    .buttonStyle(LiquidGlassButton(isProminent: false))
                }
            }
            .padding(.top, 8)
        }
        .padding(.vertical, 16)
    }

    private func pickDestinationFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = appState.loc.language == .portuguese ? "Selecionar Pasta" : "Select Folder"
        panel.directoryURL = destinationFolder

        if panel.runModal() == .OK, let selectedURL = panel.url {
            self.destinationFolder = selectedURL
        }
    }

    private func startExport() {
        guard let scope = appState.reverseSyncScope else { return }

        let config = ReverseSyncConfiguration(
            scope: scope,
            destinationFolder: destinationFolder,
            destinationMode: destinationMode,
            folderFormat: folderFormat,
            createPlaylistInAppleMusic: createAppleMusicPlaylist,
            appleMusicPlaylistName: createAppleMusicPlaylist ? appleMusicPlaylistName : nil,
            embedArtworkAndLyrics: embedArtworkAndLyrics
        )

        appState.startReverseSync(config: config)
    }
}
