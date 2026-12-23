import SwiftUI

public struct ArtistsView: View {
    @ObservedObject var appState: AppState

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        let artists = appState.artistsList

        if artists.isEmpty {
            let loc = appState.loc
            let query = appState.searchQuery.trimmingCharacters(in: .whitespaces)
            if query.isEmpty {
                MonoPodEmptyState(
                    systemImage: "music.mic",
                    title: loc.tr(.noArtistsFound),
                    message: loc.tr(.noArtistsDetail)
                )
            } else {
                MonoPodEmptyState(
                    systemImage: "magnifyingglass",
                    title: loc.english("No Results", portuguese: "Nenhum Resultado"),
                    message: loc.english("No artists match “\(query)”.", portuguese: "Nenhum artista corresponde a “\(query)”.")
                ) {
                    Button(loc.english("Clear Search", portuguese: "Limpar Busca")) {
                        appState.searchQuery = ""
                    }
                    .buttonStyle(LiquidGlassButton(isProminent: false))
                }
            }
        } else {
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(artists) { artist in
                                let isSelected = (appState.selectedArtist ?? artists.first?.name) == artist.name
                                Button {
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                        appState.selectedArtist = artist.name
                                    }
                                } label: {
                                    HStack(spacing: 12) {
                                        ZStack {
                                            Circle()
                                                .fill(isSelected ? MonoPodTheme.accentColor.opacity(0.18) : Color.primary.opacity(0.06))
                                                .frame(width: 40, height: 40)

                                            Image(systemName: "music.mic")
                                                .font(.system(size: 16, weight: .semibold))
                                                .foregroundColor(isSelected ? MonoPodTheme.accentColor : .secondary)
                                        }

                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(artist.name)
                                                .font(.system(size: 13, weight: isSelected ? .semibold : .medium, design: .rounded))
                                                .foregroundColor(isSelected ? MonoPodTheme.accentColor : .primary)
                                                .lineLimit(1)

                                            Text("\(appState.loc.tr(.albumPlural(artist.albumCount))) • \(appState.loc.tr(.trackPlural(artist.trackCount)))")
                                                .font(.system(size: 11))
                                                .foregroundColor(.secondary)
                                                .lineLimit(1)
                                        }

                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(isSelected ? MonoPodTheme.accentColor.opacity(0.14) : Color.clear)
                                    )
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .padding(.horizontal, 10)
                            }
                        }
                        .padding(.vertical, 16)
                    }
                }
                .frame(width: 280)
                .background(.regularMaterial)

                Divider()

                let activeArtistName = appState.selectedArtist ?? artists.first?.name ?? ""
                artistDetailView(for: activeArtistName)
            }
        }
    }

    @ViewBuilder
    private func artistDetailView(for artistName: String) -> some View {
        let artistTracks = appState.activeTracks.filter { track in
            let name = track.artist.isEmpty ? appState.loc.tr(.unknownArtist) : track.artist
            return name == artistName
        }

        let albumGroups = Dictionary(grouping: artistTracks) { track in
            track.album.isEmpty ? appState.loc.tr(.unknownAlbum) : track.album
        }

        let artistAlbums: [AlbumInfo] = albumGroups.map { albumTitle, tracks in
            let year = tracks.map(\.year).filter { $0 > 0 }.min() ?? 0
            return AlbumInfo(
                title: albumTitle,
                artist: artistName,
                year: year,
                trackCount: tracks.count,
                representativeTrack: tracks.first
            )
        }.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }

        let totalMs = artistTracks.reduce(0) { $0 + $1.durationMs }
        let totalMinutes = totalMs / 60000

        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                HStack(alignment: .center, spacing: 24) {
                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        MonoPodTheme.accentColor.opacity(0.9),
                                        MonoPodTheme.secondaryAccent.opacity(0.9)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 100, height: 100)
                            .shadow(color: MonoPodTheme.accentColor.opacity(0.3), radius: 12, x: 0, y: 6)

                        Image(systemName: "person.fill")
                            .font(.system(size: 40, weight: .medium))
                            .foregroundColor(.white)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text(artistName)
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundColor(.primary)
                            .lineLimit(2)

                        let parts = [
                            appState.loc.tr(.albumPlural(artistAlbums.count)),
                            appState.loc.tr(.trackPlural(artistTracks.count)),
                            totalMinutes > 0 ? appState.loc.tr(.minPlural(totalMinutes)) : nil
                        ].compactMap { $0 }.joined(separator: " • ")

                        Text(parts)
                            .font(.system(size: 15))
                            .foregroundColor(.secondary)
                    }

                    Spacer()
                }
                .padding(.horizontal, 32)
                .padding(.top, 32)

                if !artistAlbums.isEmpty {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(appState.loc.tr(.albums))
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundColor(.primary)
                            .padding(.horizontal, 32)

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 180, maximum: 220), spacing: 24)], spacing: 24) {
                            ForEach(artistAlbums) { album in
                                Button {
                                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                        appState.selectedAlbum = album.title
                                        appState.selectedTab = .albums
                                    }
                                } label: {
                                    AlbumCardView(
                                        album: album,
                                        mountPath: appState.detector.selectedDevice?.mountPath,
                                        artworkCache: appState.artworkCache
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 32)
                    }
                }

                if !artistTracks.isEmpty {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(appState.loc.tr(.songs))
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundColor(.primary)
                            .padding(.horizontal, 32)

                        LazyVStack(spacing: 0) {
                            ForEach(Array(artistTracks.enumerated()), id: \.element.id) { idx, track in
                                TrackRowView(
                                    track: track,
                                    index: idx + 1,
                                    mountPath: appState.detector.selectedDevice?.mountPath,
                                    artworkCache: appState.artworkCache,
                                    isSelected: appState.selectedTrackIDs.contains(track.id) || appState.selectedTrackID == track.id,
                                    isCurrentTrack: appState.player.currentTrack?.id == track.id,
                                    isPlaying: appState.player.isPlaying,
                                    onSelect: {
                                        let isCmd = NSEvent.modifierFlags.contains(.command)
                                        appState.selectTrack(track.id, toggle: isCmd)
                                    },
                                    onEdit: {
                                        appState.openEditModal(for: track)
                                    },
                                    onDelete: {
                                        appState.confirmDeleteTrack(track: track)
                                    },
                                    onPlay: {
                                        appState.playTrackPreview(track, inQueue: artistTracks)
                                    }
                                )
                                .padding(.horizontal, 24)
                                .background(idx % 2 == 0 ? Color.clear : Color.primary.opacity(0.015))

                                Divider().opacity(0.3)
                            }
                        }
                        .padding(.bottom, 32)
                    }
                }
            }
        }
        .background(Color.primary.opacity(0.01))
    }
}
