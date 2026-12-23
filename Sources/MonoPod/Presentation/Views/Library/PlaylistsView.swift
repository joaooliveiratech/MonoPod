import SwiftUI

public struct PlaylistsView: View {
    @ObservedObject var appState: AppState

    private let columns = [
        GridItem(.adaptive(minimum: 180, maximum: 220), spacing: 24)
    ]
    private let trackGridColumns = [
        GridItem(.adaptive(minimum: 160, maximum: 200), spacing: 20)
    ]

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        Group {
            if let playlist = appState.selectedPlaylist {
                playlistDetailView(for: playlist)
            } else {
                let isVideoFilter = appState.selectedPlaylistTypeFilter == .videos && (appState.detector.selectedDevice?.hardwareProfile.supportsVideo == true)
                let playlists = isVideoFilter ? appState.videoPlaylistsList : appState.musicPlaylistsList

                VStack(spacing: 0) {
                    if appState.detector.selectedDevice?.hardwareProfile.supportsVideo == true {
                        HStack {
                            Picker("", selection: $appState.selectedPlaylistTypeFilter) {
                                ForEach(PlaylistTypeFilter.allCases) { filter in
                                    Text(filter.title(loc: appState.loc)).tag(filter)
                                }
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 220)

                            Spacer()
                        }
                        .padding(.horizontal, 32)
                        .padding(.top, 16)
                        .padding(.bottom, 8)
                    }

                    if playlists.isEmpty {
                        let loc = appState.loc
                        let query = appState.searchQuery.trimmingCharacters(in: .whitespaces)
                        if !query.isEmpty {
                            MonoPodEmptyState(
                                systemImage: "magnifyingglass",
                                title: loc.english("No Results", portuguese: "Nenhum Resultado"),
                                message: loc.english("No playlists match “\(query)”.", portuguese: "Nenhuma playlist corresponde a “\(query)”.")
                            ) {
                                Button(loc.english("Clear Search", portuguese: "Limpar Busca")) {
                                    appState.searchQuery = ""
                                }
                                .buttonStyle(LiquidGlassButton(isProminent: false))
                            }
                        } else {
                            MonoPodEmptyState(
                                systemImage: isVideoFilter ? "film.stack" : "music.note.list",
                                title: isVideoFilter
                                    ? loc.english("No Video Playlists Found", portuguese: "Nenhuma Playlist de Vídeo")
                                    : loc.tr(.noPlaylistsFound),
                                message: isVideoFilter
                                    ? loc.english("Create playlists to organize your favorite movies, TV shows, and clips on your iPod.", portuguese: "Crie playlists para organizar seus filmes, séries e clipes favoritos no iPod.")
                                    : loc.tr(.noPlaylistsDetail)
                            ) {
                                HStack(spacing: 10) {
                                    if !isVideoFilter {
                                        Button {
                                            appState.openNewSmartPlaylistModal()
                                        } label: {
                                            Label(loc.english("New Smart Playlist", portuguese: "Nova Lista Inteligente"), systemImage: "sparkles")
                                        }
                                        .buttonStyle(LiquidGlassButton(isProminent: false))
                                    }

                                    Button {
                                        if isVideoFilter {
                                            appState.openNewVideoPlaylistModal()
                                        } else {
                                            appState.openNewPlaylistModal(isVideo: false)
                                        }
                                    } label: {
                                        Label(
                                            isVideoFilter
                                                ? loc.english("New Video Playlist", portuguese: "Nova Playlist de Vídeo")
                                                : loc.tr(.newPlaylist),
                                            systemImage: "plus"
                                        )
                                    }
                                    .buttonStyle(LiquidGlassButton(isProminent: true))
                                }
                            }
                        }
                    } else if appState.displayMode == .grid {
                        ScrollView {
                            LazyVGrid(columns: columns, spacing: 32) {
                                ForEach(playlists) { playlist in
                                    Button {
                                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                            appState.selectedPlaylist = playlist
                                        }
                                    } label: {
                                        PlaylistCardView(playlist: playlist, appState: appState)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 32)
                            .padding(.vertical, 16)
                        }
                    } else {
                        playlistTableView(playlists: playlists)
                    }
                }
                .background(Color.primary.opacity(0.01))
            }
        }
    }


