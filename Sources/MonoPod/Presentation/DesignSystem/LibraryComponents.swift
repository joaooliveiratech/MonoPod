import AppKit
import SwiftUI

public enum LibraryLayout {
    public static let pagePadding: CGFloat = 24
    public static let rowInset: CGFloat = 14
    public static let sectionSpacing: CGFloat = 24
    public static let gridSpacing: CGFloat = 20
    public static let rowHeight: CGFloat = 48
    public static let rowArtworkSize: CGFloat = 36
    public static let heroArtworkSize: CGFloat = 180
    public static let gridColumns = [GridItem(.adaptive(minimum: 160, maximum: 220), spacing: gridSpacing, alignment: .top)]
    public static let widescreenGridColumns = [GridItem(.adaptive(minimum: 240, maximum: 320), spacing: gridSpacing, alignment: .top)]
}

struct LibraryArtwork: View {
    let image: NSImage?
    let symbol: String
    var cornerRadius: CGFloat = MonoPodTheme.cardRadius

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .transition(.opacity)
                } else {
                    Rectangle()
                        .fill(.quaternary)
                    Image(systemName: symbol)
                        .font(.system(size: min(geometry.size.width, geometry.size.height) * 0.3))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(MonoPodTheme.subtleBorder, lineWidth: 0.5)
        )
        .animation(MonoPodTheme.Motion.quick, value: image != nil)
        .accessibilityHidden(true)
    }
}

struct TrackArtwork: View {
    let track: iPodTrack?
    let appState: AppState
    var symbol: String = "music.note"
    var cornerRadius: CGFloat = MonoPodTheme.cardRadius

    @State private var loaded: (trackID: UInt32, image: NSImage)?

    private struct LoadRequest: Equatable {
        let trackID: UInt32?
        let artworkID: UInt32?
        let revision: Int
    }

    var body: some View {
        let cache = appState.artworkCache
        let request = LoadRequest(trackID: track?.id, artworkID: track?.artworkID, revision: cache.revision)
        LibraryArtwork(image: image(in: cache), symbol: symbol, cornerRadius: cornerRadius)
            .task(id: request) {
                guard let track, let mountPath = appState.detector.selectedDevice?.mountPath else {
                    loaded = nil
                    return
                }
                let image = await cache.loadArtwork(for: track, mountPath: mountPath)
                guard !Task.isCancelled else { return }
                loaded = image.map { (track.id, $0) }
            }
    }

    private func image(in cache: ArtworkCache) -> NSImage? {
        guard let track else { return nil }
        if let cached = cache.artwork(for: track) { return cached }
        return loaded?.trackID == track.id ? loaded?.image : nil
    }
}

struct PlaylistArtwork: View {
    let playlist: iPodPlaylist
    let appState: AppState
    var cornerRadius: CGFloat = MonoPodTheme.cardRadius

    @State private var custom: NSImage?

    private struct LoadRequest: Equatable {
        let playlistID: UInt32
        let revision: Int
    }

    var body: some View {
        let cache = appState.artworkCache
        Group {
            if let image = cache.playlistArtwork(for: playlist.id) ?? custom {
                LibraryArtwork(image: image, symbol: playlist.symbolName, cornerRadius: cornerRadius)
            } else {
                TrackArtwork(
                    track: appState.firstTrack(in: playlist),
                    appState: appState,
                    symbol: playlist.symbolName,
                    cornerRadius: cornerRadius
                )
            }
        }
        .task(id: LoadRequest(playlistID: playlist.id, revision: cache.revision)) {
            guard let mountPath = appState.detector.selectedDevice?.mountPath else { return }
            let image = await cache.loadPlaylistArtwork(for: playlist.id, mountPath: mountPath)
            guard !Task.isCancelled else { return }
            custom = image
        }
    }
}

struct LibraryCard<Artwork: View>: View {
    let title: String
    let subtitle: String
    var caption: String?
    var titleSymbol: String?
    var progress: Double?
    var aspectRatio: CGFloat = 1
    var isSelected = false
    var isActive = false
    var isPlaying = false
    var onPlay: (() -> Void)?
    @ViewBuilder let artwork: Artwork

    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            artwork
                .aspectRatio(aspectRatio, contentMode: .fit)
                .overlay(alignment: .bottomTrailing) {
                    if let onPlay, isHovered || isActive {
                        playButton(action: onPlay)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
                        .strokeBorder(isSelected ? MonoPodTheme.accentColor : Color.clear, lineWidth: 2)
                )
                .shadow(color: .black.opacity(isHovered ? 0.18 : 0.1), radius: isHovered ? 10 : 6, y: 3)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(isActive ? MonoPodTheme.accentColor : Color.primary)
                        .lineLimit(1)

                    if let titleSymbol {
                        Image(systemName: titleSymbol)
                            .font(.system(size: 10))
                            .foregroundStyle(MonoPodTheme.accentColor)
                    }
                }

                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                if let caption {
                    Text(caption)
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }

