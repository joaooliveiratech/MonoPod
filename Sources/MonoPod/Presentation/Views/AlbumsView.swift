import SwiftUI

public struct AlbumsView: View {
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
            if let selectedAlbumName = appState.selectedAlbum {
                albumDetailView(for: selectedAlbumName)
            } else {
                let albums = appState.albumsList
                if albums.isEmpty {
                    VStack(spacing: 16) {
                        Spacer()
                        Image(systemName: "square.stack.fill")
                            .font(.system(size: 48))
                            .foregroundColor(.secondary.opacity(0.5))
                        Text(appState.loc.tr(.noAlbumsFound))
                            .font(.system(size: 18, weight: .semibold, design: .rounded))
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.primary.opacity(0.01))
                } else {
                    VStack(spacing: 0) {
                        if appState.missingArtworkAlbumsCount > 0 {
                            missingArtworkBanner
                        }

                        if appState.displayMode == .grid {
                            ScrollView {
                                LazyVGrid(columns: columns, spacing: 32) {
                                    ForEach(albums) { album in
                                        Button {
                                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                                appState.selectedAlbum = album.title
                                                appState.sortField = .trackNumber
                                                appState.sortAscending = true
                                            }
                                        } label: {
                                            AlbumCardView(
                                                album: album,
                                                mountPath: appState.detector.selectedDevice?.mountPath,
                                                artworkCache: appState.artworkCache
                                            )
                                        }
                                        .buttonStyle(.plain)
                                        .contextMenu {
                                            Button {
                                                appState.openReverseSyncModal(for: album)
                                            } label: {
                                                Label(appState.loc.tr(.exportAlbum), systemImage: "arrow.down.to.line.compact")
                                            }
                                        }
                                    }
                                }
                                .padding(.horizontal, 32)
                                .padding(.vertical, 24)
                            }
                            .background(Color.primary.opacity(0.01))
                        } else {
                            albumTableView(albums: albums)
                        }
                    }
                }
            }
        }
    }


    @ViewBuilder
    private func albumTableView(albums: [AlbumInfo]) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Text(appState.loc.tr(.colAlbum))
                    .minWidth(240, alignment: .leading)
                Spacer()
                Text(appState.loc.tr(.colArtist))
                    .minWidth(180, alignment: .leading)
                Spacer()
                Text(appState.loc.language == .portuguese ? "Ano" : "Year")
                    .frame(width: 70, alignment: .trailing)
                Text(appState.loc.language == .portuguese ? "Faixas" : "Tracks")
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
                    ForEach(Array(albums.enumerated()), id: \.element.id) { idx, album in
                        Button {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                appState.selectedAlbum = album.title
                                appState.sortField = .trackNumber
                                appState.sortAscending = true
                            }
                        } label: {
                            AlbumRowView(
                                album: album,
                                mountPath: appState.detector.selectedDevice?.mountPath,
                                artworkCache: appState.artworkCache
                            )
                            .padding(.horizontal, 24)
                            .background(idx % 2 == 0 ? Color.clear : Color.primary.opacity(0.015))
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                appState.openReverseSyncModal(for: album)
                            } label: {
                                Label(appState.loc.tr(.exportAlbum), systemImage: "arrow.down.to.line.compact")
                            }
                        }

                        Divider().opacity(0.3)
                    }
                }
            }
        }
        .background(Color.primary.opacity(0.01))
    }


    @ViewBuilder
    private func albumDetailView(for albumTitle: String) -> some View {
        let tracks = appState.currentDisplayedTracks
        let firstTrack = tracks.first
        let artistName = firstTrack?.artist ?? ""
        let year = tracks.map(\.year).filter { $0 > 0 }.min() ?? 0
        let totalMs = tracks.reduce(0) { $0 + $1.durationMs }
        let totalMinutes = totalMs / 60000
        let cachedArtwork = firstTrack.flatMap { appState.artworkCache.artwork(for: $0) }

        VStack(spacing: 0) {
            HStack {
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        appState.selectedAlbum = nil
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 13, weight: .bold))
                        Text(appState.loc.tr(.backToAlbums))
                            .font(.system(size: 14, weight: .medium))
                    }
                }
                .buttonStyle(.plain)
                .foregroundColor(MonoPodTheme.accentColor)

                Spacer()

                if cachedArtwork == nil {
                    Button {
                        appState.selectedTrackIDs = Set(tracks.map(\.id))
                        appState.openArtworkSearchModal(scope: .selectedOnly, category: .music)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 11, weight: .bold))
                            Text(appState.loc.tr(.searchArtworkHD))
                                .font(.system(size: 12, weight: .semibold))
                        }
                    }
                    .buttonStyle(LiquidGlassButton(isProminent: false))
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
                                            Color.primary.opacity(0.1),
                                            Color.primary.opacity(0.05)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                    Image(systemName: "square.stack.fill")
                                        .font(.system(size: 64, weight: .light))
                                        .foregroundColor(.secondary.opacity(0.4))
                                }
                                .frame(width: 180, height: 180)
                                .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.heroRadius, style: .continuous))
                            }
                        }
                        .shadow(color: Color.black.opacity(0.2), radius: 16, x: 0, y: 8)

                        VStack(alignment: .leading, spacing: 8) {
                            Text(albumTitle)
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundColor(.primary)
                                .lineLimit(2)

                            if !artistName.isEmpty {
                                Text(artistName)
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundColor(MonoPodTheme.accentColor)
                            }

                            let metaParts = [
                                year > 0 ? "\(year)" : nil,
                                appState.loc.tr(.trackPlural(tracks.count)),
                                totalMinutes > 0 ? appState.loc.tr(.minPlural(totalMinutes)) : nil
                            ].compactMap { $0 }.joined(separator: " • ")

                            Text(metaParts)
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)

                            if !tracks.isEmpty {
                                HStack(spacing: 12) {
                                    Button {
                                        appState.playTrackPreview(tracks[0], inQueue: tracks)
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "play.fill")
                                                .font(.system(size: 11))
                                            Text(appState.loc.tr(.playAll))
                                                .font(.system(size: 12, weight: .semibold))
                                        }
                                    }
                                    .buttonStyle(LiquidGlassButton(isProminent: true))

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

                                    Button {
                                        appState.openReverseSyncModal(for: .album(name: albumTitle, tracks: tracks))
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "arrow.down.to.line.compact")
                                                .font(.system(size: 11))
                                            Text(appState.loc.tr(.exportAlbum))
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

                    if appState.displayMode == .grid {
                        LazyVGrid(columns: trackGridColumns, spacing: 24) {
                            ForEach(tracks) { track in
                                TrackCardView(
                                    track: track,
                                    mountPath: appState.detector.selectedDevice?.mountPath,
                                    artworkCache: appState.artworkCache,
                                    isSelected: appState.selectedTrackIDs.contains(track.id) || appState.selectedTrackID == track.id,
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
                        HStack(spacing: 12) {
                            albumSortHeader(title: appState.loc.tr(.colIndex), field: .trackNumber, width: 32, alignment: .trailing)

                            HStack(spacing: 0) {
                                Spacer().frame(width: 52)
                                albumSortHeader(title: appState.loc.tr(.colTitle), field: .title, alignment: .leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Spacer().frame(width: 180)

                            albumSortHeader(title: appState.loc.tr(.colFormat), field: .fileFormat, width: 130, alignment: .trailing)

                            albumSortHeader(title: appState.loc.tr(.colDuration), field: .duration, width: 64, alignment: .trailing)

                            Spacer().frame(width: 28)
                        }
                        .font(.system(size: 12, weight: .medium, design: .default))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 8)
                        .background(Color.primary.opacity(0.02))

                        Divider().opacity(0.5)

                        LazyVStack(spacing: 0) {
                            ForEach(Array(tracks.enumerated()), id: \.element.id) { idx, track in
                                TrackRowView(
                                    track: track,
                                    index: idx + 1,
                                    mountPath: appState.detector.selectedDevice?.mountPath,
                                    artworkCache: appState.artworkCache,
                                    isSelected: appState.selectedTrackIDs.contains(track.id) || appState.selectedTrackID == track.id,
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

    @ViewBuilder
    private var missingArtworkBanner: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(MonoPodTheme.accentColor.opacity(0.12))
                    .frame(width: 36, height: 36)
                Image(systemName: "sparkles.rectangle.stack.fill")
                    .font(.system(size: 16))
                    .foregroundColor(MonoPodTheme.accentColor)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(appState.loc.tr(.missingArtworkBannerTitle(appState.missingArtworkAlbumsCount)))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(.primary)
                Text(appState.loc.tr(.missingArtworkBannerSubtitle))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            Spacer()

            Button {
                appState.openArtworkSearchModal(scope: .missingOnly, category: .music)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .bold))
                    Text(appState.loc.tr(.searchArtworkHD))
                }
            }
            .buttonStyle(MonoPodToolbarButtonStyle(isProminent: true))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(MonoPodTheme.accentColor.opacity(0.2), lineWidth: 1)
        )
        .padding(.horizontal, 24)
        .padding(.top, 12)
    }

    @ViewBuilder

    private func albumSortHeader(
        title: String,
        field: TrackSortField,
        minWidth: CGFloat? = nil,
        width: CGFloat? = nil,
        alignment: Alignment = .leading
    ) -> some View {
        let isCurrent = appState.sortField == field
        Button {
            appState.toggleSort(by: field)
        } label: {
            HStack(spacing: 4) {
                if alignment == .trailing {
                    if isCurrent {
                        Image(systemName: appState.sortAscending ? "chevron.up" : "chevron.down")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(MonoPodTheme.accentColor)
                    }
                    Text(title)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                } else {
                    Text(title)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    if isCurrent {
                        Image(systemName: appState.sortAscending ? "chevron.up" : "chevron.down")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(MonoPodTheme.accentColor)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundColor(isCurrent ? MonoPodTheme.accentColor : .secondary)
        .frame(minWidth: minWidth, alignment: alignment)
        .frame(width: width, alignment: alignment)
    }
}


public struct AlbumRowView: View {
    public let album: AlbumInfo
    public let mountPath: URL?
    @ObservedObject var artworkCache: ArtworkCache

    public var body: some View {
        let cached = artworkCache.artwork(forAlbum: album.title, artist: album.artist)

        HStack(spacing: 14) {
            ZStack {
                if let cached {
                    Image(nsImage: cached)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                        Image(systemName: "square.stack.fill")
                            .font(.system(size: 20))
                            .foregroundColor(.secondary.opacity(0.5))
                    }
                    .frame(width: 44, height: 44)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(album.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
            }
            .minWidth(200, alignment: .leading)

            Spacer()

            Text(album.artist)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
                .lineLimit(1)
                .minWidth(180, alignment: .leading)

            Spacer()

            Text(album.year > 0 ? String(album.year) : "—")
                .font(.system(size: 13, design: .monospaced))

                .foregroundColor(.secondary)
                .frame(width: 70, alignment: .trailing)

            Text("\(album.trackCount)")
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
        .task(id: album.id) {
            guard let mountPath, let track = album.representativeTrack else { return }
            await artworkCache.loadArtwork(for: track, mountPath: mountPath)
        }
    }
}


public struct AlbumCardView: View {
    public let album: AlbumInfo
    public let mountPath: URL?
    @ObservedObject var artworkCache: ArtworkCache

    public var body: some View {
        let cached = artworkCache.artwork(forAlbum: album.title, artist: album.artist)

        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                if let cached {
                    Image(nsImage: cached)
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
                                Color.primary.opacity(0.08),
                                Color.primary.opacity(0.03)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )

                        Image(systemName: "square.stack.fill")
                            .font(.system(size: 40, weight: .light))
                            .foregroundColor(.secondary.opacity(0.4))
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
                Text(album.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)

                Text(album.artist)
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .lineLimit(1)

                let meta = [album.year > 0 ? String(album.year) : nil, LocalizationManager.shared.tr(.trackPlural(album.trackCount))]
                    .compactMap { $0 }

                    .joined(separator: " • ")

                Text(meta)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary.opacity(0.8))
            }
            .padding(.top, 4)
        }
        .contentShape(Rectangle())
        .task(id: album.id) {
            guard let mountPath, let track = album.representativeTrack else { return }
            await artworkCache.loadArtwork(for: track, mountPath: mountPath)
        }
    }
}


private extension View {
    func minWidth(_ width: CGFloat, alignment: Alignment = .leading) -> some View {
        frame(minWidth: width, alignment: alignment)
    }
}
