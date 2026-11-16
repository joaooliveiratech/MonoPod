import SwiftUI
import AppKit

@MainActor
public final class NewPlaylistDraft: ObservableObject {
    @Published public var name: String = ""
    @Published public var isVideo: Bool = false
    public init(isVideo: Bool = false) {
        self.isVideo = isVideo
    }
}

@MainActor
public final class EditPlaylistDraft: ObservableObject {
    @Published public var name: String
    @Published public var description: String
    @Published public var sortOrder: UInt32
    @Published public var artworkImage: NSImage?
    @Published public var artworkRemoved: Bool = false

    public init(name: String, description: String = "", sortOrder: UInt32 = 0, initialArtwork: NSImage? = nil) {
        self.name = name
        self.description = description
        self.sortOrder = sortOrder
        self.artworkImage = initialArtwork
    }
}

@MainActor
public final class AddSongsDraft: ObservableObject {
    @Published public var selectedIDs: Set<UInt32> = []
    @Published public var searchQuery: String = ""
    public init() {}
}

public struct NewPlaylistModalView: View {
    @ObservedObject var appState: AppState
    @StateObject private var draft = NewPlaylistDraft()

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        MonoPodSheet(
            title: draft.isVideo
                ? (appState.loc.language == .portuguese ? "Nova Playlist de Vídeo" : "New Video Playlist")
                : appState.loc.tr(.newPlaylistTitle),
            subtitle: draft.isVideo
                ? (appState.loc.language == .portuguese ? "Crie uma playlist para filmes, séries ou clipes no iPod." : "Create a playlist for movies, TV shows or clips on iPod.")
                : appState.loc.tr(.newPlaylistPrompt),
            systemImage: draft.isVideo ? "film.stack" : "music.note.list",
            size: .compact
        ) {
            VStack(alignment: .leading, spacing: MonoPodTheme.sheetSpacing) {
                if appState.detector.selectedDevice?.hardwareProfile.supportsVideo == true {
                    Picker("", selection: $draft.isVideo) {
                        Label(appState.loc.language == .portuguese ? "Música" : "Music", systemImage: "music.note").tag(false)
                        Label(appState.loc.language == .portuguese ? "Vídeo" : "Video", systemImage: "film").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                VStack(alignment: .leading, spacing: 6) {
                    MonoPodFieldLabel(appState.loc.tr(.playlistNamePlaceholder))
                    TextField(appState.loc.tr(.playlistNamePlaceholder), text: $draft.name)
                        .textFieldStyle(.roundedBorder)
                }
            }
        } footer: {
            Button(appState.loc.tr(.cancel)) {
                appState.isNewPlaylistModalPresented = false
            }
            .buttonStyle(LiquidGlassButton())
            .keyboardShortcut(.cancelAction)

            Spacer()

            Button(appState.loc.tr(.createPlaylistButton)) {
                appState.createPlaylist(name: draft.name, isVideo: draft.isVideo)
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
            .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .keyboardShortcut(.defaultAction)
        }
        .onAppear {
            draft.isVideo = appState.newPlaylistDefaultIsVideo
        }
    }
}

public struct EditPlaylistModalView: View {
    public let playlist: iPodPlaylist
    @ObservedObject var appState: AppState
    @StateObject private var draft: EditPlaylistDraft

    public init(playlist: iPodPlaylist, appState: AppState) {
        self.playlist = playlist
        self.appState = appState
        let mountPath = appState.detector.selectedDevice?.mountPath
        let existingArt = appState.artworkCache.playlistArtwork(for: playlist.id, mountPath: mountPath)
        self._draft = StateObject(wrappedValue: EditPlaylistDraft(
            name: playlist.name,
            description: playlist.playlistDescription,
            sortOrder: playlist.sortOrder,
            initialArtwork: existingArt
        ))
    }

    private var displayImage: NSImage? {
        if draft.artworkRemoved {
            return nil
        }
        if let newArt = draft.artworkImage {
            return newArt
        }
        let mountPath = appState.detector.selectedDevice?.mountPath
        if let customArt = appState.artworkCache.playlistArtwork(for: playlist.id, mountPath: mountPath) {
            return customArt
        }
        let firstTrack = appState.activeTracks.first { playlist.trackIDs.contains($0.id) }
        return firstTrack.flatMap { appState.artworkCache.artwork(for: $0) }
    }

    public var body: some View {
        MonoPodSheet(
            title: appState.loc.tr(.editPlaylistTitle),
            subtitle: appState.loc.tr(.editPlaylistSubtitle),
            systemImage: "pencil.and.list.clipboard",
            size: .large
        ) {
            HStack(alignment: .top, spacing: 20) {
                VStack(spacing: 10) {
                    ZStack {
                        if let img = displayImage {
                            Image(nsImage: img)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 130, height: 130)
                                .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
                                        .stroke(MonoPodTheme.subtleBorder, lineWidth: 0.5)
                                )
                        } else {
                            ZStack {
                                Color.primary.opacity(0.04)
                                Image(systemName: "music.note.list")
                                    .font(.system(size: 40, weight: .light))
                                    .foregroundStyle(.tertiary)
                            }
                            .frame(width: 130, height: 130)
                            .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
                                    .stroke(MonoPodTheme.subtleBorder, lineWidth: 0.5)
                            )
                        }
                    }

                    VStack(spacing: 6) {
                        Button {
                            pickArtwork()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "photo")
                                Text(appState.loc.tr(.chooseArtwork))
                            }
                            .font(.system(size: 11, weight: .medium))
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(LiquidGlassButton(isProminent: false))

                        if displayImage != nil {
                            Button {
                                draft.artworkImage = nil
                                draft.artworkRemoved = true
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "trash")
                                    Text(appState.loc.tr(.removeArtwork))
                                }
                                .font(.system(size: 11))
                                .foregroundStyle(Color(nsColor: .systemRed))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(width: 130)

                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        MonoPodFieldLabel(appState.loc.tr(.playlistNamePlaceholder))
                        TextField(appState.loc.tr(.playlistNamePlaceholder), text: $draft.name)
                            .textFieldStyle(.roundedBorder)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        MonoPodFieldLabel(appState.loc.tr(.playlistDescriptionPlaceholder))
                        TextField(appState.loc.tr(.playlistDescriptionPlaceholder), text: $draft.description)
                            .textFieldStyle(.roundedBorder)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        MonoPodFieldLabel(appState.loc.tr(.playlistSortOrder))
                        Picker("", selection: $draft.sortOrder) {
                            Text(appState.loc.tr(.sortOrderManual)).tag(UInt32(0))
                            Text(appState.loc.tr(.sortOrderTitle)).tag(UInt32(1))
                            Text(appState.loc.tr(.sortOrderAlbum)).tag(UInt32(2))
                            Text(appState.loc.tr(.sortOrderArtist)).tag(UInt32(3))
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                    }
                }
            }
        } footer: {
            Button(appState.loc.tr(.cancel)) {
                appState.playlistToEdit = nil
            }
            .buttonStyle(LiquidGlassButton())
            .keyboardShortcut(.cancelAction)

            Spacer()

            Button(appState.loc.tr(.saveChanges)) {
                appState.savePlaylistEdit(
                    playlist: playlist,
                    name: draft.name,
                    description: draft.description,
                    sortOrder: draft.sortOrder,
                    artworkImage: draft.artworkImage,
                    artworkRemoved: draft.artworkRemoved
                )
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
            .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .keyboardShortcut(.defaultAction)
        }
    }

