import SwiftUI

public struct SettingsView: View {
    @Bindable var appState: AppState
    @State private var hasBackupOnDevice: Bool = false
    @State private var loudnessMode: LoudnessAnalyzer.NormalizationMode = .albumGain

    private static let cachedDarkIcon: NSImage? = {
        Bundle.main.url(forResource: "logo", withExtension: "png").flatMap { NSImage(contentsOf: $0) }
            ?? NSImage(named: NSImage.Name("logo"))
            ?? NSImage(contentsOf: Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/logo.png"))
    }()

    private static let cachedLightIcon: NSImage? = {
        Bundle.main.url(forResource: "logo-light", withExtension: "png").flatMap { NSImage(contentsOf: $0) }
            ?? NSImage(named: NSImage.Name("logo-light"))
            ?? NSImage(contentsOf: Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/logo-light.png"))
    }()

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                switch appState.selectedSettingsTab {
                case .general:
                    generalTabContent
                case .hardware:
                    hardwareTabContent
                case .maintenance:
                    maintenanceTabContent
                }
            }
            .padding(32)
            .frame(maxWidth: 780)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .task(id: appState.detector.selectedDevice?.mountPath) {
            guard let mount = appState.detector.selectedDevice?.mountPath else {
                hasBackupOnDevice = false
                return
            }
            let backupURL = mount.appendingPathComponent("iPod_Control/iTunes/iTunesDB.bak")
            hasBackupOnDevice = await Task.detached(priority: .utility) {
                FileManager.default.fileExists(atPath: backupURL.path)
            }.value
        }
    }

    // MARK: - General Tab

