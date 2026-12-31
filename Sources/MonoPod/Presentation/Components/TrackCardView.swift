import SwiftUI

struct TrackCardView: View {
    let track: iPodTrack
    let queue: [iPodTrack]
    let appState: AppState
    var playlist: iPodPlaylist?

    var body: some View {
        let isCurrent = appState.player.currentTrack?.id == track.id
        LibraryCard(
            title: track.title,
            subtitle: track.artist,
            caption: "\(track.fileFormat.uppercased()) · \(track.formattedDuration)",
            isSelected: appState.isTrackSelected(track),
            isActive: isCurrent,
            isPlaying: isCurrent && appState.player.isPlaying,
            onPlay: { appState.togglePlayback(of: track, inQueue: queue) }
        ) {
            TrackArtwork(track: track, appState: appState)
        }
        .mediaItemGestures(
            onSelect: { appState.selectTrackFromClick(track, in: queue) },
            onOpen: { appState.playTrackPreview(track, inQueue: queue) }
        )
        .contextMenu {
            TrackContextMenu(track: track, queue: queue, appState: appState, playlist: playlist)
        }
    }
}
