import SwiftUI

struct TrackContextMenu: View {
    let track: iPodTrack
    let queue: [iPodTrack]
    let appState: AppState
    var playlist: iPodPlaylist?

    var body: some View {
        let loc = appState.loc
        let isPlaying = appState.player.currentTrack?.id == track.id && appState.player.isPlaying
        let isMultiSelection = appState.selectedTrackIDs.count > 1 && appState.selectedTrackIDs.contains(track.id)

        Group {
            Button {
                appState.togglePlayback(of: track, inQueue: queue)
            } label: {
                Label(
                    isPlaying ? loc.tr(.pausePreview) : loc.tr(.playPreview),
                    systemImage: isPlaying ? "pause.fill" : "play.fill"
                )
            }

            Divider()

            Menu {
                Button {
                    appState.isNewPlaylistModalPresented = true
                } label: {
                    Label(loc.tr(.newPlaylist), systemImage: "plus")
                }

                let playlists = appState.playlistsList
                if !playlists.isEmpty {
                    Divider()
                    ForEach(playlists) { pl in
                        let isIn = pl.trackIDs.contains(track.id)
                        Button {
                            if isIn {
                                appState.removeTrackFromPlaylist(trackID: track.id, playlist: pl)
                            } else {
                                appState.addTracksToPlaylist(trackIDs: [track.id], playlist: pl)
                            }
                        } label: {
                            if isIn {
                                Label(pl.name, systemImage: "checkmark")
                            } else {
                                Text(pl.name)
                            }
                        }
                    }
                }
            } label: {
                Label(loc.tr(.addToPlaylist), systemImage: "text.badge.plus")
            }

            if !track.artist.isEmpty {
                Button {
                    appState.clearFilters()
                    appState.selectedArtist = track.artist
                    appState.selectedTab = .artists
                } label: {
                    Label(loc.tr(.goToArtist), systemImage: "music.mic")
                }
            }

            if !track.album.isEmpty {
                Button {
                    appState.clearFilters()
                    appState.selectedAlbum = track.album
                    appState.selectedTab = .albums
                } label: {
                    Label(loc.tr(.goToAlbum), systemImage: "opticaldisc")
                }
            }

            Button {
                appState.selectedTrackIDs = [track.id]
                let category: ArtworkSearchMediaCategory = track.isAudiobook ? .audiobooks : (track.isVideo ? .videos : (track.isPodcast ? .podcasts : .music))
                appState.openArtworkSearchModal(scope: .selectedOnly, category: category)
            } label: {
                Label(loc.tr(.searchArtworkHD), systemImage: "sparkles.rectangle.stack")
            }

            Divider()

            Button {
                appState.openLyricsViewer(for: track)
            } label: {
                Label(loc.tr(.viewLyrics), systemImage: "quote.bubble")
            }

            Button {
                appState.openEditModal(for: track, tab: 1)
            } label: {
                Label(loc.tr(.editLyrics), systemImage: "square.and.pencil")
            }

            Divider()

            Button {
                if isMultiSelection {
                    let tracks = appState.currentDisplayedTracks.filter { appState.selectedTrackIDs.contains($0.id) }
                    appState.openReverseSyncModal(for: tracks)
                } else {
                    appState.openReverseSyncModal(for: [track])
                }
            } label: {
                Label(loc.tr(.exportToMac), systemImage: "arrow.down.to.line.compact")
            }

            if let playlist {
                Divider()
                Button(role: .destructive) {
                    appState.removeTrackFromPlaylist(trackID: track.id, playlist: playlist)
                } label: {
                    Label(loc.tr(.removeFromPlaylist), systemImage: "minus.circle")
                }
            }

            Divider()

            if isMultiSelection {
                let count = appState.selectedTrackIDs.count
                Button {
                    appState.openBatchEditModal()
                } label: {
                    Label(
                        loc.english("Batch Edit \(count) Songs…", portuguese: "Editar \(count) Músicas em Lote…"),
                        systemImage: "square.stack.3d.up"
                    )
                }
            } else {
                Button {
                    appState.openEditModal(for: track)
                } label: {
                    Label(loc.tr(.editSongTitle), systemImage: "pencil")
                }
            }

            Divider()

            Button(role: .destructive) {
                appState.confirmDeleteTrack(track: track)
            } label: {
                Label(loc.tr(.deleteTrack), systemImage: "trash")
            }
        }
    }
}
