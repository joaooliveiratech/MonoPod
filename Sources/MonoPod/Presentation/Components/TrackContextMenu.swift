import SwiftUI

public struct TrackContextMenu: View {
    public let track: iPodTrack
    public let isPlaying: Bool
    public let onPlay: (() -> Void)?
    public let onEdit: (() -> Void)?
    public let onDelete: (() -> Void)?
    public let onRemoveFromPlaylist: (() -> Void)?

    public init(
        track: iPodTrack,
        isPlaying: Bool = false,
        onPlay: (() -> Void)? = nil,
        onEdit: (() -> Void)? = nil,
        onDelete: (() -> Void)? = nil,
        onRemoveFromPlaylist: (() -> Void)? = nil
    ) {
        self.track = track
        self.isPlaying = isPlaying
        self.onPlay = onPlay
        self.onEdit = onEdit
        self.onDelete = onDelete
        self.onRemoveFromPlaylist = onRemoveFromPlaylist
    }

    public var body: some View {
        Group {
            Button {
                onPlay?()
            } label: {
                Label(
                    isPlaying ? LocalizationManager.shared.tr(.pausePreview) : LocalizationManager.shared.tr(.playPreview),
                    systemImage: isPlaying ? "pause.fill" : "play.fill"
                )
            }

            Divider()

            Menu {
                Button {
                    AppState.shared.isNewPlaylistModalPresented = true
                } label: {
                    Label(LocalizationManager.shared.tr(.newPlaylist), systemImage: "plus")
                }

                let playlists = AppState.shared.playlistsList
                if !playlists.isEmpty {
                    Divider()
                    ForEach(playlists) { pl in
                        let isIn = pl.trackIDs.contains(track.id)
                        Button {
                            if isIn {
                                AppState.shared.removeTrackFromPlaylist(trackID: track.id, playlist: pl)
                            } else {
                                AppState.shared.addTracksToPlaylist(trackIDs: [track.id], playlist: pl)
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
                Label(LocalizationManager.shared.tr(.addToPlaylist), systemImage: "text.badge.plus")
            }

            if !track.artist.isEmpty {
                Button {
                    AppState.shared.selectedArtist = track.artist
                    AppState.shared.selectedTab = .artists
                } label: {
                    Label(LocalizationManager.shared.tr(.goToArtist), systemImage: "music.mic")
                }
            }

            if !track.album.isEmpty {
                Button {
                    AppState.shared.selectedAlbum = track.album
                    AppState.shared.selectedTab = .albums
                } label: {
                    Label(LocalizationManager.shared.tr(.goToAlbum), systemImage: "opticaldisc")
                }
            }

            Button {
                AppState.shared.selectedTrackIDs = [track.id]
                let category: ArtworkSearchMediaCategory = track.isAudiobook ? .audiobooks : (track.isVideo ? .videos : (track.isPodcast ? .podcasts : .music))
                AppState.shared.openArtworkSearchModal(scope: .selectedOnly, category: category)
            } label: {
                Label(LocalizationManager.shared.tr(.searchArtworkHD), systemImage: "sparkles.rectangle.stack")
            }

            Divider()

            Button {
                AppState.shared.openLyricsViewer(for: track)
            } label: {
                Label(LocalizationManager.shared.tr(.viewLyrics), systemImage: "quote.bubble")
            }

            Button {
                AppState.shared.openEditModal(for: track, tab: 1)
            } label: {
                Label(LocalizationManager.shared.tr(.editLyrics), systemImage: "square.and.pencil")
            }

            Divider()

            Button {
                if AppState.shared.selectedTrackIDs.contains(track.id) && AppState.shared.selectedTrackIDs.count > 1 {
                    let tracks = AppState.shared.currentDisplayedTracks.filter { AppState.shared.selectedTrackIDs.contains($0.id) }
                    AppState.shared.openReverseSyncModal(for: tracks)
                } else {
                    AppState.shared.openReverseSyncModal(for: [track])
                }
            } label: {
                Label(LocalizationManager.shared.tr(.exportToMac), systemImage: "arrow.down.to.line.compact")
            }

            if let onRemoveFromPlaylist {
                Divider()
                Button(role: .destructive) {
                    onRemoveFromPlaylist()
                } label: {
                    Label(LocalizationManager.shared.tr(.removeFromPlaylist), systemImage: "minus.circle")
                }
            }

            if let onEdit {
                Divider()
                let isMulti = AppState.shared.selectedTrackIDs.contains(track.id) && AppState.shared.selectedTrackIDs.count > 1
                if isMulti {
                    Button {
                        AppState.shared.openBatchEditModal()
                    } label: {
                        let count = AppState.shared.selectedTrackIDs.count
                        let isPT = LocalizationManager.shared.language == .portuguese
                        Label(
                            isPT ? "Editar \(count) Músicas em Lote..." : "Batch Edit \(count) Songs...",
                            systemImage: "square.stack.3d.up"
                        )
                    }
                } else {
                    Button {
                        onEdit()
                    } label: {
                        Label(LocalizationManager.shared.tr(.editSongTitle), systemImage: "pencil")
                    }
                }
            }

            if let onDelete {
                Divider()
                Button(role: .destructive) {
                    onDelete()
                } label: {
                    Label(LocalizationManager.shared.tr(.deleteTrack), systemImage: "trash")
                }
            }
        }
    }
}
