import SwiftUI
import AppKit
import UniformTypeIdentifiers

@MainActor
public final class TrackEditDraft: ObservableObject {
    public static let appleMusicGenres: [String] = [
        "Alternative",
        "Blues",
        "Classical",
        "Country",
        "Dance",
        "Electronic",
        "Folk",
        "Hip-Hop/Rap",
        "Indie",
        "Jazz",
        "Latin",
        "Metal",
        "Pop",
        "R&B/Soul",
        "Reggae",
        "Rock",
        "Soundtrack",
        "World"
    ]

    @Published public var title: String
    @Published public var artist: String
    @Published public var album: String
    @Published public var albumArtist: String
    @Published public var genre: String
    @Published public var composer: String
    @Published public var yearString: String {
        didSet {
            let sanitized = EditorYearField.sanitized(yearString)
            if sanitized != yearString {
                yearString = sanitized
            }
        }
    }
    @Published public var rating: Int
    @Published public var lyrics: String = ""
    @Published public var lyricsModified: Bool = false
    @Published public var isLyricsLoading: Bool = false
    @Published public var rememberPlaybackPosition: Bool
    @Published public var skipWhenShuffling: Bool
    @Published public var volumeAdjustment: Int
    public let soundCheck: UInt32

    public init(track: iPodTrack) {
        self.title = track.title
        self.artist = track.artist
        self.album = track.album
        self.albumArtist = track.albumArtist
        self.genre = track.genre
        self.composer = track.composer
        self.yearString = track.year > 0 ? "\(track.year)" : ""
        self.rating = track.rating
        self.rememberPlaybackPosition = track.rememberPlaybackPosition
        self.skipWhenShuffling = track.skipWhenShuffling
        self.volumeAdjustment = min(255, max(-255, track.volumeAdjustment))
        self.soundCheck = track.soundCheck
    }

    var lyricsLineCount: Int {
        lyrics.isEmpty ? 0 : lyrics.reduce(1) { $1.isNewline ? $0 + 1 : $0 }
    }

    func editLyrics(_ newValue: String) {
        lyrics = newValue
        lyricsModified = true
    }

    public func buildUpdatedTrack(from original: iPodTrack, removingArtwork: Bool = false) -> iPodTrack {
        var updated = removingArtwork ? original.clearingArtwork() : original
        updated.title = title.trimmingCharacters(in: .whitespaces)
        updated.artist = artist.trimmingCharacters(in: .whitespaces)
        updated.album = album.trimmingCharacters(in: .whitespaces)
        updated.albumArtist = albumArtist.trimmingCharacters(in: .whitespaces)
        updated.genre = genre.trimmingCharacters(in: .whitespaces)
        updated.composer = composer.trimmingCharacters(in: .whitespaces)
        updated.year = Int(yearString) ?? 0
        updated.rating = rating
        updated.rememberPlaybackPosition = rememberPlaybackPosition
        updated.skipWhenShuffling = skipWhenShuffling
        updated.volumeAdjustment = min(255, max(-255, volumeAdjustment))
        if lyricsModified {
            updated.hasLyrics = !lyrics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return updated
    }
}

public struct TrackEditModalView: View {
    public let track: iPodTrack
    @Bindable var appState: AppState
    @StateObject private var draft: TrackEditDraft
    @StateObject private var artwork = EditorArtworkModel()
    @State private var selectedTab: EditorTab
    @State private var isAutoTagging: Bool = false
    @State private var autoTagNotice: String? = nil
    @State private var isFetchingLyricsOnline: Bool = false

    public init(track: iPodTrack, appState: AppState) {
        self.track = track
        self.appState = appState
        self._draft = StateObject(wrappedValue: TrackEditDraft(track: track))
        self._selectedTab = State(initialValue: appState.editModalDefaultTab == 1 ? .lyrics : .details)
    }

    private var loc: LocalizationManager { appState.loc }
    private var isPortuguese: Bool { loc.language == .portuguese }

