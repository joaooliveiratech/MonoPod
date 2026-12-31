import SwiftUI

struct ArtistsView: View {
    let appState: AppState

    var body: some View {
        let artists = appState.artistsList
        if artists.isEmpty {
            LibraryEmptyState(
                appState: appState,
                systemImage: "music.mic",
                title: appState.loc.tr(.noArtistsFound),
                message: appState.loc.tr(.noArtistsDetail),
                noMatches: ("No artists match", "Nenhum artista corresponde a")
            ) {}
        } else {
            let selectedName = appState.selectedArtist ?? artists[0].name
            HStack(spacing: 0) {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(artists) { artist in
                            artistRow(artist, isSelected: artist.name == selectedName)
                        }
                    }
                    .padding(8)
                }
                .frame(width: 240)

                Divider().opacity(0.5)

                ArtistDetailView(name: selectedName, appState: appState)
                    .id(selectedName)
            }
        }
    }

    private func artistRow(_ artist: ArtistInfo, isSelected: Bool) -> some View {
        let loc = appState.loc
        return Button {
            appState.selectedArtist = artist.name
        } label: {
            LibraryRowTitle(
                title: artist.name,
                subtitle: "\(loc.tr(.albumPlural(artist.albumCount))) · \(loc.tr(.trackPlural(artist.trackCount)))",
                isActive: isSelected
            )
            .libraryRow(isSelected: isSelected)
        }
        .buttonStyle(.plain)
    }
}

private struct ArtistDetailView: View {
    let name: String
    let appState: AppState

    var body: some View {
        let loc = appState.loc
        let tracks = appState.tracks(byArtist: name)
        let albums = appState.albums(from: tracks)

        ScrollView {
            VStack(alignment: .leading, spacing: LibraryLayout.sectionSpacing) {
                LibraryDetailHeader(
                    eyebrow: loc.tr(.colArtist),
                    title: name,
                    metadata: [
                        loc.tr(.albumPlural(albums.count)),
                        loc.tr(.trackPlural(tracks.count)),
                        tracks.totalMinutesLabel(loc: loc)
                    ]
                ) {
                    TrackArtwork(
                        track: tracks.first,
                        appState: appState,
                        symbol: "music.mic",
                        cornerRadius: LibraryLayout.heroArtworkSize / 2
                    )
                } actions: {
                    PlaybackActions(tracks: tracks, appState: appState)
                }

                sectionTitle(loc.tr(.albums))
                AlbumGrid(albums: albums, appState: appState)

                sectionTitle(loc.tr(.songs))
                TrackRows(tracks: tracks, appState: appState)
            }
            .padding(.bottom, LibraryLayout.pagePadding)
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 17, weight: .semibold, design: .rounded))
            .padding(.horizontal, LibraryLayout.pagePadding)
    }
}
