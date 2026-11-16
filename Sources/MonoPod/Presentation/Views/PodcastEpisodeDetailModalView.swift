import SwiftUI
import AppKit

public struct PodcastEpisodeDetailModalView: View {
    let track: iPodTrack
    @ObservedObject var appState: AppState
    @Environment(\.dismiss) private var dismiss

    public init(track: iPodTrack, appState: AppState) {
        self.track = track
        self.appState = appState
    }

    public var body: some View {
        MonoPodSheet(
            title: track.title,
            subtitle: track.podcastShow,
            systemImage: "mic.fill",
            size: .large,
            height: 500,
            scrolls: false
        ) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        if track.isUnplayed {
                            Circle()
                                .fill(Color.blue)
                                .frame(width: 7, height: 7)
                            Text(appState.loc.language == .portuguese ? "Não Ouvido" : "Unplayed")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.blue)
                        } else {
                            Image(systemName: "checkmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.secondary)
                            Text(appState.loc.language == .portuguese ? "Ouvido" : "Played")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(track.isUnplayed ? Color.blue.opacity(0.1) : Color.primary.opacity(0.05))
                    .clipShape(Capsule())

                    if track.year > 0 {
                        metaChip(icon: "calendar", text: "\(track.year)")
                    }

                    metaChip(icon: "clock", text: track.formattedDuration)

                    metaChip(icon: "internaldrive", text: track.formattedSize)

                    metaChip(icon: "waveform", text: track.fileFormat.uppercased())

                    if track.isVideoPodcast {
                        HStack(spacing: 4) {
                            Image(systemName: "film")
                                .font(.system(size: 9))
                            Text(appState.loc.language == .portuguese ? "VÍDEO" : "VIDEO")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(MonoPodTheme.accentColor.opacity(0.12))
                        .foregroundStyle(MonoPodTheme.accentColor)
                        .clipShape(Capsule())
                    }

                    Spacer()
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(appState.loc.language == .portuguese ? "DESCRIÇÃO DO EPISÓDIO" : "EPISODE DESCRIPTION")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)

                    ScrollView {
                        let desc = cleanDescription(track.videoDescription)
                        if desc.isEmpty {
                            Text(appState.loc.language == .portuguese ? "Nenhuma descrição fornecida para este episódio." : "No description provided for this episode.")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                                .italic()
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, 8)
                        } else {
                            Text(desc)
                                .font(.system(size: 13))
                                .lineSpacing(4)
                                .foregroundStyle(Color.primary.opacity(0.9))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(12)
                    .background(Color.primary.opacity(0.02))
                    .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous)
                            .stroke(MonoPodTheme.subtleBorder, lineWidth: 0.5)
                    )
                }
            }
        } footer: {
            Button {
                appState.togglePodcastPlayedStatus(track: track)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: track.isUnplayed ? "checkmark.circle" : "circle")
                        .font(.system(size: 12))
                    Text(track.isUnplayed ? appState.loc.tr(.markAsPlayed) : appState.loc.tr(.markAsUnplayed))
                }
            }
            .buttonStyle(LiquidGlassButton(isProminent: false))

            Button {
                if track.isVideoPodcast {
                    appState.playVideoPreview(track: track)
                } else {
                    appState.playTrackPreview(track, inQueue: appState.allPodcastsList)
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 11))
                    Text(appState.loc.language == .portuguese ? "Reproduzir Prévia" : "Play Preview")
                }
            }
            .buttonStyle(LiquidGlassButton(isProminent: false))

            Spacer()

            Button(appState.loc.language == .portuguese ? "Fechar" : "Close") {
                dismiss()
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
            .keyboardShortcut(.cancelAction)
            .keyboardShortcut(.defaultAction)
        }
        .task {
            if let mount = appState.detector.selectedDevice?.mountPath {
                await appState.artworkCache.loadArtwork(for: track, mountPath: mount)
            }
        }
    }

    private func metaChip(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10))
            Text(text)
                .font(.system(size: 11))
                .monospacedDigit()
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.primary.opacity(0.05))
        .clipShape(Capsule())
    }

    private func cleanDescription(_ raw: String) -> String {
        guard !raw.isEmpty else { return "" }
        var text = raw.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "&amp;", with: "&")
        text = text.replacingOccurrences(of: "&lt;", with: "<")
        text = text.replacingOccurrences(of: "&gt;", with: ">")
        text = text.replacingOccurrences(of: "&quot;", with: "\"")
        text = text.replacingOccurrences(of: "&#39;", with: "'")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
