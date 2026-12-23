import SwiftUI

public struct OrphanedFilesModalView: View {
    @ObservedObject var appState: AppState

    public init(appState: AppState = .shared) {
        self.appState = appState
    }

    private var loc: LocalizationManager { appState.loc }
    private var isPortuguese: Bool { loc.language == .portuguese }

    private var selectedItems: [OrphanedFileItem] {
        appState.orphanedFiles.filter(\.isSelected)
    }

    public var body: some View {
        MonoPodSheet(
            title: isPortuguese ? "Recuperador de Arquivos Órfãos" : "Orphaned Files Scanner & Recovery",
            subtitle: isPortuguese
                ? "Localiza músicas e vídeos em iPod_Control/Music que não constam no banco de dados iTunesDB"
                : "Finds audio and video files in iPod_Control/Music that are missing from the iTunesDB database",
            systemImage: "externaldrive.badge.questionmark",
            size: .large
        ) {
            if appState.isScanningOrphanedFiles || appState.isProcessingOrphanedFiles {
                SheetProgressStatus(
                    title: appState.isScanningOrphanedFiles
                        ? (isPortuguese ? "Escaneando pastas de mídia do iPod..." : "Scanning iPod media folders...")
                        : (isPortuguese ? "Processando arquivos órfãos..." : "Processing orphaned files..."),
                    detail: appState.orphanedFilesStatusText,
                    progress: appState.orphanedFilesProgress
                )
                .padding(.vertical, 28)
            } else if appState.orphanedFiles.isEmpty {
                emptyStateView
            } else {
                resultsListView
            }
        } footer: {
            if !appState.orphanedFiles.isEmpty && !appState.isScanningOrphanedFiles && !appState.isProcessingOrphanedFiles {
                Button {
                    appState.startOrphanedFilesScan()
                } label: {
                    Label(isPortuguese ? "Reescanear" : "Rescan", systemImage: "arrow.clockwise")
                }
                .buttonStyle(LiquidGlassButton())
            }

            Spacer()

            Button(loc.tr(.cancel)) {
                appState.closeOrphanedFilesModal()
            }
            .buttonStyle(LiquidGlassButton())
            .keyboardShortcut(.cancelAction)

            if !appState.orphanedFiles.isEmpty && !appState.isScanningOrphanedFiles && !appState.isProcessingOrphanedFiles {
                Button(role: .destructive) {
                    appState.confirmDeleteOrphanedFiles()
                } label: {
                    Label(
                        isPortuguese
                            ? "Apagar (\(selectedItems.count))"
                            : "Delete (\(selectedItems.count))",
                        systemImage: "trash"
                    )
                }
                .buttonStyle(LiquidGlassButton(isDestructive: true))
                .disabled(selectedItems.isEmpty)

                Button {
                    appState.recoverSelectedOrphanedFiles()
                } label: {
                    Label(
                        isPortuguese
                            ? "Recuperar na Biblioteca (\(selectedItems.count))"
                            : "Recover to Library (\(selectedItems.count))",
                        systemImage: "tray.and.arrow.down.fill"
                    )
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
                .keyboardShortcut(.defaultAction)
                .disabled(selectedItems.isEmpty)
            }
        }
    }

    private var emptyStateView: some View {
        MonoPodSection {
            VStack(spacing: 12) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(Color(nsColor: .systemGreen))

                Text(isPortuguese ? "Nenhum Arquivo Órfão Encontrado" : "No Orphaned Files Found")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.primary)

                Text(isPortuguese
                    ? "Todos os arquivos em iPod_Control/Music estão devidamente indexados no iTunesDB."
                    : "All files in iPod_Control/Music are properly indexed in the iTunesDB.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 400)

                Button {
                    appState.startOrphanedFilesScan()
                } label: {
                    Label(isPortuguese ? "Escanear Novamente" : "Scan Again", systemImage: "arrow.clockwise")
                }
                .buttonStyle(LiquidGlassButton())
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
            .padding(28)
        }
    }

    private var resultsListView: some View {
        VStack(alignment: .leading, spacing: MonoPodTheme.sheetSpacing) {
            HStack {
                let totalBytes = selectedItems.reduce(Int64(0)) { $0 + Int64($1.fileSize) }
                let formattedSize = ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)

                Label(
                    isPortuguese
                        ? "\(appState.orphanedFiles.count) arquivo(s) não indexado(s) • \(selectedItems.count) selecionado(s) (\(formattedSize))"
                        : "\(appState.orphanedFiles.count) unindexed file(s) • \(selectedItems.count) selected (\(formattedSize))",
                    systemImage: "doc.badge.gearshape"
                )
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)

                Spacer()

                Button(isPortuguese ? "Selecionar Tudo" : "Select All") {
                    appState.setAllOrphanedFilesSelected(true)
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(MonoPodTheme.accentColor)

                Text("•")
                    .foregroundStyle(.tertiary)

                Button(isPortuguese ? "Limpar" : "Clear") {
                    appState.setAllOrphanedFilesSelected(false)
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(MonoPodTheme.accentColor)
            }

            MonoPodSection {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(appState.orphanedFiles.enumerated()), id: \.element.id) { index, item in
                            if index > 0 {
                                MonoPodRowDivider(inset: 38)
                            }
                            SheetChecklistRow(
                                isSelected: item.isSelected,
                                title: "\(item.title) — \(item.artist)",
                                subtitle: "\(item.album) • \(item.ipodPath)",
                                trailing: "\(item.fileFormat.uppercased()) • \(item.formattedDuration) • \(item.formattedSize)",
                                action: {
                                    appState.toggleOrphanedFileSelection(id: item.id)
                                }
                            )
                        }
                    }
                }
                .frame(minHeight: 200, maxHeight: 320)
            }

            SheetInlineMessage(
                kind: .info,
                text: isPortuguese
                    ? "Recuperar adiciona os arquivos de volta à biblioteca do iPod sem duplicar dados no disco."
                    : "Recovering re-indexes the files into your iPod library without duplicating data on disk."
            )
        }
    }
}
