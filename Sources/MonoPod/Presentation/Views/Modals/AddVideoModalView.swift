import SwiftUI
import UniformTypeIdentifiers

public struct AddVideoModalView: View {
    @ObservedObject var appState: AppState

    @State private var selectedURLs: [URL] = []
    @State private var videoKind: VideoKind = .movie
    @State private var singleTitle: String = ""
    @State private var singleDescription: String = ""
    @State private var tvShowName: String = ""
    @State private var seasonNumber: Int = 1
    @State private var startEpisodeNumber: Int = 1
    @State private var episodeTitle: String = ""
    @State private var posterImage: NSImage? = nil
    @State private var posterData: Data? = nil
    @State private var isSearchingTVMaze: Bool = false
    @State private var tvMazeNotice: String? = nil

    // Conversion & Playback Options
    @State private var presetMode: VideoPresetMode = .auto
    @State private var aspectRatioMode: VideoAspectRatioMode = .letterbox
    @State private var autoChapters: Bool = true
    @State private var rememberPlaybackPosition: Bool = true
    @State private var skipWhenShuffling: Bool = true

    // Subtitles: map of videoURL -> subtitleURL
    @State private var subtitleURLs: [URL: URL] = [:]

    // Batch Import Progress & Control
    @State private var isImporting: Bool = false
    @State private var overallProgress: Double = 0.0
    @State private var currentItemProgress: Double = 0.0
    @State private var importStatusText: String = ""
    @State private var currentItemIndex: Int = 0
    @State private var totalItemsCount: Int = 0
    @State private var batchTelemetry: TrackImporter.VideoBatchTelemetry? = nil
    @State private var importTask: Task<Void, Never>? = nil
    @State private var isTargetedForDrop: Bool = false

    private let supportedVideoExtensions = ["mp4", "m4v", "mov", "mkv", "avi", "wmv", "flv", "webm", "mpg", "mpeg", "ts"]

    public init(appState: AppState) {
        self.appState = appState
    }

    private var subtitleText: String {
        if let device = appState.detector.selectedDevice {
            let profile = device.hardwareProfile
            let resText = profile.maxVideoResolution.map { "\($0.width)x\($0.height)" } ?? "640x480"
            return appState.loc.language == .portuguese
                ? "Alvo: \(device.name) (\(profile.modelName), máx \(resText) @ 30fps H.264 Baseline)"
                : "Target: \(device.name) (\(profile.modelName), max \(resText) @ 30fps H.264 Baseline)"
        }
        return ""
    }

