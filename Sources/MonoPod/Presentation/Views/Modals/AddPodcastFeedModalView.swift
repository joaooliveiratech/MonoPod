import SwiftUI
import AppKit

public struct AddPodcastFeedModalView: View {
    @Bindable var appState: AppState

    @State private var feedURLText = ""
    @State private var isLoadingFeed = false
    @State private var loadedFeed: PodcastFeed?
    @State private var errorMessage: String?
    @State private var episodeQuery = ""
    @State private var downloads: [String: EpisodeDownload] = [:]
    @State private var downloadedEpisodeIDs: Set<String> = []
    @State private var feedTask: Task<Void, Never>?
    @State private var downloadQueueTail: Task<Void, Never>?

    private struct EpisodeDownload {
        var progress: Double
        var status: String
    }

    public init(appState: AppState) {
        self.appState = appState
    }

    private var loc: LocalizationManager { appState.loc }

    private var hasDevice: Bool { appState.detector.selectedDevice != nil }

    private var trimmedQuery: String {
        feedURLText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var body: some View {
        MonoPodSheet(
            title: loc.tr(.addPodcast),
            subtitle: loc.english(
                "Apple Podcasts, Anchor, Spotify for Podcasters or open RSS",
                portuguese: "Apple Podcasts, Anchor, Spotify for Podcasters ou RSS aberto"
            ),
            systemImage: "antenna.radiowaves.left.and.right",
            size: .extraLarge,
            height: 600
        ) {
            VStack(alignment: .leading, spacing: MonoPodTheme.sheetSpacing) {
                urlInputRow

                if let errorMessage {
                    SheetInlineMessage(kind: .error, text: errorMessage)
                }

                if isLoadingFeed {
                    loadingState
                } else if let feed = loadedFeed {
                    feedContent(feed)
                } else {
                    emptyState
                }
            }
        } footer: {
            if let feed = loadedFeed {
                subscriptionButton(for: feed)
            }

            Spacer()

            Button(loc.tr(.done)) {
                appState.closeAddPodcastModal()
            }
            .buttonStyle(LiquidGlassButton())
            .keyboardShortcut(.cancelAction)

            Button(loc.tr(.loadFeed)) {
                loadFeed()
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
            .keyboardShortcut(.defaultAction)
            .disabled(trimmedQuery.isEmpty || isLoadingFeed)
        }
        .onAppear {
            if let url = appState.pendingPodcastFeedURL, !url.isEmpty {
                feedURLText = url
                loadFeed()
            }
        }
        .onDisappear {
            feedTask?.cancel()
        }
        .onChange(of: appState.libraryVersion) {
            refreshDownloadedEpisodes()
        }
    }

    private var urlInputRow: some View {
        HStack(spacing: 8) {
            TextField(loc.tr(.pasteRSSOrAppleLink), text: $feedURLText)
                .textFieldStyle(.roundedBorder)
                .onSubmit(loadFeed)

            Button {
                pasteFromClipboard()
            } label: {
                Label(loc.english("Paste", portuguese: "Colar"), systemImage: "doc.on.clipboard")
            }
            .buttonStyle(LiquidGlassButton())
            .help(loc.english("Paste link from clipboard", portuguese: "Colar link da área de transferência"))
        }
    }

    private var loadingState: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.regular)
            Text(loc.english("Loading RSS feed and episodes…", portuguese: "Carregando feed RSS e episódios…"))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: MonoPodTheme.sheetSpacing) {
            ImportDropZone(
                systemImage: "link.badge.plus",
                title: loc.english("Drop a podcast link here", portuguese: "Arraste o link de um podcast aqui"),
                message: loc.english(
                    "Apple Podcasts links (podcasts.apple.com/…/id12345) or open RSS feeds (.xml, .rss, Anchor, Spotify for Podcasters, Libsyn)",
                    portuguese: "Links do Apple Podcasts (podcasts.apple.com/…/id12345) ou feeds RSS abertos (.xml, .rss, Anchor, Spotify for Podcasters, Libsyn)"
                ),
                buttonTitle: loc.english("Paste Link", portuguese: "Colar Link"),
                acceptedTypes: [.url],
                onChoose: pasteFromClipboard,
                onDrop: handleLinkDrop
            )

            if !appState.podcastSubscriptions.isEmpty {
                savedFeedsSection
            }

            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var savedFeedsSection: some View {
        MonoPodSection(loc.english("Saved Feeds on iPod", portuguese: "Feeds Salvos no iPod")) {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(appState.podcastSubscriptions.enumerated()), id: \.element.id) { index, subscription in
                        if index > 0 {
                            MonoPodRowDivider(inset: 50)
                        }
                        Button {
                            feedURLText = subscription.feedURL.absoluteString
                            loadFeed()
                        } label: {
                            HStack(spacing: 10) {
                                RemoteArtworkThumbnail(url: subscription.artworkURL, size: 28, placeholderSymbol: "mic.fill")
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(subscription.title)
                                        .font(.system(size: 13))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    if !subscription.author.isEmpty {
                                        Text(subscription.author)
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 200)
        }
    }

    private func feedContent(_ feed: PodcastFeed) -> some View {
        let query = episodeQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let episodes = query.isEmpty
            ? feed.episodes
            : feed.episodes.filter { $0.title.localizedCaseInsensitiveContains(query) }

        return VStack(alignment: .leading, spacing: 12) {
            feedBanner(feed)

            SheetSearchField(
                prompt: loc.english("Search episodes", portuguese: "Buscar episódios"),
                clearLabel: loc.english("Clear search", portuguese: "Limpar busca"),
                text: $episodeQuery
            )

            Group {
                if episodes.isEmpty {
                    MonoPodEmptyState(
                        systemImage: "magnifyingglass",
                        title: loc.english("No Episodes Found", portuguese: "Nenhum Episódio Encontrado")
                    )
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(episodes.enumerated()), id: \.element.id) { index, episode in
                                if index > 0 {
                                    MonoPodRowDivider(inset: 60)
                                }
                                episodeRow(episode, feed: feed)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: MonoPodTheme.groupRadius, style: .continuous)
                    .fill(.quinary)
            )
            .overlay(
                RoundedRectangle(cornerRadius: MonoPodTheme.groupRadius, style: .continuous)
                    .strokeBorder(MonoPodTheme.subtleBorder, lineWidth: 0.5)
            )
            .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.groupRadius, style: .continuous))
        }
    }

    private func feedBanner(_ feed: PodcastFeed) -> some View {
        let episodeCount = feed.episodes.count
        let downloadedCount = downloadedEpisodeIDs.count

        return HStack(alignment: .top, spacing: 12) {
            RemoteArtworkThumbnail(url: feed.artworkURL, size: 56, placeholderSymbol: "mic.fill")

            VStack(alignment: .leading, spacing: 2) {
                Text(feed.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if !feed.author.isEmpty {
                    Text(feed.author)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                if !feed.feedDescription.isEmpty {
                    Text(feed.feedDescription)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 4) {
                Text(episodeCount == 1
                     ? loc.english("1 episode", portuguese: "1 episódio")
                     : loc.english("\(episodeCount) episodes", portuguese: "\(episodeCount) episódios"))
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)

                if downloadedCount > 0 {
                    Label(loc.english("\(downloadedCount) on iPod", portuguese: "\(downloadedCount) no iPod"), systemImage: "checkmark.circle.fill")
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .labelStyle(TintedIconLabelStyle(tint: Color(nsColor: .systemGreen)))
                }
            }
        }
    }

    private func episodeRow(_ episode: PodcastEpisode, feed: PodcastFeed) -> some View {
        let isDownloaded = downloadedEpisodeIDs.contains(episode.id)
        let download = downloads[episode.id]

        return HStack(spacing: 12) {
            RemoteArtworkThumbnail(
                url: episode.artworkURL ?? feed.artworkURL,
                size: 36,
                placeholderSymbol: episode.isVideo ? "film" : "mic.fill"
            )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(episode.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if episode.isVideo {
                        FormatBadge(text: loc.english("VIDEO", portuguese: "VÍDEO"), tint: MonoPodTheme.accentColor)
                    }
                }

                Text(episodeDetails(episode))
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                if let download {
                    HStack(spacing: 8) {
                        ProgressView(value: min(max(download.progress, 0), 1))
                            .progressViewStyle(.linear)
                            .tint(MonoPodTheme.accentColor)
                            .frame(maxWidth: 180)
                        Text(download.status)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .padding(.top, 2)
                }
            }

            Spacer(minLength: 8)

            if isDownloaded {
                Label(loc.tr(.episodeAlreadyOnIPod), systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .labelStyle(TintedIconLabelStyle(tint: Color(nsColor: .systemGreen)))
            } else if download == nil {
                Button {
                    enqueueDownload(of: episode, from: feed)
                } label: {
                    Label(loc.tr(.downloadToIPod), systemImage: "arrow.down.circle")
                }
                .buttonStyle(LiquidGlassButton())
                .disabled(!hasDevice)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func episodeDetails(_ episode: PodcastEpisode) -> String {
        var parts: [String] = []
        if let pubDate = episode.pubDate {
            parts.append(pubDate.formatted(date: .abbreviated, time: .omitted))
        }
        parts.append(episode.formattedDuration)
        parts.append(episode.formattedSize)
        return parts.joined(separator: " · ")
    }

    private func subscriptionButton(for feed: PodcastFeed) -> some View {
        let subscription = appState.podcastSubscriptions.first { $0.feedURL == feed.feedURL }

        return Button {
            if let subscription {
                appState.removePodcastSubscription(id: subscription.id)
            } else {
                appState.savePodcastSubscription(PodcastSubscription(
                    title: feed.title,
                    author: feed.author,
                    feedURL: feed.feedURL,
                    artworkURL: feed.artworkURL
                ))
            }
        } label: {
            Label(
                subscription == nil
                    ? loc.english("Save Feed to iPod", portuguese: "Salvar Feed no iPod")
                    : loc.english("Remove Saved Feed", portuguese: "Remover Feed Salvo"),
                systemImage: subscription == nil ? "bookmark" : "bookmark.slash"
            )
        }
        .buttonStyle(LiquidGlassButton(isDestructive: subscription != nil))
        .disabled(!hasDevice)
    }

    private func pasteFromClipboard() {
        guard let string = NSPasteboard.general.string(forType: .string) else { return }
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        feedURLText = trimmed
        loadFeed()
    }

    private func handleLinkDrop(_ providers: [NSItemProvider]) {
        Task {
            guard let url = await ImportFileCollector.webURL(from: providers) else {
                errorMessage = loc.english("Only http and https links are supported.", portuguese: "Apenas links http e https são suportados.")
                return
            }
            feedURLText = url.absoluteString
            loadFeed()
        }
    }

    private func loadFeed() {
        let query = trimmedQuery
        guard !query.isEmpty else { return }

        feedTask?.cancel()
        errorMessage = nil
        isLoadingFeed = true

        feedTask = Task {
            do {
                let feed = try await PodcastFeedService.shared.fetchFeed(from: query)
                guard !Task.isCancelled else { return }
                loadedFeed = feed
                episodeQuery = ""
                isLoadingFeed = false
                refreshDownloadedEpisodes()
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
                isLoadingFeed = false
            }
        }
    }

    private func refreshDownloadedEpisodes() {
        guard let feed = loadedFeed, let tracks = appState.detector.selectedDevice?.library?.tracks else {
            downloadedEpisodeIDs = []
            return
        }

        var enclosureURLs = Set<String>()
        var titles = Set<String>()
        for track in tracks where track.isPodcast {
            if !track.podcastEnclosureURL.isEmpty {
                enclosureURLs.insert(track.podcastEnclosureURL.lowercased())
            }
            titles.insert(Self.normalizedTitle(track.title))
        }

        downloadedEpisodeIDs = Set(feed.episodes.lazy.filter { episode in
            let title = Self.normalizedTitle(episode.title)
            return enclosureURLs.contains(episode.enclosureURL.absoluteString.lowercased())
                || (!title.isEmpty && titles.contains(title))
        }.map(\.id))
    }

    private static func normalizedTitle(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func enqueueDownload(of episode: PodcastEpisode, from feed: PodcastFeed) {
        guard hasDevice, downloads[episode.id] == nil else { return }
        downloads[episode.id] = EpisodeDownload(progress: 0, status: loc.english("Waiting…", portuguese: "Aguardando…"))

        let previousDownload = downloadQueueTail
        downloadQueueTail = Task {
            await previousDownload?.value
            await download(episode, from: feed)
        }
    }

    private func download(_ episode: PodcastEpisode, from feed: PodcastFeed) async {
        guard var device = appState.detector.selectedDevice else {
            downloads.removeValue(forKey: episode.id)
            return
        }

        let isPortuguese = loc.language == .portuguese
        let episodeID = episode.id
        downloads[episodeID] = EpisodeDownload(progress: 0.05, status: loc.english("Connecting…", portuguese: "Conectando…"))

        do {
            _ = try await PodcastDownloadService.shared.downloadAndImportEpisode(
                episode: episode,
                from: feed,
                to: &device,
                isPortuguese: isPortuguese,
                onProgress: { progress, status in
                    Task { @MainActor in
                        guard downloads[episodeID] != nil else { return }
                        downloads[episodeID] = EpisodeDownload(progress: progress, status: status)
                    }
                }
            )

            downloads.removeValue(forKey: episodeID)
            appState.detector.selectedDevice = device
            refreshDownloadedEpisodes()
            appState.alertMessage = loc.english(
                "Episode \"\(episode.title)\" downloaded to iPod.",
                portuguese: "Episódio \"\(episode.title)\" baixado para o iPod."
            )
        } catch {
            downloads.removeValue(forKey: episodeID)
            errorMessage = loc.english(
                "Failed to download \"\(episode.title)\": \(error.localizedDescription)",
                portuguese: "Falha ao baixar \"\(episode.title)\": \(error.localizedDescription)"
            )
        }
    }
}

private struct TintedIconLabelStyle: LabelStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
                .foregroundStyle(tint)
            configuration.title
        }
    }
}
