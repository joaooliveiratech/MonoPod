import SwiftUI
import AppKit

public struct AudiobooksView: View {
    @ObservedObject var appState: AppState

    private static let gridColumns = [GridItem(.adaptive(minimum: 160), spacing: 20)]

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        let audiobooks = appState.filteredAudiobooksList
        Group {
            if audiobooks.isEmpty {
                emptyState
            } else {
                VStack(spacing: 0) {
                    AudiobooksSummaryBar(audiobooks: audiobooks, appState: appState, artworkCache: appState.artworkCache)

                    if appState.displayMode == .table {
                        audiobooksTable(audiobooks)
                    } else {
                        audiobooksGrid(audiobooks)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        let loc = appState.loc
        let query = appState.searchQuery.trimmingCharacters(in: .whitespaces)
        if query.isEmpty {
            MonoPodEmptyState(
                systemImage: "books.vertical",
                title: loc.tr(.noAudiobooksFound),
                message: loc.tr(.noAudiobooksDetail)
            ) {
                Button {
                    appState.isImportSheetPresented = true
                } label: {
                    Label(loc.tr(.addAudiobooks), systemImage: "plus")
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
            }
        } else {
            MonoPodEmptyState(
                systemImage: "magnifyingglass",
                title: loc.english("No Results", portuguese: "Nenhum Resultado"),
                message: loc.english("No audiobooks match “\(query)”.", portuguese: "Nenhum audiolivro corresponde a “\(query)”.")
            ) {
                Button(loc.english("Clear Search", portuguese: "Limpar Busca")) {
                    appState.searchQuery = ""
                }
                .buttonStyle(LiquidGlassButton(isProminent: false))
            }
        }
    }

    private func audiobooksTable(_ audiobooks: [iPodTrack]) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(audiobooks) { track in
                    AudiobookRowView(track: track, appState: appState, queue: audiobooks)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    private func audiobooksGrid(_ audiobooks: [iPodTrack]) -> some View {
        ScrollView {
            LazyVGrid(columns: Self.gridColumns, alignment: .leading, spacing: 20) {
                ForEach(audiobooks) { track in
                    AudiobookCardView(track: track, appState: appState, queue: audiobooks)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
    }
}

private struct AudiobooksSummaryBar: View {
    let audiobooks: [iPodTrack]
    @ObservedObject var appState: AppState
    @ObservedObject var artworkCache: ArtworkCache

    var body: some View {
        let loc = appState.loc
        let missingCoversCount = audiobooks.reduce(0) { count, track in
            artworkCache.artwork(for: track) == nil ? count + 1 : count
        }
        HStack(spacing: 12) {
            Text(summary)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer()

            if missingCoversCount > 0 {
                Button {
                    appState.openArtworkSearchModal(scope: .missingOnly, category: .audiobooks)
                } label: {
                    Label(
                        loc.english("Find Missing Covers (\(missingCoversCount))", portuguese: "Buscar Capas Ausentes (\(missingCoversCount))"),
                        systemImage: "sparkles"
                    )
                }
                .buttonStyle(MonoPodToolbarButtonStyle())
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    private var summary: String {
        let loc = appState.loc
        let count = audiobooks.count
        let totalMs = audiobooks.reduce(0) { $0 + max(0, $1.durationMs) }
        let hours = totalMs / 3_600_000
        let minutes = (totalMs % 3_600_000) / 60_000
        let duration = hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"
        return loc.language == .portuguese
            ? "\(count) \(count == 1 ? "audiolivro" : "audiolivros") · \(duration) de áudio"
            : "\(count) \(count == 1 ? "audiobook" : "audiobooks") · \(duration) of audio"
    }
}

private struct AudiobookRowView: View {
    let track: iPodTrack
    @ObservedObject var appState: AppState
    let queue: [iPodTrack]

    @State private var isHovered: Bool = false

    var body: some View {
        let loc = appState.loc
        let isCurrent = appState.player.currentTrack?.id == track.id
        let isPlaying = isCurrent && appState.player.isPlaying
        let isSelected = appState.selectedTrackIDs.contains(track.id)
        let playTitle = isPlaying ? loc.tr(.pausePreview) : loc.tr(.playPreview)
        let moreTitle = loc.english("More Actions", portuguese: "Mais Ações")

        HStack(spacing: 12) {
            Button {
                togglePlayback(track: track, queue: queue, appState: appState)
            } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(MonoPodTheme.accentColor)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(isHovered || isCurrent ? 1 : 0)
            .help(playTitle)
            .accessibilityLabel(playTitle)

            AudiobookArtworkView(
                track: track,
                artworkCache: appState.artworkCache,
                mountPath: appState.detector.selectedDevice?.mountPath,
                cornerRadius: MonoPodTheme.smallRadius
            )
            .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isCurrent ? AnyShapeStyle(MonoPodTheme.accentColor) : AnyShapeStyle(.primary))
                    .lineLimit(1)

                Text(track.authorName(loc: loc))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            AudiobookProgressLabel(track: track, loc: loc)
                .frame(width: 150, alignment: .leading)

            Text(track.formattedDuration)
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 72, alignment: .trailing)

            Text(track.formattedSize)
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .trailing)

            Menu {
                AudiobookMenuItems(track: track, queue: queue, appState: appState)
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
            .help(moreTitle)
            .accessibilityLabel(moreTitle)
        }
        .padding(.horizontal, 8)
        .frame(height: 44)
        .background(
            RoundedRectangle(cornerRadius: MonoPodTheme.smallRadius, style: .continuous)
                .fill(isSelected ? MonoPodTheme.accentColor.opacity(0.16) : (isHovered ? Color.primary.opacity(0.04) : Color.clear))
        )
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture(count: 2) {
            appState.playTrackPreview(track, inQueue: queue)
        }
        .simultaneousGesture(TapGesture().onEnded {
            appState.selectTrack(track.id, toggle: NSEvent.modifierFlags.contains(.command))
        })
        .contextMenu {
            AudiobookMenuItems(track: track, queue: queue, appState: appState)
        }
    }
}

private struct AudiobookProgressLabel: View {
    let track: iPodTrack
    let loc: LocalizationManager

    var body: some View {
        if track.bookmarkTimeMs > 0 {
            HStack(spacing: 8) {
                ProgressView(value: track.bookmarkProgress)
                    .progressViewStyle(.linear)
                    .tint(MonoPodTheme.accentColor)
                    .frame(width: 60)

                Text(track.formattedBookmark)
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(loc.tr(.bookmarkedAt(track.formattedBookmark)))
        } else {
            Text(loc.english("Not Started", portuguese: "Não Iniciado"))
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)
        }
    }
}

private struct AudiobookCardView: View {
    let track: iPodTrack
    @ObservedObject var appState: AppState
    let queue: [iPodTrack]

    @State private var isHovered: Bool = false

    var body: some View {
        let loc = appState.loc
        let isCurrent = appState.player.currentTrack?.id == track.id
        let isPlaying = isCurrent && appState.player.isPlaying
        let isSelected = appState.selectedTrackIDs.contains(track.id)
        let playTitle = isPlaying ? loc.tr(.pausePreview) : loc.tr(.playPreview)

        VStack(alignment: .leading, spacing: 8) {
            AudiobookArtworkView(
                track: track,
                artworkCache: appState.artworkCache,
                mountPath: appState.detector.selectedDevice?.mountPath,
                cornerRadius: MonoPodTheme.cardRadius
            )
            .aspectRatio(1, contentMode: .fit)
            .overlay(alignment: .bottomTrailing) {
                if isHovered || isCurrent {
                    Button {
                        togglePlayback(track: track, queue: queue, appState: appState)
                    } label: {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(MonoPodTheme.accentColor))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(8)
                    .help(playTitle)
                    .accessibilityLabel(playTitle)
                    .transition(.opacity)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
                    .strokeBorder(isSelected ? MonoPodTheme.accentColor : Color.clear, lineWidth: 2)
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isCurrent ? AnyShapeStyle(MonoPodTheme.accentColor) : AnyShapeStyle(.primary))
                    .lineLimit(1)

                Text(track.authorName(loc: loc))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                if track.bookmarkTimeMs > 0 {
                    ProgressView(value: track.bookmarkProgress)
                        .progressViewStyle(.linear)
                        .tint(MonoPodTheme.accentColor)
                        .padding(.top, 4)
                        .accessibilityLabel(loc.tr(.bookmarkedAt(track.formattedBookmark)))
                }
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.15)) {
                isHovered = hovering
            }
        }
        .onTapGesture(count: 2) {
            appState.playTrackPreview(track, inQueue: queue)
        }
        .simultaneousGesture(TapGesture().onEnded {
            appState.selectTrack(track.id, toggle: NSEvent.modifierFlags.contains(.command))
        })
        .contextMenu {
            AudiobookMenuItems(track: track, queue: queue, appState: appState)
        }
    }
}

private struct AudiobookMenuItems: View {
    let track: iPodTrack
    let queue: [iPodTrack]
    let appState: AppState

    var body: some View {
        let loc = appState.loc
        Button {
            appState.playTrackPreview(track, inQueue: queue)
        } label: {
            Label(track.bookmarkTimeMs > 0 ? loc.tr(.resumeFromBookmark) : loc.tr(.playPreview), systemImage: "play.fill")
        }

        if track.bookmarkTimeMs > 0 {
            Button {
                appState.resetBookmark(track: track)
            } label: {
                Label(loc.tr(.resetBookmark), systemImage: "arrow.counterclockwise")
            }
        }

        Divider()

        Button {
            appState.openEditModal(for: track)
        } label: {
            Label(loc.tr(.editAudiobookTitle) + "…", systemImage: "pencil")
        }

        Button {
            appState.selectTrack(track.id)
            appState.openArtworkSearchModal(scope: .selectedOnly, category: .audiobooks)
        } label: {
            Label(loc.tr(.searchArtworkOnlineSingle), systemImage: "sparkles")
        }

        Divider()

        Button(role: .destructive) {
            appState.confirmDeleteTrack(track: track)
        } label: {
            Label(loc.tr(.deleteAudiobook), systemImage: "trash")
        }
    }
}

private struct AudiobookArtworkView: View {
    let track: iPodTrack
    @ObservedObject var artworkCache: ArtworkCache
    let mountPath: URL?
    let cornerRadius: CGFloat

    var body: some View {
        ZStack {
            if let image = artworkCache.artwork(for: track) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Rectangle()
                    .fill(.quaternary)
                    .overlay(
                        Image(systemName: "books.vertical")
                            .font(.system(size: cornerRadius > MonoPodTheme.smallRadius ? 32 : 14))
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
        .task(id: track.id) {
            guard let mountPath else { return }
            await artworkCache.loadArtwork(for: track, mountPath: mountPath)
        }
    }
}

@MainActor
private func togglePlayback(track: iPodTrack, queue: [iPodTrack], appState: AppState) {
    if appState.player.currentTrack?.id == track.id {
        appState.player.togglePlayPause()
    } else {
        appState.playTrackPreview(track, inQueue: queue)
    }
}

private extension iPodTrack {
    @MainActor
    func authorName(loc: LocalizationManager) -> String {
        artist.isEmpty || artist == "Unknown Artist"
            ? loc.english("Unknown Author", portuguese: "Autor Desconhecido")
            : artist
    }
}
