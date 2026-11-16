import SwiftUI

public struct AudioConvertModalView: View {
    @ObservedObject var appState: AppState

    @State private var selectedScope: ConvertScope = .all
    @State private var isAutomaticMode: Bool = true
    @State private var selectedManualProfile: AudioProfile = .alac16_441
    @State private var modalSelectedTrackIDs: Set<UInt32> = []
    @State private var trackSearchFilter: String = ""

    public init(appState: AppState) {
        self.appState = appState
    }

    private var isPortuguese: Bool {
        appState.loc.language == .portuguese
    }

    private var device: iPodDevice? {
        appState.detector.selectedDevice
    }

    private var hardwareProfile: iPodHardwareProfile {
        if let dev = device {
            return iPodHardwareDatabase.profile(for: dev)
        }
        return iPodHardwareDatabase.profile(modelNumStr: "MC297")
    }

    private var audioTracks: [iPodTrack] {
        (device?.library?.tracks ?? []).filter { !$0.isVideo }
    }

    private var totalTracksCount: Int {
        audioTracks.count
    }

    private var filteredTracks: [iPodTrack] {
        let q = trackSearchFilter.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty { return audioTracks }
        return audioTracks.filter { $0.title.lowercased().contains(q) || $0.artist.lowercased().contains(q) }
    }

    private var incompatibleTracksCount: Int {
        guard let dev = device else { return 0 }
        return audioTracks.filter { AudioConverterService.needsConversion(track: $0, for: dev) }.count
    }

    private var effectiveProfile: AudioProfile {
        isAutomaticMode ? hardwareProfile.recommendedProfile : selectedManualProfile
    }

    public var body: some View {
        MonoPodSheet(
            title: isPortuguese ? "Conversor de Áudio do iPod" : "iPod Audio Converter",
            subtitle: isPortuguese
                ? "Otimize suas músicas para o hardware do \(hardwareProfile.modelName)"
                : "Optimize songs for \(hardwareProfile.modelName) hardware",
            systemImage: "arrow.triangle.2.circlepath",
            size: .large,
            scrolls: !appState.isConvertingAudio
        ) {
            if appState.isConvertingAudio {
                SheetProgressStatus(
                    title: isPortuguese
                        ? "Convertendo Áudio (\(effectiveProfile.name))…"
                        : "Converting Audio (\(effectiveProfile.name))…",
                    detail: appState.convertAudioStatusText,
                    progress: appState.convertAudioProgress
                )
            } else {
                configurationStateView
            }
        } footer: {
            if appState.isConvertingAudio {
                Button(isPortuguese ? "Cancelar Conversão" : "Cancel Conversion") {
                    appState.cancelAudioConversion()
                }
                .buttonStyle(LiquidGlassButton(isDestructive: true))

                Spacer()

                Button(appState.loc.tr(.runInBackground)) {
                    appState.isConvertModalPresented = false
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
                .keyboardShortcut(.defaultAction)
            } else {
                Button(appState.loc.tr(.cancel)) {
                    appState.isConvertModalPresented = false
                }
                .buttonStyle(LiquidGlassButton())
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button {
                    appState.startAudioConversion(
                        scope: selectedScope,
                        profile: effectiveProfile,
                        targetIDs: modalSelectedTrackIDs
                    )
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                        Text(isPortuguese ? "Converter Áudio (\(targetCount))" : "Convert Audio (\(targetCount))")
                    }
                }
                .buttonStyle(LiquidGlassButton(isProminent: true))
                .disabled(targetCount == 0)
                .keyboardShortcut(.defaultAction)
            }
        }
        .onAppear {
            if !appState.selectedTrackIDs.isEmpty {
                modalSelectedTrackIDs = appState.selectedTrackIDs
                selectedScope = .selected
            } else if let id = appState.selectedTrackID {
                modalSelectedTrackIDs = [id]
                selectedScope = .selected
            } else if incompatibleTracksCount > 0 {
                selectedScope = .incompatibleOnly
            } else {
                selectedScope = .all
            }
            selectedManualProfile = hardwareProfile.recommendedProfile
        }
    }