    private func pickArtwork() {
        let panel = NSOpenPanel()
        panel.title = appState.loc.tr(.chooseArtwork)
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true

        if panel.runModal() == .OK, let url = panel.url {
            if let image = NSImage(contentsOf: url) {
                draft.artworkImage = image
                draft.artworkRemoved = false
            }
        }
    }
}

public struct AddSongsToPlaylistModalView: View {
    public let playlist: iPodPlaylist
    @ObservedObject var appState: AppState
    @StateObject private var draft = AddSongsDraft()
    @State private var hoveredTrackID: UInt32? = nil

    public init(playlist: iPodPlaylist, appState: AppState) {
        self.playlist = playlist
        self.appState = appState
    }

    private var isPT: Bool { appState.loc.language == .portuguese }

    private var availableTracks: [iPodTrack] {
        let all = playlist.isVideo ? appState.allVideosList : appState.allTracksList.filter { !$0.isVideo }
        let existingSet = Set(playlist.trackIDs)
        let notInPlaylist = all.filter { !existingSet.contains($0.id) }

        let q = draft.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty {
            return notInPlaylist
        }
        return notInPlaylist.filter {
            $0.title.lowercased().contains(q) ||
            $0.artist.lowercased().contains(q) ||
            $0.album.lowercased().contains(q) ||
            $0.tvShow.lowercased().contains(q)
        }
    }

