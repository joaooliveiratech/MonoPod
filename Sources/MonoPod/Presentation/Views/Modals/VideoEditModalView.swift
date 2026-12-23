import SwiftUI

public struct VideoEditModalView: View {
    public let video: iPodTrack
    @ObservedObject var appState: AppState

    @State private var title: String
    @State private var videoKind: VideoKind
    @State private var tvShow: String
    @State private var seasonNumber: Int
    @State private var episodeNumber: Int
    @State private var tvEpisode: String
    @State private var tvNetwork: String
    @State private var videoDescription: String
    @State private var rememberPlaybackPosition: Bool
    @State private var skipWhenShuffling: Bool
    @State private var selectedTab: EditorTab = .details
    @State private var tvMazeState: TVMazeLookupState = .idle
    @State private var tvMazeTask: Task<Void, Never>?
    @StateObject private var artwork = EditorArtworkModel()

    private static let editableKinds: [VideoKind] = [.movie, .tvShow, .musicVideo]
    private static let seasonRange = 1...99
    private static let episodeRange = 1...999
    private static let movieArtistPlaceholder = "Filme"
    private static let movieAlbumPlaceholder = "Filmes"

    private enum TVMazeLookupState: Equatable {
        case idle
        case searching
        case found(String)
        case notFound
        case failed(String)
    }

    public init(video: iPodTrack, appState: AppState) {
        self.video = video
        self.appState = appState
        _title = State(initialValue: video.title)
        _videoKind = State(initialValue: video.videoKind == .none ? .movie : video.videoKind)
        _tvShow = State(initialValue: video.tvShow)
        _seasonNumber = State(initialValue: min(max(1, video.seasonNumber), Self.seasonRange.upperBound))
        _episodeNumber = State(initialValue: min(max(1, video.episodeNumber), Self.episodeRange.upperBound))
        _tvEpisode = State(initialValue: video.tvEpisode)
        _tvNetwork = State(initialValue: video.tvNetwork)
        _videoDescription = State(initialValue: video.videoDescription)
        _rememberPlaybackPosition = State(initialValue: video.rememberPlaybackPosition)
        _skipWhenShuffling = State(initialValue: video.skipWhenShuffling)
    }

    private var loc: LocalizationManager { appState.loc }
    private var isPortuguese: Bool { loc.language == .portuguese }
    private var trimmedShowName: String { tvShow.trimmingCharacters(in: .whitespaces) }

    private var videoFileURL: URL? {
        guard let mountPath = appState.detector.selectedDevice?.mountPath else { return nil }
        return AudioPlayerService.resolveFilePath(ipodPath: video.ipodPath, mountPath: mountPath)
    }

