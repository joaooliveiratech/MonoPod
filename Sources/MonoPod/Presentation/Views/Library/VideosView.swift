import SwiftUI
import AVKit

struct VideosView: View {
    @Bindable var appState: AppState

    private static let sectionOrder: [VideoKind] = [.movie, .tvShow, .musicVideo, .none]

    var body: some View {
        let library = appState.allVideosList
        let videos = appState.filteredVideosList
        VStack(spacing: 0) {
            filterBar(counts: Self.counts(for: library))

            if let previewTrack = appState.previewVideoTrack {
                previewPane(for: previewTrack)
            }

            if videos.isEmpty {
                emptyState(libraryIsEmpty: library.isEmpty)
            } else if appState.displayMode == .grid {
                videoGrid(videos)
            } else {
                videoTable(videos)
            }
        }
    }

    private static func counts(for videos: [iPodTrack]) -> [VideoFilter: Int] {
        var counts: [VideoFilter: Int] = [.all: videos.count]
        for video in videos {
            switch video.videoKind {
            case .movie: counts[.movies, default: 0] += 1
            case .tvShow: counts[.tvShows, default: 0] += 1
            case .musicVideo: counts[.musicVideos, default: 0] += 1
            case .none: break
            }
        }
        return counts
    }

    private func filterBar(counts: [VideoFilter: Int]) -> some View {
        let loc = appState.loc
        return LibrarySummaryBar {
            Picker(loc.english("Video Type", portuguese: "Tipo de Vídeo"), selection: $appState.selectedVideoFilter) {
                ForEach(VideoFilter.allCases) { filter in
                    Text("\(filter.title(loc: loc)) (\(counts[filter] ?? 0))")
                        .tag(filter)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        } trailing: {}
    }

    private func previewPane(for track: iPodTrack) -> some View {
        let loc = appState.loc
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)

                    if let subtitle = track.videoSubtitle {
                        Text(subtitle)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                Button {
                    appState.stopVideoPreview()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.primary.opacity(0.08)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(loc.tr(.closePreview))
                .accessibilityLabel(loc.tr(.closePreview))
            }

            VideoPlayerView(player: appState.videoPlayer, showsInlineControls: true)
                .frame(maxWidth: .infinity)
                .frame(height: 280)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous))
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
        .transition(.opacity)
    }

    private func emptyState(libraryIsEmpty: Bool) -> some View {
        let loc = appState.loc
        return LibraryEmptyState(
            appState: appState,
            systemImage: libraryIsEmpty ? "film.stack" : appState.selectedVideoFilter.iconName,
            title: libraryIsEmpty ? loc.tr(.noVideosFound) : appState.selectedVideoFilter.title(loc: loc),
            message: libraryIsEmpty
                ? loc.tr(.noVideosDetail)
                : loc.english("There are no videos of this type on your iPod.", portuguese: "Não há vídeos deste tipo no seu iPod."),
            noMatches: ("No videos match", "Nenhum vídeo corresponde a")
        ) {
            if libraryIsEmpty {
                Button {
                    appState.openAddVideoModal()
                } label: {
                    Label(loc.tr(.addVideos), systemImage: "plus")
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
            }
        }
    }

    private func videoGrid(_ videos: [iPodTrack]) -> some View {
        let sections = sections(for: videos)
        let showsHeaders = sections.count > 1
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: LibraryLayout.sectionSpacing) {
                ForEach(sections, id: \.kind) { section in
                    VStack(alignment: .leading, spacing: 12) {
                        if showsHeaders {
                            Text(sectionTitle(for: section.kind))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, LibraryLayout.pagePadding)
                        }

                        VideoGrid(videos: section.videos, appState: appState)
                    }
                }
            }
            .padding(.bottom, LibraryLayout.pagePadding)
        }
    }

    private func videoTable(_ videos: [iPodTrack]) -> some View {
        let loc = appState.loc
        return LibraryTable {
            HStack(spacing: 12) {
                Text(verbatim: "#")
                    .frame(width: 28)
                Text(loc.tr(.colTitle))
                    .padding(.leading, 76)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(loc.english("Kind", portuguese: "Tipo"))
                    .frame(width: 110, alignment: .leading)
                Text(loc.tr(.colDuration))
                    .frame(width: 64, alignment: .trailing)
                Text(loc.tr(.colFormat))
                    .frame(width: 56, alignment: .trailing)
                Color.clear.frame(width: 24, height: 1)
            }
            .libraryTableHeader()
        } rows: {
            VideoRows(videos: videos, appState: appState)
        }
    }

    private struct VideoSection {
        let kind: VideoKind
        let videos: [iPodTrack]
    }

    private func sections(for videos: [iPodTrack]) -> [VideoSection] {
        let grouped = Dictionary(grouping: videos, by: \.videoKind)
        return Self.sectionOrder.compactMap { kind in
            guard let videos = grouped[kind], !videos.isEmpty else { return nil }
            return VideoSection(kind: kind, videos: videos)
        }
    }

    private func sectionTitle(for kind: VideoKind) -> String {
        kind == .none
            ? appState.loc.english("Other Videos", portuguese: "Outros Vídeos")
            : kind.title(loc: appState.loc)
    }

}

struct VideoCardView: View {
    let video: iPodTrack
    let appState: AppState
    var playlist: iPodPlaylist?