    @ViewBuilder
    private func playlistTableView(playlists: [iPodPlaylist]) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Text(appState.loc.tr(.playlistLabel))
                    .frame(minWidth: 240, alignment: .leading)
                Spacer()
                Text(appState.loc.english("Description", portuguese: "Descrição"))
                    .frame(minWidth: 200, alignment: .leading)
                Spacer()
                Text(appState.loc.tr(.songs))
                    .frame(width: 80, alignment: .trailing)
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(.secondary)
            .padding(.horizontal, 32)
            .padding(.vertical, 8)
            .background(Color.primary.opacity(0.02))

            Divider().opacity(0.4)

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(playlists.enumerated()), id: \.element.id) { idx, playlist in
                        Button {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                appState.selectedPlaylist = playlist
                            }
                        } label: {
                            PlaylistRowView(playlist: playlist, appState: appState)
                                .padding(.horizontal, 24)
                                .background(idx % 2 == 0 ? Color.clear : Color.primary.opacity(0.015))
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                appState.playlistToAddSongs = playlist
                            } label: {
                                Label(appState.loc.tr(.addSongsToPlaylist), systemImage: "plus")
                            }

                            Button {
                                appState.playlistToEdit = playlist
                            } label: {
                                Label(appState.loc.tr(.editPlaylist), systemImage: "pencil")
                            }

                            Divider()

                            Button {
                                appState.openReverseSyncModal(for: playlist)
                            } label: {
                                Label(appState.loc.tr(.exportPlaylist), systemImage: "arrow.down.to.line.compact")
                            }

                            Divider()

                            Button(role: .destructive) {
                                appState.confirmDeletePlaylist(playlist: playlist)
                            } label: {
                                Label(appState.loc.tr(.deletePlaylist), systemImage: "trash")
                            }
                        }

                        Divider().opacity(0.3)
                    }
                }
            }
        }
    }


    @ViewBuilder
    private func playlistDetailView(for playlist: iPodPlaylist) -> some View {
        let tracks = appState.currentDisplayedTracks
        let firstTrack = tracks.first
        let totalMs = tracks.reduce(0) { $0 + $1.durationMs }
        let totalMinutes = totalMs / 60000
        let mountPath = appState.detector.selectedDevice?.mountPath
        let customArtwork = appState.artworkCache.playlistArtwork(for: playlist.id, mountPath: mountPath)
        let cachedArtwork = customArtwork ?? firstTrack.flatMap { appState.artworkCache.artwork(for: $0) }

        VStack(spacing: 0) {
            HStack {
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        appState.selectedPlaylist = nil
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 13, weight: .bold))
                        Text(appState.loc.tr(.playlists))
                            .font(.system(size: 14, weight: .medium))
                    }
                }
                .buttonStyle(.plain)
                .foregroundColor(MonoPodTheme.accentColor)

                Spacer()

                HStack(spacing: 12) {
                    if playlist.isSmart {
                        Button {
                            appState.recalculateSmartPlaylist(playlist: playlist)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.clockwise")
                                Text(appState.loc.english("Refresh Rules", portuguese: "Recalcular Regras"))
                            }
                        }
                        .buttonStyle(LiquidGlassButton(isProminent: true))
                    } else {
                        Button {
                            appState.playlistToAddSongs = playlist
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus")
                                Text(playlist.isVideo ? appState.loc.english("Add Videos", portuguese: "Adicionar Vídeos") : appState.loc.tr(.addSongsToPlaylist))
                            }
                        }
                        .buttonStyle(LiquidGlassButton(isProminent: true))
                    }

                    Button {
                        appState.playlistToEdit = playlist
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "pencil")
                            Text(appState.loc.tr(.editPlaylist))
                        }
                    }
                    .buttonStyle(LiquidGlassButton(isProminent: false))

                    Button {
                        appState.confirmDeletePlaylist(playlist: playlist)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                            .padding(8)
                            .background(Color.primary.opacity(0.05))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help(appState.loc.tr(.deletePlaylist))
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(.ultraThinMaterial)

            Divider().opacity(0.5)

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(alignment: .bottom, spacing: 32) {
                        ZStack {
                            if let cachedArtwork {
                                Image(nsImage: cachedArtwork)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: 180, height: 180)
                                    .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.heroRadius, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: MonoPodTheme.heroRadius, style: .continuous)
                                            .stroke(Color.white.opacity(0.1), lineWidth: 1)
                                    )
                            } else {
                                ZStack {
                                    LinearGradient(
                                        colors: [
                                            MonoPodTheme.secondaryAccent.opacity(0.8),
                                            MonoPodTheme.secondaryAccent.opacity(0.4)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )

                                    Image(systemName: playlist.isVideo ? "film.stack" : (playlist.isSmart ? "sparkles" : "music.note.list"))
                                        .font(.system(size: 64, weight: .light))
                                        .foregroundColor(.white.opacity(0.8))
                                }
                                .frame(width: 180, height: 180)
                                .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.heroRadius, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: MonoPodTheme.heroRadius, style: .continuous)
                                        .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                                    )
                            }
                        }
                        .shadow(color: Color.black.opacity(0.2), radius: 16, x: 0, y: 8)

                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Text(playlist.isVideo ? appState.loc.english("Video Playlist", portuguese: "Playlist de Vídeo") : appState.loc.tr(.playlistLabel))
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(.secondary)
                                    .textCase(.uppercase)

                                if playlist.isSmart {
                                    HStack(spacing: 4) {
                                        Image(systemName: "sparkles")
                                            .font(.system(size: 10))
                                        Text(appState.loc.english("Smart Playlist", portuguese: "Lista Inteligente"))
                                            .font(.system(size: 10, weight: .bold))
                                    }
                                    .foregroundColor(MonoPodTheme.accentColor)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(MonoPodTheme.accentColor.opacity(0.12))
                                    .clipShape(Capsule())
                                }
                            }

                            Text(playlist.name)
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                                .foregroundColor(.primary)
                                .lineLimit(2)

                            if !playlist.playlistDescription.isEmpty {
                                Text(playlist.playlistDescription)
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                                    .lineLimit(2)
                            }

                            let videoCountLabel = appState.loc.language == .portuguese
                                ? "\(tracks.count) \(tracks.count == 1 ? "vídeo" : "vídeos")"
                                : "\(tracks.count) \(tracks.count == 1 ? "video" : "videos")"
                            let metaParts = [
                                playlist.isVideo ? videoCountLabel : appState.loc.tr(.trackPlural(tracks.count)),
                                totalMinutes > 0 ? appState.loc.tr(.minPlural(totalMinutes)) : nil
                            ].compactMap { $0 }.joined(separator: " • ")

                            Text(metaParts)
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)

                            if !tracks.isEmpty {
                                HStack(spacing: 12) {
                                    Button {
                                        if playlist.isVideo {
                                            appState.playVideoPreview(track: tracks[0])
                                        } else {
                                            appState.playTrackPreview(tracks[0], inQueue: tracks)
                                        }
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "play.fill")
                                                .font(.system(size: 11))
                                            Text(appState.loc.tr(.playAll))
                                                .font(.system(size: 12, weight: .semibold))
                                        }
                                    }
                                    .buttonStyle(LiquidGlassButton(isProminent: true))

                                    if !playlist.isVideo {
                                        Button {
                                            let shuffled = tracks.shuffled()
                                            if let first = shuffled.first {
                                                appState.playTrackPreview(first, inQueue: shuffled)
                                            }
                                        } label: {
                                            HStack(spacing: 6) {
                                                Image(systemName: "shuffle")
                                                    .font(.system(size: 11))
                                                Text(appState.loc.tr(.shuffle))
                                                    .font(.system(size: 12, weight: .semibold))
                                            }
                                        }
                                        .buttonStyle(LiquidGlassButton(isProminent: false))
                                    }

                                    Button {
                                        appState.openReverseSyncModal(for: playlist)
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "arrow.down.to.line.compact")
                                                .font(.system(size: 11))
                                            Text(appState.loc.tr(.exportPlaylist))
                                                .font(.system(size: 12, weight: .semibold))
                                        }
                                    }
                                    .buttonStyle(LiquidGlassButton(isProminent: false))
                                }
                                .padding(.top, 4)
                            }
                        }
                        .padding(.bottom, 8)

                        Spacer()
                    }
                    .padding(.horizontal, 32)
                    .padding(.top, 28)

                    Divider()
                        .padding(.horizontal, 32)
                        .opacity(0.5)

                    if tracks.isEmpty {
                        VStack(spacing: 16) {
                            Spacer()
                            Image(systemName: playlist.isVideo ? "film.stack" : "music.note.list")
                                .font(.system(size: 48))
                                .foregroundColor(.secondary.opacity(0.4))
                            Text(playlist.isVideo ? (appState.loc.language == .portuguese ? "Nenhum vídeo nesta playlist" : "No videos in this playlist") : appState.loc.tr(.playlistEmpty))
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.secondary)

                            Button {
                                appState.playlistToAddSongs = playlist
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "plus.circle.fill")
                                    Text(playlist.isVideo ? (appState.loc.language == .portuguese ? "Adicionar Vídeos" : "Add Videos") : appState.loc.tr(.addSongsToPlaylist))
                                }
                            }
                            .buttonStyle(LiquidGlassButton(isProminent: true))
                            .padding(.top, 8)

                            Spacer()
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 48)
                    } else if playlist.isVideo {
                        if appState.displayMode == .grid {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220, maximum: 280), spacing: 20)], spacing: 20) {
                                ForEach(tracks) { video in
                                    VideoCardView(
                                        video: video,
                                        mountPath: appState.detector.selectedDevice?.mountPath,
                                        artworkCache: appState.artworkCache,
                                        isSelected: appState.selectedTrackIDs.contains(video.id) || appState.selectedTrackID == video.id,
                                        isPlaying: appState.previewVideoTrack?.id == video.id,
                                        onSelect: {
                                            let isCmd = NSEvent.modifierFlags.contains(.command)
                                            appState.selectTrack(video.id, toggle: isCmd)
                                        },
                                        onPlay: {
                                            if appState.previewVideoTrack?.id == video.id {
                                                appState.stopVideoPreview()
                                            } else {
                                                appState.playVideoPreview(track: video)
                                            }
                                        },
                                        onEdit: {
                                            appState.openEditVideoModal(for: video)
                                        },
                                        onDelete: {
                                            appState.removeTrackFromPlaylist(trackID: video.id, playlist: playlist)
                                        }
                                    )
                                }
                            }
                            .padding(.horizontal, 32)
                            .padding(.bottom, 32)
                        } else {
                            LazyVStack(spacing: 0) {
                                ForEach(Array(tracks.enumerated()), id: \.element.id) { idx, video in
                                    VideoRowView(
                                        video: video,
                                        index: idx + 1,
                                        mountPath: appState.detector.selectedDevice?.mountPath,
                                        artworkCache: appState.artworkCache,
                                        isSelected: appState.selectedTrackIDs.contains(video.id) || appState.selectedTrackID == video.id,
                                        isPlaying: appState.previewVideoTrack?.id == video.id,
                                        onSelect: {
                                            let isCmd = NSEvent.modifierFlags.contains(.command)
                                            appState.selectTrack(video.id, toggle: isCmd)
                                        },
                                        onPlay: {
                                            if appState.previewVideoTrack?.id == video.id {
                                                appState.stopVideoPreview()
                                            } else {
                                                appState.playVideoPreview(track: video)
                                            }
                                        },
                                        onEdit: {
                                            appState.openEditVideoModal(for: video)
                                        },
                                        onDelete: {
                                            appState.removeTrackFromPlaylist(trackID: video.id, playlist: playlist)
                                        }
                                    )
                                    .padding(.horizontal, 24)
                                    .background(idx % 2 == 0 ? Color.clear : Color.primary.opacity(0.015))

                                    Divider().opacity(0.3)
                                }
                            }
                            .padding(.bottom, 32)
                        }
                    } else if appState.displayMode == .grid {
                        LazyVGrid(columns: trackGridColumns, spacing: 24) {
                            ForEach(tracks) { track in
                                TrackCardView(
                                    track: track,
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
                                        appState.playTrackPreview(track, inQueue: tracks)
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 32)
                        .padding(.bottom, 32)
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(tracks.enumerated()), id: \.element.id) { idx, track in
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
                                    onRemoveFromPlaylist: {
                                        appState.removeTrackFromPlaylist(trackID: track.id, playlist: playlist)
                                    },
                                    onPlay: {
                                        appState.playTrackPreview(track, inQueue: tracks)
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
            .background(Color.primary.opacity(0.01))
        }
    }
}


public struct PlaylistRowView: View {
    public let playlist: iPodPlaylist
    @ObservedObject var appState: AppState

    public var body: some View {
        let mountPath = appState.detector.selectedDevice?.mountPath
        let customArtwork = appState.artworkCache.playlistArtwork(for: playlist.id, mountPath: mountPath)
        let tracksByID = appState.libraryDomainStats.tracksByID
        let firstTrack = playlist.trackIDs.lazy.compactMap { tracksByID[$0] }.first
        let cachedArtwork = customArtwork ?? firstTrack.flatMap { appState.artworkCache.artwork(for: $0) }

        HStack(spacing: 14) {
            ZStack {
                if let cachedArtwork {
                    Image(nsImage: cachedArtwork)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(MonoPodTheme.secondaryAccent.opacity(0.3))
                        Image(systemName: playlist.isVideo ? "film.stack" : (playlist.isSmart ? "sparkles" : "music.note.list"))
                            .font(.system(size: 20))
                            .foregroundColor(.white.opacity(0.8))
                    }
                    .frame(width: 44, height: 44)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(playlist.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)

                    if playlist.isSmart {
                        HStack(spacing: 3) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 9))
                            Text(appState.loc.language == .portuguese ? "Inteligente" : "Smart")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .foregroundColor(MonoPodTheme.accentColor)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(MonoPodTheme.accentColor.opacity(0.12))
                        .clipShape(Capsule())
                    }
                }
            }
            .frame(minWidth: 200, alignment: .leading)

            Spacer()

            Text(playlist.playlistDescription.isEmpty ? "—" : playlist.playlistDescription)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
                .lineLimit(1)
                .frame(minWidth: 180, alignment: .leading)

            Spacer()

            Text("\(playlist.trackIDs.count)")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundColor(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.primary.opacity(0.05))
                .clipShape(Capsule())
                .frame(width: 80, alignment: .trailing)

            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondary.opacity(0.4))
                .padding(.leading, 4)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .task(id: playlist.id) {
            guard let mountPath = appState.detector.selectedDevice?.mountPath,
                  let track = firstTrack else { return }
            await appState.artworkCache.loadArtwork(for: track, mountPath: mountPath)
        }
    }
}


