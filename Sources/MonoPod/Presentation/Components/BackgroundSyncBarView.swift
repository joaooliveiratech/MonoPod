import SwiftUI

public struct BackgroundSyncBarView: View {
    @ObservedObject var appState: AppState

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        if let task = appState.activeBackgroundTask {
            VStack(spacing: 0) {
                Divider().opacity(0.5)

                HStack(spacing: 14) {
                    // Domain Icon with rotating indicator
                    ZStack {
                        Circle()
                            .fill(MonoPodTheme.accentColor.opacity(0.12))
                            .frame(width: 32, height: 32)

                        let isAnimated = appState.isSyncing || appState.isImporting || appState.isSearchingArtwork || appState.isReverseSyncing
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(MonoPodTheme.accentColor)
                            .rotationEffect(.degrees(isAnimated ? 360 : 0))
                            .animation(.linear(duration: 1.5).repeatForever(autoreverses: false), value: isAnimated)
                    }

                    // Domain badge
                    Text(task.mediaDomain.localizedLabel(isPortuguese: appState.loc.language == .portuguese))
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundColor(MonoPodTheme.accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(MonoPodTheme.accentColor.opacity(0.12))
                        .clipShape(Capsule())

                    // Title and status detail
                    VStack(alignment: .leading, spacing: 2) {
                        Text(task.title)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundColor(.primary)
                            .lineLimit(1)

                        if !task.detail.isEmpty {
                            Text(task.detail)
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(minWidth: 180, maxWidth: 300, alignment: .leading)

                    // Linear progress bar
                    if task.progress >= 0 {
                        ProgressView(value: min(1.0, max(0.0, task.progress)), total: 1.0)
                            .progressViewStyle(.linear)
                            .tint(MonoPodTheme.accentColor)
                            .frame(maxWidth: .infinity)

                        Text("\(Int(min(1.0, max(0.0, task.progress)) * 100))%")
                            .font(.system(size: 11, weight: .bold).monospacedDigit())
                            .foregroundColor(.secondary)
                            .frame(width: 40, alignment: .trailing)
                    } else {
                        ProgressView()
                            .controlSize(.small)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    // Action buttons
                    HStack(spacing: 8) {
                        Button {
                            appState.openBackgroundSyncModal()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.system(size: 10))
                                Text(appState.loc.language == .portuguese ? "Ver Detalhes" : "Details")
                                    .font(.system(size: 11, weight: .medium))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.primary.opacity(0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .help(appState.loc.language == .portuguese ? "Abrir detalhes da sincronização" : "Open sync details")

                        if task.isCancellable {
                            Button {
                                appState.cancelActiveBackgroundTask()
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary.opacity(0.8))
                            }
                            .buttonStyle(.plain)
                            .help(appState.loc.tr(.cancel))
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(.regularMaterial)
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
