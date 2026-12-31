import SwiftUI
import AppKit

public struct NewSmartPlaylistModalView: View {
    @Bindable var appState: AppState

    @State private var selectedPreset: SmartPlaylistPreset = .recentlyAdded
    @State private var playlistName: String = ""
    @State private var days: Int = 30
    @State private var limit: Int = 50
    @State private var startYear: Int = 1980
    @State private var endYear: Int = 1999

    // Custom rule state
    @State private var customField: SmartRuleField = .genre
    @State private var customOp: SmartRuleOperator = .contains
    @State private var customStringValue: String = "Rock"
    @State private var customIntValue: Int = 1990
    @State private var customSort: SmartPlaylistSort = .title
    @State private var customLimit: Int = 50

    public init(appState: AppState) {
        self.appState = appState
    }

    private var loc: LocalizationManager { appState.loc }
    private var isPortuguese: Bool { loc.language == .portuguese }

    private var allTracks: [iPodTrack] {
        appState.detector.selectedDevice?.library?.tracks ?? []
    }

    private var currentDefinition: SmartPlaylistDefinition {
        let dummyID: UInt32 = 99999
        switch selectedPreset {
        case .recentlyAdded:
            return .recentlyAdded(id: dummyID, days: days, limit: limit > 0 ? limit : nil)
        case .mostPlayed:
            return .mostPlayed(id: dummyID, limit: limit)
        case .fiveStars:
            return .fiveStars(id: dummyID)
        case .eightiesNineties:
            return .eightiesNineties(id: dummyID, startYear: startYear, endYear: endYear)
        case .custom:
            let rule: SmartRule
            switch customField {
            case .title, .artist, .album, .genre:
                rule = SmartRule(field: customField, op: customOp, stringValue: customStringValue)
            case .year, .rating, .playCount, .dateAddedDays:
                rule = SmartRule(field: customField, op: customOp, intValue: customIntValue)
            }
            return SmartPlaylistDefinition(
                id: dummyID,
                preset: .custom,
                matchAllRules: true,
                rules: [rule],
                limit: customLimit > 0 ? customLimit : nil,
                sortBy: customSort
            )
        }
    }

    private var matchingTracksCount: Int {
        currentDefinition.evaluate(against: allTracks).count
    }

