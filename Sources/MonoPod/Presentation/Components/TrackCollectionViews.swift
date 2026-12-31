import SwiftUI

struct TrackGrid: View {
    let tracks: [iPodTrack]
    let appState: AppState
    var playlist: iPodPlaylist?

    var body: some View {
        LazyVGrid(columns: LibraryLayout.gridColumns, alignment: .leading, spacing: LibraryLayout.gridSpacing) {
            ForEach(tracks) { track in
                TrackCardView(track: track, queue: tracks, appState: appState, playlist: playlist)
            }
        }
        .padding(.horizontal, LibraryLayout.pagePadding)
        .padding(.vertical, LibraryLayout.gridSpacing)
    }
}

struct TrackRows: View {
    let tracks: [iPodTrack]
    let appState: AppState
    var playlist: iPodPlaylist?

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                TrackRowView(track: track, index: index + 1, queue: tracks, appState: appState, playlist: playlist)
            }
        }
        .padding(.horizontal, LibraryLayout.rowInset)
        .padding(.vertical, 8)
    }
}

struct TrackTableHeader: View {
    enum LeadingColumn {
        case selection
        case trackNumber
    }

    let tracks: [iPodTrack]
    let appState: AppState
    var leading: LeadingColumn = .selection

    var body: some View {
        let loc = appState.loc
        HStack(spacing: 12) {
            Group {
                switch leading {
                case .selection:
                    selectionToggle
                case .trackNumber:
                    sortHeader(loc.tr(.colIndex), field: .trackNumber, alignment: .trailing)
                }
            }
            .frame(width: 28)

            sortHeader(loc.tr(.colTitle), field: .title)
                .padding(.leading, LibraryLayout.rowArtworkSize + 12)
                .frame(maxWidth: .infinity, alignment: .leading)

            sortHeader(loc.tr(.colAlbum), field: .album)
                .frame(width: 180)

            sortHeader(loc.tr(.colFormat), field: .fileFormat, alignment: .trailing)
                .frame(width: 136)

            sortHeader(loc.tr(.colDuration), field: .duration, alignment: .trailing)
                .frame(width: 64)

            Color.clear.frame(width: 24, height: 1)
        }
        .libraryTableHeader()
    }

    private var selectionToggle: some View {
        let loc = appState.loc
        let selectedIDs = appState.selectedTrackIDs
        let hasSelection = !selectedIDs.isEmpty && tracks.contains { selectedIDs.contains($0.id) }
        let isAllSelected = hasSelection && tracks.allSatisfy { selectedIDs.contains($0.id) }
        let label = hasSelection
            ? loc.english("Deselect all", portuguese: "Desmarcar todas")
            : loc.english("Select all visible songs", portuguese: "Selecionar todas as músicas visíveis")
        return Button {
            withAnimation(MonoPodTheme.Motion.quick) {
                if hasSelection {
                    appState.clearTrackSelection()
                } else {
                    appState.selectAllTracks()
                }
            }
        } label: {
            Image(systemName: isAllSelected ? "checkmark.circle.fill" : (hasSelection ? "minus.circle.fill" : "circle"))
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(hasSelection ? MonoPodTheme.accentColor : Color.secondary)
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    private func sortHeader(_ title: String, field: TrackSortField, alignment: Alignment = .leading) -> some View {
        MonoPodSortableColumnHeader(
            title,
            isActive: appState.sortField == field,
            isAscending: appState.sortAscending,
            alignment: alignment
        ) {
            appState.toggleSort(by: field)
        }
    }
}

struct VideoGrid: View {
    let videos: [iPodTrack]
    let appState: AppState
    var playlist: iPodPlaylist?

    var body: some View {
        let usesPosters = videos.allSatisfy(\.videoKind.usesPosterArtwork)
        LazyVGrid(
            columns: usesPosters ? LibraryLayout.gridColumns : LibraryLayout.widescreenGridColumns,
            alignment: .leading,
            spacing: LibraryLayout.gridSpacing
        ) {
            ForEach(videos) { video in
                VideoCardView(video: video, appState: appState, playlist: playlist)
            }
        }
        .padding(.horizontal, LibraryLayout.pagePadding)
    }
}

struct VideoRows: View {
    let videos: [iPodTrack]
    let appState: AppState
    var playlist: iPodPlaylist?

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(videos.enumerated()), id: \.element.id) { index, video in
                VideoRowView(video: video, index: index + 1, appState: appState, playlist: playlist)
            }
        }
        .padding(.horizontal, LibraryLayout.rowInset)
        .padding(.vertical, 8)
    }
}