    @ViewBuilder
    private var configurationStateView: some View {
        VStack(alignment: .leading, spacing: MonoPodTheme.sheetSpacing) {
            // Hardware Profile Summary Section
            MonoPodSection(isPortuguese ? "Hardware de Áudio Detectado" : "Detected Audio Hardware") {
                MonoPodRow(
                    systemImage: "ipod",
                    tint: MonoPodTheme.accentColor,
                    title: "\(hardwareProfile.modelName) • \(hardwareProfile.generation)",
                    subtitle: "DAC: \(hardwareProfile.dacInfo) • \(isPortuguese ? "Máx" : "Max"): \(hardwareProfile.maxSampleRate / 1000) kHz / \(hardwareProfile.maxBitDepth)-bit"
                ) {
                    HStack(spacing: 5) {
                        if hardwareProfile.supportsALAC {
                            codecBadge("ALAC", color: .green)
                        }
                        if hardwareProfile.supportsAAC {
                            codecBadge("AAC", color: .blue)
                        }
                        codecBadge("MP3", color: .orange)
                    }
                }
            }

            // Scope Selection Section
            MonoPodSection(isPortuguese ? "Escopo da Conversão" : "Conversion Scope") {
                VStack(spacing: 0) {
                    scopeOptionRow(
                        scope: .selected,
                        icon: "checkmark.circle",
                        title: isPortuguese
                            ? "Músicas selecionadas (\(modalSelectedTrackIDs.count) selecionadas)"
                            : "Selected songs (\(modalSelectedTrackIDs.count) selected)",
                        disabled: totalTracksCount == 0
                    )

                    if selectedScope == .selected {
                        songChecklistView
                            .padding(.horizontal, 12)
                            .padding(.bottom, 10)
                    }

                    MonoPodRowDivider(inset: 42)

                    scopeOptionRow(
                        scope: .incompatibleOnly,
                        icon: "waveform.badge.exclamationmark",
                        title: isPortuguese
                            ? "Apenas faixas incompatíveis / Hi-Res (\(incompatibleTracksCount) encontradas)"
                            : "Incompatible / Hi-Res tracks only (\(incompatibleTracksCount) found)",
                        disabled: incompatibleTracksCount == 0
                    )

                    MonoPodRowDivider(inset: 42)

                    scopeOptionRow(
                        scope: .all,
                        icon: "music.note.list",
                        title: isPortuguese
                            ? "Todas as músicas da biblioteca (\(totalTracksCount) músicas)"
                            : "All songs in library (\(totalTracksCount) songs)",
                        disabled: totalTracksCount == 0
                    )
                }
            }

            // Target Format Section
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    MonoPodFieldLabel(isPortuguese ? "Formato de Destino" : "Target Format")
                    Spacer()
                    Picker("", selection: $isAutomaticMode) {
                        Text(isPortuguese ? "Automático (Recomendado)" : "Automatic (Recommended)")
                            .tag(true)
                        Text(isPortuguese ? "Manual" : "Manual")
                            .tag(false)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 280)
                }

                if isAutomaticMode {
                    automaticModeCard
                } else {
                    manualProfilesList
                }
            }
        }
    }

    @ViewBuilder
    private var songChecklistView: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                        .font(.system(size: 11))
                    TextField(isPortuguese ? "Filtrar por título ou artista..." : "Filter by title or artist...", text: $trackSearchFilter)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.primary.opacity(0.05))
                .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous))

                Spacer()

                Button(isPortuguese ? "Marcar todas" : "Select all") {
                    modalSelectedTrackIDs = Set(audioTracks.map(\.id))
                }
                .font(.system(size: 11, weight: .medium))
                .buttonStyle(.plain)
                .foregroundStyle(MonoPodTheme.accentColor)

                Text("•").foregroundStyle(.secondary).font(.system(size: 10))

                Button(isPortuguese ? "Desmarcar" : "Deselect") {
                    modalSelectedTrackIDs.removeAll()
                }
                .font(.system(size: 11, weight: .medium))
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }

            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(filteredTracks) { trk in
                        let isChecked = modalSelectedTrackIDs.contains(trk.id)
                        Button {
                            if isChecked {
                                modalSelectedTrackIDs.remove(trk.id)
                            } else {
                                modalSelectedTrackIDs.insert(trk.id)
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                                    .foregroundStyle(isChecked ? MonoPodTheme.accentColor : .secondary)
                                    .font(.system(size: 13))

                                Text(trk.title)
                                    .font(.system(size: 12, weight: isChecked ? .semibold : .regular))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Text("— \(trk.artist)")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)

                                Spacer()

                                Text(trk.fileFormat.uppercased())
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Color.primary.opacity(0.06))
                                    .clipShape(Capsule())
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(isChecked ? MonoPodTheme.accentColor.opacity(0.08) : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.smallRadius, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(4)
            }
            .frame(height: 120)
            .background(Color.primary.opacity(0.03))
            .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous)
                    .strokeBorder(MonoPodTheme.subtleBorder, lineWidth: 0.5)
            )
        }
    }

    @ViewBuilder
    private var automaticModeCard: some View {
        MonoPodSection {
            MonoPodRow(
                systemImage: "sparkles",
                tint: .green,
                title: hardwareProfile.recommendedProfile.name,
                subtitle: isPortuguese
                    ? "Configuração ideal para seu \(hardwareProfile.modelName) (16-bit / \(hardwareProfile.recommendedProfile.sampleRate / 1000) kHz sem engasgos no buffer)."
                    : "Optimal profile for your \(hardwareProfile.modelName) (16-bit / \(hardwareProfile.recommendedProfile.sampleRate / 1000) kHz with zero buffer stutters)."
            ) {
                codecBadge(
                    hardwareProfile.recommendedProfile.codec.isLossless
                        ? (isPortuguese ? "Sem Perdas" : "Lossless")
                        : (isPortuguese ? "Alta Qualidade" : "High Quality"),
                    color: .green
                )
            }
        }
    }

    @ViewBuilder
    private var manualProfilesList: some View {
        MonoPodSection {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(hardwareProfile.supportedProfiles.enumerated()), id: \.element.id) { index, prof in
                        if index > 0 {
                            MonoPodRowDivider(inset: 42)
                        }
                        Button {
                            selectedManualProfile = prof
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: selectedManualProfile.id == prof.id ? "largecircle.fill.circle" : "circle")
                                    .foregroundStyle(selectedManualProfile.id == prof.id ? MonoPodTheme.accentColor : .secondary)
                                    .font(.system(size: 14))

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(prof.name)
                                            .font(.system(size: 12.5, weight: selectedManualProfile.id == prof.id ? .semibold : .medium))
                                            .foregroundStyle(.primary)

                                        if prof.codec.isLossless {
                                            codecBadge(isPortuguese ? "Sem Perdas" : "Lossless", color: .purple)
                                        }
                                    }

                                    Text(prof.localizedSubtitle(isPortuguese: isPortuguese))
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Text("\(prof.sampleRate / 1000) kHz")
                                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.primary.opacity(0.05))
                                    .clipShape(Capsule())
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(selectedManualProfile.id == prof.id ? MonoPodTheme.accentColor.opacity(0.08) : Color.clear)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 165)
        }
    }

    @ViewBuilder
    private func scopeOptionRow(scope: ConvertScope, icon: String, title: String, disabled: Bool) -> some View {
        Button {
            if !disabled {
                selectedScope = scope
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: selectedScope == scope ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(selectedScope == scope && !disabled ? MonoPodTheme.accentColor : Color.secondary.opacity(0.5))
                    .font(.system(size: 14))

                Image(systemName: icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(disabled ? Color.secondary.opacity(0.4) : Color.secondary)
                    .frame(width: 16)

                Text(title)
                    .font(.system(size: 12.5, weight: selectedScope == scope ? .semibold : .regular))
                    .foregroundStyle(disabled ? Color.secondary.opacity(0.5) : Color.primary)

                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(selectedScope == scope && !disabled ? MonoPodTheme.accentColor.opacity(0.06) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    @ViewBuilder
    private func codecBadge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.12))
            .clipShape(Capsule())
    }

    private var targetCount: Int {
        switch selectedScope {
        case .selected:
            return modalSelectedTrackIDs.count
        case .incompatibleOnly:
            return incompatibleTracksCount
        case .all:
            return totalTracksCount
        }
    }
}
