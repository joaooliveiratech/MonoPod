import SwiftUI
import AppKit

public struct DisconnectedWelcomeView: View {
    @ObservedObject var appState: AppState
    @State private var isScanningFeedback: Bool = false

    public init(appState: AppState) {
        self.appState = appState
    }

    private var isPT: Bool { appState.loc.language == .portuguese }

    public var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 28) {
                    heroSection
                    actionButtons
                    featureCardsGrid
                    supportedModelsStrip
                }
                .padding(.horizontal, 36)
                .padding(.vertical, 32)
                .frame(maxWidth: 700)
                .frame(minHeight: geo.size.height, alignment: .center)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.primary.opacity(0.015))
    }

    // MARK: - Hero Section

    private var heroSection: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                MonoPodTheme.accentColor.opacity(0.18),
                                MonoPodTheme.secondaryAccent.opacity(0.08),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 12,
                            endRadius: 88
                        )
                    )
                    .frame(width: 176, height: 176)

                iPodDeviceIllustrationView(size: .large, modelName: "iPod Classic")
                    .shadow(color: Color.black.opacity(0.18), radius: 14, x: 0, y: 8)
            }

            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(isScanningFeedback ? MonoPodTheme.accentColor : Color(nsColor: .systemGreen))
                        .frame(width: 7, height: 7)
                    Text(
                        isScanningFeedback
                            ? (isPT ? "Procurando dispositivos…" : "Scanning for devices…")
                            : (isPT ? "Detecção automática via USB ativa" : "Automatic USB detection active")
                    )
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 4)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(MonoPodTheme.subtleBorder, lineWidth: 0.5)
                )

                Text(isPT ? "Pronto para o Seu iPod" : "Ready for Your iPod")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)

                Text(
                    isPT
                        ? "Conecte seu iPod via USB para gerenciar músicas, audiolivros, podcasts e vídeos — ou abra diretamente uma pasta de iPod ou cartão SD iFlash do seu Mac."
                        : "Connect your iPod via USB to manage music, audiobooks, podcasts, and videos — or open any local iPod folder or iFlash SD card directly from your Mac."
                )
                .font(.system(size: 13.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .frame(maxWidth: 480)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Actions

    private var actionButtons: some View {
        HStack(spacing: 12) {
            Button {
                openFolderPicker()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 13, weight: .semibold))
                    Text(isPT ? "Abrir Pasta do iPod…" : "Open iPod Folder…")
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))

            Button {
                triggerScan()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .semibold))
                        .rotationEffect(.degrees(isScanningFeedback ? 360 : 0))
                        .animation(
                            isScanningFeedback
                                ? .linear(duration: 0.7).repeatForever(autoreverses: false)
                                : .default,
                            value: isScanningFeedback
                        )
                    Text(isPT ? "Buscar Dispositivos" : "Scan for Devices")
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
            }
            .buttonStyle(LiquidGlassButton(isProminent: false))
            .disabled(isScanningFeedback)
        }
    }

    // MARK: - Feature Guide Cards

    private var featureCardsGrid: some View {
        HStack(alignment: .top, spacing: 12) {
            guideCard(
                systemImage: "cable.connector",
                tint: Color(nsColor: .systemBlue),
                title: isPT ? "Conecte via USB" : "Plug In via USB",
                detail: isPT
                    ? "Conecte o iPod ao Mac e verifique se ele aparece no Finder como disco."
                    : "Connect your iPod to your Mac and make sure Disk Use is enabled in Finder."
            )

            guideCard(
                systemImage: "sdcard.fill",
                tint: MonoPodTheme.accentColor,
                title: isPT ? "Sem iPod por Perto?" : "No iPod on Hand?",
                detail: isPT
                    ? "Abra um cartão SD iFlash, backup local ou volume montado sem precisar do aparelho."
                    : "Open an iFlash SD card, local backup folder, or mounted volume directly."
            )

            guideCard(
                systemImage: "sparkles",
                tint: Color(nsColor: .systemPurple),
                title: isPT ? "Biblioteca Completa" : "Full Media Suite",
                detail: isPT
                    ? "Importe ALAC/FLAC, busque capas HD, sincronize podcasts e converta vídeos."
                    : "Import ALAC/FLAC, fetch HD artwork, sync podcasts, and transcode videos."
            )
        }
    }

    private func guideCard(
        systemImage: String,
        tint: Color,
        title: String,
        detail: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            MonoPodIconTile(systemImage: systemImage, tint: tint, size: 30)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: MonoPodTheme.containerRadius, style: .continuous)
                .fill(.quinary)
        )
        .overlay(
            RoundedRectangle(cornerRadius: MonoPodTheme.containerRadius, style: .continuous)
                .strokeBorder(MonoPodTheme.subtleBorder, lineWidth: 0.5)
        )
    }

    // MARK: - Supported Models Strip

    private var supportedModelsStrip: some View {
        let models = ["iPod Classic", "iPod Video (5G/5.5G)", "iPod Nano", "iPod Mini", "iFlash Mod"]
        return VStack(spacing: 8) {
            Text(isPT ? "MODELOS COMPATÍVEIS" : "SUPPORTED DEVICES")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.tertiary)
                .tracking(0.8)

            HStack(spacing: 6) {
                ForEach(models, id: \.self) { model in
                    Text(model)
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.primary.opacity(0.045))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(MonoPodTheme.subtleBorder, lineWidth: 0.5)
                        )
                }
            }
        }
        .padding(.top, 4)
    }

    // MARK: - Helpers

    private func openFolderPicker() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = appState.loc.tr(.browseFolder)
        if panel.runModal() == .OK, let url = panel.url {
            appState.detector.selectCustomFolder(url: url)
        }
    }

    private func triggerScan() {
        isScanningFeedback = true
        appState.detector.scanVolumes()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 750_000_000)
            isScanningFeedback = false
        }
    }
}
