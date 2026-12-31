import SwiftUI
import AppKit

public struct FolderSyncModalView: View {
    @Bindable var appState: AppState

    @State private var selectedFolderURL: URL? = nil
    @State private var isScanning: Bool = false
    @State private var syncPlan: FolderSyncPlan? = nil
    @State private var removeExtraTracks: Bool = false

    public init(appState: AppState) {
        self.appState = appState
    }

    private var isPortuguese: Bool {
        appState.loc.language == .portuguese
    }

    public var body: some View {
        MonoPodSheet(
            title: isPortuguese ? "Sincronização Inteligente de Pasta" : "Smart Folder Sync",
            subtitle: isPortuguese
                ? "Compare uma pasta do Mac com o iPod e sincronize apenas novidades sem re-converter"
                : "Compare a Mac folder with your iPod and sync only new tracks without re-encoding",
            systemImage: "folder.badge.gearshape",
            size: .large,
            scrolls: true
        ) {
            VStack(alignment: .leading, spacing: MonoPodTheme.sheetSpacing) {
                MonoPodSection(isPortuguese ? "Pasta de Origem no Mac" : "Source Folder on Mac") {
                    MonoPodRow(
                        systemImage: "folder.fill",
                        tint: MonoPodTheme.accentColor,
                        title: selectedFolderURL?.lastPathComponent ?? (isPortuguese ? "Nenhuma pasta selecionada" : "No folder selected"),
                        subtitle: selectedFolderURL?.path ?? (isPortuguese ? "Escolha uma pasta de músicas para calcular a diferença" : "Choose a music folder to compute diff")
                    ) {
                        Button(isPortuguese ? "Escolher Pasta…" : "Choose Folder…") {
                            chooseFolder()
                        }
                        .buttonStyle(MonoPodToolbarButtonStyle(isProminent: true))
                        .controlSize(.regular)
                        .disabled(isScanning)
                    }
                }

                if isScanning {
                    HStack(spacing: 12) {
                        ProgressView().controlSize(.small)
                        Text(isPortuguese ? "Analisando arquivos e comparando com a biblioteca do iPod…" : "Scanning files and comparing with iPod library…")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 24)
                } else if let plan = syncPlan {
                    MonoPodSection(isPortuguese ? "Resumo da Comparação (Diff)" : "Diff Summary") {
                        VStack(spacing: 0) {
                            MonoPodRow(
                                systemImage: "plus.circle.fill",
                                tint: .green,
                                title: isPortuguese ? "Novas músicas para adicionar" : "New songs to add",
                                subtitle: isPortuguese
                                    ? "Serão importadas e convertidas apenas se necessário (originais intactos)"
                                    : "Will be imported and converted only if needed (originals untouched)"
                            ) {
                                Text("\(plan.filesToAdd.count)")
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .foregroundStyle(.green)
                            }

                            MonoPodRowDivider(inset: 42)

                            MonoPodRow(
                                systemImage: "checkmark.circle.fill",
                                tint: .blue,
                                title: isPortuguese ? "Já sincronizadas (puladas)" : "Already synced (skipped)",
                                subtitle: isPortuguese
                                    ? "Já existem no iPod — não serão re-convertidas nem duplicadas"
                                    : "Already on iPod — will not be re-converted or duplicated"
                            ) {
                                Text("\(plan.alreadySyncedCount)")
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }

                            MonoPodRowDivider(inset: 42)

                            MonoPodRow(
                                systemImage: "trash.circle.fill",
                                tint: .orange,
                                title: isPortuguese ? "Remover músicas ausentes da pasta (\(plan.extraTracksOnDevice.count))" : "Remove songs missing from folder (\(plan.extraTracksOnDevice.count))",
                                subtitle: isPortuguese
                                    ? "Opcional: apaga do iPod faixas que não existem nesta pasta (espelhamento)"
                                    : "Optional: deletes tracks from iPod that are not in this folder (mirror mode)"
                            ) {
                                Toggle("", isOn: $removeExtraTracks)
                                    .toggleStyle(.switch)
                                    .controlSize(.small)
                                    .labelsHidden()
                                    .disabled(plan.extraTracksOnDevice.isEmpty)
                            }
                        }
                    }

                    if !plan.filesToAdd.isEmpty {
                        MonoPodSection(isPortuguese ? "Prévia de Novas Faixas" : "New Tracks Preview") {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(plan.filesToAdd.prefix(8), id: \.self) { url in
                                    Label(url.lastPathComponent, systemImage: "music.note")
                                        .font(.system(size: 12))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                if plan.filesToAdd.count > 8 {
                                    Text(isPortuguese ? "+ \(plan.filesToAdd.count - 8) arquivos adicionais" : "+ \(plan.filesToAdd.count - 8) more files")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                        }
                    }
                }
            }
        } footer: {
            Button(appState.loc.tr(.cancel)) {
                appState.isFolderSyncModalPresented = false
            }
            .buttonStyle(LiquidGlassButton())
            .keyboardShortcut(.cancelAction)

            Spacer()

            Button {
                executeSync()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                    Text(isPortuguese ? "Sincronizar Agora" : "Sync Now")
                }
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
            .disabled(syncPlan == nil || isScanning || ((syncPlan?.filesToAdd.isEmpty ?? true) && (!removeExtraTracks || (syncPlan?.extraTracksOnDevice.isEmpty ?? true))))
            .keyboardShortcut(.defaultAction)
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = isPortuguese ? "Analisar Pasta" : "Scan Folder"
        if panel.runModal() == .OK, let url = panel.url {
            selectedFolderURL = url
            scan(url: url)
        }
    }

    private func scan(url: URL) {
        guard let tracks = appState.detector.selectedDevice?.library?.tracks else { return }
        isScanning = true
        syncPlan = nil
        Task {
            let plan = await Task.detached(priority: .userInitiated) {
                await FolderSyncService.computeSyncPlan(folderURL: url, existingTracks: tracks)
            }.value
            await MainActor.run {
                self.syncPlan = plan
                self.isScanning = false
            }
        }
    }

    private func executeSync() {
        guard let plan = syncPlan else { return }
        appState.isFolderSyncModalPresented = false
        appState.executeFolderSync(plan: plan, removeExtraTracks: removeExtraTracks)
    }
}