    private var allFilteredSelected: Bool {
        let tracks = availableTracks
        guard !tracks.isEmpty else { return false }
        return tracks.allSatisfy { draft.selectedIDs.contains($0.id) }
    }

    private func selectAllFiltered() {
        withAnimation(.easeInOut(duration: 0.15)) {
            for track in availableTracks {
                draft.selectedIDs.insert(track.id)
            }
        }
    }

    private func deselectAllFiltered() {
        withAnimation(.easeInOut(duration: 0.15)) {
            let filteredIDs = Set(availableTracks.map(\.id))
            draft.selectedIDs.subtract(filteredIDs)
        }
    }

    private func toggleSelectAll() {
        if allFilteredSelected {
            deselectAllFiltered()
        } else {
            selectAllFiltered()
        }
    }

    private func trackSubtitle(_ track: iPodTrack) -> String {
        if track.isVideo {
            if track.videoKind == .tvShow {
                return "\(track.tvShow) • T\(track.seasonNumber):E\(track.episodeNumber)"
            }
            return track.videoKind.title(loc: appState.loc)
        }
        return "\(track.artist) • \(track.album)"
    }

    public var body: some View {
        MonoPodSheet(
            title: playlist.isVideo
                ? (isPT ? "Adicionar Vídeos à Playlist" : "Add Videos to Playlist")
                : appState.loc.tr(.addSongsToPlaylistTitle(playlist.name)),
            subtitle: playlist.isVideo
                ? (isPT ? "Selecione os vídeos para adicionar à playlist \"\(playlist.name)\"" : "Select videos to add to \"\(playlist.name)\"")
                : appState.loc.tr(.selectSongsToAdd),
            systemImage: playlist.isVideo ? "film.stack" : "plus.circle.fill",
            size: .large,
            height: 560,
            scrolls: false
        ) {
            VStack(spacing: 12) {
                // Filter and Bulk Actions Bar
                HStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                            .font(.system(size: 13))

                        TextField(
                            playlist.isVideo
                                ? (isPT ? "Buscar vídeos..." : "Search videos...")
                                : appState.loc.tr(.searchSongsPlaceholder),
                            text: $draft.searchQuery
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))

                        if !draft.searchQuery.isEmpty {
                            Button {
                                draft.searchQuery = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                                    .font(.system(size: 13))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(.regularMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous)
                            .stroke(MonoPodTheme.subtleBorder, lineWidth: 0.5)
                    )

                    // Select All / Deselect All Button
                    Button {
                        toggleSelectAll()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: allFilteredSelected ? "checkmark.circle.fill" : "checklist")
                                .font(.system(size: 11, weight: .semibold))
                            Text(allFilteredSelected
                                ? (isPT ? "Desmarcar Todas" : "Deselect All")
                                : (isPT ? "Selecionar Todas" : "Select All"))
                                .font(.system(size: 12, weight: .medium))
                        }
                    }
                    .buttonStyle(LiquidGlassButton(isProminent: allFilteredSelected))
                    .disabled(availableTracks.isEmpty)
                    .help(isPT ? "Selecionar ou desmarcar todas as faixas listadas (⌘A)" : "Select or deselect all listed tracks (⌘A)")
                    .keyboardShortcut("a", modifiers: .command)
                }