public struct PlaylistCardView: View {
    public let playlist: iPodPlaylist
    @ObservedObject var appState: AppState

    public var body: some View {
        let mountPath = appState.detector.selectedDevice?.mountPath
        let customArtwork = appState.artworkCache.playlistArtwork(for: playlist.id, mountPath: mountPath)
        let tracksByID = appState.libraryDomainStats.tracksByID
        let firstTrack = playlist.trackIDs.lazy.compactMap { tracksByID[$0] }.first
        let cachedArtwork = customArtwork ?? firstTrack.flatMap { appState.artworkCache.artwork(for: $0) }

        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                if let cachedArtwork {
                    Image(nsImage: cachedArtwork)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(maxWidth: .infinity)
                        .aspectRatio(1, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                        )
                } else {
                    ZStack {
                        LinearGradient(
                            colors: [
                                MonoPodTheme.secondaryAccent.opacity(0.7),
                                MonoPodTheme.secondaryAccent.opacity(0.3)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )

                        Image(systemName: playlist.isVideo ? "film.stack" : (playlist.isSmart ? "sparkles" : "music.note.list"))
                            .font(.system(size: 40, weight: .light))
                            .foregroundColor(.white.opacity(0.8))
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                    )
                }
            }
            .shadow(color: Color.black.opacity(0.1), radius: 8, x: 0, y: 4)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(playlist.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)

                    if playlist.isSmart {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11))
                            .foregroundColor(MonoPodTheme.accentColor)
                    }
                }

                let cardVideoCountLabel = appState.loc.language == .portuguese
                    ? "\(playlist.trackIDs.count) \(playlist.trackIDs.count == 1 ? "vídeo" : "vídeos")"
                    : "\(playlist.trackIDs.count) \(playlist.trackIDs.count == 1 ? "video" : "videos")"
                Text(playlist.isVideo ? cardVideoCountLabel : appState.loc.tr(.trackPlural(playlist.trackIDs.count)))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.top, 4)
        }
        .contentShape(Rectangle())
        .task(id: playlist.id) {
            guard let mountPath = appState.detector.selectedDevice?.mountPath,
                  let track = firstTrack else { return }
            await appState.artworkCache.loadArtwork(for: track, mountPath: mountPath)
        }
        .contextMenu {
            Button {
                appState.playlistToAddSongs = playlist
            } label: {
                Label(appState.loc.tr(.addSongsToPlaylist), systemImage: "plus")
            }

            Button {
                appState.playlistToEdit = playlist
            } label: {
                Label(appState.loc.tr(.editPlaylist), systemImage: "pencil")
            }

            Button {
                appState.openReverseSyncModal(for: playlist)
            } label: {
                Label(appState.loc.tr(.exportPlaylist), systemImage: "arrow.down.to.line.compact")
            }

            Divider()

            Button(role: .destructive) {
                appState.confirmDeletePlaylist(playlist: playlist)
            } label: {
                Label(appState.loc.tr(.deletePlaylist), systemImage: "trash")
            }
        }
    }
}
