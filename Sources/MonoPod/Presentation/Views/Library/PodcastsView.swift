import SwiftUI
import AppKit
import ImageIO

struct PodcastsView: View {
    let appState: AppState
    @AppStorage("podcastFilterOnlyUnplayed") private var showOnlyUnplayed: Bool = false
    @State private var selectedEpisodeForDetail: iPodTrack? = nil

    var body: some View {
        let shows = appState.podcastShows
        Group {
            if shows.isEmpty {
                emptyState
            } else if let showName = appState.selectedPodcastShow,
                      let show = shows.first(where: { $0.name == showName }) {
                PodcastShowDetailView(
                    show: show,
                    appState: appState,
                    subscriptionArtworkURL: subscriptionArtworkURLs[show.name.lowercased()],
                    showOnlyUnplayed: $showOnlyUnplayed,
                    selectedEpisodeForDetail: $selectedEpisodeForDetail
                )
            } else {
                showsGrid(shows)
            }
        }
        .sheet(item: $selectedEpisodeForDetail) { track in
            PodcastEpisodeDetailModalView(track: track, appState: appState)
        }
    }

    private var subscriptionArtworkURLs: [String: URL] {
        var urls: [String: URL] = [:]
        for subscription in appState.podcastSubscriptions {
            guard let artworkURL = subscription.artworkURL else { continue }
            let key = subscription.title.lowercased()
            if urls[key] == nil {
                urls[key] = artworkURL
            }
        }
        return urls
    }

    private var emptyState: some View {
        let loc = appState.loc
        return LibraryEmptyState(
            appState: appState,
            systemImage: "antenna.radiowaves.left.and.right",
            title: loc.tr(.noPodcastsFound),
            message: loc.tr(.noPodcastsDetail),
            noMatches: ("No podcasts match", "Nenhum podcast corresponde a")
        ) {
            Button {
                appState.openAddPodcastModal()
            } label: {
                Label(loc.tr(.addPodcast), systemImage: "plus")
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
        }
    }

    private func showsGrid(_ shows: [PodcastShowInfo]) -> some View {
        let artworkURLs = subscriptionArtworkURLs
        return ScrollView {
            LazyVGrid(columns: LibraryLayout.gridColumns, alignment: .leading, spacing: LibraryLayout.gridSpacing) {
                ForEach(shows) { show in
                    PodcastShowCardView(
                        show: show,
                        appState: appState,
                        subscriptionArtworkURL: artworkURLs[show.name.lowercased()]
                    )
                }
            }
            .padding(.horizontal, LibraryLayout.pagePadding)
            .padding(.vertical, LibraryLayout.gridSpacing)
        }
    }
}

private struct PodcastShowCardView: View {
    let show: PodcastShowInfo
    let appState: AppState
    let subscriptionArtworkURL: URL?