    public var body: some View {
        MonoPodSheet(
            title: isPortuguese ? "Informações da Música" : "Song Info",
            subtitle: loc.tr(.editSongSubtitle),
            systemImage: "music.note",
            size: .large,
            height: EditorLayout.sheetHeight,
            scrolls: true
        ) {
            VStack(alignment: .leading, spacing: MonoPodTheme.sheetSpacing) {
                EditorTabPicker(selection: $selectedTab, tabs: [.details, .lyrics, .playback], loc: loc)

                switch selectedTab {
                case .details: details
                case .lyrics: lyricsEditor
                case .playback:
                    EditorPlaybackOptionsSection(
                        rememberPlaybackPosition: $draft.rememberPlaybackPosition,
                        skipWhenShuffling: $draft.skipWhenShuffling,
                        volumeAdjustment: $draft.volumeAdjustment,
                        soundCheck: draft.soundCheck,
                        loc: loc
                    )
                }
            }
        } footer: {
            Button(role: .destructive) {
                appState.confirmDeleteTrack(track: track)
            } label: {
                Label(loc.tr(.deleteTrack), systemImage: "trash")
            }
            .buttonStyle(LiquidGlassButton(isDestructive: true))

            Spacer()

            Button(loc.tr(.cancel)) {
                appState.closeEditModal()
            }
            .buttonStyle(LiquidGlassButton())
            .keyboardShortcut(.cancelAction)

            Button(loc.tr(.saveChanges)) {
                save()
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
            .keyboardShortcut(.defaultAction)
            .disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .task {
            await artwork.loadExisting(for: track, appState: appState)
        }
        .task {
            await loadLyrics()
        }
        .onDisappear {
            artwork.cancel()
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                if let notice = autoTagNotice {
                    Text(notice)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    Task { await autoTagTrack() }
                } label: {
                    HStack(spacing: 5) {
                        if isAutoTagging {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "wand.and.stars")
                        }
                        Text(isPortuguese ? "Auto-Tag (Apple Music)" : "Auto-Tag (Apple Music)")
                    }
                }
                .buttonStyle(LiquidGlassButton())
                .disabled(isAutoTagging || (draft.title.isEmpty && draft.artist.isEmpty))
            }

            EditorDetailsLayout {
                EditorArtworkPanel(model: artwork, loc: loc, placeholderSymbol: "music.note", onSearch: searchOnlineArtwork)
            } form: {
                Grid(alignment: .leading, horizontalSpacing: EditorLayout.columnSpacing, verticalSpacing: EditorLayout.rowSpacing) {
                    GridRow {
                        EditorTextField(label: loc.tr(.trackTitle), text: $draft.title)
                        EditorTextField(label: loc.tr(.trackArtist), text: $draft.artist)
                    }
                    GridRow {
                        EditorTextField(label: loc.tr(.trackAlbum), text: $draft.album)
                        EditorTextField(label: loc.tr(.trackAlbumArtist), text: $draft.albumArtist)
                    }
                    GridRow {
                        EditorGenreField(
                            label: loc.tr(.trackGenre),
                            text: $draft.genre,
                            suggestions: TrackEditDraft.appleMusicGenres,
                            menuHelp: isPortuguese ? "Escolher um gênero do Apple Music" : "Choose an Apple Music genre"
                        )
                        EditorTextField(label: loc.tr(.trackComposer), text: $draft.composer)
                    }
                    GridRow {
                        EditorYearField(label: loc.tr(.trackYear), text: $draft.yearString, isPortuguese: isPortuguese)
                        EditorField(label: loc.tr(.trackRating)) {
                            EditorRatingControl(rating: $draft.rating, isPortuguese: isPortuguese)
                        }
                    }
                }
            }
        }
    }

