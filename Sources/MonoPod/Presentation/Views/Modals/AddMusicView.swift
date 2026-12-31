import SwiftUI
import UniformTypeIdentifiers

public struct AddMusicView: View {
    @Bindable var appState: AppState
    @State private var isCollectingFiles = false

    public init(appState: AppState) {
        self.appState = appState
    }

    private var loc: LocalizationManager { appState.loc }

    private var isAudiobookMode: Bool { appState.selectedTab == .audiobooks }

    private var hardwareProfile: iPodHardwareProfile? {
        appState.detector.selectedDevice.map { iPodHardwareDatabase.profile(for: $0) }
    }

    private var targetProfile: AudioProfile? {
        hardwareProfile?.recommendedProfile
    }

    public var body: some View {
        let files = appState.selectedFilesToImport

        MonoPodSheet(
            title: isAudiobookMode ? loc.tr(.addAudiobooks) : loc.tr(.addSongs),
            subtitle: isAudiobookMode
                ? loc.english("Select audiobooks (.m4b) to transfer and sync with your iPod.", portuguese: "Selecione audiolivros (.m4b) para transferir e sincronizar com seu iPod.")
                : loc.english("Select audio files to transfer and sync with your iPod.", portuguese: "Selecione arquivos de áudio para transferir e sincronizar com seu iPod."),
            systemImage: isAudiobookMode ? "book.fill" : "music.note",
            size: .large
        ) {
            if appState.isImporting {
                SheetProgressStatus(
                    title: loc.english("Importing to iPod…", portuguese: "Importando para o iPod…"),
                    detail: appState.importStatusText,
                    progress: appState.importProgress
                )
            } else {
                VStack(alignment: .leading, spacing: MonoPodTheme.sheetSpacing) {
                    ImportDropZone(
                        systemImage: isAudiobookMode ? "books.vertical" : "waveform.badge.plus",
                        title: files.isEmpty
                            ? loc.english("Drop audio files or folders here", portuguese: "Arraste arquivos de áudio ou pastas aqui")
                            : loc.english("Add more files", portuguese: "Adicionar mais arquivos"),
                        message: isAudiobookMode
                            ? loc.english("M4B audiobooks and other audio formats", portuguese: "Audiolivros M4B e outros formatos de áudio")
                            : loc.english("MP3, AAC, ALAC, WAV, AIFF, FLAC, Ogg, CUE and more", portuguese: "MP3, AAC, ALAC, WAV, AIFF, FLAC, Ogg, CUE e mais"),
                        buttonTitle: loc.english("Choose Files…", portuguese: "Escolher Arquivos…"),
                        isCompact: !files.isEmpty,
                        acceptedTypes: [.fileURL],
                        onChoose: pickFiles,
                        onDrop: handleDrop
                    )

                    if !files.isEmpty {
                        fileList(files)

                        if files.contains(where: willConvert) {
                            SheetInlineMessage(
                                kind: .info,
                                text: loc.english(
                                    "Incompatible audio files will be converted automatically to \(targetProfile?.name ?? "ALAC/AAC") for \(hardwareProfile?.modelName ?? "your iPod").",
                                    portuguese: "Arquivos de áudio incompatíveis serão convertidos automaticamente para \(targetProfile?.name ?? "ALAC/AAC") para o \(hardwareProfile?.modelName ?? "seu iPod")."
                                )
                            )
                        }
                    }
                }
            }
        } footer: {
            Spacer()

            if appState.isImporting {
                Button(loc.tr(.runInBackground)) {
                    appState.isImportSheetPresented = false
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
                .keyboardShortcut(.defaultAction)
            } else {
                Button(loc.tr(.cancel)) {
                    appState.isImportSheetPresented = false
                }
                .buttonStyle(LiquidGlassButton())
                .keyboardShortcut(.cancelAction)

                Button(importButtonTitle(count: files.count)) {
                    let selectedFiles = appState.selectedFilesToImport
                    appState.isImportSheetPresented = false
                    appState.prepareImport(urls: selectedFiles)
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
                .keyboardShortcut(.defaultAction)
                .disabled(files.isEmpty || isCollectingFiles)
            }
        }
    }

    private func fileList(_ files: [URL]) -> some View {
        ImportFileListSection(
            title: loc.english("\(files.count) files ready", portuguese: "\(files.count) arquivos prontos"),
            clearTitle: loc.english("Clear All", portuguese: "Limpar Tudo"),
            itemCount: files.count,
            maxListHeight: 220,
            onClear: { appState.selectedFilesToImport = [] }
        ) {
            ForEach(Array(files.enumerated()), id: \.element) { index, url in
                if index > 0 {
                    MonoPodRowDivider(inset: 42)
                }
                fileRow(url)
            }
        }
    }

    private func fileRow(_ url: URL) -> some View {
        let fileExtension = url.pathExtension.lowercased()
        let convertsOnImport = willConvert(url)

        return ImportFileRow(
            fileName: url.lastPathComponent,
            removeLabel: loc.english("Remove \(url.lastPathComponent)", portuguese: "Remover \(url.lastPathComponent)"),
            onRemove: { appState.selectedFilesToImport.removeAll { $0 == url } }
        ) {
            Image(systemName: convertsOnImport ? "arrow.triangle.2.circlepath" : "music.note")
                .font(.system(size: 13))
                .foregroundStyle(convertsOnImport ? AnyShapeStyle(MonoPodTheme.accentColor) : AnyShapeStyle(.secondary))
        } trailing: {
            if fileExtension == "cue" {
                FormatBadge(text: "CUE → SPLIT", tint: MonoPodTheme.accentColor)
            } else if convertsOnImport, let targetProfile {
                FormatBadge(text: "\(fileExtension.uppercased()) → \(targetProfile.codec.rawValue.uppercased())", tint: MonoPodTheme.accentColor)
            } else {
                FormatBadge(text: fileExtension.uppercased())
            }
        }
    }

    private func willConvert(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        if ext == "cue" || AudioConverterService.unsupportedExtensions.contains(ext) {
            return true
        }
        if let profile = hardwareProfile {
            if ext == "alac" && !profile.supportsALAC {
                return true
            }
            if (ext == "aac" || ext == "m4a" || ext == "m4b") && !profile.supportsAAC {
                return true
            }
        }
        return false
    }

    private func importButtonTitle(count: Int) -> String {
        guard count > 0 else { return loc.english("Import to iPod", portuguese: "Importar para o iPod") }
        return count == 1
            ? loc.english("Import 1 File", portuguese: "Importar 1 Arquivo")
            : loc.english("Import \(count) Files", portuguese: "Importar \(count) Arquivos")
    }

    private func handleDrop(_ providers: [NSItemProvider]) {
        Task {
            let urls = await ImportFileCollector.fileURLs(from: providers)
            addFiles(urls)
        }
    }

    private func pickFiles() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = ImportFileCollector.contentTypes(for: ImportFileCollector.audioExtensions) + [.audio]
        panel.prompt = loc.english("Add", portuguese: "Adicionar")

        if panel.runModal() == .OK {
            addFiles(panel.urls)
        }
    }

    private func addFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        isCollectingFiles = true

        Task {
            let collected = await ImportFileCollector.collect(urls, allowedExtensions: ImportFileCollector.audioExtensions)
            isCollectingFiles = false

            guard !collected.isEmpty else {
                appState.alertMessage = loc.tr(.unsupportedAudioFormat)
                return
            }

            var existing = Set(appState.selectedFilesToImport)
            let newFiles = collected.filter { existing.insert($0).inserted }
            appState.selectedFilesToImport.append(contentsOf: newFiles)
        }
    }
}