    var body: some View {
        let loc = appState.loc
        let unplayedCount = show.unplayedCount
        Button {
            withAnimation(MonoPodTheme.Motion.standard) {
                appState.selectedPodcastShow = show.name
            }
        } label: {
            LibraryCard(title: show.name, subtitle: show.author) {
                PodcastShowArtworkView(show: show, appState: appState, subscriptionArtworkURL: subscriptionArtworkURL)
                    .overlay(alignment: .topTrailing) {
                        if unplayedCount > 0 {
                            UnplayedCountBadge(count: unplayedCount)
                                .padding(8)
                        }
                    }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(show.name)
        .accessibilityValue(loc.tr(.unplayedBadge(unplayedCount)))
        .contextMenu { PodcastShowMenuItems(show: show, appState: appState) }
    }
}

private struct PodcastShowMenuItems: View {
    let show: PodcastShowInfo
    let appState: AppState

    var body: some View {
        let loc = appState.loc
        Button {
            appState.markAllEpisodes(in: show.name, unplayed: false)
        } label: {
            Label(loc.tr(.markAsPlayed), systemImage: "checkmark.circle")
        }

        Button {
            appState.markAllEpisodes(in: show.name, unplayed: true)
        } label: {
            Label(loc.tr(.markAsUnplayed), systemImage: "circle.fill")
        }

        if let feedURL = show.validatedFeedURL {
            Divider()

            Button {
                appState.openAddPodcastModal(withURL: feedURL)
            } label: {
                Label(loc.english("Check for New Episodes…", portuguese: "Procurar Novos Episódios…"), systemImage: "arrow.clockwise")
            }
        }
    }
}

private struct UnplayedCountBadge: View {
    let count: Int

    var body: some View {
        Text("\(count)")
            .font(.system(size: 11, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule(style: .continuous).fill(Color(nsColor: .systemBlue)))
    }
}

private struct PodcastShowDetailView: View {
    let show: PodcastShowInfo
    let appState: AppState
    let subscriptionArtworkURL: URL?
    @Binding var showOnlyUnplayed: Bool
    @Binding var selectedEpisodeForDetail: iPodTrack?

    private enum EpisodeFilter: Hashable {
        case all
        case unplayed
    }

    private var filterBinding: Binding<EpisodeFilter> {
        Binding(
            get: { showOnlyUnplayed ? .unplayed : .all },
            set: { showOnlyUnplayed = ($0 == .unplayed) }
        )
    }

    var body: some View {
        let unplayedCount = show.unplayedCount
        let episodes = showOnlyUnplayed ? show.tracks.filter(\.isUnplayed) : show.tracks
        let playableQueue = show.tracks.filter { !$0.isVideoPodcast }

        VStack(spacing: 0) {
            LibraryDetailBar(backTitle: appState.loc.tr(.podcastShows)) {
                withAnimation(MonoPodTheme.Motion.standard) { appState.selectedPodcastShow = nil }
            } actions: {
                LibraryMoreMenu {
                    PodcastShowMenuItems(show: show, appState: appState)
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: LibraryLayout.sectionSpacing) {
                    header(unplayedCount: unplayedCount, playableQueue: playableQueue)

                    VStack(spacing: 0) {
                        episodesHeader(unplayedCount: unplayedCount)
                            .padding(.horizontal, LibraryLayout.pagePadding)

                        if episodes.isEmpty {
                            allPlayedState
                        } else {
                            LazyVStack(spacing: 0) {
                                ForEach(episodes) { track in
                                    PodcastEpisodeRowView(
                                        track: track,
                                        appState: appState,
                                        playableQueue: playableQueue,
                                        onShowDetails: { selectedEpisodeForDetail = track }
                                    )
                                }
                            }
                            .padding(.horizontal, LibraryLayout.rowInset)
                            .padding(.vertical, 8)
                        }
                    }
                }
                .padding(.bottom, LibraryLayout.pagePadding)
            }
        }
    }

    private func header(unplayedCount: Int, playableQueue: [iPodTrack]) -> some View {
        let loc = appState.loc
        return LibraryDetailHeader(
            eyebrow: "Podcast",
            title: show.name,
            subtitle: show.author,
            metadata: [
                loc.count(show.totalEpisodes, english: ("episode", "episodes"), portuguese: ("episódio", "episódios")),
                unplayedCount > 0 ? loc.tr(.unplayedBadge(unplayedCount)) : nil
            ]
        ) {
            PodcastShowArtworkView(show: show, appState: appState, subscriptionArtworkURL: subscriptionArtworkURL)
        } actions: {
            if playableQueue.isEmpty, let firstVideo = show.tracks.first(where: \.isVideoPodcast) {
                Button {
                    appState.playVideoPreview(track: firstVideo)
                } label: {
                    Label(loc.tr(.playAll), systemImage: "play.fill")
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
            } else {
                PlaybackActions(tracks: playableQueue, appState: appState)
            }
        }
    }

    private func episodesHeader(unplayedCount: Int) -> some View {
        let loc = appState.loc
        return HStack {
            Text(loc.tr(.podcastEpisodes))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)

            Spacer()

            Picker(loc.english("Filter", portuguese: "Filtro"), selection: filterBinding) {
                Text(loc.english("All (\(show.totalEpisodes))", portuguese: "Todos (\(show.totalEpisodes))"))
                    .tag(EpisodeFilter.all)
                Text(loc.english("Unplayed (\(unplayedCount))", portuguese: "Não Ouvidos (\(unplayedCount))"))
                    .tag(EpisodeFilter.unplayed)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }
    }

    private var allPlayedState: some View {
        let loc = appState.loc
        return MonoPodEmptyState(
            systemImage: "checkmark.circle",
            title: loc.english("All Caught Up", portuguese: "Tudo em Dia"),
            message: loc.english("Every episode of this show has been played.", portuguese: "Todos os episódios deste show foram ouvidos.")
        ) {
            Button(loc.english("Show All Episodes", portuguese: "Mostrar Todos os Episódios")) {
                showOnlyUnplayed = false
            }
            .buttonStyle(LiquidGlassButton())
        }
        .frame(minHeight: 240)
    }

}

private struct PodcastEpisodeRowView: View {
    let track: iPodTrack
    let appState: AppState
    let playableQueue: [iPodTrack]
    let onShowDetails: () -> Void

    @State private var isHovered = false

    var body: some View {
        let loc = appState.loc
        let isCurrent = appState.player.currentTrack?.id == track.id
        let isPlaying = isCurrent && appState.player.isPlaying
        let playedToggleTitle = track.isUnplayed ? loc.tr(.markAsPlayed) : loc.tr(.markAsUnplayed)

        HStack(spacing: 12) {
            Button {
                appState.togglePodcastPlayedStatus(track: track)
            } label: {
                Circle()
                    .fill(track.isUnplayed ? Color(nsColor: .systemBlue) : Color.clear)
                    .overlay(Circle().strokeBorder(track.isUnplayed ? Color.clear : Color.secondary.opacity(0.5), lineWidth: 1))
                    .frame(width: 8, height: 8)
                    .frame(width: 16, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(playedToggleTitle)
            .accessibilityLabel(playedToggleTitle)

            LibraryPlayIndicator(
                index: nil,
                isHovered: isHovered,
                isActive: isCurrent,
                isPlaying: isPlaying,
                onPlay: play
            )

            LibraryRowTitle(
                title: track.title,
                subtitle: subtitle,
                isActive: isCurrent,
                symbol: track.isVideoPodcast ? "film" : nil
            )

            LibraryRowValue(track.formattedDuration, width: 64)

            LibraryRowValue(track.formattedSize, width: 64)

            LibraryMoreMenu { menuItems }
        }
        .libraryRow { isHovered = $0 }
        .onTapGesture(count: 2, perform: onShowDetails)
        .contextMenu { menuItems }
    }

    private var subtitle: String? {
        var parts: [String] = []
        if track.year > 0 {
            parts.append(String(track.year))
        }
        if !track.videoDescription.isEmpty {
            parts.append(track.videoDescription)
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var menuItems: some View {
        let loc = appState.loc
        Button(action: play) {
            Label(loc.tr(.playPreview), systemImage: "play.fill")
        }

        Button(action: onShowDetails) {
            Label(loc.english("Episode Details…", portuguese: "Detalhes do Episódio…"), systemImage: "info.circle")
        }

        Button {
            appState.togglePodcastPlayedStatus(track: track)
        } label: {
            Label(
                track.isUnplayed ? loc.tr(.markAsPlayed) : loc.tr(.markAsUnplayed),
                systemImage: track.isUnplayed ? "checkmark.circle" : "circle.fill"
            )
        }

        Divider()

        Button(role: .destructive) {
            appState.confirmDeleteTrack(track: track)
        } label: {
            Label(loc.english("Delete from iPod…", portuguese: "Excluir do iPod…"), systemImage: "trash")
        }
    }

    private func play() {
        if track.isVideoPodcast {
            appState.playVideoPreview(track: track)
        } else if appState.player.currentTrack?.id == track.id {
            appState.player.togglePlayPause()
        } else {
            appState.playTrackPreview(track, inQueue: playableQueue)
        }
    }
}

private struct PodcastShowArtworkView: View {
    let show: PodcastShowInfo
    let appState: AppState
    let subscriptionArtworkURL: URL?

    @State private var image: NSImage?

    private struct LoadRequest: Equatable {
        let showID: String
        let artworkURL: URL?
        let revision: Int
    }

    var body: some View {
        let cache = appState.artworkCache
        let cached = show.artworkTrack.flatMap { cache.artwork(for: $0) }
        LibraryArtwork(image: cached ?? image, symbol: "antenna.radiowaves.left.and.right")
            .task(id: LoadRequest(showID: show.id, artworkURL: subscriptionArtworkURL, revision: cache.revision)) {
                await loadArtwork(from: cache)
            }
    }

    private func loadArtwork(from cache: ArtworkCache) async {
        guard let track = show.artworkTrack, cache.artwork(for: track) == nil else { return }
        if let mountPath = appState.detector.selectedDevice?.mountPath,
           let loaded = await cache.loadArtwork(for: track, mountPath: mountPath) {
            image = loaded
            return
        }
        guard let subscriptionArtworkURL,
              let remoteImage = await RemoteArtworkLoader.image(from: subscriptionArtworkURL),
              !Task.isCancelled,
              cache.artwork(for: track) == nil else { return }
        cache.saveImage(remoteImage, for: track)
    }
}

private enum RemoteArtworkLoader {
    static let maximumByteCount = 10 * 1024 * 1024
    static let maximumPixelSize = 1200
    static let timeout: TimeInterval = 15

    static func image(from url: URL) async -> NSImage? {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else { return nil }
        guard let data = await download(url) else { return nil }
        guard let cgImage = await Task.detached(priority: .utility, operation: { decodeThumbnail(from: data) }).value else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }

    private static func download(_ url: URL) async -> Data? {
        let request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: timeout)
        guard let (bytes, response) = try? await URLSession.shared.bytes(for: request),
              let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode),
              httpResponse.expectedContentLength <= Int64(maximumByteCount) else { return nil }

        var data = Data()
        if httpResponse.expectedContentLength > 0 {
            data.reserveCapacity(Int(httpResponse.expectedContentLength))
        }
        do {
            for try await byte in bytes {
                data.append(byte)
                if data.count > maximumByteCount { return nil }
            }
        } catch {
            return nil
        }
        return data
    }

    private static func decodeThumbnail(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixelSize
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

private extension PodcastShowInfo {
    var validatedFeedURL: String? {
        guard let rawURL = tracks.first(where: { !$0.podcastRSSURL.isEmpty })?.podcastRSSURL,
              let url = URL(string: rawURL),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              url.host?.isEmpty == false else { return nil }
        return rawURL
    }
}