                if let progress {
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)
                        .tint(MonoPodTheme.accentColor)
                        .padding(.top, 4)
                }
            }
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .animation(MonoPodTheme.Motion.quick, value: isHovered)
    }

    private func playButton(action: @escaping () -> Void) -> some View {
        let loc = LocalizationManager.shared
        let label = isPlaying ? loc.tr(.pausePreview) : loc.tr(.playPreview)
        return Button(action: action) {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Circle().fill(MonoPodTheme.accentColor))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .padding(8)
        .help(label)
        .accessibilityLabel(label)
        .transition(.opacity)
    }
}

struct LibraryRowBackground: ViewModifier {
    let isSelected: Bool
    @State private var isHovered = false
    var onHoverChange: ((Bool) -> Void)?

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 10)
            .frame(minHeight: LibraryLayout.rowHeight)
            .background(
                RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous)
                    .fill(isSelected ? MonoPodTheme.accentColor.opacity(0.14) : (isHovered ? Color.primary.opacity(0.05) : Color.clear))
            )
            .contentShape(Rectangle())
            .onHover { hovering in
                isHovered = hovering
                onHoverChange?(hovering)
            }
            .animation(MonoPodTheme.Motion.quick, value: isHovered)
            .animation(MonoPodTheme.Motion.quick, value: isSelected)
    }
}

extension View {
    func libraryRow(isSelected: Bool = false, onHoverChange: ((Bool) -> Void)? = nil) -> some View {
        modifier(LibraryRowBackground(isSelected: isSelected, onHoverChange: onHoverChange))
    }

    func mediaItemGestures(onSelect: @escaping () -> Void, onOpen: @escaping () -> Void) -> some View {
        onTapGesture(count: 2, perform: onOpen)
            .simultaneousGesture(TapGesture().onEnded(onSelect))
    }

    func libraryTableHeader() -> some View {
        font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, LibraryLayout.pagePadding)
            .frame(height: 32)
            .background(Color.primary.opacity(0.03))
    }
}

struct LibraryPlayIndicator: View {
    let index: Int?
    let isHovered: Bool
    let isActive: Bool
    let isPlaying: Bool
    let onPlay: () -> Void

    var body: some View {
        let loc = LocalizationManager.shared
        let label = isPlaying ? loc.tr(.pausePreview) : loc.tr(.playPreview)
        ZStack {
            if isHovered || isActive {
                Button(action: onPlay) {
                    Image(systemName: playingSymbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(MonoPodTheme.accentColor)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(label)
                .accessibilityLabel(label)
            } else if let index {
                Text("\(index)")
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 28)
    }

    private var playingSymbol: String {
        guard isPlaying else { return "play.fill" }
        return isHovered ? "pause.fill" : "speaker.wave.2.fill"
    }
}

struct LibraryRowTitle: View {
    let title: String
    let subtitle: String?
    var isActive = false
    var symbol: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isActive ? MonoPodTheme.accentColor : Color.primary)
                    .lineLimit(1)

                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct LibraryRowValue: View {
    let text: String
    let width: CGFloat
    var alignment: Alignment = .trailing

    init(_ text: String, width: CGFloat, alignment: Alignment = .trailing) {
        self.text = text
        self.width = width
        self.alignment = alignment
    }

    var body: some View {
        Text(text)
            .font(.system(size: 12).monospacedDigit())
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .frame(width: width, alignment: alignment)
    }
}

struct LibraryCollectionRow<Artwork: View>: View {
    let title: String
    var badge: (text: String, symbol: String)?
    let detail: String
    var year: String?
    let count: Int
    @ViewBuilder let artwork: Artwork

    var body: some View {
        HStack(spacing: 12) {
            artwork
                .frame(width: LibraryLayout.rowArtworkSize, height: LibraryLayout.rowArtworkSize)

            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if let badge {
                    MonoPodBadge(badge.text, systemImage: badge.symbol, tint: MonoPodTheme.accentColor)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let year {
                LibraryRowValue(year, width: 64)
            }

            LibraryRowValue("\(count)", width: 64)

            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.tertiary)
                .frame(width: 12)
        }
        .libraryRow()
    }
}

struct LibraryMoreMenu<Items: View>: View {
    @ViewBuilder let items: Items

    var body: some View {
        let title = LocalizationManager.shared.english("More Actions", portuguese: "Mais Ações")
        Menu {
            items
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
        .help(title)
        .accessibilityLabel(title)
    }
}

struct LibraryDetailBar<Actions: View>: View {
    let backTitle: String
    let onBack: () -> Void
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button(action: onBack) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 12, weight: .semibold))
                        Text(backTitle)
                            .font(.system(size: 13, weight: .medium))
                    }
                    .foregroundStyle(MonoPodTheme.accentColor)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer()

                actions
            }
            .buttonStyle(MonoPodToolbarButtonStyle())
            .padding(.horizontal, LibraryLayout.pagePadding)
            .frame(height: 48)