    private var lyricsEditor: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(loc.tr(.lyricsCount(draft.lyricsLineCount, draft.lyrics.count)))
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    Task { await fetchLyricsOnline() }
                } label: {
                    HStack(spacing: 5) {
                        if isFetchingLyricsOnline {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "magnifyingglass")
                        }
                        Text(isPortuguese ? "Buscar Letra" : "Fetch Lyrics")
                    }
                }
                .buttonStyle(LiquidGlassButton())
                .disabled(isFetchingLyricsOnline || draft.title.trimmingCharacters(in: .whitespaces).isEmpty)

                Button {
                    if let pasted = NSPasteboard.general.string(forType: .string) {
                        draft.editLyrics(pasted)
                    }
                } label: {
                    Label(loc.tr(.pasteLyrics), systemImage: "doc.on.clipboard")
                }
                .buttonStyle(LiquidGlassButton())

                Button(role: .destructive) {
                    draft.editLyrics("")
                } label: {
                    Label(loc.tr(.clearLyrics), systemImage: "trash")
                }
                .buttonStyle(LiquidGlassButton(isDestructive: true))
                .disabled(draft.lyrics.isEmpty)
            }
            .disabled(draft.isLyricsLoading)

            ZStack(alignment: .topLeading) {
                TextEditor(text: Binding(get: { draft.lyrics }, set: { draft.editLyrics($0) }))
                    .font(.system(size: 13))
                    .lineSpacing(4)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .disabled(draft.isLyricsLoading)
                    .accessibilityLabel(loc.tr(.lyrics))

                if draft.isLyricsLoading {
                    VStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(loc.tr(.lyricsLoading))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if draft.lyrics.isEmpty {
                    Text(loc.tr(.lyricsPlaceholder))
                        .font(.system(size: 13))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .allowsHitTesting(false)
                }
            }
            .frame(height: EditorLayout.lyricsEditorHeight)
            .background(
                RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous)
                    .fill(.quinary)
            )
            .overlay(
                RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous)
                    .strokeBorder(MonoPodTheme.subtleBorder, lineWidth: 0.5)
            )

            Label(loc.tr(.ipodLyricsTip), systemImage: "lightbulb")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func loadLyrics() async {
        draft.isLyricsLoading = true
        let existingLyrics = await appState.loadLyrics(for: track)
        if let existingLyrics, !draft.lyricsModified {
            draft.lyrics = existingLyrics
        }
        draft.isLyricsLoading = false
    }

    private func fetchLyricsOnline() async {
        isFetchingLyricsOnline = true
        defer { isFetchingLyricsOnline = false }
        if let fetched = await OnlineLyricsService.fetchLyrics(
            title: draft.title,
            artist: draft.artist,
            album: draft.album,
            durationSeconds: track.durationMs / 1000
        ) {
            draft.editLyrics(fetched)
        } else {
            autoTagNotice = isPortuguese ? "Letra não encontrada no LRCLIB." : "Lyrics not found on LRCLIB."
        }
    }

    private func autoTagTrack() async {
        isAutoTagging = true
        autoTagNotice = nil
        defer { isAutoTagging = false }

        if let suggestion = await MetadataLookupService.lookupTrack(
            title: draft.title,
            artist: draft.artist,
            album: draft.album
        ) {
            if !suggestion.title.isEmpty { draft.title = suggestion.title }
            if !suggestion.artist.isEmpty { draft.artist = suggestion.artist }
            if !suggestion.album.isEmpty { draft.album = suggestion.album }
            if !suggestion.genre.isEmpty { draft.genre = suggestion.genre }
            if suggestion.year > 0 { draft.yearString = "\(suggestion.year)" }
            autoTagNotice = isPortuguese ? "Metadados preenchidos via Apple Music!" : "Metadata filled via Apple Music!"
        } else {
            autoTagNotice = isPortuguese ? "Nenhum resultado encontrado." : "No match found."
        }
    }

    private func searchOnlineArtwork() {
        let album = draft.album
        let artist = draft.artist
        let title = draft.title
        let isAudiobook = track.isAudiobook
        let isVideo = track.isVideo
        let videoKind = track.videoKind
        artwork.searchOnline {
            await ArtworkSearchService.shared.searchArtwork(
                album: album,
                artist: artist,
                title: title,
                isAudiobook: isAudiobook,
                isVideo: isVideo,
                videoKind: videoKind
            )
        }
    }

    private func save() {
        artwork.cancel()
        appState.saveEditedTrack(
            original: track,
            updated: draft.buildUpdatedTrack(from: track, removingArtwork: artwork.isRemoved),
            newArtworkImage: artwork.replacementImage,
            removeArtwork: artwork.isRemoved,
            newLyrics: draft.lyricsModified ? draft.lyrics : nil
        )
    }
}

enum EditorLayout {
    static let sheetHeight: CGFloat = 600
    static let artworkSide: CGFloat = 180
    static let columnSpacing: CGFloat = 12
    static let rowSpacing: CGFloat = 12
    static let lyricsEditorHeight: CGFloat = 300
    static let tabPickerWidth: CGFloat = 320
}

enum EditorTab: Hashable {
    case details
    case lyrics
    case playback

    @MainActor
    func title(loc: LocalizationManager) -> String {
        switch self {
        case .details: return loc.tr(.lyricsTabMetadata)
        case .lyrics: return loc.tr(.lyricsTabLyrics)
        case .playback: return loc.english("Playback", portuguese: "Reprodução")
        }
    }
}

extension iPodTrack {
    func clearingArtwork() -> iPodTrack {
        var cleared = self
        cleared.artworkID = 0
        cleared.artworkCount = 0
        cleared.artworkSize = 0
        return cleared
    }
}

struct EditorTabPicker: View {
    @Binding var selection: EditorTab
    let tabs: [EditorTab]
    let loc: LocalizationManager

    var body: some View {
        Picker("", selection: $selection) {
            ForEach(tabs, id: \.self) { tab in
                Text(tab.title(loc: loc)).tag(tab)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: EditorLayout.tabPickerWidth)
        .frame(maxWidth: .infinity)
    }
}

struct EditorDetailsLayout<Artwork: View, Form: View>: View {
    @ViewBuilder let artwork: Artwork
    @ViewBuilder let form: Form

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            artwork
            form.frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}

struct EditorField<Content: View>: View {
    let label: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            MonoPodFieldLabel(label)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct EditorTextField: View {
    let label: String
    @Binding var text: String
    var prompt: String? = nil

    var body: some View {
        EditorField(label: label) {
            TextField("", text: $text, prompt: prompt.map { Text($0) })
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(label)
        }
    }
}

struct EditorYearField: View {
    let label: String
    @Binding var text: String
    let isPortuguese: Bool