    public var body: some View {
        MonoPodSheet(
            title: appState.loc.tr(.addVideos),
            subtitle: subtitleText,
            systemImage: "film",
            size: .large,
            height: 640,
            scrolls: true
        ) {
            if isImporting {
                importProgressView
                    .padding(16)
            } else {
                VStack(spacing: 20) {
                    fileSelectionBox

                    if !selectedURLs.isEmpty {
                        kindPicker

                        if videoKind == .tvShow {
                            tvShowFields
                        } else {
                            standardVideoFields
                        }

                        conversionOptionsSection

                        batchQueueSection

                        posterSection
                    }
                }
            }
        } footer: {
            Button(appState.loc.tr(.cancel)) {
                if isImporting {
                    cancelImport()
                }
                appState.closeAddVideoModal()
            }
            .buttonStyle(LiquidGlassButton(isDestructive: isImporting))
            .keyboardShortcut(.cancelAction)

            Spacer()

            if !isImporting {
                Button {
                    startVideoImport()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.circle.fill")
                        Text(selectedURLs.isEmpty
                            ? (appState.loc.language == .portuguese ? "Importar Vídeos" : "Import Videos")
                            : (appState.loc.language == .portuguese
                                ? "Importar \(selectedURLs.count) Vídeo\(selectedURLs.count > 1 ? "s" : "")"
                                : "Import \(selectedURLs.count) Video\(selectedURLs.count > 1 ? "s" : "")"))
                    }
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
                .disabled(selectedURLs.isEmpty || isImporting)
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    // MARK: - File Selection Area

    @ViewBuilder
    private var fileSelectionBox: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isTargetedForDrop ? MonoPodTheme.accentColor : Color.primary.opacity(0.16), style: StrokeStyle(lineWidth: isTargetedForDrop ? 2.5 : 1.5, dash: [6, 6]))
                .background(isTargetedForDrop ? MonoPodTheme.accentColor.opacity(0.06) : Color.primary.opacity(0.02))

            VStack(spacing: 12) {
                Image(systemName: selectedURLs.isEmpty ? "film.stack" : "film.fill")
                    .font(.system(size: 36))
                    .foregroundColor(MonoPodTheme.accentColor)

                if selectedURLs.isEmpty {
                    VStack(spacing: 4) {
                        Text(appState.loc.language == .portuguese
                            ? "Arraste vídeos ou pastas aqui"
                            : "Drag videos or folders here")
                            .font(.system(size: 13, weight: .semibold))

                        Text(appState.loc.language == .portuguese
                            ? "Suporta MP4, M4V, MOV, MKV, AVI, etc. Vídeos incompatíveis são convertidos automaticamente."
                            : "Supports MP4, M4V, MOV, MKV, AVI, etc. Incompatible videos are auto-converted.")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    }

                    Button(appState.loc.language == .portuguese ? "Selecionar Vídeos..." : "Select Videos...") {
                        pickVideos()
                    }
                    .buttonStyle(LiquidGlassButton(isProminent: false))
                } else {
                    VStack(spacing: 4) {
                        Text(selectedURLs.count == 1
                            ? selectedURLs[0].lastPathComponent
                            : "\(selectedURLs.count) \(appState.loc.language == .portuguese ? "vídeos na fila de importação" : "videos in import queue")")
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)

                        HStack(spacing: 12) {
                            Button(appState.loc.language == .portuguese ? "Adicionar Mais..." : "Add More...") {
                                pickVideos(append: true)
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 11))
                            .foregroundColor(MonoPodTheme.accentColor)

                            Text("•").foregroundColor(.secondary)

                            Button(appState.loc.language == .portuguese ? "Limpar Seleção" : "Clear All") {
                                selectedURLs.removeAll()
                                subtitleURLs.removeAll()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 11))
                            .foregroundColor(.red.opacity(0.8))
                        }
                    }
                }
            }
            .padding(16)
        }
        .frame(height: 140)
        .onDrop(of: [.fileURL], isTargeted: $isTargetedForDrop) { providers in
            handleDrop(providers: providers)
            return true
        }
    }

    // MARK: - Kind Picker

    @ViewBuilder
    private var kindPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(appState.loc.language == .portuguese ? "Tipo de Conteúdo" : "Content Type")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.secondary)

            Picker("", selection: $videoKind) {
                Text(appState.loc.tr(.movies)).tag(VideoKind.movie)
                Text(appState.loc.tr(.tvShows)).tag(VideoKind.tvShow)
                Text(appState.loc.tr(.musicVideos)).tag(VideoKind.musicVideo)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    // MARK: - TV Show Fields

    @ViewBuilder
    private var tvShowFields: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(appState.loc.tr(.showTitle))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                    TextField(appState.loc.language == .portuguese ? "Ex: The Office, Breaking Bad" : "e.g. The Office, Breaking Bad", text: $tvShowName)
                        .textFieldStyle(.roundedBorder)
                }

                Button {
                    searchTVMaze()
                } label: {
                    HStack(spacing: 4) {
                        if isSearchingTVMaze {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "magnifyingglass")
                        }
                        Text(appState.loc.language == .portuguese ? "Buscar Pôster/Dados" : "Search Poster")
                    }
                }
                .buttonStyle(LiquidGlassButton(isProminent: false))
                .padding(.top, 18)
                .disabled(tvShowName.isEmpty || isSearchingTVMaze)
            }

            if let notice = tvMazeNotice {
                Text(notice)
                    .font(.system(size: 11))
                    .foregroundColor(notice.starts(with: "✓") ? .green : .secondary)
            }

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(appState.loc.tr(.seasonNumber))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                    Stepper("\(seasonNumber)", value: $seasonNumber, in: 1...99)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(appState.loc.language == .portuguese ? "Episódio Inicial" : "Start Episode")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                    Stepper("\(startEpisodeNumber)", value: $startEpisodeNumber, in: 1...999)
                }
            }

            if selectedURLs.count == 1 {
                VStack(alignment: .leading, spacing: 4) {
                    Text(appState.loc.tr(.episodeTitle))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                    TextField(appState.loc.language == .portuguese ? "Ex: Piloto" : "e.g. Pilot", text: $episodeTitle)
                        .textFieldStyle(.roundedBorder)
                }
            }
        }
        .padding(14)
        .background(Color.primary.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - Standard Video Fields

    @ViewBuilder
    private var standardVideoFields: some View {
        VStack(alignment: .leading, spacing: 14) {
            if selectedURLs.count == 1 {
                VStack(alignment: .leading, spacing: 4) {
                    Text(appState.loc.tr(.colTitle))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                    TextField(appState.loc.language == .portuguese ? "Título" : "Title", text: $singleTitle)
                        .textFieldStyle(.roundedBorder)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(appState.loc.language == .portuguese ? "Descrição (Opcional)" : "Description (Optional)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                TextField(appState.loc.language == .portuguese ? "Sinopse ou informações adicionais" : "Synopsis or additional information", text: $singleDescription)
                    .textFieldStyle(.roundedBorder)
            }
        }
        .padding(14)
        .background(Color.primary.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - Conversion & Playback Options Section

    @ViewBuilder
    private var conversionOptionsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(appState.loc.language == .portuguese ? "Opções de Vídeo e iPod" : "Video & iPod Options")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.secondary)

            // Preset Mode
            VStack(alignment: .leading, spacing: 6) {
                Text(appState.loc.language == .portuguese ? "Resolução & Perfil de Hardware" : "Resolution & Profile")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)

                Picker("", selection: $presetMode) {
                    Text(appState.loc.language == .portuguese ? "Automático (iPod conectado)" : "Auto (Connected iPod)").tag(VideoPresetMode.auto)
                    Text("Classic / 5G (640x480)").tag(VideoPresetMode.classic640x480)
                    Text("Nano 3G/4G/5G (320x240)").tag(VideoPresetMode.nano320x240)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            // Aspect Ratio Mode
            VStack(alignment: .leading, spacing: 6) {
                Text(appState.loc.language == .portuguese ? "Proporção de Tela (Aspect Ratio)" : "Aspect Ratio")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)

                Picker("", selection: $aspectRatioMode) {
                    Text(appState.loc.language == .portuguese ? "Letterbox (16:9 c/ barras)" : "Letterbox (16:9 padded)").tag(VideoAspectRatioMode.letterbox)
                    Text(appState.loc.language == .portuguese ? "Pan & Scan (4:3 tela cheia)" : "Pan & Scan (4:3 full screen)").tag(VideoAspectRatioMode.panAndScan)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            // Flags & Features Toggles
            HStack(spacing: 20) {
                Toggle(isOn: $rememberPlaybackPosition) {
                    Text(appState.loc.language == .portuguese ? "Lembrar Posição (Resume)" : "Remember Position")
                        .font(.system(size: 11))
                }
                .toggleStyle(.checkbox)
                .help(appState.loc.language == .portuguese ? "Retoma de onde parou no iPod" : "Resumes where stopped")

                Toggle(isOn: $skipWhenShuffling) {
                    Text(appState.loc.language == .portuguese ? "Pular no Shuffle" : "Skip in Shuffle")
                        .font(.system(size: 11))
                }
                .toggleStyle(.checkbox)
                .help(appState.loc.language == .portuguese ? "Não toca no aleatório de músicas" : "Skip when shuffling")

                Toggle(isOn: $autoChapters) {
                    Text(appState.loc.language == .portuguese ? "Capítulos (a cada 10 min)" : "Chapters (every 10m)")
                        .font(.system(size: 11))
                }
                .toggleStyle(.checkbox)
                .help(appState.loc.language == .portuguese ? "Cria marcadores para avançar com o Click Wheel" : "Creates Click Wheel chapter markers")
            }
            .padding(.top, 4)
        }
        .padding(14)
        .background(Color.primary.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - Batch Queue & Subtitles Section

    @ViewBuilder
    private var batchQueueSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(appState.loc.language == .portuguese ? "Arquivos & Legendas (.srt)" : "Files & Subtitles (.srt)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.secondary)

                Spacer()

                Text("\(selectedURLs.count) \(appState.loc.language == .portuguese ? "item(ns)" : "item(s)")")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            LazyVStack(spacing: 6) {
                ForEach(Array(selectedURLs.enumerated()), id: \.element) { index, url in
                    HStack(spacing: 10) {
                        if videoKind == .tvShow {
                            Text("E\(startEpisodeNumber + index)")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundColor(MonoPodTheme.accentColor)
                                .frame(width: 32, alignment: .leading)
                        } else {
                            Image(systemName: "film")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }

                        Text(url.lastPathComponent)
                            .font(.system(size: 12))
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Spacer()

                        // Subtitle status & picker
                        if let srtURL = subtitleURLs[url] {
                            HStack(spacing: 4) {
                                Image(systemName: "captions.bubble.fill")
                                    .font(.system(size: 11))
                                    .foregroundColor(MonoPodTheme.accentColor)
                                Text(srtURL.lastPathComponent)
                                    .font(.system(size: 10))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .frame(maxWidth: 120)

                                Button {
                                    subtitleURLs.removeValue(forKey: url)
                                } label: {
                                    Image(systemName: "xmark.circle")
                                        .font(.system(size: 10))
                                        .foregroundColor(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(MonoPodTheme.accentColor.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.badgeRadius, style: .continuous))
                        } else {
                            Button(appState.loc.language == .portuguese ? "+ Legenda" : "+ Subtitle") {
                                pickSubtitle(for: url)
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(MonoPodTheme.accentColor)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.primary.opacity(0.02))
                    .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.badgeRadius, style: .continuous))
                }
            }
        }
        .padding(14)
        .background(Color.primary.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - Poster Section

    @ViewBuilder
    private var posterSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(appState.loc.language == .portuguese ? "Pôster / Capa do Vídeo" : "Video Poster / Artwork")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.secondary)

            HStack(spacing: 16) {
                ZStack {
                    if let img = posterImage {
                        Image(nsImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.primary.opacity(0.06))
                            .overlay(
                                Image(systemName: "film")
                                    .font(.system(size: 24))
                                    .foregroundColor(.secondary.opacity(0.5))
                            )
                    }
                }
                .frame(width: 80, height: 110)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                )

                VStack(alignment: .leading, spacing: 8) {
                    Text(posterImage == nil
                        ? (appState.loc.language == .portuguese ? "Será extraído automaticamente do primeiro frame do vídeo." : "Will be automatically captured from video frame.")
                        : (appState.loc.language == .portuguese ? "Pôster customizado definido." : "Custom poster set."))
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)

                    HStack(spacing: 8) {
                        Button(appState.loc.language == .portuguese ? "Escolher Arquivo..." : "Choose File...") {
                            pickPosterImage()
                        }
                        .buttonStyle(LiquidGlassButton(isProminent: false))

                        if posterImage != nil {
                            Button(appState.loc.language == .portuguese ? "Usar Frame Automático" : "Use Auto Frame") {
                                posterImage = nil
                                posterData = nil
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                        }
                    }
                }

                Spacer()
            }
        }
        .padding(14)
        .background(Color.primary.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - Progress View

    // MARK: - Progress View (Apple Pro Dashboard)

    @ViewBuilder
    private var importProgressView: some View {
        VStack(spacing: 18) {
            // Hardware Acceleration Badge
            HStack(spacing: 8) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(MonoPodTheme.accentColor)

                Text("Apple Silicon Media Engine (VideoToolbox H.264 HW)")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(MonoPodTheme.accentColor)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(MonoPodTheme.accentColor.opacity(0.12))
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(MonoPodTheme.accentColor.opacity(0.25), lineWidth: 1)
            )

            // Hero Card: Current Processing Video
            HStack(spacing: 16) {
                ZStack {
                    if let img = posterImage {
                        Image(nsImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(LinearGradient(
                                colors: [MonoPodTheme.accentColor.opacity(0.25), Color.primary.opacity(0.04)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ))
                            .overlay(
                                Image(systemName: "film.fill")
                                    .font(.system(size: 26))
                                    .foregroundColor(MonoPodTheme.accentColor)
                            )
                    }
                }
                .frame(width: 64, height: 88)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                )

                VStack(alignment: .leading, spacing: 5) {
                    Text(batchTelemetry?.currentItemTitle ?? (selectedURLs.indices.contains(currentItemIndex) ? selectedURLs[currentItemIndex].lastPathComponent : "Vídeo"))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)
                        .lineLimit(2)

                    Text(importStatusText)
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text("H.264 Baseline L3.0")
                            .font(.system(size: 10, weight: .medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.06))
                            .cornerRadius(4)

                        Text(presetMode == .nano320x240 ? "320x240" : "640x480")
                            .font(.system(size: 10, weight: .medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.06))
                            .cornerRadius(4)

                        if selectedURLs.indices.contains(currentItemIndex),
                           subtitleURLs[selectedURLs[currentItemIndex]] != nil {
                            Text("SRT")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(.green)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.green.opacity(0.12))
                                .cornerRadius(4)
                        }
                    }
                }

                Spacer()
            }
            .padding(12)
            .background(Color.primary.opacity(0.03))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )

            // Real-Time Telemetry Grid (4 Metrics)
            HStack(spacing: 10) {
                telemetryCard(
                    icon: "gauge.with.dots.needle.bottom.50percent",
                    title: appState.loc.language == .portuguese ? "Velocidade" : "Speed",
                    value: (batchTelemetry?.conversionTelemetry?.speed ?? 0) > 0
                        ? String(format: "%.1fx", batchTelemetry!.conversionTelemetry!.speed)
                        : "—",
                    caption: appState.loc.language == .portuguese ? "tempo real" : "real-time"
                )

                telemetryCard(
                    icon: "film",
                    title: appState.loc.language == .portuguese ? "Taxa" : "FPS",
                    value: (batchTelemetry?.conversionTelemetry?.fps ?? 0) > 0
                        ? "\(Int(batchTelemetry!.conversionTelemetry!.fps)) fps"
                        : "—",
                    caption: appState.loc.language == .portuguese ? "hardware" : "silicon"
                )

                telemetryCard(
                    icon: "clock",
                    title: appState.loc.language == .portuguese ? "Minutagem" : "Position",
                    value: formatDuration(batchTelemetry?.conversionTelemetry?.currentSeconds ?? 0),
                    caption: formatDuration(batchTelemetry?.conversionTelemetry?.totalSeconds ?? 0)
                )

                telemetryCard(
                    icon: "hourglass",
                    title: appState.loc.language == .portuguese ? "Restante" : "Remaining",
                    value: (batchTelemetry?.conversionTelemetry?.remainingSeconds ?? 0) > 0
                        ? formatETA(batchTelemetry!.conversionTelemetry!.remainingSeconds)
                        : "—",
                    caption: appState.loc.language == .portuguese ? "estimado" : "estimated"
                )
            }

            // Dual Progress Bars
            VStack(spacing: 12) {
                // Item Progress Bar
                VStack(spacing: 5) {
                    HStack {
                        Text(appState.loc.language == .portuguese ? "Progresso do Arquivo" : "Current File Progress")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)
                        Spacer()
                        Text("\(Int((batchTelemetry?.currentItemProgress ?? overallProgress) * 100))%")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundColor(.primary)
                    }

                    ProgressView(value: batchTelemetry?.currentItemProgress ?? overallProgress, total: 1.0)
                        .progressViewStyle(.linear)
                        .tint(MonoPodTheme.accentColor)
                        .frame(height: 7)
                        .clipShape(Capsule())
                }

                // Batch Queue Progress (if multiple items)
                if totalItemsCount > 1 {
                    VStack(spacing: 5) {
                        HStack {
                            Text(appState.loc.language == .portuguese
                                ? "Fila Geral (\(currentItemIndex + 1) de \(totalItemsCount))"
                                : "Batch Queue (\(currentItemIndex + 1) of \(totalItemsCount))")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(Int(overallProgress * 100))%")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundColor(.secondary)
                        }

                        ProgressView(value: overallProgress, total: 1.0)
                            .progressViewStyle(.linear)
                            .tint(.secondary.opacity(0.8))
                            .frame(height: 5)
                            .clipShape(Capsule())
                    }
                }
            }
            .padding(12)
            .background(Color.primary.opacity(0.03))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            // Batch Queue mini-list if multiple items
            if totalItemsCount > 1 {
                VStack(alignment: .leading, spacing: 6) {
                    Text(appState.loc.language == .portuguese ? "Status da Fila" : "Queue Status")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)

                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(Array(selectedURLs.enumerated()), id: \.element) { idx, url in
                                HStack(spacing: 8) {
                                    if idx < currentItemIndex {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(.green)
                                            .font(.system(size: 11))
                                    } else if idx == currentItemIndex {
                                        Image(systemName: "arrow.triangle.2.circlepath")
                                            .foregroundColor(MonoPodTheme.accentColor)
                                            .font(.system(size: 11))
                                    } else {
                                        Image(systemName: "clock")
                                            .foregroundColor(.secondary.opacity(0.6))
                                            .font(.system(size: 11))
                                    }

                                    Text(url.lastPathComponent)
                                        .font(.system(size: 11))
                                        .foregroundColor(idx == currentItemIndex ? .primary : .secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)

                                    Spacer()

                                    Text(idx < currentItemIndex
                                        ? (appState.loc.language == .portuguese ? "Concluído" : "Completed")
                                        : (idx == currentItemIndex
                                            ? "\(Int((batchTelemetry?.currentItemProgress ?? 0) * 100))%"
                                            : (appState.loc.language == .portuguese ? "Aguardando" : "Pending")))
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundColor(idx == currentItemIndex ? MonoPodTheme.accentColor : .secondary)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(idx == currentItemIndex ? MonoPodTheme.accentColor.opacity(0.08) : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.badgeRadius, style: .continuous))
                            }
                        }
                    }
                    .frame(maxHeight: 80)
                }
            }
        }
        .frame(maxWidth: 520)
    }

    @ViewBuilder
    private func telemetryCard(icon: String, title: String, value: String, caption: String) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 9))
                    .foregroundColor(MonoPodTheme.accentColor)
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.secondary)
            }

            Text(value)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(.primary)
                .lineLimit(1)

            Text(caption)
                .font(.system(size: 9))
                .foregroundColor(.secondary.opacity(0.8))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .padding(.horizontal, 4)
        .background(Color.primary.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }

    private func formatDuration(_ seconds: Double) -> String {
        iPodTrack.formatClock(seconds: seconds)
    }

    private func formatETA(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds > 0 else { return "—" }
        let totalSecs = Int(seconds)
        let h = totalSecs / 3600
        let m = (totalSecs % 3600) / 60
        let s = totalSecs % 60
        if h > 0 {
            return String(format: "~%dh %02dm", h, m)
        } else if m > 0 {
            return String(format: "~%dm %02ds", m, s)
        } else {
            return String(format: "~%ds", s)
        }
    }

    // MARK: - Actions

    private func handleDrop(providers: [NSItemProvider]) {
        Task { @MainActor in
            let droppedURLs = await ImportFileCollector.fileURLs(from: providers)
            if !droppedURLs.isEmpty {
                processAddedFiles(droppedURLs, append: false)
            }
        }
    }

    private func pickVideos(append: Bool = false) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = supportedVideoExtensions.compactMap { UTType(filenameExtension: $0) }
        panel.prompt = appState.loc.language == .portuguese ? "Selecionar" : "Select"

        if panel.runModal() == .OK {
            processAddedFiles(panel.urls, append: append)
        }
    }

    private func processAddedFiles(_ urls: [URL], append: Bool) {
        let filtered = urls.filter { url in
            supportedVideoExtensions.contains(url.pathExtension.lowercased())
        }

        let sorted = filtered.sorted {
            $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
        }

        if append {
            var set = Set(selectedURLs)
            for u in sorted {
                if !set.contains(u) {
                    selectedURLs.append(u)
                    set.insert(u)
                }
            }
        } else {
            selectedURLs = sorted
        }

        // Auto-discover matching .srt subtitles
        for u in selectedURLs {
            if subtitleURLs[u] == nil {
                if let srt = SubtitleService.findMatchingSubtitles(for: u).first {
                    subtitleURLs[u] = srt
                }
            }
        }

        if selectedURLs.count == 1 {
            singleTitle = selectedURLs[0].deletingPathExtension().lastPathComponent
        }

        // Auto-detect TV Show name and Episode from first filename if available
        if let first = selectedURLs.first {
            let filename = first.deletingPathExtension().lastPathComponent
            parseTVShowFilename(filename)
        }
    }

    private func parseTVShowFilename(_ filename: String) {
        // Match S01E02 or 1x02
        let pattern = #"(?i)(.*?)[ ._-]+s(\d{1,2})e(\d{1,3})"#
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let ns = filename as NSString
            if let match = regex.firstMatch(in: filename, range: NSRange(location: 0, length: ns.length)) {
                let showName = ns.substring(with: match.range(at: 1)).replacingOccurrences(of: ".", with: " ").trimmingCharacters(in: .whitespaces)
                let sNum = Int(ns.substring(with: match.range(at: 2))) ?? 1
                let eNum = Int(ns.substring(with: match.range(at: 3))) ?? 1

                if tvShowName.isEmpty && !showName.isEmpty {
                    self.tvShowName = showName
                    self.videoKind = .tvShow
                    self.seasonNumber = sNum
                    self.startEpisodeNumber = eNum
                }
            }
        }
    }

    private func pickSubtitle(for videoURL: URL) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [UTType(filenameExtension: "srt")].compactMap { $0 }
        panel.prompt = appState.loc.language == .portuguese ? "Selecionar Legenda" : "Select Subtitle"

        if panel.runModal() == .OK, let url = panel.url {
            subtitleURLs[videoURL] = url
        }
    }

    private func pickPosterImage() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.jpeg, .png, .tiff]

        if panel.runModal() == .OK, let url = panel.url {
            if let data = try? Data(contentsOf: url), let img = NSImage(data: data) {
                posterData = data
                posterImage = img
            }
        }
    }

    private func searchTVMaze() {
        guard !tvShowName.isEmpty else { return }
        isSearchingTVMaze = true
        tvMazeNotice = nil

        Task {
            do {
                let shows = try await VideoMetadataService.searchTVShows(query: tvShowName)
                if let show = shows.first {
                    await MainActor.run {
                        self.tvShowName = show.name
                    }

                    if let ep = try? await VideoMetadataService.fetchEpisode(showID: show.id, season: seasonNumber, episode: startEpisodeNumber) {
                        await MainActor.run {
                            if !ep.name.isEmpty && self.selectedURLs.count == 1 {
                                self.episodeTitle = ep.name
                            }
                        }
                    }

                    if let posterURL = show.posterURL ?? show.mediumPosterURL,
                       let data = try? await VideoMetadataService.downloadImageData(from: posterURL),
                       let img = NSImage(data: data) {
                        await MainActor.run {
                            let isPT = self.appState.loc.language == .portuguese
                            self.posterData = data
                            self.posterImage = img
                            self.tvMazeNotice = isPT ? "✓ Encontrado: \(show.name)" : "✓ Found: \(show.name)"
                        }
                    } else {
                        await MainActor.run {
                            let isPT = self.appState.loc.language == .portuguese
                            self.tvMazeNotice = isPT ? "✓ Encontrado: \(show.name) (sem pôster)" : "✓ Found: \(show.name) (no poster)"
                        }
                    }
                } else {
                    await MainActor.run {
                        let isPT = self.appState.loc.language == .portuguese
                        self.tvMazeNotice = isPT ? "Nenhuma série encontrada no TVMaze." : "No TV show found on TVMaze."
                    }
                }
                await MainActor.run {
                    self.isSearchingTVMaze = false
                }
            } catch {
                await MainActor.run {
                    let isPT = self.appState.loc.language == .portuguese
                    self.isSearchingTVMaze = false
                    self.tvMazeNotice = isPT ? "Erro ao buscar TVMaze: \(error.localizedDescription)" : "TVMaze search error: \(error.localizedDescription)"
                }
            }
        }
    }

    private func cancelImport() {
        importTask?.cancel()
        importTask = nil
        isImporting = false
    }

    private func startVideoImport() {
        guard var device = appState.detector.selectedDevice, !selectedURLs.isEmpty else { return }

        isImporting = true
        overallProgress = 0.0
        currentItemProgress = 0.0
        totalItemsCount = selectedURLs.count
        currentItemIndex = 0
        importStatusText = appState.loc.language == .portuguese ? "Iniciando fila em lote..." : "Starting batch queue..."

        let items: [TrackImporter.VideoImportItem] = selectedURLs.enumerated().map { idx, url in
            let title: String
            if videoKind == .tvShow {
                title = episodeTitle.isEmpty ? url.deletingPathExtension().lastPathComponent : episodeTitle
            } else {
                title = singleTitle.isEmpty ? url.deletingPathExtension().lastPathComponent : singleTitle
            }

            return TrackImporter.VideoImportItem(
                url: url,
                kind: videoKind,
                show: tvShowName,
                season: seasonNumber,
                episode: startEpisodeNumber + idx,
                episodeTitle: title,
                description: singleDescription,
                customPosterData: posterData,
                subtitleURL: subtitleURLs[url],
                preset: presetMode,
                aspectRatio: aspectRatioMode,
                autoChapters: autoChapters,
                rememberPlaybackPosition: rememberPlaybackPosition,
                skipWhenShuffling: skipWhenShuffling
            )
        }

        importTask = Task {
            do {
                let result = try await TrackImporter.importVideos(
                    items: items,
                    to: &device,
                    onProgress: { prog, status in
                        Task { @MainActor in
                            self.overallProgress = prog
                            self.importStatusText = status
                        }
                    },
                    onTelemetry: { telem in
                        Task { @MainActor in
                            self.batchTelemetry = telem
                            self.currentItemIndex = telem.currentItemIndex
                            self.totalItemsCount = telem.totalItemsCount
                            self.currentItemProgress = telem.currentItemProgress
                            self.overallProgress = telem.overallProgress
                            self.importStatusText = telem.statusText
                        }
                    }
                )

                await MainActor.run {
                    let isPT = self.appState.loc.language == .portuguese
                    self.appState.detector.selectedDevice = device
                    self.appState.selectedTab = .videos
                    self.appState.closeAddVideoModal()
                    self.appState.alertMessage = isPT
                        ? "✓ \(result.importedTracks.count) vídeo(s) adicionado(s) com sucesso!"
                        : "✓ \(result.importedTracks.count) video(s) added successfully!"
                }
            } catch {
                await MainActor.run {
                    let isPT = self.appState.loc.language == .portuguese
                    self.isImporting = false
                    if Task.isCancelled {
                        self.appState.alertMessage = isPT ? "Importação em lote cancelada." : "Batch import cancelled."
                    } else {
                        self.appState.alertMessage = isPT
                            ? "Erro na importação: \(error.localizedDescription)"
                            : "Import error: \(error.localizedDescription)"
                    }
                }
            }
        }
    }
}
