import SwiftUI
import AppKit

public struct AudioPreviewPlayerBar: View {
    @ObservedObject var appState: AppState
    @ObservedObject var player: AudioPlayerService
    @State private var isHoveringScrubber: Bool = false
    @State private var dragScrubProgress: Double? = nil

    public init(appState: AppState = .shared) {
        self.appState = appState
        self.player = appState.player
    }

    public var body: some View {
        if player.isVisible, let track = player.currentTrack {
            VStack(spacing: 0) {
                Divider()
                    .opacity(0.6)

                HStack(spacing: 16) {
                    // LEFT: Track Info & Artwork
                    HStack(spacing: 12) {
                        artworkThumbnail(for: track)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(track.title)
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundColor(.primary)
                                    .lineLimit(1)

                                formatBadge(for: track)

                                if track.bookmarkTimeMs > 0 {
                                    Image(systemName: "bookmark.fill")
                                        .font(.system(size: 10))
                                        .foregroundColor(MonoPodTheme.accentColor)
                                        .help(appState.loc.tr(.bookmarkedAt(track.formattedBookmark)))
                                }
                            }

                            Text("\(track.artist) — \(track.album)")
                                .font(.system(size: 11, weight: .regular))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(minWidth: 200, maxWidth: 280, alignment: .leading)

                    Spacer(minLength: 8)

                    // CENTER: Transport Controls & Scrubber
                    VStack(spacing: 5) {
                        // Transport Buttons
                        HStack(spacing: 18) {
                            Button {
                                player.previousTrack()
                            } label: {
                                Image(systemName: "backward.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(.primary.opacity(0.85))
                            }
                            .buttonStyle(.plain)
                            .help(appState.loc.language == .portuguese ? "Faixa anterior / Início" : "Previous track / Start")

                            Button {
                                player.skip(by: -15)
                            } label: {
                                Image(systemName: "gobackward.15")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("-15s")

                            Button {
                                player.togglePlayPause()
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(MonoPodTheme.accentColor)
                                        .frame(width: 32, height: 32)
                                        .shadow(color: MonoPodTheme.accentColor.opacity(0.35), radius: 6, x: 0, y: 2)

                                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(.white)
                                        .offset(x: player.isPlaying ? 0 : 1)
                                }
                            }
                            .buttonStyle(.plain)
                            .keyboardShortcut(.space, modifiers: [])
                            .help(player.isPlaying ? appState.loc.tr(.pausePreview) : appState.loc.tr(.playPreview))

                            Button {
                                player.skip(by: 15)
                            } label: {
                                Image(systemName: "goforward.15")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("+15s")

                            Button {
                                player.nextTrack()
                            } label: {
                                Image(systemName: "forward.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(.primary.opacity(0.85))
                            }
                            .buttonStyle(.plain)
                            .help(appState.loc.language == .portuguese ? "Próxima faixa" : "Next track")
                        }

                        let hasHours = (player.currentTrack?.durationMs ?? 0) >= 3_600_000 || player.currentTime >= 3600
                        let labelWidth: CGFloat = hasHours ? 64 : 40

                        // Scrubber Bar
                        HStack(spacing: 8) {
                            Text(currentDisplayTime)
                                .font(.system(size: 11, weight: .medium).monospacedDigit())
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                                .frame(width: labelWidth, alignment: .trailing)

                            scrubberView
                                .frame(height: 14)

                            Text(player.formattedRemainingTime)
                                .font(.system(size: 11, weight: .medium).monospacedDigit())
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                                .frame(width: labelWidth, alignment: .leading)
                        }
                        .frame(maxWidth: hasHours ? 460 : 420)
                    }

                    Spacer(minLength: 8)

                    // RIGHT: Volume & Mac Speakers & Close
                    HStack(spacing: 12) {
                        // Playback Speed Button (1x / 2x)
                        Menu {
                            Button("1.0x (Normal)") {
                                player.setPlaybackRate(1.0)
                            }
                            Button("1.25x") {
                                player.setPlaybackRate(1.25)
                            }
                            Button("1.5x") {
                                player.setPlaybackRate(1.5)
                            }
                            Button("2.0x (2x)") {
                                player.setPlaybackRate(2.0)
                            }
                        } label: {
                            Text(String(format: "%.2gx", player.playbackRate))
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundColor(player.playbackRate != 1.0 ? MonoPodTheme.accentColor : .secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(player.playbackRate != 1.0 ? MonoPodTheme.accentColor.opacity(0.18) : Color.primary.opacity(0.06))
                                )
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .help(appState.loc.tr(.playbackSpeed))

                        // Lyrics button
                        Button {
                            if appState.isLyricsViewerPresented {
                                appState.closeLyricsViewer()
                            } else {
                                appState.openLyricsViewer(for: track)
                            }
                        } label: {
                            Image(systemName: track.hasLyrics ? "quote.bubble.fill" : "quote.bubble")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(appState.isLyricsViewerPresented ? MonoPodTheme.accentColor : (track.hasLyrics ? .primary : .secondary))
                                .padding(5)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(appState.isLyricsViewerPresented ? MonoPodTheme.accentColor.opacity(0.18) : Color.clear)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(appState.loc.tr(.lyrics))

                        // Speaker badge
                        HStack(spacing: 4) {
                            Image(systemName: "hifispeaker.fill")
                                .font(.system(size: 11))
                            Text(appState.loc.language == .portuguese ? "Mac" : "Mac")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                        }
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.primary.opacity(0.05))
                        .clipShape(Capsule())
                        .help(appState.loc.tr(.playingViaMacSpeakers))

                        // Volume Control
                        HStack(spacing: 6) {
                            Button {
                                player.toggleMute()
                            } label: {
                                Image(systemName: volumeIconName)
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                                    .frame(width: 16)
                            }
                            .buttonStyle(.plain)

                            Slider(value: Binding(
                                get: { Double(player.volume) },
                                set: {
                                    player.volume = Float($0)
                                    if player.isMuted && $0 > 0 {
                                        player.isMuted = false
                                    }
                                }
                            ), in: 0...1)
                            .frame(width: 76)
                            .controlSize(.mini)
                        }

                        // Close button
                        Button {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                player.close()
                            }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.secondary.opacity(0.8))
                                .padding(5)
                                .background(Color.primary.opacity(0.06))
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help(appState.loc.tr(.closePreview))
                    }
                    .frame(minWidth: 200, alignment: .trailing)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private var currentDisplayTime: String {
        if let drag = dragScrubProgress {
            let sec = drag * player.duration
            let mins = Int(sec) / 60
            let s = Int(sec) % 60
            return String(format: "%d:%02d", mins, s)
        }
        return player.formattedCurrentTime
    }

    private var currentProgress: Double {
        if let drag = dragScrubProgress {
            return drag
        }
        guard player.duration > 0 else { return 0.0 }
        return max(0.0, min(1.0, player.currentTime / player.duration))
    }

    private var scrubberView: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                // Background Track
                Capsule()
                    .fill(Color.primary.opacity(0.12))
                    .frame(height: isHoveringScrubber ? 6 : 4)

                // Fill Track
                Capsule()
                    .fill(MonoPodTheme.accentColor)
                    .frame(width: max(0, min(geo.size.width, geo.size.width * currentProgress)),
                           height: isHoveringScrubber ? 6 : 4)

                // Thumb circle
                if isHoveringScrubber || dragScrubProgress != nil {
                    Circle()
                        .fill(Color.white)
                        .shadow(color: Color.black.opacity(0.3), radius: 3, x: 0, y: 1)
                        .frame(width: 12, height: 12)
                        .offset(x: max(0, min(geo.size.width - 12, geo.size.width * currentProgress - 6)))
                }
            }
            .frame(height: geo.size.height, alignment: .center)
            .contentShape(Rectangle())
            .onHover { isHoveringScrubber = $0 }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        player.isSeeking = true
                        let fraction = max(0.0, min(1.0, value.location.x / geo.size.width))
                        dragScrubProgress = fraction
                    }
                    .onEnded { value in
                        let fraction = max(0.0, min(1.0, value.location.x / geo.size.width))
                        let target = fraction * player.duration
                        player.currentTime = target
                        dragScrubProgress = nil
                        player.seek(to: target)
                    }
            )
        }
    }

    private var volumeIconName: String {
        if player.isMuted || player.volume == 0 {
            return "speaker.slash.fill"
        } else if player.volume < 0.33 {
            return "speaker.wave.1.fill"
        } else if player.volume < 0.66 {
            return "speaker.wave.2.fill"
        } else {
            return "speaker.wave.3.fill"
        }
    }

    @ViewBuilder
    private func artworkThumbnail(for track: iPodTrack) -> some View {
        let art = appState.artworkCache.artwork(for: track)
        if let art {
            Image(nsImage: art)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .shadow(color: Color.black.opacity(0.12), radius: 3, x: 0, y: 1)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(MonoPodTheme.accentColor.opacity(0.12))
                    .frame(width: 40, height: 40)

                Image(systemName: "music.note")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(MonoPodTheme.accentColor)
            }
        }
    }

    @ViewBuilder
    private func formatBadge(for track: iPodTrack) -> some View {
        let fmt = track.fileFormat.lowercased()
        let khz = String(format: "%.1f kHz", Double(track.sampleRate > 0 ? track.sampleRate : 44100) / 1000.0)
            .replacingOccurrences(of: ".0 kHz", with: " kHz")
        if fmt == "alac" {
            Text("ALAC • \(khz)")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(Color.green.opacity(0.18))
                .foregroundColor(.green)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        } else {
            Text("\(track.fileFormat.uppercased()) • \(khz)")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(Color.secondary.opacity(0.12))
                .foregroundColor(.secondary)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        }
    }
}
