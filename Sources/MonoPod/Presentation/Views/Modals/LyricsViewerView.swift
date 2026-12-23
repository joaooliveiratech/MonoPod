import SwiftUI
import AppKit

public struct LyricsViewerView: View {
    public let track: iPodTrack
    @ObservedObject var appState: AppState
    @State private var isSearchingOnline = false
    @State private var onlineStatusMessage: String?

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
                    if appState.isViewerLyricsLoading || isSearchingOnline {
                        VStack(spacing: 12) {
                            ProgressView()
                                .controlSize(.regular)
                            Text(
                                isSearchingOnline
                                    ? appState.loc.english("Searching LRCLIB for lyrics...", portuguese: "Buscando letra no LRCLIB...")
                                    : appState.loc.tr(.lyricsLoading)
                            )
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
                            message: onlineStatusMessage ?? ""
                        ) {
                            HStack(spacing: 10) {
                                Button {
                                    fetchOnlineLyrics()
                                } label: {
                                    Label(
                                        appState.loc.english("Search Online", portuguese: "Buscar Online"),
                                        systemImage: "sparkles"
                                    )
                                }
                                .buttonStyle(LiquidGlassButton(isProminent: true))

                                Button {
                                    appState.closeLyricsViewer()
                                    appState.openEditModal(for: track, tab: 1)
                                } label: {
                                    Label(appState.loc.tr(.addLyrics), systemImage: "pencil")
                                }
                                .buttonStyle(LiquidGlassButton())
                            }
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
                fetchOnlineLyrics()
            } label: {
                Label(
                    appState.loc.english("Fetch Online", portuguese: "Buscar Online"),
                    systemImage: "sparkles"
                )
            }
            .buttonStyle(LiquidGlassButton())
            .disabled(isSearchingOnline)

            Button {
                appState.closeLyricsViewer()
                appState.openEditModal(for: track, tab: 1)
            } label: {
                Label(appState.loc.tr(.editLyrics), systemImage: "pencil")
            }
            .buttonStyle(LiquidGlassButton())

            Button(appState.loc.english("Close", portuguese: "Fechar")) {
                appState.closeLyricsViewer()
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
            .keyboardShortcut(.cancelAction)
        }
    }

    private func fetchOnlineLyrics() {
        isSearchingOnline = true
        onlineStatusMessage = nil
        let targetTrack = track
        let durationSec = targetTrack.durationMs > 0 ? Double(targetTrack.durationMs) / 1000.0 : nil

        Task {
            let result = await LyricsService.fetchOnlineLyrics(
                title: targetTrack.title,
                artist: targetTrack.artist,
                album: targetTrack.album,
                durationSeconds: durationSec
            )

            await MainActor.run {
                isSearchingOnline = false
                if let result, !result.plainLyrics.isEmpty {
                    var updated = targetTrack
                    updated.hasLyrics = true
                    appState.currentViewerLyrics = result.plainLyrics
                    appState.saveEditedTrack(
                        original: targetTrack,
                        updated: updated,
                        newLyrics: result.plainLyrics
                    )
                } else if result?.isInstrumental == true {
                    onlineStatusMessage = appState.loc.english(
                        "This track is marked as instrumental on LRCLIB.",
                        portuguese: "Esta faixa está marcada como instrumental no LRCLIB."
                    )
                } else {
                    onlineStatusMessage = appState.loc.english(
                        "No lyrics found on LRCLIB for this track.",
                        portuguese: "Nenhuma letra encontrada no LRCLIB para esta faixa."
                    )
                }
            }
        }
    }
}
