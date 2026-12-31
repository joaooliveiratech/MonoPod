import SwiftUI

struct AudiobooksView: View {
    let appState: AppState

    var body: some View {
        let audiobooks = appState.filteredAudiobooksList
        if audiobooks.isEmpty {
            emptyState
        } else {
            VStack(spacing: 0) {
                LibrarySummaryBar {
                    Text(summary(of: audiobooks))
                } trailing: {
                    MissingCoversButton(
                        count: audiobooks.count { !appState.artworkCache.hasArtwork(for: $0) },
                        category: .audiobooks,
                        appState: appState
                    )
                }

                ScrollView {
                    if appState.displayMode == .table {
                        LazyVStack(spacing: 0) {
                            ForEach(audiobooks) { track in
                                AudiobookRowView(track: track, appState: appState, queue: audiobooks)
                            }
                        }
                        .padding(.horizontal, LibraryLayout.rowInset)
                        .padding(.bottom, 8)
                    } else {
                        LazyVGrid(columns: LibraryLayout.gridColumns, alignment: .leading, spacing: LibraryLayout.gridSpacing) {
                            ForEach(audiobooks) { track in
                                AudiobookCardView(track: track, appState: appState, queue: audiobooks)
                            }
                        }
                        .padding(.horizontal, LibraryLayout.pagePadding)
                        .padding(.bottom, LibraryLayout.pagePadding)
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        let loc = appState.loc
        return LibraryEmptyState(
            appState: appState,
            systemImage: "books.vertical",
            title: loc.tr(.noAudiobooksFound),
            message: loc.tr(.noAudiobooksDetail),
            noMatches: ("No audiobooks match", "Nenhum audiolivro corresponde a")
        ) {
            Button {
                appState.isImportSheetPresented = true
            } label: {
                Label(loc.tr(.addAudiobooks), systemImage: "plus")
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
        }
    }

    private func summary(of audiobooks: [iPodTrack]) -> String {
        let loc = appState.loc
        let totalMinutes = audiobooks.reduce(0) { $0 + max(0, $1.durationMs) } / 60_000
        let duration = totalMinutes >= 60 ? "\(totalMinutes / 60)h \(totalMinutes % 60)m" : "\(totalMinutes)m"
        return loc.english("\(duration) of audio", portuguese: "\(duration) de áudio")
    }
}

private struct AudiobookRowView: View {
    let track: iPodTrack
    let appState: AppState
    let queue: [iPodTrack]

    @State private var isHovered = false

    var body: some View {
        let loc = appState.loc
        let isCurrent = appState.player.currentTrack?.id == track.id

        HStack(spacing: 12) {
            LibraryPlayIndicator(
                index: nil,
                isHovered: isHovered,
                isActive: isCurrent,
                isPlaying: isCurrent && appState.player.isPlaying,
                onPlay: { appState.togglePlayback(of: track, inQueue: queue) }
            )

            TrackArtwork(track: track, appState: appState, symbol: "books.vertical", cornerRadius: MonoPodTheme.badgeRadius)
                .frame(width: LibraryLayout.rowArtworkSize, height: LibraryLayout.rowArtworkSize)

            LibraryRowTitle(title: track.title, subtitle: track.authorName(loc: loc), isActive: isCurrent)

            AudiobookProgressLabel(track: track, loc: loc)
                .frame(width: 150, alignment: .leading)

            LibraryRowValue(track.formattedDuration, width: 72)

            LibraryRowValue(track.formattedSize, width: 64)

            LibraryMoreMenu {
                AudiobookMenuItems(track: track, queue: queue, appState: appState)
            }
        }
        .libraryRow(isSelected: appState.isTrackSelected(track)) { isHovered = $0 }
        .mediaItemGestures(
            onSelect: { appState.selectTrackFromClick(track, in: queue) },
            onOpen: { appState.playTrackPreview(track, inQueue: queue) }
        )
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
    let appState: AppState
    let queue: [iPodTrack]

    var body: some View {
        let isCurrent = appState.player.currentTrack?.id == track.id
        LibraryCard(
            title: track.title,
            subtitle: track.authorName(loc: appState.loc),
            progress: track.bookmarkTimeMs > 0 ? track.bookmarkProgress : nil,
            isSelected: appState.isTrackSelected(track),
            isActive: isCurrent,
            isPlaying: isCurrent && appState.player.isPlaying,
            onPlay: { appState.togglePlayback(of: track, inQueue: queue) }
        ) {
            TrackArtwork(track: track, appState: appState, symbol: "books.vertical")
        }
        .mediaItemGestures(
            onSelect: { appState.selectTrackFromClick(track, in: queue) },
            onOpen: { appState.playTrackPreview(track, inQueue: queue) }
        )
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

private extension iPodTrack {
    @MainActor
    func authorName(loc: LocalizationManager) -> String {
        artist.isEmpty || artist == "Unknown Artist"
            ? loc.english("Unknown Author", portuguese: "Autor Desconhecido")
            : artist
    }
}