                // Songs List
                ScrollView {
                    LazyVStack(spacing: 2) {
                        let tracks = availableTracks
                        if tracks.isEmpty {
                            MonoPodEmptyState(
                                systemImage: playlist.isVideo ? "film" : "music.note",
                                title: draft.searchQuery.isEmpty
                                    ? (playlist.isVideo
                                        ? (isPT ? "Todos os vídeos já estão nesta playlist." : "All videos are already in this playlist.")
                                        : (isPT ? "Todas as músicas da biblioteca já estão nesta playlist." : "All library tracks are already in this playlist."))
                                    : (isPT ? "Nenhum item correspondente encontrado." : "No matching items found."),
                                message: ""
                            )
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                        } else {
                            ForEach(tracks) { track in
                                songRow(track: track)
                            }
                        }
                    }
                    .padding(4)
                }
                .background(Color.primary.opacity(0.015))
                .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous)
                        .stroke(MonoPodTheme.subtleBorder, lineWidth: 0.5)
                )
            }
        } footer: {
            HStack(spacing: 8) {
                // Counter pill
                HStack(spacing: 6) {
                    Circle()
                        .fill(draft.selectedIDs.isEmpty ? Color.secondary.opacity(0.35) : MonoPodTheme.accentColor)
                        .frame(width: 7, height: 7)

                    Text(isPT
                        ? "\(draft.selectedIDs.count) selecionada\(draft.selectedIDs.count == 1 ? "" : "s")"
                        : "\(draft.selectedIDs.count) selected")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(draft.selectedIDs.isEmpty ? .secondary : .primary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                )

                if !draft.selectedIDs.isEmpty {
                    Button(isPT ? "Limpar" : "Clear") {
                        withAnimation {
                            draft.selectedIDs.removeAll()
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                }
            }

            Spacer()

            Button(appState.loc.tr(.cancel)) {
                appState.playlistToAddSongs = nil
            }
            .buttonStyle(LiquidGlassButton())
            .keyboardShortcut(.cancelAction)

            Button(confirmButtonTitle) {
                appState.addTracksToPlaylist(trackIDs: Array(draft.selectedIDs), playlist: playlist)
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
            .disabled(draft.selectedIDs.isEmpty)
            .keyboardShortcut(.defaultAction)
        }
    }

    private func songRow(track: iPodTrack) -> some View {
        let isSelected = draft.selectedIDs.contains(track.id)
        let isHovered = hoveredTrackID == track.id
        let mountPath = appState.detector.selectedDevice?.mountPath
        let artwork = appState.artworkCache.artwork(for: track)

        return Button {
            withAnimation(.easeInOut(duration: 0.12)) {
                if isSelected {
                    draft.selectedIDs.remove(track.id)
                } else {
                    draft.selectedIDs.insert(track.id)
                }
            }
        } label: {
            HStack(spacing: 10) {
                // Selection indicator
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16))
                    .foregroundStyle(isSelected ? MonoPodTheme.accentColor : .secondary.opacity(0.45))
                    .frame(width: 20)

                // Artwork Thumbnail
                ZStack {
                    if let artwork {
                        Image(nsImage: artwork)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        Color.primary.opacity(0.05)
                        Image(systemName: track.isVideo ? "film" : "music.note")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary.opacity(0.6))
                    }
                }
                .frame(width: 34, height: 34)
                .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.badgeRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: MonoPodTheme.badgeRadius, style: .continuous)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 0.5)
                )

                // Title and Subtitle
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(trackSubtitle(track))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                // Format badge
                if !track.fileFormat.isEmpty {
                    FormatBadge(text: track.fileFormat.uppercased())
                }

                // Duration
                Text(track.formattedDuration)
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous)
                    .fill(
                        isSelected
                            ? MonoPodTheme.accentColor.opacity(0.12)
                            : (isHovered ? Color.primary.opacity(0.04) : Color.clear)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredTrackID = hovering ? track.id : nil
        }
        .task(id: track.id) {
            if let mountPath, artwork == nil && track.hasArtwork {
                await appState.artworkCache.loadArtwork(for: track, mountPath: mountPath)
            }
        }
    }

    private var confirmButtonTitle: String {
        let count = draft.selectedIDs.count
        if playlist.isVideo {
            if count == 0 { return isPT ? "Adicionar Vídeos" : "Add Videos" }
            return isPT ? "Adicionar (\(count))" : "Add (\(count))"
        }
        if count == 0 { return appState.loc.tr(.addSongs) }
        return isPT ? "Adicionar (\(count))" : "Add (\(count))"
    }
}