    var body: some View {
        let isPlaying = appState.previewVideoTrack?.id == video.id
        LibraryCard(
            title: video.title,
            subtitle: video.videoSubtitle ?? video.formattedDuration,
            aspectRatio: video.videoKind.artworkAspectRatio,
            isSelected: appState.isTrackSelected(video),
            isActive: isPlaying,
            isPlaying: isPlaying,
            onPlay: { appState.toggleVideoPreview(of: video) }
        ) {
            TrackArtwork(track: video, appState: appState, symbol: video.videoKind.iconName)
        }
        .mediaItemGestures(
            onSelect: { appState.selectTrackFromClick(video, in: []) },
            onOpen: { appState.toggleVideoPreview(of: video) }
        )
        .contextMenu {
            VideoContextMenuItems(video: video, appState: appState, playlist: playlist)
        }
    }
}

struct VideoRowView: View {
    let video: iPodTrack
    let index: Int
    let appState: AppState
    var playlist: iPodPlaylist?

    @State private var isHovered = false

    var body: some View {
        let loc = appState.loc
        let isPlaying = appState.previewVideoTrack?.id == video.id

        HStack(spacing: 12) {
            LibraryPlayIndicator(
                index: index,
                isHovered: isHovered,
                isActive: isPlaying,
                isPlaying: isPlaying,
                onPlay: { appState.toggleVideoPreview(of: video) }
            )

            TrackArtwork(track: video, appState: appState, symbol: video.videoKind.iconName, cornerRadius: MonoPodTheme.badgeRadius)
                .frame(width: 64, height: LibraryLayout.rowArtworkSize)

            LibraryRowTitle(title: video.title, subtitle: video.videoSubtitle, isActive: isPlaying)

            Label(loc.english(video.videoKind.titleEN, portuguese: video.videoKind.titlePT), systemImage: video.videoKind.iconName)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: 110, alignment: .leading)

            LibraryRowValue(video.formattedDuration, width: 64)

            LibraryRowValue(video.fileFormat.uppercased(), width: 56)

            LibraryMoreMenu {
                VideoContextMenuItems(video: video, appState: appState, playlist: playlist)
            }
        }
        .libraryRow(isSelected: appState.isTrackSelected(video)) { isHovered = $0 }
        .mediaItemGestures(
            onSelect: { appState.selectTrackFromClick(video, in: []) },
            onOpen: { appState.toggleVideoPreview(of: video) }
        )
        .contextMenu {
            VideoContextMenuItems(video: video, appState: appState, playlist: playlist)
        }
    }
}

private struct VideoContextMenuItems: View {
    let video: iPodTrack
    let appState: AppState
    let playlist: iPodPlaylist?

    var body: some View {
        let loc = appState.loc
        let isPlaying = appState.previewVideoTrack?.id == video.id
        Button {
            appState.toggleVideoPreview(of: video)
        } label: {
            Label(isPlaying ? loc.tr(.pausePreview) : loc.tr(.videoPreview), systemImage: isPlaying ? "pause.fill" : "play.fill")
        }

        VideoPlaylistMenu(video: video, appState: appState)

        Button {
            appState.openEditVideoModal(for: video)
        } label: {
            Label(loc.english("Edit Metadata…", portuguese: "Editar Metadados…"), systemImage: "pencil")
        }

        Button {
            appState.selectedTrackIDs = [video.id]
            appState.openArtworkSearchModal(scope: .selectedOnly, category: .videos)
        } label: {
            Label(loc.english("Find Poster Online…", portuguese: "Buscar Pôster Online…"), systemImage: "sparkles")
        }

        Divider()

        if let playlist {
            Button(role: .destructive) {
                appState.removeTrackFromPlaylist(trackID: video.id, playlist: playlist)
            } label: {
                Label(loc.tr(.removeFromPlaylist), systemImage: "minus.circle")
            }
        }

        Button(role: .destructive) {
            appState.confirmDeleteTrack(track: video)
        } label: {
            Label(loc.english("Delete Video…", portuguese: "Excluir Vídeo…"), systemImage: "trash")
        }
    }
}

private struct VideoPlaylistMenu: View {
    let video: iPodTrack
    let appState: AppState

    var body: some View {
        let loc = appState.loc
        let playlists = appState.videoPlaylistsList
        Menu {
            Button {
                appState.openNewVideoPlaylistModal()
            } label: {
                Label(loc.english("New Video Playlist…", portuguese: "Nova Playlist de Vídeo…"), systemImage: "plus")
            }

            if !playlists.isEmpty {
                Divider()

                ForEach(playlists) { playlist in
                    let containsVideo = playlist.trackIDs.contains(video.id)
                    Button {
                        if containsVideo {
                            appState.removeTrackFromPlaylist(trackID: video.id, playlist: playlist)
                        } else {
                            appState.addTracksToPlaylist(trackIDs: [video.id], playlist: playlist)
                        }
                    } label: {
                        if containsVideo {
                            Label(playlist.name, systemImage: "checkmark")
                        } else {
                            Text(playlist.name)
                        }
                    }
                }
            }
        } label: {
            Label(loc.tr(.addToPlaylist), systemImage: "text.badge.plus")
        }
    }
}

extension VideoKind {
    var usesPosterArtwork: Bool {
        self == .movie || self == .tvShow
    }

    var artworkAspectRatio: CGFloat {
        usesPosterArtwork ? 2.0 / 3.0 : 16.0 / 9.0
    }
}

private extension iPodTrack {
    static let placeholderArtistNames: Set<String> = ["Filme", "Vídeo", "Movie", "Video", "Unknown Artist"]

    var videoSubtitle: String? {
        if videoKind == .tvShow && (!tvShow.isEmpty || seasonNumber > 0) {
            let episodeCode = "S\(seasonNumber) E\(episodeNumber)"
            return tvShow.isEmpty ? episodeCode : "\(tvShow) · \(episodeCode)"
        }
        if !artist.isEmpty && !Self.placeholderArtistNames.contains(artist) {
            return artist
        }
        return year > 0 ? String(year) : nil
    }
}
