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
    public var isCurrentTrack: Bool
    public var isPlaying: Bool
    public var onSelect: (() -> Void)?
    public var onPlay: (() -> Void)?

    public init(
        track: iPodTrack,
        index: Int,
        mountPath: URL? = nil,
        artworkCache: ArtworkCache,
        isSelected: Bool = false,
        isCurrentTrack: Bool = false,
        isPlaying: Bool = false,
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
        self.isCurrentTrack = isCurrentTrack
        self.isPlaying = isPlaying
        self.onSelect = onSelect
        self.onEdit = onEdit
        self.onDelete = onDelete
        self.onRemoveFromPlaylist = onRemoveFromPlaylist
        self.onPlay = onPlay
    }

    @State private var isPencilHovered: Bool = false
    @State private var isRowHovered: Bool = false

    public var body: some View {
        let artwork = artworkCache.artwork(for: track)
        let isCurrent = isCurrentTrack
        let isPlaying = isCurrentTrack && self.isPlaying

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

                MonoPodArtworkThumbnail(
                    image: artwork,
                    fallbackSymbol: "music.note",
                    size: 40,
                    cornerRadius: MonoPodTheme.badgeRadius,
                    tint: MonoPodTheme.accentColor
                )
                .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)

                VStack(alignment: .leading, spacing: 4) {
                    Text(track.title)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isCurrent ? MonoPodTheme.accentColor : Color.primary)
                        .lineLimit(1)

                    Text(track.artist)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(track.album)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(width: 180, alignment: .leading)

                HStack(spacing: 6) {
                    if track.hasLyrics {
                        Image(systemName: "quote.bubble.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(MonoPodTheme.accentColor.opacity(0.85))
                            .help(LocalizationManager.shared.tr(.lyrics))
                    }

                    MonoPodBadge(
                        track.fileFormat.lowercased() == "alac" ? "ALAC" : track.fileFormat.uppercased(),
                        tint: track.fileFormat.lowercased() == "alac" ? Color(nsColor: .systemGreen) : .secondary
                    )

                    Text(track.formattedBitrate)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary.opacity(0.85))
                        .frame(width: 68, alignment: .trailing)
                }
                .frame(width: 130, alignment: .trailing)

                Text(track.formattedDuration)
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(.secondary)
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
                .fill(isSelected ? MonoPodTheme.accentColor.opacity(0.11) : (isRowHovered ? Color.primary.opacity(0.045) : Color.clear))
        )
        .overlay(alignment: .leading) {
            if isSelected {
                Capsule(style: .continuous)
                    .fill(MonoPodTheme.accentColor)
                    .frame(width: 3, height: 22)
                    .padding(.leading, 2)
            }
        }
        .onHover { isRowHovered = $0 }
        .animation(MonoPodTheme.Motion.quick, value: isRowHovered)
        .animation(MonoPodTheme.Motion.quick, value: isSelected)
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
