import SwiftUI
import AVKit

public struct VideosView: View {
    @ObservedObject var appState: AppState

    private static let posterColumns = [GridItem(.adaptive(minimum: 160), spacing: 20)]
    private static let widescreenColumns = [GridItem(.adaptive(minimum: 240), spacing: 20)]
    private static let sectionOrder: [VideoKind] = [.movie, .tvShow, .musicVideo, .none]

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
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
        return HStack {
            Picker(loc.english("Video Type", portuguese: "Tipo de Vídeo"), selection: $appState.selectedVideoFilter) {
                ForEach(VideoFilter.allCases) { filter in
                    Text("\(filter.title(loc: loc)) (\(counts[filter] ?? 0))")
                        .tag(filter)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()

            Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 12)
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

    @ViewBuilder
    private func emptyState(libraryIsEmpty: Bool) -> some View {
        let loc = appState.loc
        let query = appState.searchQuery.trimmingCharacters(in: .whitespaces)
        if libraryIsEmpty {
            MonoPodEmptyState(
                systemImage: "film.stack",
                title: loc.tr(.noVideosFound),
                message: loc.tr(.noVideosDetail)
            ) {
                Button {
                    appState.openAddVideoModal()
                } label: {
                    Label(loc.tr(.addVideos), systemImage: "plus")
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
            }
        } else if !query.isEmpty {
            MonoPodEmptyState(
                systemImage: "magnifyingglass",
                title: loc.english("No Results", portuguese: "Nenhum Resultado"),
                message: loc.english("No videos match “\(query)”.", portuguese: "Nenhum vídeo corresponde a “\(query)”.")
            ) {
                Button(loc.english("Clear Search", portuguese: "Limpar Busca")) {
                    appState.searchQuery = ""
                }
                .buttonStyle(LiquidGlassButton(isProminent: false))
            }
        } else {
            MonoPodEmptyState(
                systemImage: appState.selectedVideoFilter.iconName,
                title: appState.selectedVideoFilter.title(loc: loc),
                message: loc.english("There are no videos of this type on your iPod.", portuguese: "Não há vídeos deste tipo no seu iPod.")
            )
        }
    }

    private func videoGrid(_ videos: [iPodTrack]) -> some View {
        let sections = sections(for: videos)
        let showsHeaders = sections.count > 1
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                ForEach(sections, id: \.kind) { section in
                    VStack(alignment: .leading, spacing: 12) {
                        if showsHeaders {
                            Text(sectionTitle(for: section.kind))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }

                        LazyVGrid(
                            columns: section.kind.usesPosterArtwork ? Self.posterColumns : Self.widescreenColumns,
                            alignment: .leading,
                            spacing: 20
                        ) {
                            ForEach(section.videos) { video in
                                VideoCardView(
                                    video: video,
                                    mountPath: appState.detector.selectedDevice?.mountPath,
                                    artworkCache: appState.artworkCache,
                                    isSelected: isSelected(video),
                                    isPlaying: appState.previewVideoTrack?.id == video.id,
                                    onSelect: { select(video) },
                                    onPlay: { togglePreview(video) },
                                    onEdit: { appState.openEditVideoModal(for: video) },
                                    onDelete: { appState.confirmDeleteTrack(track: video) }
                                )
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
    }

    private func videoTable(_ videos: [iPodTrack]) -> some View {
        let loc = appState.loc
        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text(verbatim: "#")
                    .frame(width: 28, alignment: .trailing)
                Text(loc.tr(.colTitle))
                    .padding(.leading, 76)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(loc.english("Kind", portuguese: "Tipo"))
                    .frame(width: 110, alignment: .leading)
                Text(loc.tr(.colDuration))
                    .frame(width: 64, alignment: .trailing)
                Text(loc.tr(.colFormat))
                    .frame(width: 56, alignment: .trailing)
                Spacer()
                    .frame(width: 56)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 24)
            .padding(.vertical, 6)

            Divider()

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(videos.enumerated()), id: \.element.id) { index, video in
                        VideoRowView(
                            video: video,
                            index: index + 1,
                            mountPath: appState.detector.selectedDevice?.mountPath,
                            artworkCache: appState.artworkCache,
                            isSelected: isSelected(video),
                            isPlaying: appState.previewVideoTrack?.id == video.id,
                            onSelect: { select(video) },
                            onPlay: { togglePreview(video) },
                            onEdit: { appState.openEditVideoModal(for: video) },
                            onDelete: { appState.confirmDeleteTrack(track: video) }
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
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

    private func isSelected(_ video: iPodTrack) -> Bool {
        appState.selectedTrackIDs.contains(video.id) || appState.selectedTrackID == video.id
    }

    private func select(_ video: iPodTrack) {
        appState.selectTrack(video.id, toggle: NSEvent.modifierFlags.contains(.command))
    }

    private func togglePreview(_ video: iPodTrack) {
        if appState.previewVideoTrack?.id == video.id {
            appState.stopVideoPreview()
        } else {
            appState.playVideoPreview(track: video)
        }
    }
}

public struct VideoCardView: View {
    public let video: iPodTrack
    public let mountPath: URL?
    @ObservedObject var artworkCache: ArtworkCache
    public var isSelected: Bool = false
    public let isPlaying: Bool
    public var onSelect: (() -> Void)? = nil
    public let onPlay: () -> Void
    public let onEdit: () -> Void
    public let onDelete: () -> Void

    @State private var isHovered: Bool = false

    public var body: some View {
        let loc = LocalizationManager.shared
        let playTitle = isPlaying ? loc.tr(.pausePreview) : loc.tr(.playPreview)
        VStack(alignment: .leading, spacing: 8) {
            VideoArtworkView(image: artworkCache.artwork(for: video), kind: video.videoKind, cornerRadius: MonoPodTheme.cardRadius)
                .aspectRatio(video.videoKind.artworkAspectRatio, contentMode: .fit)
                .overlay {
                    if isHovered || isPlaying {
                        ZStack {
                            RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
                                .fill(Color.black.opacity(0.3))

                            Button(action: onPlay) {
                                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 40, height: 40)
                                    .background(Circle().fill(.ultraThinMaterial))
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .help(playTitle)
                            .accessibilityLabel(playTitle)
                        }
                        .transition(.opacity)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
                        .strokeBorder(isSelected ? MonoPodTheme.accentColor : Color.clear, lineWidth: 2)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(video.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(video.videoSubtitle ?? video.formattedDuration)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: onPlay)
        .simultaneousGesture(TapGesture().onEnded { onSelect?() })
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.15)) {
                isHovered = hovering
            }
        }
        .contextMenu {
            VideoContextMenuItems(video: video, isPlaying: isPlaying, onPlay: onPlay, onEdit: onEdit, onDelete: onDelete)
        }
        .task(id: video.id) {
            guard let mountPath else { return }
            await artworkCache.loadArtwork(for: video, mountPath: mountPath)
        }
    }
}

public struct VideoRowView: View {
    public let video: iPodTrack
    public let index: Int
    public let mountPath: URL?
    @ObservedObject var artworkCache: ArtworkCache
    public var isSelected: Bool = false
    public let isPlaying: Bool
    public var onSelect: (() -> Void)? = nil
    public let onPlay: () -> Void
    public let onEdit: () -> Void
    public let onDelete: () -> Void

    @State private var isHovered: Bool = false

    public var body: some View {
        let loc = LocalizationManager.shared
        let playTitle = isPlaying ? loc.tr(.pausePreview) : loc.tr(.playPreview)
        let editTitle = loc.english("Edit Metadata", portuguese: "Editar Metadados")
        let deleteTitle = loc.english("Delete Video", portuguese: "Excluir Vídeo")

        HStack(spacing: 12) {
            ZStack {
                if isHovered || isPlaying {
                    Button(action: onPlay) {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(MonoPodTheme.accentColor)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(playTitle)
                    .accessibilityLabel(playTitle)
                } else {
                    Text("\(index)")
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 28, alignment: .trailing)

            VideoArtworkView(image: artworkCache.artwork(for: video), kind: video.videoKind, cornerRadius: MonoPodTheme.smallRadius)
                .frame(width: 64, height: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text(video.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isSelected || isPlaying ? AnyShapeStyle(MonoPodTheme.accentColor) : AnyShapeStyle(.primary))
                    .lineLimit(1)

                if let subtitle = video.videoSubtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Label(video.videoKind.displayTitle(loc: loc), systemImage: video.videoKind.iconName)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: 110, alignment: .leading)

            Text(video.formattedDuration)
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .trailing)

            Text(video.fileFormat.uppercased())
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .trailing)

            HStack(spacing: 4) {
                Button(action: onEdit) {
                    Image(systemName: "pencil")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(editTitle)
                .accessibilityLabel(editTitle)

                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.system(size: 12))
                        .foregroundStyle(Color(nsColor: .systemRed))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(deleteTitle)
                .accessibilityLabel(deleteTitle)
            }
            .frame(width: 56, alignment: .trailing)
            .opacity(isHovered || isSelected ? 1 : 0)
        }
        .padding(.horizontal, 8)
        .frame(height: 44)
        .background(
            RoundedRectangle(cornerRadius: MonoPodTheme.smallRadius, style: .continuous)
                .fill(isSelected ? MonoPodTheme.accentColor.opacity(0.16) : (isHovered ? Color.primary.opacity(0.04) : Color.clear))
        )
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: onPlay)
        .simultaneousGesture(TapGesture().onEnded { onSelect?() })
        .onHover { isHovered = $0 }
        .contextMenu {
            VideoContextMenuItems(video: video, isPlaying: isPlaying, onPlay: onPlay, onEdit: onEdit, onDelete: onDelete)
        }
        .task(id: video.id) {
            guard let mountPath else { return }
            await artworkCache.loadArtwork(for: video, mountPath: mountPath)
        }
    }
}

private struct VideoArtworkView: View {
    let image: NSImage?
    let kind: VideoKind
    let cornerRadius: CGFloat

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Rectangle()
                    .fill(.quaternary)
                    .overlay(
                        Image(systemName: kind.iconName)
                            .font(.system(size: cornerRadius > MonoPodTheme.smallRadius ? 28 : 13))
                            .foregroundStyle(.tertiary)
                    )
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(MonoPodTheme.subtleBorder, lineWidth: 0.5)
        )
        .accessibilityHidden(true)
    }
}

private struct VideoContextMenuItems: View {
    let video: iPodTrack
    let isPlaying: Bool
    let onPlay: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        let loc = LocalizationManager.shared
        Button(action: onPlay) {
            Label(isPlaying ? loc.tr(.pausePreview) : loc.tr(.videoPreview), systemImage: isPlaying ? "pause.fill" : "play.fill")
        }

        VideoPlaylistMenu(video: video)

        Button(action: onEdit) {
            Label(loc.english("Edit Metadata…", portuguese: "Editar Metadados…"), systemImage: "pencil")
        }

        Button {
            AppState.shared.selectedTrackIDs = [video.id]
            AppState.shared.openArtworkSearchModal(scope: .selectedOnly, category: .videos)
        } label: {
            Label(loc.english("Find Poster Online…", portuguese: "Buscar Pôster Online…"), systemImage: "sparkles")
        }

        Divider()

        Button(role: .destructive, action: onDelete) {
            Label(loc.english("Delete Video…", portuguese: "Excluir Vídeo…"), systemImage: "trash")
        }
    }
}

private struct VideoPlaylistMenu: View {
    let video: iPodTrack

    var body: some View {
        let appState = AppState.shared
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

private extension VideoKind {
    var usesPosterArtwork: Bool {
        self == .movie || self == .tvShow
    }

    var artworkAspectRatio: CGFloat {
        usesPosterArtwork ? 2.0 / 3.0 : 16.0 / 9.0
    }

    @MainActor
    func displayTitle(loc: LocalizationManager) -> String {
        loc.language == .portuguese ? titlePT : titleEN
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
