import SwiftUI
import AppKit

public struct TrackRowView: View {
    public let track: iPodTrack
    public let index: Int
    public let mountPath: URL?
    @ObservedObject var artworkCache: ArtworkCache
    public var onEdit: (() -> Void)?
    public var onDelete: (() -> Void)?
    public var onRemoveFromPlaylist: (() -> Void)?
    public var isSelected: Bool
    public var onSelect: (() -> Void)?
    public var onPlay: (() -> Void)?

    public init(
        track: iPodTrack,
        index: Int,
        mountPath: URL? = nil,
        artworkCache: ArtworkCache,
        isSelected: Bool = false,
        onSelect: (() -> Void)? = nil,
        onEdit: (() -> Void)? = nil,
        onDelete: (() -> Void)? = nil,
        onRemoveFromPlaylist: (() -> Void)? = nil,
        onPlay: (() -> Void)? = nil
    ) {
        self.track = track
        self.index = index
        self.mountPath = mountPath
        self.artworkCache = artworkCache
        self.isSelected = isSelected
        self.onSelect = onSelect
        self.onEdit = onEdit
        self.onDelete = onDelete
        self.onRemoveFromPlaylist = onRemoveFromPlaylist
        self.onPlay = onPlay
    }

    @State private var isPencilHovered: Bool = false
    @State private var isRowHovered: Bool = false
    @ObservedObject private var player = AudioPlayerService.shared

    public var body: some View {
        let artwork = artworkCache.artwork(for: track)
        let isCurrent = player.currentTrack?.id == track.id
        let isPlaying = isCurrent && player.isPlaying

        HStack(spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    if isPlaying {
                        Button {
                            onPlay?()
                        } label: {
                            Image(systemName: "speaker.wave.2.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(MonoPodTheme.accentColor)
                        }
                        .buttonStyle(.plain)
                    } else if isRowHovered || isCurrent {
                        Button {
                            onPlay?()
                        } label: {
                            Image(systemName: "play.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(MonoPodTheme.accentColor)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text("\(index)")
                            .font(.system(size: 12, weight: .regular).monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                }
                .frame(width: 32, alignment: .trailing)

                Group {
                    if let artwork {
                        Image(nsImage: artwork)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 40, height: 40)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(MonoPodTheme.accentColor.opacity(0.1))
                                .frame(width: 40, height: 40)

                            Image(systemName: "music.note")
                                .font(.system(size: 16))
                                .foregroundColor(MonoPodTheme.accentColor)
                        }
                    }
                }
                .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)

                VStack(alignment: .leading, spacing: 4) {
                    Text(track.title)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                        .foregroundColor(isSelected ? MonoPodTheme.accentColor : .primary)
                        .lineLimit(1)

                    Text(track.artist)
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(track.album)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .frame(width: 180, alignment: .leading)

                HStack(spacing: 6) {
                    if track.hasLyrics {
                        Image(systemName: "quote.bubble.fill")
                            .font(.system(size: 10))
                            .foregroundColor(MonoPodTheme.accentColor.opacity(0.85))
                            .help(LocalizationManager.shared.tr(.lyrics))
                    }

                    if track.fileFormat.lowercased() == "alac" {
                        Text("ALAC")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.green.opacity(0.15))
                            .foregroundColor(.green)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    } else {
                        Text(track.fileFormat.uppercased())
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.12))
                            .foregroundColor(.secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }

                    Text(track.formattedBitrate)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.secondary.opacity(0.85))
                        .frame(width: 68, alignment: .trailing)
                }
                .frame(width: 130, alignment: .trailing)

                Text(track.formattedDuration)
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundColor(.secondary)
                    .frame(width: 64, alignment: .trailing)
            }

            if let onEdit {
                Button(action: onEdit) {
                    Image(systemName: "pencil")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(isPencilHovered ? MonoPodTheme.accentColor : .secondary.opacity(0.75))
                        .frame(width: 28, height: 28)
                        .background(
                            Circle()
                                .fill(isPencilHovered ? Color.primary.opacity(0.08) : Color.clear)
                        )
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .onHover { isPencilHovered = $0 }
                .help(LocalizationManager.shared.tr(.editSongTitle))
            } else {
                Spacer().frame(width: 28)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? MonoPodTheme.accentColor.opacity(0.16) : (isRowHovered ? Color.primary.opacity(0.04) : Color.clear))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(isSelected ? MonoPodTheme.accentColor.opacity(0.3) : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            if let onPlay {
                onPlay()
            } else {
                onEdit?()
            }
        }
        .simultaneousGesture(
            TapGesture().onEnded {
                onSelect?()
            }
        )
        .contextMenu {
            TrackContextMenu(
                track: track,
                isPlaying: isPlaying,
                onPlay: onPlay,
                onEdit: onEdit,
                onDelete: onDelete,
                onRemoveFromPlaylist: onRemoveFromPlaylist
            )
        }
        .task(id: track.id) {
            guard let mountPath else { return }
            await artworkCache.loadArtwork(for: track, mountPath: mountPath)
        }
    }
}
