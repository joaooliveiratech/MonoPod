import SwiftUI

/// Modal sheet for inspecting iPod disk S.M.A.R.T. metrics, health status, and verifying flash/mechanical integrity.
public struct DiskHealthInspectorModalView: View {
    @Bindable var appState: AppState

    @State private var isShowingDiagnosticGuide: Bool = false
    @State private var isShowingManualInputSheet: Bool = false

    // Manual input fields
    @State private var inputReallocs: String = "0"
    @State private var inputPending: String = "0"
    @State private var inputHours: String = "0"
    @State private var inputRetracts: String = "0"
    @State private var inputStartStops: String = "0"
    @State private var inputTempCurrent: String = "30"
    @State private var inputTempMin: String = "20"
    @State private var inputTempMax: String = "45"

    public init(appState: AppState) {
        self.appState = appState
    }

    private var isPortuguese: Bool {
        appState.loc.language == .portuguese
    }

    public var body: some View {
        MonoPodSheet(
            title: appState.loc.tr(.diskHealthInspectorTitle),
            subtitle: appState.loc.tr(.diskHealthInspectorSubtitle),
            systemImage: "heart.text.square.fill",
            tint: appState.diskDiagnosticReport?.healthStatus.color ?? MonoPodTheme.accentColor,
            size: .extraLarge,
            height: 580,
            scrolls: true
        ) {
            contentView
        } footer: {
            footerView
        }
        .sheet(isPresented: $isShowingManualInputSheet) {
            manualInputSheetView
        }
        .onAppear {
            if let report = appState.diskDiagnosticReport, report.smartAttributes.isVerified {
                populateInputFields(from: report.smartAttributes)
            }
        }
    }

    // MARK: - Main Content

    @ViewBuilder
    private var contentView: some View {
        VStack(spacing: 16) {
            if appState.isAnalyzingDiskHealth && appState.diskDiagnosticReport == nil {
                loadingView
            } else if let report = appState.diskDiagnosticReport {
                heroStatusCard(report: report)
                kernelIOSection(report: report)
                surfaceScanSection(report: report)
                smartAttributesSection(report: report)
                recommendationsCard(report: report)
                if isShowingDiagnosticGuide {
                    diagnosticGuideCard
                }
            } else {
                noDataView
            }
        }
    }

    // MARK: - Loading View

    private var loadingView: some View {
        VStack(spacing: 16) {
            Spacer()
            ProgressView()
                .scaleEffect(1.3)
                .padding(.bottom, 8)
            Text(isPortuguese ? "Lendo atributos de disco e S.M.A.R.T. do iPod..." : "Reading iPod disk attributes and S.M.A.R.T. data...")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.primary)
            Text(isPortuguese ? "Consultando subsistema I/O e registros de diagnóstico..." : "Querying I/O subsystem and diagnostic logs...")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(minHeight: 280)
    }

    // MARK: - No Data View