    public var body: some View {
        MonoPodSheet(
            title: isPortuguese ? "Informações do Vídeo" : "Video Info",
            subtitle: isPortuguese
                ? "Modifique os detalhes do vídeo e o pôster gravados no iPod."
                : "Modify video details and poster stored on your iPod.",
            systemImage: "film",
            size: .large,
            height: EditorLayout.sheetHeight,
            scrolls: true
        ) {
            VStack(alignment: .leading, spacing: MonoPodTheme.sheetSpacing) {
                EditorTabPicker(selection: $selectedTab, tabs: [.details, .playback], loc: loc)

                switch selectedTab {
                case .playback:
                    EditorPlaybackOptionsSection(
                        rememberPlaybackPosition: $rememberPlaybackPosition,
                        skipWhenShuffling: $skipWhenShuffling,
                        loc: loc
                    )
                default:
                    details
                }
            }
        } footer: {
            Spacer()

            Button(loc.tr(.cancel)) {
                appState.closeEditVideoModal()
            }
            .buttonStyle(LiquidGlassButton())
            .keyboardShortcut(.cancelAction)

            Button(loc.tr(.saveChanges)) {
                save()
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
            .keyboardShortcut(.defaultAction)
            .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .task {
            await artwork.loadExisting(for: video, appState: appState)
        }
        .onDisappear {
            tvMazeTask?.cancel()
            artwork.cancel()
        }
    }

    private var details: some View {
        EditorDetailsLayout {
            EditorArtworkPanel(model: artwork, loc: loc, placeholderSymbol: "film", onSearch: searchOnlineArtwork) {
                Button {
                    if let videoFileURL {
                        artwork.captureFrame(from: videoFileURL)
                    }
                } label: {
                    HStack(spacing: 6) {
                        if artwork.activity == .capturing {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "camera")
                        }
                        Text(isPortuguese ? "Extrair Quadro" : "Capture Frame")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(LiquidGlassButton())
                .disabled(videoFileURL == nil)
            }
        } form: {
            Grid(alignment: .leading, horizontalSpacing: EditorLayout.columnSpacing, verticalSpacing: EditorLayout.rowSpacing) {
                GridRow {
                    EditorTextField(label: loc.tr(.colTitle), text: $title)
                    EditorField(label: isPortuguese ? "Tipo de Conteúdo" : "Content Type") {
                        Picker("", selection: $videoKind) {
                            ForEach(Self.editableKinds) { kind in
                                Text(kind.title(loc: loc)).tag(kind)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                    }
                }

                if videoKind == .tvShow {
                    GridRow {
                        EditorField(label: loc.tr(.showTitle)) {
                            HStack(spacing: 4) {
                                TextField("", text: $tvShow)
                                    .textFieldStyle(.roundedBorder)
                                    .accessibilityLabel(loc.tr(.showTitle))
                                    .onSubmit(lookUpTVMaze)

                                tvMazeButton
                            }
                        }
                        EditorTextField(label: isPortuguese ? "Emissora" : "Network", text: $tvNetwork)
                    }
                    GridRow {
                        EditorField(label: loc.tr(.seasonNumber)) {
                            numberField(value: $seasonNumber, range: Self.seasonRange, label: loc.tr(.seasonNumber))
                        }
                        EditorField(label: loc.tr(.episodeNumber)) {
                            numberField(value: $episodeNumber, range: Self.episodeRange, label: loc.tr(.episodeNumber))
                        }
                    }
                    GridRow {
                        EditorTextField(label: loc.tr(.episodeTitle), text: $tvEpisode)
                            .gridCellColumns(2)
                    }
                    if let message = tvMazeMessage {
                        GridRow {
                            Text(message.text)
                                .font(.system(size: 11))
                                .foregroundStyle(message.isSuccess ? AnyShapeStyle(Color(nsColor: .systemGreen)) : AnyShapeStyle(.secondary))
                                .fixedSize(horizontal: false, vertical: true)
                                .gridCellColumns(2)
                        }
                    }
                }

                GridRow {
                    EditorField(label: loc.tr(.colDescription)) {
                        TextEditor(text: $videoDescription)
                            .font(.system(size: 13))
                            .scrollContentBackground(.hidden)
                            .padding(4)
                            .frame(height: 88)
                            .background(
                                RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous)
                                    .fill(.quinary)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous)
                                    .strokeBorder(MonoPodTheme.subtleBorder, lineWidth: 0.5)
                            )
                            .accessibilityLabel(loc.tr(.colDescription))
                    }
                    .gridCellColumns(2)
                }
            }
        }
    }

    private var tvMazeButton: some View {
        let help = isPortuguese ? "Buscar série no TVMaze" : "Look up show on TVMaze"
        return Button(action: lookUpTVMaze) {
            if tvMazeState == .searching {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: "sparkle.magnifyingglass")
            }
        }
        .buttonStyle(.borderless)
        .frame(width: 22, height: 22)
        .disabled(trimmedShowName.isEmpty || tvMazeState == .searching)
        .help(help)
        .accessibilityLabel(help)
    }

    private var tvMazeMessage: (text: String, isSuccess: Bool)? {
        switch tvMazeState {
        case .idle, .searching:
            return nil
        case .found(let name):
            return (isPortuguese ? "Encontrado no TVMaze: \(name)" : "Found on TVMaze: \(name)", true)
        case .notFound:
            return (isPortuguese ? "Nenhuma série encontrada no TVMaze." : "No show found on TVMaze.", false)
        case .failed(let reason):
            return (isPortuguese ? "Falha ao buscar no TVMaze: \(reason)" : "TVMaze lookup failed: \(reason)", false)
        }
    }

    private func numberField(value: Binding<Int>, range: ClosedRange<Int>, label: String) -> some View {
        HStack(spacing: 4) {
            TextField("", value: value, format: .number)
                .textFieldStyle(.roundedBorder)
                .monospacedDigit()
                .accessibilityLabel(label)
            Stepper("", value: value, in: range)
                .labelsHidden()
                .accessibilityLabel(label)
        }
    }

    private func searchOnlineArtwork() {
        let isTVShow = videoKind == .tvShow
        let album = isTVShow ? trimmedShowName : video.album
        let artist = isTVShow ? trimmedShowName : video.artist
        let title = title
        let kind = videoKind
        artwork.searchOnline {
            await ArtworkSearchService.shared.searchArtwork(
                album: album,
                artist: artist,
                title: title,
                isVideo: true,
                videoKind: kind
            )
        }
    }

    private func lookUpTVMaze() {
        let query = trimmedShowName
        guard !query.isEmpty else { return }
        let season = seasonNumber
        let episode = episodeNumber
        tvMazeTask?.cancel()
        tvMazeState = .searching
        tvMazeTask = Task {
            do {
                guard let show = try await VideoMetadataService.searchTVShows(query: query).first else {
                    tvMazeState = .notFound
                    return
                }
                try Task.checkCancellation()
                tvShow = show.name

                if let found = try? await VideoMetadataService.fetchEpisode(showID: show.id, season: season, episode: episode) {
                    try Task.checkCancellation()
                    if !found.name.isEmpty {
                        tvEpisode = found.name
                    }
                    if !found.summary.isEmpty && videoDescription.isEmpty {
                        videoDescription = found.summary
                    }
                }

                tvMazeState = .found(show.name)
                if let posterURL = show.posterURL ?? show.mediumPosterURL {
                    artwork.downloadImage(from: posterURL)
                }
            } catch is CancellationError {
                return
            } catch {
                tvMazeState = .failed(error.localizedDescription)
            }
        }
    }

    private func save() {
        tvMazeTask?.cancel()
        artwork.cancel()

        let isTVShow = videoKind == .tvShow
        let showName = trimmedShowName
        var updated = video
        updated.title = title.trimmingCharacters(in: .whitespaces)
        updated.videoDescription = videoDescription
        updated.rememberPlaybackPosition = rememberPlaybackPosition
        updated.skipWhenShuffling = skipWhenShuffling
        updated.hasLyrics = false
        updated.movieFlag = 1
        updated.mediaType = videoKind.rawValue
        updated.seasonNumber = isTVShow ? seasonNumber.clamped(to: Self.seasonRange) : 0
        updated.episodeNumber = isTVShow ? episodeNumber.clamped(to: Self.episodeRange) : 0
        updated.tvShow = isTVShow ? showName : ""
        updated.tvEpisode = isTVShow ? tvEpisode.trimmingCharacters(in: .whitespaces) : ""
        updated.tvNetwork = isTVShow ? tvNetwork.trimmingCharacters(in: .whitespaces) : ""

        switch videoKind {
        case .tvShow:
            if !showName.isEmpty {
                updated.artist = showName
                updated.album = showName
            }
            updated.albumArtist = showName
            updated.genre = "TV Shows"
            updated.trackNumber = updated.episodeNumber
            updated.discNumber = updated.seasonNumber
        case .musicVideo:
            updated.genre = "Music Video"
        case .movie, .none:
            updated.artist = Self.movieArtistPlaceholder
            updated.album = Self.movieAlbumPlaceholder
            updated.genre = "Movie"
        }

        if artwork.isRemoved {
            updated.artworkID = 0
            updated.artworkCount = 0
        } else if artwork.replacementImage != nil {
            updated.artworkCount = 1
        }

        appState.saveEditedVideo(
            original: video,
            updated: updated,
            newPosterImage: artwork.replacementImage,
            removePoster: artwork.isRemoved
        )
    }
}

private extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}
