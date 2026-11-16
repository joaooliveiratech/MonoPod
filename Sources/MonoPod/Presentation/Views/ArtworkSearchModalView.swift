import SwiftUI
import AppKit

public struct ArtworkSearchModalView: View {
    @ObservedObject var appState: AppState

    public init(appState: AppState) {
        self.appState = appState
    }

    private var isDone: Bool {
        !appState.isSearchingArtwork && appState.artworkSearchProgress >= 1.0 && appState.artworkSearchStats.total > 0
    }

    private var targetTracks: [iPodTrack] {
        appState.targetTracksForArtworkSearch()
    }

    private var missingCount: Int {
        guard let library = appState.detector.selectedDevice?.library else { return 0 }
        let parser = ArtworkDBParser(mountPath: appState.detector.selectedDevice?.mountPath ?? URL(fileURLWithPath: "/"))
        let existingIDs = Set(parser.allEntries().map(\.imageID))

        let domainTracks: [iPodTrack]
        switch appState.artworkSearchCategory {
        case .music:
            domainTracks = library.tracks.filter { !$0.isAudiobook && !$0.isPodcast && !$0.isVideo }
        case .audiobooks:
            domainTracks = library.tracks.filter { $0.isAudiobook }
        case .podcasts:
            domainTracks = library.tracks.filter { $0.isPodcast }
        case .videos:
            domainTracks = library.tracks.filter { $0.isVideo }
        case .all:
            domainTracks = library.tracks
        }

        return domainTracks.filter { trk in
            trk.artworkID == 0 || !existingIDs.contains(trk.artworkID) || appState.artworkCache.artwork(for: trk) == nil
        }.count
    }

    private var totalDomainCount: Int {
        guard let library = appState.detector.selectedDevice?.library else { return 0 }
        switch appState.artworkSearchCategory {
        case .music:
            return library.tracks.filter { !$0.isAudiobook && !$0.isPodcast && !$0.isVideo }.count
        case .audiobooks:
            return library.tracks.filter { $0.isAudiobook }.count
        case .podcasts:
            return library.tracks.filter { $0.isPodcast }.count
        case .videos:
            return library.tracks.filter { $0.isVideo }.count
        case .all:
            return library.tracks.count
        }
    }

    private var providerDescription: String {
        switch appState.artworkSearchCategory {
        case .music:
            return appState.loc.language == .portuguese
                ? "Fontes: Apple Music & MusicBrainz • Até 1400×1400 HD"
                : "Sources: Apple Music & MusicBrainz • Up to 1400×1400 HD"
        case .audiobooks:
            return appState.loc.language == .portuguese
                ? "Fonte: Catálogo de Audiolivros da Apple • Até 1400×1400 HD"
                : "Source: Apple Books Catalog • Up to 1400×1400 HD"
        case .podcasts:
            return appState.loc.language == .portuguese
                ? "Fonte: Apple Podcasts Directory • Até 1400×1400 HD"
                : "Source: Apple Podcasts Directory • Up to 1400×1400 HD"
        case .videos:
            return appState.loc.language == .portuguese
                ? "Fonte: Apple TV / iTunes Store • Resolução 1080p"
                : "Source: Apple TV / iTunes Store • 1080p Resolution"
        case .all:
            return appState.loc.language == .portuguese
                ? "Fontes: Apple Media Services & MusicBrainz"
                : "Sources: Apple Media Services & MusicBrainz"
        }
    }

