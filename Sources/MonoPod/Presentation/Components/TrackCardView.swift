import AppKit
import SwiftUI

public struct TrackCardView: View {
    public let track: iPodTrack
    public let mountPath: URL?
    @ObservedObject var artworkCache: ArtworkCache
    public var onEdit: (() -> Void)?
    public var onDelete: (() -> Void)?
    public var isSelected: Bool
    public var isCurrentTrack: Bool
    public var isPlaying: Bool
    public var onSelect: (() -> Void)?
    public var onPlay: (() -> Void)?

    public init(
        track: iPodTrack,
        mountPath: URL? = nil,
        artworkCache: ArtworkCache,
        isSelected: Bool = false,
        isCurrentTrack: Bool = false,
        isPlaying: Bool = false,
        onSelect: (() -> Void)? = nil,
        onEdit: (() -> Void)? = nil,
        onDelete: (() -> Void)? = nil,
        onPlay: (() -> Void)? = nil
    ) {
        self.track = track
        self.mountPath = mountPath
        self.artworkCache = artworkCache
        self.isSelected = isSelected
        self.isCurrentTrack = isCurrentTrack
        self.isPlaying = isPlaying
        self.onSelect = onSelect
        self.onEdit = onEdit
        self.onDelete = onDelete
        self.onPlay = onPlay
    }

    @State private var isHovered: Bool = false

    public var body: some View {
        let artwork = artworkCache.artwork(for: track)
        let isCurrent = isCurrentTrack
        let isPlaying = isCurrentTrack && self.isPlaying

        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                if let artwork {
                    Image(nsImage: artwork)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(maxWidth: .infinity)
                        .aspectRatio(1, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.smallRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: MonoPodTheme.smallRadius, style: .continuous)
                                .stroke(Color.black.opacity(0.1), lineWidth: 0.5)
                        )
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: MonoPodTheme.smallRadius, style: .continuous)
                            .fill(Color.secondary.opacity(0.1))

                        Image(systemName: "music.note")
                            .font(.system(size: 32, weight: .light))
                            .foregroundColor(.secondary.opacity(0.5))
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .overlay(
                        RoundedRectangle(cornerRadius: MonoPodTheme.smallRadius, style: .continuous)
                            .stroke(Color.black.opacity(0.1), lineWidth: 0.5)
                    )
                }

                if isHovered || isCurrent {
                    Button {
                        onPlay?()
                    } label: {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(MonoPodTheme.accentColor)
                            .offset(x: isPlaying ? 0 : 1)
                            .frame(width: 44, height: 44)
                            .glassEffect(.regular.interactive(), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
            }
            .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)

            VStack(alignment: .leading, spacing: 3) {
                Text(track.title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? MonoPodTheme.accentColor : Color.primary)
                    .lineLimit(1)

                Text(track.artist)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Text("\(track.fileFormat.uppercased()) • \(track.formattedDuration)")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary.opacity(0.8))
            }
            .padding(.horizontal, 4)
            .padding(.top, 4)
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isSelected ? MonoPodTheme.accentColor.opacity(0.12) : (isHovered ? Color.primary.opacity(0.04) : Color.clear))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isSelected ? MonoPodTheme.accentColor : Color.clear, lineWidth: 1.5)
        )
        .onHover { isHovered = $0 }
        .animation(MonoPodTheme.Motion.quick, value: isHovered)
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
                onDelete: onDelete
            )
        }
        .task(id: track.id) {
            guard let mountPath else { return }
            await artworkCache.loadArtwork(for: track, mountPath: mountPath)
        }
    }
}
