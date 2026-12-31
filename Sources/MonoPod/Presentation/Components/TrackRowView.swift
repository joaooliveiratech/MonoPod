import SwiftUI

struct TrackRowView: View {
    let track: iPodTrack
    let index: Int
    let queue: [iPodTrack]
    let appState: AppState
    var playlist: iPodPlaylist?

    @State private var isHovered = false

    var body: some View {
        let loc = appState.loc
        let isCurrent = appState.player.currentTrack?.id == track.id
        let isLossless = track.fileFormat.lowercased() == "alac"

        HStack(spacing: 12) {
            LibraryPlayIndicator(
                index: index,
                isHovered: isHovered,
                isActive: isCurrent,
                isPlaying: isCurrent && appState.player.isPlaying,
                onPlay: { appState.togglePlayback(of: track, inQueue: queue) }
            )

            TrackArtwork(track: track, appState: appState, cornerRadius: MonoPodTheme.badgeRadius)
                .frame(width: LibraryLayout.rowArtworkSize, height: LibraryLayout.rowArtworkSize)

            LibraryRowTitle(title: track.title, subtitle: track.artist, isActive: isCurrent)

            LibraryRowValue(track.album, width: 180, alignment: .leading)

            HStack(spacing: 6) {
                if track.hasLyrics {
                    Image(systemName: "quote.bubble.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(MonoPodTheme.accentColor)
                        .help(loc.tr(.lyrics))
                }

                MonoPodBadge(track.fileFormat.uppercased(), tint: isLossless ? Color(nsColor: .systemGreen) : .secondary)

                LibraryRowValue(track.formattedBitrate, width: 60)
            }
            .frame(width: 136, alignment: .trailing)

            LibraryRowValue(track.formattedDuration, width: 64)

            Button {
                appState.openEditModal(for: track)
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(isHovered ? 1 : 0.5)
            .help(loc.tr(.editSongTitle))
            .accessibilityLabel(loc.tr(.editSongTitle))
        }
        .libraryRow(isSelected: appState.isTrackSelected(track)) { isHovered = $0 }
        .mediaItemGestures(
            onSelect: { appState.selectTrackFromClick(track, in: queue) },
            onOpen: { appState.playTrackPreview(track, inQueue: queue) }
        )
        .contextMenu {
            TrackContextMenu(track: track, queue: queue, appState: appState, playlist: playlist)
        }
    }
}