    public var body: some View {
        MonoPodSheet(
            title: isPortuguese ? "Nova Playlist Inteligente" : "New Smart Playlist",
            subtitle: isPortuguese
                ? "Crie listas baseadas em regras dinâmicas que o iPod entende e reproduz nativamente."
                : "Create playlists with dynamic rules that the iPod understands and plays natively.",
            systemImage: "sparkles",
            size: .large,
            height: 540,
            scrolls: true
        ) {
            VStack(alignment: .leading, spacing: 20) {
                // Presets Grid
                VStack(alignment: .leading, spacing: 8) {
                    MonoPodFieldLabel(isPortuguese ? "MODELO OU TIPO DE REGRA" : "TEMPLATE OR RULE TYPE")

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(SmartPlaylistPreset.allCases) { preset in
                            presetCard(preset)
                        }
                    }
                }

                Divider().opacity(0.4)

                // Playlist Name
                VStack(alignment: .leading, spacing: 6) {
                    MonoPodFieldLabel(isPortuguese ? "NOME DA PLAYLIST NO IPOD" : "PLAYLIST NAME ON IPOD")
                    TextField(isPortuguese ? "Nome da Playlist" : "Playlist Name", text: $playlistName)
                        .textFieldStyle(.roundedBorder)
                }

                // Preset Specific Controls
                presetControls

                // Live Matching Preview
                HStack(spacing: 10) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 16))
                        .foregroundStyle(Color(nsColor: .systemGreen))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(isPortuguese ? "Músicas Correspondentes Agora" : "Matching Songs Right Now")
                            .font(.system(size: 12, weight: .semibold))
                        Text(isPortuguese
                             ? "\(matchingTracksCount) faixas encontradas na sua biblioteca que atendem a estas regras"
                             : "\(matchingTracksCount) tracks found in your library matching these rules")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text("\(matchingTracksCount)")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color(nsColor: .systemGreen).opacity(0.15))
                        .foregroundStyle(Color(nsColor: .systemGreen))
                        .clipShape(Capsule())
                }
                .padding(12)
                .background(.quaternary.opacity(0.5))
                .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.groupRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: MonoPodTheme.groupRadius, style: .continuous)
                        .strokeBorder(MonoPodTheme.subtleBorder, lineWidth: 0.5)
                )
            }
        } footer: {
            Button(appState.loc.tr(.cancel)) {
                appState.isNewSmartPlaylistModalPresented = false
            }
            .buttonStyle(LiquidGlassButton())
            .keyboardShortcut(.cancelAction)

            Spacer()

            Button(isPortuguese ? "Criar Playlist Inteligente" : "Create Smart Playlist") {
                createPlaylist()
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
            .disabled(playlistName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .keyboardShortcut(.defaultAction)
        }
        .onAppear {
            updateDefaultName()
        }
    }

    @ViewBuilder
    private func presetCard(_ preset: SmartPlaylistPreset) -> some View {
        let isSelected = selectedPreset == preset
        Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                selectedPreset = preset
                updateDefaultName()
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: preset.systemImage)
                    .font(.system(size: 18))
                    .foregroundStyle(isSelected ? Color(nsColor: .systemBlue) : .secondary)
                    .frame(width: 28, height: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text(preset.defaultName(isPortuguese: isPortuguese))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isSelected ? .primary : Color.primary.opacity(0.85))
                        .lineLimit(1)
                    Text(preset.defaultDescription(isPortuguese: isPortuguese))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(Color(nsColor: .systemBlue))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(isSelected ? Color(nsColor: .systemBlue).opacity(0.12) : Color.primary.opacity(0.03))
            .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.groupRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: MonoPodTheme.groupRadius, style: .continuous)
                    .strokeBorder(isSelected ? Color(nsColor: .systemBlue).opacity(0.4) : MonoPodTheme.subtleBorder, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var presetControls: some View {
        switch selectedPreset {
        case .recentlyAdded:
            MonoPodSection(isPortuguese ? "Parâmetros de Adição Recente" : "Recently Added Parameters") {
                MonoPodRow(
                    systemImage: "calendar",
                    tint: .blue,
                    title: isPortuguese ? "Janela de Dias" : "Days Window",
                    subtitle: isPortuguese ? "Músicas importadas nos últimos \(days) dias" : "Tracks imported in the last \(days) days"
                ) {
                    Picker("", selection: $days) {
                        Text(isPortuguese ? "Últimos 7 dias" : "Last 7 days").tag(7)
                        Text(isPortuguese ? "Últimos 14 dias" : "Last 14 days").tag(14)
                        Text(isPortuguese ? "Últimos 30 dias" : "Last 30 days").tag(30)
                        Text(isPortuguese ? "Últimos 60 dias" : "Last 60 days").tag(60)
                        Text(isPortuguese ? "Últimos 90 dias" : "Last 90 days").tag(90)
                        Text(isPortuguese ? "Últimos 180 dias" : "Last 180 days").tag(180)
                        Text(isPortuguese ? "Último 1 ano (365 dias)" : "Last 1 year (365 days)").tag(365)
                    }
                    .pickerStyle(.menu)
                    .frame(width: 170)
                }

                MonoPodRowDivider(inset: 50)

                MonoPodRow(
                    systemImage: "number",
                    tint: .blue,
                    title: isPortuguese ? "Limite Máximo" : "Maximum Limit",
                    subtitle: isPortuguese ? "Limita a lista às músicas mais recentes" : "Limits to most recent tracks"
                ) {
                    Picker("", selection: $limit) {
                        Text("25").tag(25)
                        Text("50").tag(50)
                        Text("100").tag(100)
                        Text("200").tag(200)
                        Text(isPortuguese ? "Sem Limite" : "No Limit").tag(0)
                    }
                    .pickerStyle(.menu)
                    .frame(width: 120)
                }
            }

        case .mostPlayed:
            MonoPodSection(isPortuguese ? "Parâmetros das Mais Tocadas" : "Most Played Parameters") {
                MonoPodRow(
                    systemImage: "flame.fill",
                    tint: .orange,
                    title: isPortuguese ? "Quantidade de Faixas" : "Number of Tracks",
                    subtitle: isPortuguese ? "Ordenadas pelas maiores contagens de reprodução do iPod" : "Ranked by highest iPod play count"
                ) {
                    Picker("", selection: $limit) {
                        Text("Top 25").tag(25)
                        Text("Top 50").tag(50)
                        Text("Top 100").tag(100)
                        Text("Top 200").tag(200)
                    }
                    .pickerStyle(.menu)
                    .frame(width: 120)
                }
            }

        case .fiveStars:
            MonoPodSection(isPortuguese ? "Parâmetros de Favoritas" : "Favorites Parameters") {
                MonoPodRow(
                    systemImage: "star.fill",
                    tint: .yellow,
                    title: isPortuguese ? "Classificação" : "Rating",
                    subtitle: isPortuguese ? "Inclui todas as músicas avaliadas com 5 estrelas (100%)" : "Includes all songs rated with 5 stars (100%)"
                ) {
                    HStack(spacing: 3) {
                        ForEach(0..<5) { _ in
                            Image(systemName: "star.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(Color.yellow)
                        }
                    }
                }
            }

        case .eightiesNineties:
            MonoPodSection(isPortuguese ? "Intervalo de Anos (Flashback)" : "Year Range (Flashback)") {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(isPortuguese ? "Ano Inicial" : "Start Year")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        TextField("1980", value: $startYear, format: .number)
                            .textFieldStyle(.roundedBorder)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(isPortuguese ? "Ano Final" : "End Year")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        TextField("1999", value: $endYear, format: .number)
                            .textFieldStyle(.roundedBorder)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }

        case .custom:
            MonoPodSection(isPortuguese ? "Regra Personalizada" : "Custom Rule") {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Picker(isPortuguese ? "Campo" : "Field", selection: $customField) {
                            ForEach(SmartRuleField.allCases) { field in
                                Text(field.localizedLabel(isPortuguese: isPortuguese)).tag(field)
                            }
                        }
                        .frame(minWidth: 120)

                        Picker(isPortuguese ? "Operador" : "Operator", selection: $customOp) {
                            ForEach(SmartRuleOperator.allCases) { op in
                                Text(op.localizedLabel(isPortuguese: isPortuguese)).tag(op)
                            }
                        }
                        .frame(minWidth: 120)

                        if customField == .genre || customField == .artist || customField == .album || customField == .title {
                            TextField(isPortuguese ? "Valor" : "Value", text: $customStringValue)
                                .textFieldStyle(.roundedBorder)
                        } else {
                            TextField("1990", value: $customIntValue, format: .number)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 80)
                        }
                    }

                    HStack(spacing: 16) {
                        Picker(isPortuguese ? "Ordenar por" : "Sort by", selection: $customSort) {
                            ForEach(SmartPlaylistSort.allCases) { sort in
                                Text(sort.localizedLabel(isPortuguese: isPortuguese)).tag(sort)
                            }
                        }
                        .frame(minWidth: 160)

                        Picker(isPortuguese ? "Limite" : "Limit", selection: $customLimit) {
                            Text("25").tag(25)
                            Text("50").tag(50)
                            Text("100").tag(100)
                            Text(isPortuguese ? "Sem Limite" : "No Limit").tag(0)
                        }
                        .frame(minWidth: 100)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
        }
    }

    private func updateDefaultName() {
        playlistName = selectedPreset.defaultName(isPortuguese: isPortuguese)
    }

    private func createPlaylist() {
        appState.createSmartPlaylist(
            preset: selectedPreset,
            name: playlistName,
            days: days,
            limit: limit,
            startYear: startYear,
            endYear: endYear,
            customDefinition: selectedPreset == .custom ? currentDefinition : nil
        )
    }
}
