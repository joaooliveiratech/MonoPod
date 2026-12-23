import SwiftUI
import AppKit
import ImageIO

public struct PodcastsView: View {
    @ObservedObject var appState: AppState
    @AppStorage("podcastFilterOnlyUnplayed") private var showOnlyUnplayed: Bool = false
    @State private var selectedEpisodeForDetail: iPodTrack? = nil

    private static let gridColumns = [GridItem(.adaptive(minimum: 160), spacing: 20)]

    public var body: some View {
        let shows = appState.podcastShows
        Group {
            if shows.isEmpty {
                emptyState
            } else if let showName = appState.selectedPodcastShow,
                      let show = shows.first(where: { $0.name == showName }) {
                PodcastShowDetailView(
                    show: show,
                    appState: appState,
                    artworkCache: appState.artworkCache,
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

    @ViewBuilder
    private var emptyState: some View {
        let loc = appState.loc
        let query = appState.searchQuery.trimmingCharacters(in: .whitespaces)
        if query.isEmpty {
            MonoPodEmptyState(
                systemImage: "antenna.radiowaves.left.and.right",
                title: loc.tr(.noPodcastsFound),
                message: loc.tr(.noPodcastsDetail)
            ) {
                Button {
                    appState.openAddPodcastModal()
                } label: {
                    Label(loc.tr(.addPodcast), systemImage: "plus")
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
            }
        } else {
            MonoPodEmptyState(
                systemImage: "magnifyingglass",
                title: loc.english("No Results", portuguese: "Nenhum Resultado"),
                message: loc.english("No podcasts match “\(query)”.", portuguese: "Nenhum podcast corresponde a “\(query)”.")
            ) {
                Button(loc.english("Clear Search", portuguese: "Limpar Busca")) {
                    appState.searchQuery = ""
                }
                .buttonStyle(LiquidGlassButton(isProminent: false))
            }
        }
    }

    private func showsGrid(_ shows: [PodcastShowInfo]) -> some View {
        let artworkURLs = subscriptionArtworkURLs
        return ScrollView {
            LazyVGrid(columns: Self.gridColumns, alignment: .leading, spacing: 20) {
                ForEach(shows) { show in
                    PodcastShowCardView(
                        show: show,
                        appState: appState,
                        artworkCache: appState.artworkCache,
                        subscriptionArtworkURL: artworkURLs[show.name.lowercased()]
                    )
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 24)
        }
    }
}

private struct PodcastShowCardView: View {
    let show: PodcastShowInfo
    @ObservedObject var appState: AppState
    let artworkCache: ArtworkCache
    let subscriptionArtworkURL: URL?

    var body: some View {
        let loc = appState.loc
        let unplayedCount = show.unplayedCount
        Button {
            withAnimation(.easeOut(duration: 0.2)) {
                appState.selectedPodcastShow = show.name
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                PodcastShowArtworkView(
                    show: show,
                    artworkCache: artworkCache,
                    mountPath: appState.detector.selectedDevice?.mountPath,
                    subscriptionArtworkURL: subscriptionArtworkURL
                )
                .aspectRatio(1, contentMode: .fit)
                .overlay(alignment: .topTrailing) {
                    if unplayedCount > 0 {
                        UnplayedCountBadge(count: unplayedCount)
                            .padding(8)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(show.name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(show.author)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(show.name)
        .accessibilityValue(loc.tr(.unplayedBadge(unplayedCount)))
        .contextMenu {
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
    @ObservedObject var appState: AppState
    let artworkCache: ArtworkCache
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

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                backButton
                    .padding(.bottom, 16)

                header(unplayedCount: unplayedCount, playableQueue: playableQueue)
                    .padding(.bottom, 24)

                episodesHeader(unplayedCount: unplayedCount)
                    .padding(.bottom, 8)

                if episodes.isEmpty {
                    allPlayedState
                } else {
                    ForEach(episodes) { track in
                        PodcastEpisodeRowView(
                            track: track,
                            appState: appState,
                            playableQueue: playableQueue,
                            onShowDetails: { selectedEpisodeForDetail = track }
                        )
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 24)
        }
    }

    private var backButton: some View {
        Button {
            withAnimation(.easeOut(duration: 0.2)) {
                appState.selectedPodcastShow = nil
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 12, weight: .semibold))
                Text(appState.loc.tr(.podcastShows))
                    .font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(MonoPodTheme.accentColor)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func header(unplayedCount: Int, playableQueue: [iPodTrack]) -> some View {
        let loc = appState.loc
        return HStack(alignment: .bottom, spacing: 20) {
            PodcastShowArtworkView(
                show: show,
                artworkCache: artworkCache,
                mountPath: appState.detector.selectedDevice?.mountPath,
                subscriptionArtworkURL: subscriptionArtworkURL
            )
            .frame(width: 180, height: 180)

            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: "PODCAST")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)

                Text(show.name)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                Text(metaLine(unplayedCount: unplayedCount))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    Button {
                        play(playableQueue)
                    } label: {
                        Label(loc.tr(.playAll), systemImage: "play.fill")
                    }
                    .buttonStyle(LiquidGlassButton(isProminent: true))
                    .disabled(show.tracks.isEmpty)

                    Button {
                        play(playableQueue.shuffled())
                    } label: {
                        Label(loc.tr(.shuffle), systemImage: "shuffle")
                    }
                    .buttonStyle(LiquidGlassButton())
                    .disabled(playableQueue.isEmpty)

                    showActionsMenu
                }
                .padding(.top, 8)
            }

            Spacer(minLength: 0)
        }
    }

    private var showActionsMenu: some View {
        let loc = appState.loc
        let moreTitle = loc.english("More Actions", portuguese: "Mais Ações")
        return Menu {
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
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 28, height: 28)
                .background(Circle().fill(Color.primary.opacity(0.08)))
                .contentShape(Circle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(moreTitle)
        .accessibilityLabel(moreTitle)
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

    private func metaLine(unplayedCount: Int) -> String {
        let loc = appState.loc
        let count = show.totalEpisodes
        let episodes = loc.language == .portuguese
            ? "\(count) \(count == 1 ? "episódio" : "episódios")"
            : "\(count) \(count == 1 ? "episode" : "episodes")"
        var parts = [show.author, episodes]
        if unplayedCount > 0 {
            parts.append(loc.tr(.unplayedBadge(unplayedCount)))
        }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func play(_ queue: [iPodTrack]) {
        if let first = queue.first {
            appState.playTrackPreview(first, inQueue: queue)
        } else if let firstVideo = show.tracks.first(where: \.isVideoPodcast) {
            appState.playVideoPreview(track: firstVideo)
        }
    }
}

private struct PodcastEpisodeRowView: View {
    let track: iPodTrack
    @ObservedObject var appState: AppState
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

            Button(action: play) {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MonoPodTheme.accentColor)
                    .frame(width: 20, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(isHovered || isCurrent ? 1 : 0)
            .help(isPlaying ? loc.tr(.pausePreview) : loc.tr(.playPreview))
            .accessibilityLabel(isPlaying ? loc.tr(.pausePreview) : loc.tr(.playPreview))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(track.title)
                        .font(.system(size: 13, weight: track.isUnplayed ? .semibold : .regular))
                        .foregroundStyle(isCurrent ? AnyShapeStyle(MonoPodTheme.accentColor) : AnyShapeStyle(.primary))
                        .lineLimit(1)

                    if track.isVideoPodcast {
                        Image(systemName: "film")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .help(loc.english("Video", portuguese: "Vídeo"))
                            .accessibilityLabel(loc.english("Video", portuguese: "Vídeo"))
                    }
                }

                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(track.formattedDuration)
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .trailing)

            Text(track.formattedSize)
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .trailing)

            Menu {
                menuItems
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(loc.english("More Actions", portuguese: "Mais Ações"))
            .accessibilityLabel(loc.english("More Actions", portuguese: "Mais Ações"))
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 44)
        .background(
            RoundedRectangle(cornerRadius: MonoPodTheme.smallRadius, style: .continuous)
                .fill(isHovered ? Color.primary.opacity(0.04) : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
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
    @ObservedObject var artworkCache: ArtworkCache
    let mountPath: URL?
    let subscriptionArtworkURL: URL?

    var body: some View {
        let image = show.artworkTrack.flatMap { artworkCache.artwork(for: $0) }
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Rectangle()
                    .fill(.quaternary)
                    .overlay(
                        Image(systemName: "antenna.radiowaves.left.and.right")
                            .font(.system(size: 32, weight: .regular))
                            .foregroundStyle(.tertiary)
                    )
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
                .strokeBorder(MonoPodTheme.subtleBorder, lineWidth: 0.5)
        )
        .accessibilityHidden(true)
        .task(id: show.id) {
            await loadArtwork()
        }
    }

    private func loadArtwork() async {
        guard let track = show.artworkTrack, artworkCache.artwork(for: track) == nil else { return }
        if let mountPath, await artworkCache.loadArtwork(for: track, mountPath: mountPath) != nil {
            return
        }
        guard let subscriptionArtworkURL,
              let remoteImage = await RemoteArtworkLoader.image(from: subscriptionArtworkURL),
              !Task.isCancelled,
              artworkCache.artwork(for: track) == nil else { return }
        artworkCache.saveImage(remoteImage, for: track)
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