    @ViewBuilder
    private var generalTabContent: some View {
        settingsSection(title: appState.loc.english("Language & Region", portuguese: "Idioma & Localização")) {
            settingsRow(
                icon: "globe",
                iconColor: .blue,
                title: appState.loc.tr(.languageLabel),
                subtitle: appState.loc.english("Display language for interface text", portuguese: "Idioma de exibição dos textos da interface")
            ) {
                Picker("", selection: Binding(
                    get: { appState.loc.language },
                    set: { appState.loc.language = $0 }
                )) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName).tag(lang)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 150)
            }
        }

        settingsSection(title: appState.loc.english("Appearance & Icon", portuguese: "Aparência & Ícone")) {
            settingsRow(
                icon: "dock.rectangle",
                iconColor: .purple,
                title: appState.loc.english("Dock Icon Style", portuguese: "Estilo do Ícone no Dock"),
                subtitle: appState.loc.english("Switches automatically with macOS or locks preference", portuguese: "Alterna automaticamente com o macOS ou fixa na variante preferida")
            ) {
                Picker("", selection: Binding(
                    get: { AppDelegate.shared?.iconPreference ?? .automatic },
                    set: { AppDelegate.shared?.iconPreference = $0 }
                )) {
                    ForEach(AppIconPreference.allCases) { pref in
                        Text(pref.displayName(loc: appState.loc)).tag(pref)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 190)
            }

            rowDivider(inset: 54)

            HStack(spacing: 20) {
                iconChoiceCard(
                    pref: .automatic,
                    title: appState.loc.english("Automatic", portuguese: "Automático"),
                    subtitle: appState.loc.english("macOS System", portuguese: "Sistema macOS"),
                    imageName: nil
                )

                iconChoiceCard(
                    pref: .dark,
                    title: "Space Black",
                    subtitle: appState.loc.english("Dark Mode", portuguese: "Modo Escuro"),
                    imageName: "logo.png"
                )

                iconChoiceCard(
                    pref: .light,
                    title: "Classic Silver",
                    subtitle: appState.loc.english("Light Mode", portuguese: "Modo Claro"),
                    imageName: "logo-light.png"
                )

                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            rowDivider(inset: 54)

            settingsRow(
                icon: "menubar.rectangle",
                iconColor: .indigo,
                title: appState.loc.english("Show iPod Icon in Menu Bar", portuguese: "Mostrar Ícone do iPod na Barra de Menus"),
                subtitle: appState.loc.english(
                    "Displays quick iPod status, playback controls, and eject button in the macOS menu bar",
                    portuguese: "Exibe status rápido do iPod, controles de reprodução e botão de ejetar na barra de menus do macOS"
                )
            ) {
                Toggle("", isOn: $appState.showMenuBarIcon)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
        }

        settingsSection(title: appState.loc.english("High-Resolution Album Artwork", portuguese: "Capas de Álbuns em Alta Resolução (HD)")) {
            settingsRow(
                icon: "sparkles.rectangle.stack.fill",
                iconColor: .pink,
                title: appState.loc.tr(.autoFetchArtworkOnImportTitle),
                subtitle: appState.loc.tr(.autoFetchArtworkOnImportSubtitle)
            ) {
                Toggle("", isOn: $appState.autoFetchArtworkOnImport)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }

            rowDivider(inset: 54)

            settingsRow(
                icon: "magnifyingglass.circle.fill",
                iconColor: .purple,
                title: appState.loc.tr(.searchArtworkHD),
                subtitle: appState.loc.english(
                    "Searches Apple Music & MusicBrainz for library tracks missing artwork",
                    portuguese: "Busca capas no Apple Music e MusicBrainz para faixas da biblioteca sem imagem"
                )
            ) {
                Button {
                    appState.openArtworkSearchModal(scope: .missingOnly)
                } label: {
                    Text(appState.loc.english("Scan Library...", portuguese: "Verificar Biblioteca..."))
                }
                .buttonStyle(MonoPodToolbarButtonStyle())
                .controlSize(.regular)
                .disabled(appState.detector.selectedDevice == nil)
            }
        }

        settingsSection(title: appState.loc.tr(.appInfoSection)) {
            settingsRow(
                icon: "info.circle.fill",
                iconColor: .gray,
                title: "MonoPod",
                subtitle: appState.loc.english("Native iPod Manager for macOS", portuguese: "Gerenciador nativo de iPod para macOS")
            ) {
                Text("v\(MonoPodVersion.appVersion)")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.primary.opacity(0.06))
                    .clipShape(Capsule())
            }

            rowDivider(inset: 54)

            settingsRow(
                icon: "cpu",
                iconColor: .gray,
                title: appState.loc.english("Architecture", portuguese: "Arquitetura"),
                subtitle: "Apple Silicon & Swift 6 Native"
            ) {
                Text("arm64")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            rowDivider(inset: 54)

            settingsRow(
                icon: "doc.plaintext",
                iconColor: .gray,
                title: appState.loc.english("License", portuguese: "Licença"),
                subtitle: "Open Source"
            ) {
                Text("MIT License")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Hardware Tab

    @ViewBuilder
    private var hardwareTabContent: some View {
        if let device = appState.detector.selectedDevice {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 16) {
                    iPodDeviceIllustrationView(size: .large, modelName: device.modelName)
                        .padding(.trailing, 4)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(device.name)
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                        Text(device.modelName)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 4) {
                        Text(device.formattedTotalSpace)
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                        Text("\(device.formattedFreeSpace) \(appState.loc.english("free", portuguese: "livres"))")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }

                DeviceStorageBar(device: device)
                    .padding(.top, 4)
            }
            .padding(18)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.containerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: MonoPodTheme.containerRadius, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )

            settingsSection(title: appState.loc.tr(.deviceInfoSection)) {
                specItem(label: appState.loc.tr(.hardwareModel), value: device.modelName)

                if !device.modelNumber.isEmpty {
                    rowDivider(inset: 14)
                    specItem(label: appState.loc.tr(.modelIdentifier), value: device.modelNumber, isMono: true)
                }

                rowDivider(inset: 14)
                specItem(label: appState.loc.tr(.deviceGeneration), value: device.generation)

                rowDivider(inset: 14)
                specItem(label: appState.loc.tr(.totalCapacity), value: device.formattedTotalSpace)

                rowDivider(inset: 14)
                specItem(label: appState.loc.tr(.availableSpace), value: device.formattedFreeSpace)

                rowDivider(inset: 14)
                specItem(label: appState.loc.tr(.usedSpace), value: "\(device.formattedUsedSpace) (\(Int(device.usagePercentage * 100))%)")

                rowDivider(inset: 14)
                specItem(label: appState.loc.tr(.filesystemFormat), value: device.filesystemFormat)

                if !device.serialNumber.isEmpty {
                    rowDivider(inset: 14)
                    specItem(label: appState.loc.tr(.serialNumber), value: device.serialNumber, isMono: true)
                }

                if !device.firewireGUIDString.isEmpty {
                    rowDivider(inset: 14)
                    specItem(label: appState.loc.tr(.firewireGUID), value: "0x" + device.firewireGUIDString, isMono: true)
                }

                if !device.buildID.isEmpty {
                    rowDivider(inset: 14)
                    specItem(label: appState.loc.tr(.firmwareBuild), value: device.buildID, isMono: true)
                }

                if let tracks = device.library?.tracks {
                    rowDivider(inset: 14)
                    specItem(label: appState.loc.tr(.songsInLibrary), value: "\(tracks.count)")
                }
            }

            settingsSection(title: appState.loc.tr(.diskHealthInspectorTitle)) {
                let isPT = appState.loc.language == .portuguese
                let report = appState.diskDiagnosticReport
                let isVerified = report?.smartAttributes.isVerified == true
                let healthColor = report?.healthStatus.color ?? .secondary
                let titleText = report?.healthStatus.localizedTitle(isPortuguese: isPT)
                    ?? (isPT ? "Saúde do Disco (S.M.A.R.T.)" : "Disk Health (S.M.A.R.T.)")
                let subtitleText: String = {
                    if let report {
                        if isVerified {
                            let reallocLabel = isPT ? "Realocados" : "Reallocs"
                            let pendingLabel = isPT ? "Pendentes" : "Pending"
                            return "\(report.storageTechnology.displayName(isPortuguese: isPT)) • \(report.smartAttributes.reallocatedSectors) \(reallocLabel) • \(report.smartAttributes.pendingSectors) \(pendingLabel)"
                        } else if let scan = report.surfaceScanResult {
                            return "\(report.storageTechnology.displayName(isPortuguese: isPT)) • \(scan.passed ? (isPT ? "Varredura 100% OK" : "Surface Scan 100% OK") : (isPT ? "\(scan.badBlocksCount) Blocos Falhos" : "\(scan.badBlocksCount) Bad Blocks"))"
                        } else {
                            return "\(report.storageTechnology.displayName(isPortuguese: isPT)) • \(isPT ? "Diagnóstico Pendente (Aguardando Verificação)" : "Diagnosis Pending (Awaiting Verification)")"
                        }
                    }
                    return appState.loc.tr(.diskHealthInspectorSubtitle)
                }()

                settingsRow(
                    icon: "heart.text.square.fill",
                    iconColor: healthColor,
                    title: titleText,
                    subtitle: subtitleText
                ) {
                    Button {
                        appState.openDiskHealthInspectorModal()
                    } label: {
                        Text(isPT ? "Inspecionar Disco..." : "Inspect Drive...")
                    }
                    .buttonStyle(MonoPodToolbarButtonStyle())
                    .controlSize(.regular)
                }
            }
        } else {
            VStack(spacing: 16) {
                Spacer()
                Image(systemName: "ipod")
                    .font(.system(size: 48))
                    .foregroundStyle(.secondary.opacity(0.4))
                Text(appState.loc.tr(.noDeviceConnected))
                    .font(.system(size: 16, weight: .semibold))
                Text(appState.loc.tr(.connectIPodPrompt))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity, minHeight: 240)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.containerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: MonoPodTheme.containerRadius, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
    }

    // MARK: - Maintenance Tab

    @ViewBuilder
    private var maintenanceTabContent: some View {
        settingsSection(title: appState.loc.english("Backup & Recovery", portuguese: "Backup e Recuperação")) {
            settingsRow(
                icon: "arrow.down.doc.fill",
                iconColor: .blue,
                title: appState.loc.english("Export Library Backup", portuguese: "Exportar Backup da Biblioteca"),
                subtitle: appState.loc.english("Saves an iTunesDB.bak backup file to your Mac", portuguese: "Salva um arquivo de backup iTunesDB.bak no seu Mac")
            ) {
                Button {
                    appState.exportDatabaseBackupToMac()
                } label: {
                    Text(appState.loc.english("Export...", portuguese: "Exportar..."))
                }
                .buttonStyle(MonoPodToolbarButtonStyle())
                .controlSize(.regular)
                .disabled(appState.detector.selectedDevice == nil)
            }

            rowDivider(inset: 54)

            settingsRow(
                icon: "arrow.up.doc.fill",
                iconColor: .purple,
                title: appState.loc.english("Restore Backup from Mac File", portuguese: "Restaurar Backup do Mac"),
                subtitle: appState.loc.english("Restores iPod database from any backup file on Mac", portuguese: "Restaura o banco de dados a partir de qualquer arquivo no Mac")
            ) {
                Button {
                    appState.restoreDatabaseBackupFromMacFile()
                } label: {
                    Text(appState.loc.english("Choose File...", portuguese: "Escolher Arquivo..."))
                }
                .buttonStyle(MonoPodToolbarButtonStyle())
                .controlSize(.regular)
                .disabled(appState.detector.selectedDevice == nil || appState.isSyncing)
            }

            rowDivider(inset: 54)

            settingsRow(
                icon: "arrow.counterclockwise",
                iconColor: .orange,
                title: appState.loc.english("Restore Device Backup", portuguese: "Restaurar Backup do iPod"),
                subtitle: hasBackupOnDevice
                    ? appState.loc.english("Authentic backup available on device (iTunesDB.bak)", portuguese: "Backup autêntico disponível no iPod (iTunesDB.bak)")
                    : appState.loc.english("No backup found on device disk", portuguese: "Nenhum backup encontrado no disco do dispositivo")
            ) {
                HStack(spacing: 8) {
                    if hasBackupOnDevice {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color.green)
                                .frame(width: 6, height: 6)
                            Text(appState.loc.english("Available", portuguese: "Disponível"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Button {
                        appState.isConfirmRestorePresented = true
                    } label: {
                        Text(appState.loc.english("Restore...", portuguese: "Restaurar..."))
                    }
                    .buttonStyle(MonoPodToolbarButtonStyle())
                    .controlSize(.regular)
                    .disabled(appState.detector.selectedDevice == nil || !hasBackupOnDevice || appState.isSyncing)
                }
            }
        }

        settingsSection(title: appState.loc.english("Storage & Local Cache", portuguese: "Armazenamento & Cache Local")) {
            settingsRow(
                icon: "photo.stack.fill",
                iconColor: .teal,
                title: appState.loc.english("Album Artwork Cache", portuguese: "Cache de Capas de Álbuns"),
                subtitle: appState.loc.english(
                    "Thumbnails stored in ~/Library/Caches to accelerate loading",
                    portuguese: "Miniaturas armazenadas em ~/Library/Caches para aceleração do carregamento"
                )
            ) {
                HStack(spacing: 8) {
                    if appState.isArtworkCacheClearedNotice {
                        Text(appState.loc.english("Cleared", portuguese: "Limpo com sucesso"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.green)
                    }

                    Button {
                        appState.artworkCache.clearCache()
                        withAnimation {
                            appState.isArtworkCacheClearedNotice = true
                        }
                    } label: {
                        Text(appState.loc.english("Clear Cache...", portuguese: "Limpar Cache..."))
                    }
                    .buttonStyle(MonoPodToolbarButtonStyle())
                    .controlSize(.regular)
                }
            }

            rowDivider(inset: 54)

            settingsRow(
                icon: "sparkles.rectangle.stack.fill",
                iconColor: .pink,
                title: appState.loc.english("Automatic HD Artwork Finder", portuguese: "Buscador Automático de Capas HD"),
                subtitle: appState.loc.english(
                    "Finds missing covers in high resolution on Apple Music and MusicBrainz and links to tracks",
                    portuguese: "Busca capas ausentes em alta resolução no Apple Music e MusicBrainz e vincula às faixas"
                )
            ) {
                Button {
                    appState.openArtworkSearchModal(scope: .missingOnly)
                } label: {
                    Text(appState.loc.english("Find Covers...", portuguese: "Buscar Capas..."))
                }
                .buttonStyle(MonoPodToolbarButtonStyle())
                .controlSize(.regular)
                .disabled(appState.detector.selectedDevice == nil || appState.isSyncing)
            }

            rowDivider(inset: 54)

            settingsRow(
                icon: "doc.on.doc.fill",
                iconColor: .orange,
                title: appState.loc.english("Duplicate Tracks Cleaner", portuguese: "Detector de Músicas Duplicadas"),
                subtitle: appState.loc.english(
                    "Scans for matching titles, approximate durations, and identical files in /iPod_Control/Music/ to free space",
                    portuguese: "Escaneia faixas com mesmo título e duração aproximada ou arquivos idênticos em /iPod_Control/Music/ para liberar espaço"
                )
            ) {
                Button {
                    appState.openDuplicateCleanerModal()
                } label: {
                    Text(appState.loc.english("Scan Duplicates...", portuguese: "Escanear Duplicadas..."))
                }
                .buttonStyle(MonoPodToolbarButtonStyle())
                .controlSize(.regular)
                .disabled(appState.detector.selectedDevice == nil || appState.isSyncing)
            }

            rowDivider(inset: 54)

            settingsRow(
                icon: "speaker.wave.3.fill",
                iconColor: .green,
                title: appState.loc.english("Recalibrate Library Volume & Sound Check", portuguese: "Recalibrar Volume & Sound Check"),
                subtitle: appState.loc.english(
                    "Resets volume adjustment to 0% and recalculates Apple Sound Check (-16 LUFS) by Track or Album Gain without re-encoding",
                    portuguese: "Restaura o ajuste de volume para 0% e recalcula o Apple Sound Check (-16 LUFS) por Faixa ou Álbum sem re-converter"
                )
            ) {
                HStack(spacing: 8) {
                    Picker("", selection: $loudnessMode) {
                        Text(appState.loc.english("Album Gain", portuguese: "Por Álbum")).tag(LoudnessAnalyzer.NormalizationMode.albumGain)
                        Text(appState.loc.english("Track Gain", portuguese: "Por Faixa")).tag(LoudnessAnalyzer.NormalizationMode.trackGain)
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .frame(width: 112)

                    Button {
                        appState.recalibrateLibraryVolume(mode: loudnessMode)
                    } label: {
                        Text(appState.loc.english("Recalibrate...", portuguese: "Recalibrar..."))
                    }
                    .buttonStyle(MonoPodToolbarButtonStyle())
                    .controlSize(.regular)
                    .disabled(appState.detector.selectedDevice == nil || appState.isSyncing || appState.isConvertingAudio)
                }
            }

            rowDivider(inset: 54)

            settingsRow(
                icon: "externaldrive.badge.questionmark",
                iconColor: .cyan,
                title: appState.loc.english("Orphaned Files Scanner & Recovery", portuguese: "Recuperador de Arquivos Órfãos"),
                subtitle: appState.loc.english(
                    "Finds audio/video files on the iPod disk that are missing from iTunesDB to recover or delete them",
                    portuguese: "Encontra arquivos de áudio/vídeo no disco do iPod ausentes do iTunesDB para recuperar ou remover"
                )
            ) {
                Button {
                    appState.openOrphanedFilesModal()
                } label: {
                    Text(appState.loc.english("Scan Orphaned...", portuguese: "Escanear Órfãos..."))
                }
                .buttonStyle(MonoPodToolbarButtonStyle())
                .controlSize(.regular)
                .disabled(appState.detector.selectedDevice == nil || appState.isSyncing)
            }
        }

        settingsSection(title: appState.loc.english("Diagnostics & Logs", portuguese: "Diagnóstico & Logs")) {
            settingsRow(
                icon: "heart.text.square.fill",
                iconColor: .pink,
                title: appState.loc.tr(.diskHealthInspectorTitle),
                subtitle: appState.loc.tr(.diskHealthInspectorSubtitle)
            ) {
                Button {
                    appState.openDiskHealthInspectorModal()
                } label: {
                    Text(appState.loc.english("Inspect Drive...", portuguese: "Inspecionar Disco..."))
                }
                .buttonStyle(MonoPodToolbarButtonStyle())
                .controlSize(.regular)
                .disabled(appState.detector.selectedDevice == nil)
            }

            rowDivider(inset: 54)

            settingsRow(
                icon: "terminal.fill",
                iconColor: .gray,
                title: appState.loc.english("Debug & Runtime Logs", portuguese: "Logs de Execução (Debug)"),
                subtitle: appState.loc.english(
                    "Saved to ~/Library/Logs/MonoPod/monopod.log for error analysis and troubleshooting",
                    portuguese: "Salvos em ~/Library/Logs/MonoPod/monopod.log para análise de erros e suporte"
                )
            ) {
                Button {
                    LoggerService.shared.openLogsFolder()
                } label: {
                    Text(appState.loc.english("Open Logs Folder...", portuguese: "Abrir Pasta de Logs..."))
                }
                .buttonStyle(MonoPodToolbarButtonStyle())
                .controlSize(.regular)
            }
        }
    }

    // MARK: - Reusable Apple Settings Helpers

    @ViewBuilder
    private func settingsSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        MonoPodSection(title) {
            content()
        }
    }

    @ViewBuilder
    private func settingsRow<ActionContent: View>(
        icon: String,
        iconColor: Color,
        title: String,
        subtitle: String? = nil,
        @ViewBuilder trailing: () -> ActionContent
    ) -> some View {
        MonoPodRow(systemImage: icon, tint: iconColor, title: title, subtitle: subtitle, trailing: trailing)
    }

    @ViewBuilder
    private func rowDivider(inset: CGFloat = 0) -> some View {
        MonoPodRowDivider(inset: inset)
    }

    @ViewBuilder
    private func specItem(label: String, value: String, isMono: Bool = false) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.primary)
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: isMono ? .regular : .medium, design: isMono ? .monospaced : .default))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private func iconChoiceCard(pref: AppIconPreference, title: String, subtitle: String, imageName: String?) -> some View {
        let currentPref = AppDelegate.shared?.iconPreference ?? .automatic
        let isSelected = currentPref == pref

        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                AppDelegate.shared?.iconPreference = pref
            }
        } label: {
            VStack(spacing: 8) {
                ZStack(alignment: .bottomTrailing) {
                    Group {
                        if let imageName {
                            let img: NSImage? = imageName.contains("light") ? Self.cachedLightIcon : Self.cachedDarkIcon
                            if let img {
                                Image(nsImage: img)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                            } else {
                                RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
                                    .fill(Color.secondary.opacity(0.15))
                            }
                        } else {
                            if let darkImg = Self.cachedDarkIcon, let lightImg = Self.cachedLightIcon {
                                GeometryReader { g in
                                    HStack(spacing: 0) {
                                        Image(nsImage: darkImg)
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                            .frame(width: g.size.width / 2, height: g.size.height, alignment: .leading)
                                            .clipped()
                                        Image(nsImage: lightImg)
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                            .frame(width: g.size.width / 2, height: g.size.height, alignment: .trailing)
                                            .clipped()
                                    }
                                }
                            } else {
                                Image(systemName: "circle.righthalf.filled")
                                    .font(.system(size: 28))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .frame(width: 58, height: 58)
                    .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
                            .stroke(
                                isSelected ? MonoPodTheme.accentColor : Color.primary.opacity(0.12),
                                lineWidth: isSelected ? 2.5 : 1
                            )
                    )
                    .shadow(
                        color: isSelected ? MonoPodTheme.accentColor.opacity(0.3) : Color.black.opacity(0.08),
                        radius: isSelected ? 6 : 4,
                        x: 0,
                        y: 2
                    )

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(MonoPodTheme.accentColor)
                            .background(Circle().fill(Color(nsColor: .windowBackgroundColor)))
                            .offset(x: 3, y: 3)
                    }
                }

                VStack(spacing: 2) {
                    Text(title)
                        .font(.system(size: 12, weight: isSelected ? .bold : .medium, design: .rounded))
                        .foregroundStyle(isSelected ? .primary : .secondary)

                    Text(subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary.opacity(0.8))
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 10)
            .background(
                RoundedRectangle(cornerRadius: MonoPodTheme.containerRadius, style: .continuous)
                    .fill(isSelected ? MonoPodTheme.accentColor.opacity(0.08) : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }


}