            Divider().opacity(0.5)
        }
    }
}

struct LibraryDetailHeader<Artwork: View, Actions: View>: View {
    let eyebrow: String
    var badge: (text: String, symbol: String)?
    let title: String
    var subtitle: String?
    var description: String?
    let metadata: [String?]
    @ViewBuilder let artwork: Artwork
    @ViewBuilder let actions: Actions

    var body: some View {
        HStack(alignment: .bottom, spacing: LibraryLayout.sectionSpacing) {
            artwork
                .frame(width: LibraryLayout.heroArtworkSize, height: LibraryLayout.heroArtworkSize)
                .shadow(color: .black.opacity(0.2), radius: 14, y: 6)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(eyebrow)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)

                    if let badge {
                        MonoPodBadge(badge.text, systemImage: badge.symbol, tint: MonoPodTheme.accentColor)
                    }
                }

                Text(title)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(MonoPodTheme.accentColor)
                        .lineLimit(1)
                }

                if let description, !description.isEmpty {
                    Text(description)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Text(metadata.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    actions
                }
                .padding(.top, 8)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, LibraryLayout.pagePadding)
        .padding(.top, LibraryLayout.pagePadding)
    }
}

struct PlaybackActions: View {
    let tracks: [iPodTrack]
    let appState: AppState

    var body: some View {
        Button {
            play(tracks)
        } label: {
            Label(appState.loc.tr(.playAll), systemImage: "play.fill")
        }
        .buttonStyle(LiquidGlassButton(isProminent: true))
        .disabled(tracks.isEmpty)

        Button {
            play(tracks.shuffled())
        } label: {
            Label(appState.loc.tr(.shuffle), systemImage: "shuffle")
        }
        .buttonStyle(LiquidGlassButton())
        .disabled(tracks.isEmpty)
    }

    private func play(_ queue: [iPodTrack]) {
        guard let first = queue.first else { return }
        appState.playTrackPreview(first, inQueue: queue)
    }
}

struct LibraryEmptyState<Actions: View>: View {
    let appState: AppState
    let systemImage: String
    let title: String
    let message: String
    let noMatches: (english: String, portuguese: String)
    @ViewBuilder let actions: Actions

    var body: some View {
        let loc = appState.loc
        let query = appState.searchQuery.trimmingCharacters(in: .whitespaces)
        if query.isEmpty {
            MonoPodEmptyState(systemImage: systemImage, title: title, message: message) { actions }
        } else {
            MonoPodEmptyState(
                systemImage: "magnifyingglass",
                title: loc.english("No Results", portuguese: "Nenhum Resultado"),
                message: loc.english("\(noMatches.english) “\(query)”.", portuguese: "\(noMatches.portuguese) “\(query)”.")
            ) {
                Button(loc.english("Clear Search", portuguese: "Limpar Busca")) {
                    appState.searchQuery = ""
                }
                .buttonStyle(LiquidGlassButton())
            }
        }
    }
}

struct MissingCoversButton: View {
    let count: Int
    let category: ArtworkSearchMediaCategory
    let appState: AppState

    var body: some View {
        if count > 0 {
            Button {
                appState.openArtworkSearchModal(scope: .missingOnly, category: category)
            } label: {
                Label(
                    appState.loc.english("Find Missing Covers (\(count))", portuguese: "Buscar Capas Ausentes (\(count))"),
                    systemImage: "sparkles"
                )
            }
            .buttonStyle(MonoPodToolbarButtonStyle())
        }
    }
}

struct LibraryTable<Header: View, Rows: View>: View {
    @ViewBuilder let header: Header
    @ViewBuilder let rows: Rows

    @State private var tableWidth: CGFloat = 0
    @State private var rowsWidth: CGFloat = 0

    var body: some View {
        let scrollerWidth = max(0, tableWidth - rowsWidth)
        VStack(spacing: 0) {
            header
                .padding(.trailing, scrollerWidth)
                .background(alignment: .trailing) {
                    Color.primary.opacity(0.03).frame(width: scrollerWidth)
                }
            Divider().opacity(0.5)
            ScrollView {
                rows
                    .frame(maxWidth: .infinity)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowsWidth = $0 }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { tableWidth = $0 }
        }
    }
}

struct LibrarySummaryBar<Leading: View, Trailing: View>: View {
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            leading
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer()
            trailing
        }
        .padding(.horizontal, LibraryLayout.pagePadding)
        .frame(height: 48)
    }
}

extension iPodPlaylist {
    var symbolName: String {
        if isVideo { return "film.stack" }
        return isSmart ? "sparkles" : "music.note.list"
    }
}