    private var noDataView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "externaldrive.badge.questionmark")
                .font(.system(size: 48))
                .foregroundStyle(.secondary.opacity(0.5))
            Text(isPortuguese ? "Nenhum relatório de diagnóstico disponível" : "No diagnostic report available")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
            Button {
                appState.refreshDiskHealth()
            } label: {
                Text(isPortuguese ? "Analisar Disco Agora" : "Analyze Drive Now")
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
            Spacer()
        }
        .frame(minHeight: 280)
    }

    // MARK: - Hero Status Card

    @ViewBuilder
    private func heroStatusCard(report: DiskDiagnosticReport) -> some View {
        VStack(spacing: 14) {
            HStack(alignment: .center, spacing: 18) {
                ZStack {
                    Circle()
                        .fill(report.healthStatus.color.opacity(0.14))
                        .frame(width: 58, height: 58)

                    Image(systemName: report.healthStatus.systemIcon)
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(report.healthStatus.color)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(report.healthStatus.localizedTitle(isPortuguese: isPortuguese))
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)

                        Text(report.storageTechnology.displayName(isPortuguese: isPortuguese))
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.primary.opacity(0.08))
                            .clipShape(Capsule())
                    }

                    Text(report.storageTechnology.descriptionText(isPortuguese: isPortuguese))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text(ByteCountFormatter.string(fromByteCount: report.totalBytes, countStyle: .file))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Text(isPortuguese
                        ? "\(ByteCountFormatter.string(fromByteCount: report.freeBytes, countStyle: .file)) livres"
                        : "\(ByteCountFormatter.string(fromByteCount: report.freeBytes, countStyle: .file)) free")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)

                    if !report.bsdName.isEmpty {
                        Text("/dev/\(report.bsdName)")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary.opacity(0.8))
                    }
                }
            }

            Divider()

            HStack {
                let sourceLabel = report.smartAttributes.isVerified
                    ? report.smartAttributes.source.localizedLabel(isPortuguese: isPortuguese)
                    : (isPortuguese ? "Subsistema macOS (I/O Kernel Ativo)" : "macOS Storage Subsystem (Kernel I/O Active)")

                Label(sourceLabel, systemImage: report.smartAttributes.isVerified ? "info.circle" : "checkmark.shield")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                Spacer()

                Text(report.smartAttributes.timestamp, style: .date)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Text(report.smartAttributes.timestamp, style: .time)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
                .stroke(report.healthStatus.color.opacity(0.25), lineWidth: 1.5)
        )
    }

    // MARK: - Kernel I/O & Bus Diagnostics Section

    @ViewBuilder
    private func kernelIOSection(report: DiskDiagnosticReport) -> some View {
        if let io = report.ioStorageStatistics {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(isPortuguese ? "Diagnóstico de Barramento & Kernel I/O (macOS)" : "Bus Diagnostics & Kernel I/O (macOS)")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                        Text(isPortuguese
                            ? "Estatísticas em tempo real reportadas pelo driver IOBlockStorageDriver via IOKit."
                            : "Real-time statistics reported by IOBlockStorageDriver via IOKit.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Label(
                        io.isFaultFree
                            ? (isPortuguese ? "Barramento Estável (0 Erros)" : "Bus Stable (0 Errors)")
                            : (isPortuguese ? "Falhas Detectadas no Barramento" : "Bus Faults Detected"),
                        systemImage: io.isFaultFree ? "checkmark.shield.fill" : "exclamationmark.triangle.fill"
                    )
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(io.isFaultFree ? .green : .orange)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background((io.isFaultFree ? Color.green : Color.orange).opacity(0.12))
                    .clipShape(Capsule())
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    kernelMetricCard(
                        title: isPortuguese ? "Erros Leitura" : "Read Errors",
                        value: "\(io.readErrors)",
                        subtitle: io.readErrors == 0 ? (isPortuguese ? "0 falhas" : "0 faults") : (isPortuguese ? "Falha no disco" : "Disk fault"),
                        icon: "checkmark.shield.fill",
                        color: io.readErrors == 0 ? .green : .red
                    )

                    kernelMetricCard(
                        title: isPortuguese ? "Erros Gravação" : "Write Errors",
                        value: "\(io.writeErrors)",
                        subtitle: io.writeErrors == 0 ? (isPortuguese ? "0 falhas" : "0 faults") : (isPortuguese ? "Falha na escrita" : "Write fault"),
                        icon: "checkmark.shield.fill",
                        color: io.writeErrors == 0 ? .green : .red
                    )

                    kernelMetricCard(
                        title: isPortuguese ? "Retentativas" : "Retries",
                        value: "\(io.readRetries)",
                        subtitle: io.readRetries == 0 ? (isPortuguese ? "0 retentativas" : "0 retries") : (isPortuguese ? "Cabo/Conector" : "Cable/Port"),
                        icon: "arrow.triangle.2.circlepath.circle.fill",
                        color: io.readRetries == 0 ? .green : .orange
                    )

                    kernelMetricCard(
                        title: isPortuguese ? "Operações I/O" : "I/O Operations",
                        value: "\(io.readOps + io.writeOps)",
                        subtitle: isPortuguese ? "\(io.formattedBytesRead) lidos" : "\(io.formattedBytesRead) read",
                        icon: "bolt.horizontal.circle.fill",
                        color: .blue
                    )
                }
            }
            .padding(16)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
    }

    @ViewBuilder
    private func kernelMetricCard(
        title: String,
        value: String,
        subtitle: String,
        icon: String,
        color: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundStyle(color)
            }
            Text(value)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
            Text(subtitle)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(10)
        .background(Color.primary.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous))
    }

    // MARK: - Surface Scan Section

    @ViewBuilder
    private func surfaceScanSection(report: DiskDiagnosticReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(appState.loc.tr(.surfaceScanTitle))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                    Text(isPortuguese
                        ? "Benchmark de leitura não-destrutivo medindo velocidade e integridade de blocos."
                        : "Non-destructive read benchmark measuring speed and block integrity.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if appState.isSurfaceScanning {
                    Button {
                        appState.cancelDiskSurfaceScan()
                    } label: {
                        Text(appState.loc.tr(.stopSurfaceScan))
                    }
                    .buttonStyle(LiquidGlassButton(isDestructive: true))
                    .controlSize(.small)
                } else {
                    Button {
                        appState.startDiskSurfaceScan()
                    } label: {
                        Label(
                            report.surfaceScanResult != nil
                                ? (isPortuguese ? "Refazer Teste" : "Re-run Test")
                                : appState.loc.tr(.startSurfaceScan),
                            systemImage: report.surfaceScanResult != nil ? "arrow.clockwise" : "play.fill"
                        )
                    }
                    .buttonStyle(LiquidGlassButton(isProminent: true))
                    .controlSize(.small)
                }
            }

            if appState.isSurfaceScanning {
                VStack(spacing: 6) {
                    ProgressView(value: appState.surfaceScanProgress)
                        .progressViewStyle(.linear)
                        .tint(MonoPodTheme.accentColor)

                    HStack {
                        Text(appState.surfaceScanStatusText)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(appState.surfaceScanProgress, format: .percent.precision(.fractionLength(0)))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            } else if let scan = report.surfaceScanResult {
                HStack(spacing: 20) {
                    HStack(spacing: 6) {
                        Image(systemName: scan.passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(scan.passed ? .green : .red)
                        Text(scan.passed
                            ? (isPortuguese ? "100% Blocos Saudáveis (\(scan.totalBlocksTested)/\(scan.totalBlocksTested))" : "100% Blocks Passed (\(scan.totalBlocksTested)/\(scan.totalBlocksTested))")
                            : (isPortuguese ? "\(scan.badBlocksCount) Blocos com Falha" : "\(scan.badBlocksCount) Bad Blocks"))
                            .font(.system(size: 12, weight: .semibold))
                    }

                    HStack(spacing: 4) {
                        Text(isPortuguese ? "Velocidade Medida:" : "Measured Speed:")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        Text(String(format: "%.1f MB/s", scan.readSpeedMBps))
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                    }

                    HStack(spacing: 4) {
                        Text(isPortuguese ? "Latência Média:" : "Avg Latency:")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        Text(String(format: "%.1f ms", scan.averageLatencyMs))
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                    }

                    Spacer()
                }
                .padding(10)
                .background(Color.primary.opacity(0.04))
                .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous))
            }
        }
        .padding(16)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    // MARK: - S.M.A.R.T. Attributes Section

    @ViewBuilder
    private func smartAttributesSection(report: DiskDiagnosticReport) -> some View {
        let smart = report.smartAttributes
        let isVerified = smart.isVerified

        VStack(alignment: .leading, spacing: 12) {
            // Header Banner
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: isVerified ? "checkmark.seal.fill" : "info.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(isVerified ? .green : MonoPodTheme.accentColor)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 3) {
                    Text(isPortuguese
                        ? "Atributos S.M.A.R.T. de Hardware (Chip Interno do iPod)"
                        : "Hardware S.M.A.R.T. Attributes (Internal Drive Chip)")
                        .font(.system(size: 14, weight: .bold, design: .rounded))

                    Text(isVerified
                        ? (isPortuguese
                            ? "Valores registrados do firmware do iPod. Clique nos cartões ou no botão ao lado para atualizar."
                            : "Values logged from iPod firmware. Click any card or the button to update.")
                        : (isPortuguese
                            ? "O macOS não expõe o chip ATA via USB. Consulte os valores no Modo de Diagnóstico do iPod e registre-os aqui para acompanhamento contínuo."
                            : "macOS cannot query the ATA chip directly over USB. Check values on the iPod Diagnostic screen and log them here for tracking."))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                HStack(spacing: 8) {
                    Button {
                        isShowingManualInputSheet = true
                    } label: {
                        Label(
                            isVerified
                                ? (isPortuguese ? "Editar Valores..." : "Edit Values...")
                                : (isPortuguese ? "Registrar Valores..." : "Log Values..."),
                            systemImage: "square.and.pencil"
                        )
                    }
                    .buttonStyle(LiquidGlassButton(isProminent: !isVerified))
                    .controlSize(.small)

                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isShowingDiagnosticGuide.toggle()
                        }
                    } label: {
                        Label(
                            isPortuguese ? "Guia" : "Guide",
                            systemImage: isShowingDiagnosticGuide ? "chevron.up" : "chevron.down"
                        )
                    }
                    .buttonStyle(LiquidGlassButton(isProminent: false))
                    .controlSize(.small)
                }
            }
            .padding(12)
            .background(Color.primary.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.groupRadius, style: .continuous))

            // S.M.A.R.T. Metrics Grid (Interactive: Tapping any card opens manual entry)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                // 1. Reallocated Sectors (Critical)
                smartMetricCard(
                    title: appState.loc.tr(.reallocatedSectorsTitle),
                    value: isVerified ? "\(smart.reallocatedSectors)" : (isPortuguese ? "Pendente" : "Pending"),
                    subtitle: isVerified
                        ? (smart.reallocatedSectors == 0
                            ? (isPortuguese ? "Zero setores remapeados" : "Zero remapped sectors")
                            : (isPortuguese ? "Setores danificados isolados" : "Damaged sectors isolated"))
                        : (isPortuguese ? "Toque para registrar" : "Click to enter value"),
                    icon: "shield.checkered",
                    color: isVerified
                        ? (smart.reallocatedSectors == 0 ? .green : (smart.reallocatedSectors < 10 ? .orange : .red))
                        : .secondary,
                    isImportant: isVerified && smart.reallocatedSectors > 0,
                    isVerified: isVerified
                )

                // 2. Pending Sectors (Critical)
                smartMetricCard(
                    title: appState.loc.tr(.pendingSectorsTitle),
                    value: isVerified ? "\(smart.pendingSectors)" : (isPortuguese ? "Pendente" : "Pending"),
                    subtitle: isVerified
                        ? (smart.pendingSectors == 0
                            ? (isPortuguese ? "Nenhum setor instável" : "Zero unstable sectors")
                            : (isPortuguese ? "Setores instáveis (risco alto)" : "Unstable sectors (high risk)"))
                        : (isPortuguese ? "Toque para registrar" : "Click to enter value"),
                    icon: "exclamationmark.octagon.fill",
                    color: isVerified
                        ? (smart.pendingSectors == 0 ? .green : .red)
                        : .secondary,
                    isImportant: isVerified && smart.pendingSectors > 0,
                    isVerified: isVerified
                )

                // 3. Power-On Hours
                smartMetricCard(
                    title: appState.loc.tr(.powerOnHoursTitle),
                    value: isVerified ? smart.formattedPowerOnHours(isPortuguese: isPortuguese) : (isPortuguese ? "Pendente" : "Pending"),
                    subtitle: isVerified
                        ? (isPortuguese ? "Tempo total energizado" : "Total powered duration")
                        : (isPortuguese ? "Toque para registrar" : "Click to enter value"),
                    icon: "clock.arrow.circlepath",
                    color: isVerified ? .blue : .secondary,
                    isVerified: isVerified
                )

                // 4. Temperature
                smartMetricCard(
                    title: appState.loc.tr(.temperatureTitle),
                    value: isVerified ? smart.formattedTemperature : (isPortuguese ? "Pendente" : "Pending"),
                    subtitle: isVerified
                        ? (smart.formattedTempRange ?? (isPortuguese ? "Temperatura operacional" : "Operating temperature"))
                        : (isPortuguese ? "Toque para registrar" : "Click to enter value"),
                    icon: "thermometer.medium",
                    color: isVerified
                        ? ((smart.temperatureCelsius ?? 0) >= 48 ? .orange : .teal)
                        : .secondary,
                    isVerified: isVerified
                )

                // 5. Retracts (Head park / shock events)
                smartMetricCard(
                    title: appState.loc.tr(.retractsTitle),
                    value: isVerified ? "\(smart.retractsCount)" : (isPortuguese ? "Pendente" : "Pending"),
                    subtitle: isVerified
                        ? (isPortuguese ? "Estacionamentos de segurança" : "Emergency head parkings")
                        : (isPortuguese ? "Toque para registrar" : "Click to enter value"),
                    icon: "arrow.down.to.line.compact",
                    color: isVerified ? .purple : .secondary,
                    isVerified: isVerified
                )

                // 6. Start/Stop Cycles
                smartMetricCard(
                    title: appState.loc.tr(.startStopsTitle),
                    value: isVerified ? "\(smart.startStopCycles)" : (isPortuguese ? "Pendente" : "Pending"),
                    subtitle: isVerified
                        ? (isPortuguese ? "Ciclos de rotação / motor" : "Spindle motor spin cycles")
                        : (isPortuguese ? "Toque para registrar" : "Click to enter value"),
                    icon: "powercircle.fill",
                    color: isVerified ? .indigo : .secondary,
                    isVerified: isVerified
                )
            }
        }
        .padding(16)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func smartMetricCard(
        title: String,
        value: String,
        subtitle: String,
        icon: String,
        color: Color,
        isImportant: Bool = false,
        isVerified: Bool = true
    ) -> some View {
        Button {
            isShowingManualInputSheet = true
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(color)
                }

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value)
                        .font(.system(size: isVerified ? 20 : 16, weight: .bold, design: .rounded))
                        .foregroundStyle(isVerified ? .primary : .secondary)
                        .lineLimit(1)

                    if !isVerified {
                        Image(systemName: "pencil")
                            .font(.system(size: 10))
                            .foregroundStyle(MonoPodTheme.accentColor)
                    }
                }

                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(isVerified ? .secondary : MonoPodTheme.accentColor)
                    .lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.containerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: MonoPodTheme.containerRadius, style: .continuous)
                    .stroke(isImportant ? color.opacity(0.35) : Color.primary.opacity(0.06), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Recommendations Card

    @ViewBuilder
    private func recommendationsCard(report: DiskDiagnosticReport) -> some View {
        let items = report.recommendations(isPortuguese: isPortuguese)

        VStack(alignment: .leading, spacing: 10) {
            Label(isPortuguese ? "Diagnóstico & Recomendações do Especialista" : "Diagnosis & Expert Guidance", systemImage: "sparkles")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)

            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(MonoPodTheme.accentColor)
                        .padding(.top, 2)

                    Text(item)
                        .font(.system(size: 12))
                        .foregroundStyle(.primary.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if report.healthStatus == .warning || report.healthStatus == .critical {
                HStack {
                    Spacer()
                    Button {
                        appState.exportDatabaseBackupToMac()
                    } label: {
                        Label(isPortuguese ? "Fazer Backup da Biblioteca Agora" : "Export Library Backup Now", systemImage: "arrow.down.doc.fill")
                    }
                    .buttonStyle(LiquidGlassButton(isProminent: true))
                    .controlSize(.small)
                }
                .padding(.top, 6)
            }
        }
        .padding(16)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    // MARK: - Diagnostic Mode Guide Card

    @ViewBuilder
    private var diagnosticGuideCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(appState.loc.tr(.diagnosticAssistantTitle), systemImage: "wrench.and.screwdriver.fill")
                    .font(.system(size: 13, weight: .bold, design: .rounded))

                Spacer()

                Button {
                    isShowingManualInputSheet = true
                } label: {
                    Label(appState.loc.tr(.logManualDiagnostics), systemImage: "square.and.pencil")
                }
                .buttonStyle(LiquidGlassButton(isProminent: false))
                .controlSize(.small)
            }

            Text(isPortuguese
                ? "Como verificar os dados diretamente na tela do seu iPod Classic / Video (5G, 6G, 7G):"
                : "How to check hardware S.M.A.R.T. data directly on your iPod Classic / Video screen:")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                stepBadge(number: "1", title: isPortuguese ? "Reiniciar" : "Reset", detail: isPortuguese ? "Segure Menu + Centro por ~6s" : "Hold Menu + Center for ~6s")
                Image(systemName: "chevron.right").font(.system(size: 11)).foregroundStyle(.secondary.opacity(0.6))
                stepBadge(number: "2", title: isPortuguese ? "Diagnóstico" : "Diagnostic", detail: isPortuguese ? "Ao surgir a Maçã, segure Rewind + Centro" : "At Apple logo, hold Rewind + Center")
                Image(systemName: "chevron.right").font(.system(size: 11)).foregroundStyle(.secondary.opacity(0.6))
                stepBadge(number: "3", title: "HDSMARTData", detail: "Manual Test ▸ IO ▸ HardDrive ▸ HDSMARTData")
            }
            .padding(.vertical, 4)
        }
        .padding(16)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func stepBadge(number: String, title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(number)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 16, height: 16)
                    .background(Circle().fill(MonoPodTheme.accentColor))
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
            }
            Text(detail)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Footer View

    @ViewBuilder
    private var footerView: some View {
        Button {
            appState.refreshDiskHealth()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.clockwise")
                Text(appState.loc.tr(.refreshDiagnostics))
            }
        }
        .buttonStyle(LiquidGlassButton(isProminent: false))
        .disabled(appState.isAnalyzingDiskHealth || appState.isSurfaceScanning)

        Spacer()

        Button {
            appState.closeDiskHealthInspectorModal()
        } label: {
            Text(appState.loc.tr(.done))
        }
        .buttonStyle(LiquidGlassButton(isProminent: true))
        .keyboardShortcut(.defaultAction)
    }

    // MARK: - Manual Input Sheet View

    @ViewBuilder
    private var manualInputSheetView: some View {
        MonoPodSheet(
            title: isPortuguese ? "Registrar Valores do iPod" : "Log Values from iPod",
            subtitle: isPortuguese
                ? "Insira os números exibidos na tela HDSMARTData do iPod para salvá-los no disco."
                : "Enter the numbers shown on your iPod HDSMARTData screen to persist them to disk.",
            systemImage: "square.and.pencil",
            size: .regular,
            scrolls: true
        ) {
            VStack(alignment: .leading, spacing: 14) {
                MonoPodSection(isPortuguese ? "Atributos S.M.A.R.T. Críticos" : "Critical S.M.A.R.T. Attributes") {
                    VStack(spacing: 8) {
                        HStack {
                            Text(isPortuguese ? "Reallocs (Setores Realocados)" : "Reallocs (Reallocated Sectors)")
                                .font(.system(size: 12))
                            Spacer()
                            TextField("0", text: $inputReallocs)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 110)
                        }
                        HStack {
                            Text(isPortuguese ? "Pending Sectors (Setores Pendentes)" : "Pending Sectors")
                                .font(.system(size: 12))
                            Spacer()
                            TextField("0", text: $inputPending)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 110)
                        }
                        HStack {
                            Text(isPortuguese ? "PowerOn Hours (Horas de Uso)" : "PowerOn Hours")
                                .font(.system(size: 12))
                            Spacer()
                            TextField("0", text: $inputHours)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 110)
                        }
                    }
                    .padding(12)
                }

                MonoPodSection(isPortuguese ? "Métricas Físicas & Mecânicas" : "Physical & Mechanical Metrics") {
                    VStack(spacing: 8) {
                        HStack {
                            Text(isPortuguese ? "Retracts (Retrações)" : "Retracts")
                                .font(.system(size: 12))
                            Spacer()
                            TextField("0", text: $inputRetracts)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 110)
                        }
                        HStack {
                            Text(isPortuguese ? "Start/Stops (Ciclos)" : "Start/Stops (Cycles)")
                                .font(.system(size: 12))
                            Spacer()
                            TextField("0", text: $inputStartStops)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 110)
                        }
                        HStack(spacing: 10) {
                            Text(isPortuguese ? "Temp (°C Atual / Min / Max)" : "Temp (°C Cur / Min / Max)")
                                .font(.system(size: 12))
                            Spacer()
                            TextField("30", text: $inputTempCurrent)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 55)
                            TextField("20", text: $inputTempMin)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 55)
                            TextField("45", text: $inputTempMax)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 55)
                        }
                    }
                    .padding(12)
                }
            }
        } footer: {
            Button(isPortuguese ? "Cancelar" : "Cancel") {
                isShowingManualInputSheet = false
            }
            .buttonStyle(LiquidGlassButton(isProminent: false))

            Spacer()

            Button(isPortuguese ? "Salvar no iPod" : "Save to iPod") {
                saveManualEntries()
                isShowingManualInputSheet = false
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
            .keyboardShortcut(.defaultAction)
        }
    }

    private func populateInputFields(from smart: DiskSmartAttributes) {
        if smart.isVerified {
            inputReallocs = "\(smart.reallocatedSectors)"
            inputPending = "\(smart.pendingSectors)"
            inputHours = "\(smart.powerOnHours)"
            inputRetracts = "\(smart.retractsCount)"
            inputStartStops = "\(smart.startStopCycles)"
            inputTempCurrent = "\(smart.temperatureCelsius ?? 30)"
            inputTempMin = "\(smart.temperatureMinCelsius ?? 20)"
            inputTempMax = "\(smart.temperatureMaxCelsius ?? 45)"
        } else {
            inputReallocs = "0"
            inputPending = "0"
            inputHours = "0"
            inputRetracts = "0"
            inputStartStops = "0"
            inputTempCurrent = "30"
            inputTempMin = "20"
            inputTempMax = "45"
        }
    }

    private func saveManualEntries() {
        let reallocs = Int(inputReallocs.trimmingCharacters(in: .whitespaces)) ?? 0
        let pending = Int(inputPending.trimmingCharacters(in: .whitespaces)) ?? 0
        let hours = Int(inputHours.trimmingCharacters(in: .whitespaces)) ?? 0
        let retracts = Int(inputRetracts.trimmingCharacters(in: .whitespaces)) ?? 0
        let startStops = Int(inputStartStops.trimmingCharacters(in: .whitespaces)) ?? 0
        let tempCur = Int(inputTempCurrent.trimmingCharacters(in: .whitespaces))
        let tempMin = Int(inputTempMin.trimmingCharacters(in: .whitespaces))
        let tempMax = Int(inputTempMax.trimmingCharacters(in: .whitespaces))

        appState.saveManualSmartData(
            reallocatedSectors: reallocs,
            pendingSectors: pending,
            powerOnHours: hours,
            temperatureCelsius: tempCur,
            temperatureMinCelsius: tempMin,
            temperatureMaxCelsius: tempMax,
            retractsCount: retracts,
            startStopCycles: startStops
        )
    }
}
