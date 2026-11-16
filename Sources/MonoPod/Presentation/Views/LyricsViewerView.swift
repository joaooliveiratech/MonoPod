import SwiftUI
import AppKit

public struct LyricsViewerView: View {
    public let track: iPodTrack
    @ObservedObject var appState: AppState

    public init(track: iPodTrack, appState: AppState) {
        self.track = track
        self.appState = appState
    }

    public var body: some View {
        MonoPodSheet(
            title: track.title,
            subtitle: "\(track.artist) — \(track.album)",
            systemImage: "quote.bubble.fill",
            size: .large,
            height: 520,
            scrolls: false
        ) {
            VStack(spacing: 12) {
                ZStack {
                    if appState.isViewerLyricsLoading {
                        VStack(spacing: 12) {
                            ProgressView()
                                .controlSize(.regular)
                            Text(appState.loc.tr(.lyricsLoading))
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if let lyrics = appState.currentViewerLyrics, !lyrics.isEmpty {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(lyrics)
                                    .font(.system(size: 15))
                                    .lineSpacing(6)
                                    .foregroundStyle(Color.primary.opacity(0.92))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(20)
                        }
                    } else {
                        MonoPodEmptyState(
                            systemImage: "quote.bubble",
                            title: appState.loc.tr(.noLyricsAvailable),
                            message: ""
                        ) {
                            Button {
                                appState.closeLyricsViewer()
                                appState.openEditModal(for: track, tab: 1)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "pencil")
                                    Text(appState.loc.tr(.addLyrics))
                                }
                            }
                            .buttonStyle(LiquidGlassButton(isProminent: true))
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(24)
                    }
                }
                .background(Color.primary.opacity(0.015))
                .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous)
                        .stroke(MonoPodTheme.subtleBorder, lineWidth: 0.5)
                )
            }
        } footer: {
            HStack(spacing: 6) {
                Image(systemName: "lightbulb.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Color(nsColor: .systemYellow))

                Text(appState.loc.tr(.ipodLyricsTip))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous))

            Spacer()

            Button {
                appState.closeLyricsViewer()
                appState.openEditModal(for: track, tab: 1)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "pencil")
                    Text(appState.loc.tr(.editLyrics))
                }
            }
            .buttonStyle(LiquidGlassButton(isProminent: false))

            Button(appState.loc.language == .portuguese ? "Fechar" : "Close") {
                appState.closeLyricsViewer()
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
            .keyboardShortcut(.cancelAction)
            .keyboardShortcut(.defaultAction)
        }
    }
}