    public var body: some View {
        MonoPodSheet(
            title: appState.loc.tr(.searchArtworkModalTitle),
            subtitle: appState.loc.tr(.searchArtworkModalSubtitle),
            systemImage: "sparkles.rectangle.stack.fill",
            size: .regular
        ) {
            if !appState.isSearchingArtwork && !isDone {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        Text(appState.loc.language == .portuguese ? "Mídia:" : "Media:")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 60, alignment: .trailing)

                        Picker("", selection: $appState.artworkSearchCategory) {
                            ForEach(ArtworkSearchMediaCategory.allCases) { cat in
                                Label(cat.localizedLabel(isPortuguese: appState.loc.language == .portuguese), systemImage: cat.iconName)
                                    .tag(cat)
                            }
                        }
                        .pickerStyle(.menu)
                        .frame(maxWidth: 220)

                        Spacer()
                    }

                    HStack(alignment: .top, spacing: 12) {
                        Text(appState.loc.language == .portuguese ? "Escopo:" : "Scope:")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 60, alignment: .trailing)
                            .padding(.top, 2)

                        VStack(alignment: .leading, spacing: 10) {
                            scopeRadioOption(
                                scope: .missingOnly,
                                title: appState.loc.language == .portuguese
                                    ? "Apenas itens sem capa (\(missingCount))"
                                    : "Missing artwork only (\(missingCount))",
                                subtitle: appState.loc.language == .portuguese
                                    ? "Busca apenas para faixas sem imagem no iPod"
                                    : "Only scans tracks lacking artwork on the device"
                            )

                            let selCount = appState.selectedTrackIDs.count
                            scopeRadioOption(
                                scope: .selectedOnly,
                                title: selCount > 0
                                    ? (appState.loc.language == .portuguese ? "Itens selecionados (\(selCount))" : "Selected tracks (\(selCount))")
                                    : (appState.loc.language == .portuguese ? "Itens selecionados (nenhum)" : "Selected tracks (none)"),
                                subtitle: appState.loc.language == .portuguese
                                    ? "Atualiza somente as faixas selecionadas na lista"
                                    : "Updates only currently highlighted items",
                                isDisabled: selCount == 0
                            )

                            scopeRadioOption(
                                scope: .all,
                                title: appState.loc.language == .portuguese
                                    ? "Toda a biblioteca nesta categoria (\(totalDomainCount))"
                                    : "Entire library in this category (\(totalDomainCount))",
                                subtitle: appState.loc.language == .portuguese
                                    ? "Verifica e substitui capas de todos os itens"
                                    : "Re-checks and updates artwork for all items"
                            )
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            let count = targetTracks.count
                            Image(systemName: count > 0 ? "checkmark.circle.fill" : "info.circle")
                                .font(.system(size: 12))
                                .foregroundStyle(count > 0 ? MonoPodTheme.accentColor : .secondary)

                            Text(count > 0
                                ? (appState.loc.language == .portuguese
                                    ? "\(count) \(count == 1 ? "item pronto" : "itens prontos") para sincronização."
                                    : "\(count) \(count == 1 ? "item" : "items") ready to sync.")
                                : (appState.loc.language == .portuguese
                                    ? "Nenhum item pendente para este escopo."
                                    : "No items pending for this scope."))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(count > 0 ? Color.primary : Color.secondary)
                        }

                        Text(providerDescription)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.leading, 72)
                    .padding(.top, 4)
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(appState.artworkSearchStatusText)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Spacer()

                        if appState.isSearchingArtwork {
                            ProgressView()
                                .controlSize(.small)
                        }
                    }

                    ProgressView(value: appState.artworkSearchProgress)
                        .progressViewStyle(.linear)
                        .tint(MonoPodTheme.accentColor)

                    HStack {
                        let (found, total) = appState.artworkSearchStats
                        Text(appState.loc.tr(.searchArtworkProgress(Int(appState.artworkSearchProgress * Double(total)), total, found)))
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(.secondary)

                        Spacer()

                        Text("\(Int(appState.artworkSearchProgress * 100))%")
                            .font(.system(size: 11, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(MonoPodTheme.accentColor)
                    }

                    if !appState.artworkSearchResultsPreview.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Array(appState.artworkSearchResultsPreview.enumerated()), id: \.offset) { _, res in
                                    Image(nsImage: res.image)
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                        .frame(width: 48, height: 48)
                                        .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.smallRadius, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: MonoPodTheme.smallRadius, style: .continuous)
                                                .stroke(MonoPodTheme.subtleBorder, lineWidth: 0.5)
                                        )
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
        } footer: {
            if appState.isSearchingArtwork {
                Button(appState.loc.tr(.searchArtworkCancel)) {
                    appState.cancelArtworkSearch()
                }
                .buttonStyle(LiquidGlassButton(isDestructive: true))

                Spacer()

                Button {
                    appState.closeArtworkSearchModal()
                } label: {
                    Text(appState.loc.language == .portuguese ? "Segundo Plano" : "Run in Background")
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
                .keyboardShortcut(.defaultAction)
            } else {
                Button(appState.loc.tr(.cancel)) {
                    appState.closeArtworkSearchModal()
                }
                .buttonStyle(LiquidGlassButton())
                .keyboardShortcut(.cancelAction)

                Spacer()

                if isDone {
                    Button(appState.loc.tr(.searchArtworkDone)) {
                        appState.closeArtworkSearchModal()
                    }
                    .buttonStyle(LiquidGlassButton(isProminent: true))
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button {
                        appState.startArtworkSearch()
                    } label: {
                        Text(appState.loc.tr(.searchArtworkStart))
                    }
                    .buttonStyle(LiquidGlassButton(isProminent: true))
                    .keyboardShortcut(.defaultAction)
                    .disabled(targetTracks.isEmpty)
                }
            }
        }
    }

    private func scopeRadioOption(
        scope: ArtworkSearchScope,
        title: String,
        subtitle: String,
        isDisabled: Bool = false
    ) -> some View {
        let isSelected = appState.artworkSearchScope == scope && !isDisabled

        return Button {
            if !isDisabled {
                appState.artworkSearchScope = scope
            }
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 13))
                    .foregroundStyle(isSelected ? MonoPodTheme.accentColor : (isDisabled ? Color.secondary.opacity(0.3) : Color.secondary))
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 12.5, weight: isSelected ? .medium : .regular))
                        .foregroundStyle(isDisabled ? Color.secondary.opacity(0.5) : Color.primary)

                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(isDisabled ? Color.secondary.opacity(0.4) : Color.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
    }
}
