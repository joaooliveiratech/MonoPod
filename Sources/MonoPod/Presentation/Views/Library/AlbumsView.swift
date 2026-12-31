import SwiftUI

struct AlbumsView: View {
    let appState: AppState

    var body: some View {
        let albums = appState.albumsList
        if let album = appState.selectedAlbum {
            AlbumDetailView(title: album, appState: appState)
        } else if albums.isEmpty {
            LibraryEmptyState(
                appState: appState,
                systemImage: "square.stack",
                title: appState.loc.tr(.noAlbumsFound),
                message: appState.loc.tr(.noSongsDetail),
                noMatches: ("No albums match", "Nenhum álbum corresponde a")
            ) {}
        } else {
            let missingCovers = appState.missingArtworkAlbumsCount
            VStack(spacing: 0) {
                if missingCovers > 0 {
                    LibrarySummaryBar {} trailing: {
                        MissingCoversButton(count: missingCovers, category: .music, appState: appState)
                    }
                }

                if appState.displayMode == .grid {
                    ScrollView {
                        AlbumGrid(albums: albums, appState: appState)
                            .padding(.top, missingCovers > 0 ? 4 : LibraryLayout.gridSpacing)
                            .padding(.bottom, LibraryLayout.pagePadding)
                    }
                } else {
                    albumTable(albums)
                }
            }
        }
    }

    private func albumTable(_ albums: [AlbumInfo]) -> some View {
        let loc = appState.loc
        return LibraryTable {
            HStack(spacing: 12) {
                Color.clear.frame(width: LibraryLayout.rowArtworkSize, height: 1)
                Text(loc.tr(.colAlbum))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(loc.tr(.colArtist))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(loc.english("Year", portuguese: "Ano"))
                    .frame(width: 64, alignment: .trailing)
                Text(loc.english("Tracks", portuguese: "Faixas"))
                    .frame(width: 64, alignment: .trailing)
                Color.clear.frame(width: 12, height: 1)
            }
            .libraryTableHeader()
        } rows: {
            LazyVStack(spacing: 0) {
                ForEach(albums) { album in
                    Button {
                        withAnimation(MonoPodTheme.Motion.standard) { appState.openAlbum(album) }
                    } label: {
                        LibraryCollectionRow(
                            title: album.title,
                            detail: album.artist,
                            year: album.year > 0 ? String(album.year) : "—",
                            count: album.trackCount
                        ) {
                            TrackArtwork(
                                track: album.representativeTrack,
                                appState: appState,
                                symbol: "square.stack",
                                cornerRadius: MonoPodTheme.badgeRadius
                            )
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu { AlbumMenuItems(album: album, appState: appState) }
                }
            }
            .padding(.horizontal, LibraryLayout.rowInset)
            .padding(.vertical, 8)
        }
    }
}

struct AlbumGrid: View {
    let albums: [AlbumInfo]
    let appState: AppState

    var body: some View {
        LazyVGrid(columns: LibraryLayout.gridColumns, alignment: .leading, spacing: LibraryLayout.gridSpacing) {
            ForEach(albums) { album in
                Button {
                    withAnimation(MonoPodTheme.Motion.standard) { appState.openAlbum(album) }
                } label: {
                    LibraryCard(
                        title: album.title,
                        subtitle: album.artist,
                        caption: [album.year > 0 ? String(album.year) : nil, appState.loc.tr(.trackPlural(album.trackCount))]
                            .compactMap { $0 }
                            .joined(separator: " · ")
                    ) {
                        TrackArtwork(track: album.representativeTrack, appState: appState, symbol: "square.stack")
                    }
                }
                .buttonStyle(.plain)
                .contextMenu { AlbumMenuItems(album: album, appState: appState) }
            }
        }
        .padding(.horizontal, LibraryLayout.pagePadding)
    }
}

private struct AlbumMenuItems: View {
    let album: AlbumInfo
    let appState: AppState

    var body: some View {
        Button {
            appState.openReverseSyncModal(for: album)
        } label: {
            Label(appState.loc.tr(.exportAlbum), systemImage: "arrow.down.to.line.compact")
        }
    }
}

private struct AlbumDetailView: View {
    let title: String
    let appState: AppState

    var body: some View {
        let loc = appState.loc
        let tracks = appState.currentDisplayedTracks
        let coverTrack = tracks.first
        let year = tracks.map(\.year).filter { $0 > 0 }.min()
        let isMissingCover = coverTrack.map { !appState.artworkCache.hasArtwork(for: $0) } ?? false

        VStack(spacing: 0) {
            LibraryDetailBar(backTitle: loc.tr(.backToAlbums)) {
                withAnimation(MonoPodTheme.Motion.standard) { appState.selectedAlbum = nil }
            } actions: {
                if isMissingCover {
                    Button {
                        appState.selectedTrackIDs = Set(tracks.map(\.id))
                        appState.openArtworkSearchModal(scope: .selectedOnly, category: .music)
                    } label: {
                        Label(loc.tr(.searchArtworkHD), systemImage: "sparkles")
                    }
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: LibraryLayout.sectionSpacing) {
                    LibraryDetailHeader(
                        eyebrow: loc.tr(.colAlbum),
                        title: title,
                        subtitle: appState.selectedAlbumArtist ?? coverTrack?.artist,
                        metadata: [year.map(String.init), loc.tr(.trackPlural(tracks.count)), tracks.totalMinutesLabel(loc: loc)]
                    ) {
                        TrackArtwork(
                            track: coverTrack,
                            appState: appState,
                            symbol: "square.stack",
                            cornerRadius: MonoPodTheme.heroRadius
                        )
                    } actions: {
                        PlaybackActions(tracks: tracks, appState: appState)
                        Button {
                            appState.openReverseSyncModal(for: .album(name: title, tracks: tracks))
                        } label: {
                            Label(loc.tr(.exportAlbum), systemImage: "arrow.down.to.line.compact")
                        }
                        .buttonStyle(LiquidGlassButton())
                    }

                    if appState.displayMode == .grid {
                        TrackGrid(tracks: tracks, appState: appState)
                    } else {
                        VStack(spacing: 0) {
                            TrackTableHeader(tracks: tracks, appState: appState, leading: .trackNumber)
                            Divider().opacity(0.5)
                            TrackRows(tracks: tracks, appState: appState)
                        }
                    }
                }
                .padding(.bottom, LibraryLayout.pagePadding)
            }
        }
    }
}

extension [iPodTrack] {
    @MainActor
    func totalMinutesLabel(loc: LocalizationManager) -> String? {
        let minutes = reduce(0) { $0 + Swift.max(0, $1.durationMs) } / 60_000
        return minutes > 0 ? loc.tr(.minPlural(minutes)) : nil
    }
}