    nonisolated static func sanitized(_ value: String) -> String {
        String(value.filter(\.isASCIIDigit).prefix(4))
    }

    var body: some View {
        EditorTextField(label: label, text: $text, prompt: isPortuguese ? "AAAA" : "YYYY")
            .onChange(of: text) { _, newValue in
                let sanitized = Self.sanitized(newValue)
                if sanitized != newValue {
                    text = sanitized
                }
            }
    }
}

private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}

struct EditorGenreField: View {
    let label: String
    @Binding var text: String
    let suggestions: [String]
    let menuHelp: String

    var body: some View {
        EditorField(label: label) {
            HStack(spacing: 4) {
                TextField("", text: $text)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel(label)

                Menu {
                    ForEach(suggestions, id: \.self) { genre in
                        Button(genre) { text = genre }
                    }
                } label: {
                    Image(systemName: "list.bullet")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(menuHelp)
                .accessibilityLabel(menuHelp)
            }
        }
    }
}

struct EditorRatingControl: View {
    @Binding var rating: Int
    let isPortuguese: Bool

    private static let pointsPerStar = 20

    var body: some View {
        HStack(spacing: 4) {
            ForEach(1...5, id: \.self) { star in
                let starRating = star * Self.pointsPerStar
                let isFilled = starRating <= rating
                Button {
                    rating = rating == starRating ? 0 : starRating
                } label: {
                    Image(systemName: isFilled ? "star.fill" : "star")
                        .font(.system(size: 15))
                        .foregroundStyle(isFilled ? AnyShapeStyle(Color(nsColor: .systemYellow)) : AnyShapeStyle(.tertiary))
                        .frame(width: 20, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(starLabel(star))
                .accessibilityLabel(starLabel(star))
            }
        }
    }

    private func starLabel(_ count: Int) -> String {
        if isPortuguese {
            return count == 1 ? "1 estrela" : "\(count) estrelas"
        }
        return count == 1 ? "1 star" : "\(count) stars"
    }
}

struct EditorPlaybackOptionsSection: View {
    @Binding var rememberPlaybackPosition: Bool
    @Binding var skipWhenShuffling: Bool
    var volumeAdjustment: Binding<Int>? = nil
    var soundCheck: UInt32 = 0
    let loc: LocalizationManager

    private var isPortuguese: Bool { loc.language == .portuguese }

    private func formattedVolumePercent(_ raw: Int) -> String {
        let pct = Int((Double(raw) / 255.0 * 100.0).rounded())
        if pct > 0 { return "+\(pct)%" }
        return "\(pct)%"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MonoPodTheme.sheetSpacing) {
            MonoPodSection(isPortuguese ? "Opções de Reprodução no iPod" : "iPod Playback Options") {
                MonoPodRow(
                    systemImage: "bookmark.fill",
                    tint: Color(nsColor: .systemBlue),
                    title: isPortuguese ? "Lembrar Posição de Reprodução" : "Remember Playback Position",
                    subtitle: isPortuguese ? "Retoma de onde parou no iPod" : "Resumes from where you left off on the iPod"
                ) {
                    Toggle("", isOn: $rememberPlaybackPosition)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                        .accessibilityLabel(isPortuguese ? "Lembrar Posição de Reprodução" : "Remember Playback Position")
                }

                MonoPodRowDivider(inset: 50)

                MonoPodRow(
                    systemImage: "shuffle",
                    tint: Color(nsColor: .systemOrange),
                    title: isPortuguese ? "Pular no Modo Aleatório" : "Skip When Shuffling",
                    subtitle: isPortuguese ? "Não toca durante a reprodução aleatória" : "Never plays when shuffling"
                ) {
                    Toggle("", isOn: $skipWhenShuffling)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                        .accessibilityLabel(isPortuguese ? "Pular no Modo Aleatório" : "Skip When Shuffling")
                }
            }

            if let volumeAdjustment {
                MonoPodSection(isPortuguese ? "Ajuste de Volume no iPod" : "iPod Volume Adjustment") {
                    VStack(spacing: 0) {
                        MonoPodRow(
                            systemImage: "speaker.wave.2.fill",
                            tint: Color(nsColor: .systemGreen),
                            title: isPortuguese ? "Ganho Individual da Faixa" : "Track Volume Adjust",
                            subtitle: isPortuguese
                                ? "Padrão Apple: 0% (neutro). Ajuste apenas se esta faixa for muito baixa ou alta."
                                : "Apple default: 0% (neutral). Adjust only if this track is noticeably quiet or loud."
                        ) {
                            HStack(spacing: 8) {
                                Text(formattedVolumePercent(volumeAdjustment.wrappedValue))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(volumeAdjustment.wrappedValue == 0 ? .secondary : MonoPodTheme.accentColor)
                                    .frame(width: 44, alignment: .trailing)

                                Slider(
                                    value: Binding(
                                        get: { Double(volumeAdjustment.wrappedValue) },
                                        set: { volumeAdjustment.wrappedValue = Int($0.rounded()) }
                                    ),
                                    in: -255...255
                                )
                                .frame(width: 140)
                                .controlSize(.small)

                                Button(isPortuguese ? "0%" : "0%") {
                                    volumeAdjustment.wrappedValue = 0
                                }
                                .buttonStyle(MonoPodToolbarButtonStyle())
                                .controlSize(.mini)
                                .disabled(volumeAdjustment.wrappedValue == 0)
                            }
                        }

                        if let gainDB = LoudnessAnalyzer.gainDB(forSoundCheck: soundCheck) {
                            MonoPodRowDivider(inset: 50)

                            MonoPodRow(
                                systemImage: "waveform.path.ecg",
                                tint: .secondary,
                                title: "Sound Check",
                                subtitle: isPortuguese
                                    ? "Aplicado automaticamente quando 'Verif. de Som' está ativo nos Ajustes do iPod"
                                    : "Applied automatically when Sound Check is enabled in iPod Settings"
                            ) {
                                Text(String(format: "%+.1f dB", gainDB))
                                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }
}

enum EditorImageLoader {
    static let maximumImageBytes = 50 * 1024 * 1024
    static let maximumPixelDimension: CGFloat = 1200

    static func image(at url: URL) -> NSImage? {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer {
            if isScoped { url.stopAccessingSecurityScopedResource() }
        }
        guard let fileSize = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              fileSize > 0, fileSize <= maximumImageBytes,
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return NSImage(data: data)
    }

    static func image(from data: Data) -> NSImage? {
        guard !data.isEmpty, data.count <= maximumImageBytes else { return nil }
        return NSImage(data: data)
    }

    static func isWebURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return scheme == "https" || scheme == "http"
    }
}

@MainActor
final class EditorArtworkModel: ObservableObject {
    enum Activity: Equatable {
        case searching
        case importing
        case capturing
    }

    enum Notice: Equatable {
        case found
        case notFound
        case unreadableImage
        case captureFailed
    }

    @Published private(set) var existingImage: NSImage?
    @Published private(set) var replacementImage: NSImage?
    @Published private(set) var isRemoved = false
    @Published private(set) var activity: Activity?
    @Published private(set) var notice: Notice?
    private var work: Task<Void, Never>?

    var displayedImage: NSImage? {
        isRemoved ? nil : (replacementImage ?? existingImage)
    }

    func loadExisting(for track: iPodTrack, appState: AppState) async {
        let cache = appState.artworkCache
        if let cached = cache.artwork(for: track) {
            existingImage = cached
            return
        }
        guard let mountPath = appState.detector.selectedDevice?.mountPath else { return }
        let loaded = await cache.loadArtwork(for: track, mountPath: mountPath)
        existingImage = loaded ?? cache.artwork(for: track)
    }

    func searchOnline(_ search: @escaping @Sendable () async -> ArtworkSearchResult?) {
        perform(.searching, successNotice: .found, failureNotice: .notFound) {
            await search()?.image
        }
    }

    func importImage(from url: URL) {
        perform(.importing, successNotice: nil, failureNotice: .unreadableImage) {
            EditorImageLoader.image(at: url)
        }
    }

    func captureFrame(from videoURL: URL) {
        perform(.capturing, successNotice: nil, failureNotice: .captureFailed) {
            try? await VideoMetadataService.captureFrame(from: videoURL)
        }
    }

    func downloadImage(from url: URL) {
        guard EditorImageLoader.isWebURL(url) else {
            notice = .notFound
            return
        }
        perform(.searching, successNotice: .found, failureNotice: .notFound) {
            guard let data = try? await VideoMetadataService.downloadImageData(from: url) else { return nil }
            return EditorImageLoader.image(from: data)
        }
    }

    func remove() {
        cancel()
        replacementImage = nil
        isRemoved = true
        notice = nil
    }

    func cancel() {
        work?.cancel()
        work = nil
        activity = nil
    }

    private func perform(
        _ kind: Activity,
        successNotice: Notice?,
        failureNotice: Notice,
        produce: @escaping @Sendable () async -> NSImage?
    ) {
        work?.cancel()
        activity = kind
        notice = nil
        let maximumDimension = EditorImageLoader.maximumPixelDimension
        work = Task { [weak self] in
            let image = await Task.detached(priority: .userInitiated) { () -> NSImage? in
                guard let image = await produce() else { return nil }
                return ArtworkCache.fitMaxDimension(image, maxDimension: maximumDimension)
            }.value
            guard let self, !Task.isCancelled else { return }
            self.activity = nil
            self.work = nil
            if let image {
                self.replacementImage = image
                self.isRemoved = false
                self.notice = successNotice
            } else {
                self.notice = failureNotice
            }
        }
    }
}

struct EditorArtworkPanel<ExtraActions: View>: View {
    @ObservedObject var model: EditorArtworkModel
    let loc: LocalizationManager
    let placeholderSymbol: String
    let onSearch: () -> Void
    @ViewBuilder let extraActions: ExtraActions
    @State private var isImporterPresented = false

    private var isPortuguese: Bool { loc.language == .portuguese }
    private var isBusy: Bool { model.activity != nil }

    var body: some View {
        VStack(spacing: 12) {
            artwork

            VStack(spacing: 8) {
                Button(action: onSearch) {
                    HStack(spacing: 6) {
                        if model.activity == .searching {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "sparkles")
                        }
                        Text(model.activity == .searching ? loc.tr(.searchArtworkOnlineSearching) : loc.tr(.searchArtworkOnlineSingle))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(LiquidGlassButton())

                Button {
                    isImporterPresented = true
                } label: {
                    HStack(spacing: 6) {
                        if model.activity == .importing {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "photo")
                        }
                        Text(loc.tr(.changeArtwork))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(LiquidGlassButton())

                extraActions

                if model.displayedImage != nil {
                    Button(role: .destructive) {
                        model.remove()
                    } label: {
                        Label(loc.tr(.removeArtwork), systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LiquidGlassButton(isDestructive: true))
                }
            }
            .disabled(isBusy)

            if let notice = model.notice {
                Text(message(for: notice))
                    .font(.system(size: 11))
                    .foregroundStyle(notice == .found ? AnyShapeStyle(Color(nsColor: .systemGreen)) : AnyShapeStyle(.secondary))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(width: EditorLayout.artworkSide)
        .animation(.easeOut(duration: 0.15), value: model.notice)
        .fileImporter(isPresented: $isImporterPresented, allowedContentTypes: [.image]) { result in
            if case .success(let url) = result {
                model.importImage(from: url)
            }
        }
    }

    private var artwork: some View {
        let shape = RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
        return ZStack {
            shape.fill(.quaternary)

            if let image = model.displayedImage {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: placeholderSymbol)
                    .font(.system(size: 44, weight: .regular))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(width: EditorLayout.artworkSide, height: EditorLayout.artworkSide)
        .clipShape(shape)
        .overlay(shape.strokeBorder(MonoPodTheme.subtleBorder, lineWidth: 0.5))
        .accessibilityElement()
        .accessibilityLabel(loc.tr(.artworkSection))
    }

    private func message(for notice: EditorArtworkModel.Notice) -> String {
        switch notice {
        case .found: return loc.tr(.searchArtworkOnlineFound)
        case .notFound: return loc.tr(.searchArtworkOnlineNotFound)
        case .unreadableImage: return isPortuguese ? "Não foi possível ler esta imagem." : "This image could not be read."
        case .captureFailed: return isPortuguese ? "Não foi possível extrair um quadro do vídeo." : "Could not capture a frame from the video."
        }
    }
}

extension EditorArtworkPanel where ExtraActions == EmptyView {
    init(model: EditorArtworkModel, loc: LocalizationManager, placeholderSymbol: String, onSearch: @escaping () -> Void) {
        self.init(model: model, loc: loc, placeholderSymbol: placeholderSymbol, onSearch: onSearch) { EmptyView() }
    }
}

public struct BatchTrackEditChanges: Sendable {
    public var artist: String?
    public var album: String?
    public var albumArtist: String?
    public var genre: String?
    public var composer: String?
    public var year: Int?
    public var rating: Int?
    public var rememberPlaybackPosition: Bool?
    public var skipWhenShuffling: Bool?

    public init(
        artist: String? = nil,
        album: String? = nil,
        albumArtist: String? = nil,
        genre: String? = nil,
        composer: String? = nil,
        year: Int? = nil,
        rating: Int? = nil,
        rememberPlaybackPosition: Bool? = nil,
        skipWhenShuffling: Bool? = nil
    ) {
        self.artist = artist
        self.album = album
        self.albumArtist = albumArtist
        self.genre = genre
        self.composer = composer
        self.year = year
        self.rating = rating
        self.rememberPlaybackPosition = rememberPlaybackPosition
        self.skipWhenShuffling = skipWhenShuffling
    }
}

public struct BatchTrackEditModalView: View {
    public let tracks: [iPodTrack]
    @Bindable var appState: AppState
    @StateObject private var artwork = EditorArtworkModel()

    @State private var artist: String
    @State private var album: String
    @State private var albumArtist: String
    @State private var genre: String
    @State private var composer: String
    @State private var yearString: String
    @State private var rating: Int
    @State private var ratingModified = false
    @State private var applyRememberPosition = false
    @State private var rememberPlaybackPosition: Bool
    @State private var applySkipShuffle = false
    @State private var skipWhenShuffling: Bool

    private let initialArtist: String
    private let initialAlbum: String
    private let initialAlbumArtist: String
    private let initialGenre: String
    private let initialComposer: String
    private let initialYearString: String

    public init(tracks: [iPodTrack], appState: AppState) {
        self.tracks = tracks
        self.appState = appState

        func sharedString(_ keyPath: KeyPath<iPodTrack, String>) -> String {
            guard let first = tracks.first?[keyPath: keyPath] else { return "" }
            return tracks.allSatisfy({ $0[keyPath: keyPath] == first }) ? first : ""
        }

        let sArtist = sharedString(\.artist)
        let sAlbum = sharedString(\.album)
        let sAlbumArtist = sharedString(\.albumArtist)
        let sGenre = sharedString(\.genre)
        let sComposer = sharedString(\.composer)
        let firstYear = tracks.first?.year ?? 0
        let sYear = (firstYear > 0 && tracks.allSatisfy({ $0.year == firstYear })) ? "\(firstYear)" : ""
        let firstRating = tracks.first?.rating ?? 0
        let sRating = tracks.allSatisfy({ $0.rating == firstRating }) ? firstRating : 0

        self.initialArtist = sArtist
        self.initialAlbum = sAlbum
        self.initialAlbumArtist = sAlbumArtist
        self.initialGenre = sGenre
        self.initialComposer = sComposer
        self.initialYearString = sYear

        self._artist = State(initialValue: sArtist)
        self._album = State(initialValue: sAlbum)
        self._albumArtist = State(initialValue: sAlbumArtist)
        self._genre = State(initialValue: sGenre)
        self._composer = State(initialValue: sComposer)
        self._yearString = State(initialValue: sYear)
        self._rating = State(initialValue: sRating)
        self._rememberPlaybackPosition = State(initialValue: tracks.first?.rememberPlaybackPosition ?? false)
        self._skipWhenShuffling = State(initialValue: tracks.first?.skipWhenShuffling ?? false)
    }

    private var loc: LocalizationManager { appState.loc }
    private var isPortuguese: Bool { loc.language == .portuguese }
    private var mixedPrompt: String { isPortuguese ? "Vários Valores (manter)" : "Multiple Values (keep)" }

    public var body: some View {
        MonoPodSheet(
            title: isPortuguese ? "Editar \(tracks.count) Músicas em Lote" : "Batch Edit \(tracks.count) Songs",
            subtitle: isPortuguese
                ? "Apenas os campos alterados serão aplicados às \(tracks.count) faixas selecionadas"
                : "Only modified fields will be applied across the \(tracks.count) selected tracks",
            systemImage: "square.stack.3d.up.fill",
            size: .large,
            height: EditorLayout.sheetHeight,
            scrolls: true
        ) {
            VStack(alignment: .leading, spacing: MonoPodTheme.sheetSpacing) {
                EditorDetailsLayout {
                    EditorArtworkPanel(
                        model: artwork,
                        loc: loc,
                        placeholderSymbol: "square.stack.fill",
                        onSearch: searchOnlineArtwork
                    )
                } form: {
                    Grid(alignment: .leading, horizontalSpacing: EditorLayout.columnSpacing, verticalSpacing: EditorLayout.rowSpacing) {
                        GridRow {
                            EditorTextField(label: loc.tr(.trackArtist), text: $artist, prompt: initialArtist.isEmpty ? mixedPrompt : nil)
                            EditorTextField(label: loc.tr(.trackAlbum), text: $album, prompt: initialAlbum.isEmpty ? mixedPrompt : nil)
                        }
                        GridRow {
                            EditorTextField(label: loc.tr(.trackAlbumArtist), text: $albumArtist, prompt: initialAlbumArtist.isEmpty ? mixedPrompt : nil)
                            EditorGenreField(
                                label: loc.tr(.trackGenre),
                                text: $genre,
                                suggestions: TrackEditDraft.appleMusicGenres,
                                menuHelp: isPortuguese ? "Escolher um gênero do Apple Music" : "Choose an Apple Music genre"
                            )
                        }
                        GridRow {
                            EditorTextField(label: loc.tr(.trackComposer), text: $composer, prompt: initialComposer.isEmpty ? mixedPrompt : nil)
                            EditorYearField(label: loc.tr(.trackYear), text: $yearString, isPortuguese: isPortuguese)
                        }
                        GridRow {
                            EditorField(label: loc.tr(.trackRating)) {
                                EditorRatingControl(
                                    rating: Binding(
                                        get: { rating },
                                        set: {
                                            rating = $0
                                            ratingModified = true
                                        }
                                    ),
                                    isPortuguese: isPortuguese
                                )
                            }
                            Spacer()
                        }
                    }
                }

                MonoPodSection(isPortuguese ? "Opções de Reprodução em Lote" : "Batch Playback Options") {
                    MonoPodRow(
                        systemImage: "bookmark.fill",
                        tint: Color(nsColor: .systemBlue),
                        title: isPortuguese ? "Alterar 'Lembrar Posição'" : "Modify 'Remember Playback Position'",
                        subtitle: isPortuguese ? "Define se o iPod retoma a faixa de onde parou" : "Sets whether the iPod resumes playback position"
                    ) {
                        HStack(spacing: 10) {
                            if applyRememberPosition {
                                Toggle(isPortuguese ? "Ativo" : "On", isOn: $rememberPlaybackPosition)
                                    .toggleStyle(.checkbox)
                                    .font(.system(size: 12))
                            }
                            Toggle("", isOn: $applyRememberPosition)
                                .toggleStyle(.switch)
                                .controlSize(.small)
                                .labelsHidden()
                        }
                    }

                    MonoPodRowDivider(inset: 50)

                    MonoPodRow(
                        systemImage: "shuffle",
                        tint: Color(nsColor: .systemOrange),
                        title: isPortuguese ? "Alterar 'Pular no Aleatório'" : "Modify 'Skip When Shuffling'",
                        subtitle: isPortuguese ? "Define se as faixas são ignoradas no modo aleatório" : "Sets whether tracks are skipped when shuffling"
                    ) {
                        HStack(spacing: 10) {
                            if applySkipShuffle {
                                Toggle(isPortuguese ? "Ativo" : "On", isOn: $skipWhenShuffling)
                                    .toggleStyle(.checkbox)
                                    .font(.system(size: 12))
                            }
                            Toggle("", isOn: $applySkipShuffle)
                                .toggleStyle(.switch)
                                .controlSize(.small)
                                .labelsHidden()
                        }
                    }
                }
            }
        } footer: {
            Button(loc.tr(.cancel)) {
                appState.closeBatchEditModal()
            }
            .buttonStyle(LiquidGlassButton())
            .keyboardShortcut(.cancelAction)

            Spacer()

            Button(loc.tr(.saveChanges)) {
                saveBatch()
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
            .keyboardShortcut(.defaultAction)
        }
        .task {
            if let rep = tracks.first {
                await artwork.loadExisting(for: rep, appState: appState)
            }
        }
        .onDisappear {
            artwork.cancel()
        }
    }

    private func searchOnlineArtwork() {
        let searchAlbum = album.isEmpty ? (tracks.first?.album ?? "") : album
        let searchArtist = artist.isEmpty ? (tracks.first?.artist ?? "") : artist
        let searchTitle = tracks.first?.title ?? ""
        artwork.searchOnline {
            await ArtworkSearchService.shared.searchArtwork(
                album: searchAlbum,
                artist: searchArtist,
                title: searchTitle,
                isAudiobook: false
            )
        }
    }

    private func saveBatch() {
        artwork.cancel()
        let trimmedArtist = artist.trimmingCharacters(in: .whitespaces)
        let trimmedAlbum = album.trimmingCharacters(in: .whitespaces)
        let trimmedAlbumArtist = albumArtist.trimmingCharacters(in: .whitespaces)
        let trimmedGenre = genre.trimmingCharacters(in: .whitespaces)
        let trimmedComposer = composer.trimmingCharacters(in: .whitespaces)
        let trimmedYear = yearString.trimmingCharacters(in: .whitespaces)

        let changes = BatchTrackEditChanges(
            artist: (trimmedArtist != initialArtist && !trimmedArtist.isEmpty) ? trimmedArtist : nil,
            album: (trimmedAlbum != initialAlbum && !trimmedAlbum.isEmpty) ? trimmedAlbum : nil,
            albumArtist: (trimmedAlbumArtist != initialAlbumArtist && !trimmedAlbumArtist.isEmpty) ? trimmedAlbumArtist : nil,
            genre: (trimmedGenre != initialGenre && !trimmedGenre.isEmpty) ? trimmedGenre : nil,
            composer: (trimmedComposer != initialComposer && !trimmedComposer.isEmpty) ? trimmedComposer : nil,
            year: (trimmedYear != initialYearString) ? Int(trimmedYear) : nil,
            rating: ratingModified ? rating : nil,
            rememberPlaybackPosition: applyRememberPosition ? rememberPlaybackPosition : nil,
            skipWhenShuffling: applySkipShuffle ? skipWhenShuffling : nil
        )

        appState.saveBatchEditedTracks(
            tracks: tracks,
            changes: changes,
            newArtworkImage: artwork.replacementImage,
            removeArtwork: artwork.isRemoved
        )
    }
}
