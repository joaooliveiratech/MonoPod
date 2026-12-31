import SwiftUI

/// Modal view for scanning, reviewing, and cleaning duplicate tracks on the iPod.
public struct DuplicateCleanerModalView: View {
    @Bindable var appState: AppState

    @State private var filterMode: DuplicateFilterMode = .all
    @State private var searchText: String = ""

    public init(appState: AppState) {
        self.appState = appState
    }

    private var isPortuguese: Bool {
        appState.loc.language == .portuguese
    }

    public var body: some View {
        MonoPodSheet(
            title: appState.loc.tr(.duplicateDetectorTitle),
            subtitle: appState.loc.tr(.duplicateDetectorSubtitle),
            systemImage: "doc.on.doc.fill",
            size: .large
        ) {
            contentView
        } footer: {
            footerView
        }
        .frame(minWidth: 720, idealWidth: 800, minHeight: 520, idealHeight: 600)
    }

    // MARK: - Main Content State Dispatcher

    @ViewBuilder
    private var contentView: some View {
        if appState.isScanningDuplicates {
            scanningView
        } else if let result = appState.duplicateRemovalResult {
            completedView(result: result)
        } else if appState.duplicateGroups.isEmpty {
            emptyView
        } else {
            resultsView
        }
    }

    // MARK: - Scanning State

    private var scanningView: some View {
        VStack(spacing: 20) {
            Spacer()

            ProgressView()
                .scaleEffect(1.2)
                .padding(.bottom, 8)

            Text(appState.duplicateScanStatusText.isEmpty ? appState.loc.tr(.scanningDuplicates) : appState.duplicateScanStatusText)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.primary)

            if appState.duplicateScanProgress > 0 {
                ProgressView(value: min(1.0, max(0.0, appState.duplicateScanProgress)))
                    .progressViewStyle(.linear)
                    .tint(MonoPodTheme.accentColor)
                    .frame(maxWidth: 320)

                Text(min(1.0, max(0.0, appState.duplicateScanProgress)), format: .percent.precision(.fractionLength(0)))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            Text(isPortuguese
                ? "Comparando hashes criptográficos de arquivos e metadados de áudio..."
                : "Comparing cryptographic file hashes and audio metadata...")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Empty State (No Duplicates)

    private var emptyView: some View {
        VStack(spacing: 16) {
            Spacer()

            ZStack {
                Circle()
                    .fill(Color.green.opacity(0.12))
                    .frame(width: 72, height: 72)

                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(.green)
            }

            VStack(spacing: 6) {
                Text(appState.loc.tr(.noDuplicatesFoundTitle))
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)

                Text(appState.loc.tr(.noDuplicatesFoundSubtitle))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 400)
            }

            Button {
                appState.startDuplicateScan()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                    Text(appState.loc.tr(.scanDuplicates))
                }
            }
            .buttonStyle(LiquidGlassButton(isProminent: false))
            .padding(.top, 8)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Results State (Duplicates Found)

    private var resultsView: some View {
        VStack(spacing: 12) {
            // Metrics Header Bar
            metricsBar

            // Filter & Search Controls
            controlsBar

            // Scrollable List of Duplicate Groups
            ScrollView {
                LazyVStack(spacing: 14) {
                    ForEach(filteredGroups) { group in
                        duplicateGroupCard(group: group)
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollIndicators(.visible)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Metrics Summary Bar

    private var metricsBar: some View {
        HStack(spacing: 16) {
            metricItem(
                icon: "folder.badge.gearshape",
                color: .blue,
                label: isPortuguese ? "Grupos" : "Groups",
                value: "\(appState.duplicateGroups.count)"
            )

            Divider().frame(height: 24)

            metricItem(
                icon: "doc.on.doc",
                color: .orange,
                label: isPortuguese ? "Cópias Duplicadas" : "Duplicate Copies",
                value: "\(appState.totalDuplicatesSelectedCount)"
            )

            Divider().frame(height: 24)

            metricItem(
                icon: "internaldrive.fill",
                color: .green,
                label: isPortuguese ? "Espaço a Economizar" : "Space to Save",
                value: appState.formattedTotalDuplicatesSelectedSpace
            )

            Spacer()

            Button {
                appState.startDuplicateScan()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10))
                    Text(appState.loc.tr(.refresh))
                        .font(.system(size: 11))
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(appState.loc.tr(.refresh))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.primary.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.groupRadius, style: .continuous))
    }

    private func metricItem(icon: String, color: Color, label: String, value: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(color)

            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                Text(label)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Search & Filters Controls

    private var controlsBar: some View {
        HStack(spacing: 10) {
            // Search field
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 12))

                TextField(
                    isPortuguese ? "Filtrar por título ou artista..." : "Filter by title or artist...",
                    text: $searchText
                )
                .textFieldStyle(.plain)
                .font(.system(size: 12))

                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(0.05))
            .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous))
            .frame(maxWidth: 240)

            Spacer()

            // Filter mode picker
            Picker("", selection: $filterMode) {
                Text(appState.loc.tr(.filterAll)).tag(DuplicateFilterMode.all)
                Text(appState.loc.tr(.filterIdenticalOnly)).tag(DuplicateFilterMode.identicalOnly)
                Text(appState.loc.tr(.filterMetadataOnly)).tag(DuplicateFilterMode.metadataOnly)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 260)

            // Quick selection buttons
            Button(appState.loc.tr(.selectAll)) {
                appState.selectAllDuplicates(select: true)
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(MonoPodTheme.accentColor)

            Text("•").foregroundStyle(.secondary.opacity(0.5)).font(.system(size: 10))

            Button(appState.loc.tr(.deselectAll)) {
                appState.selectAllDuplicates(select: false)
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
        }
    }

    // MARK: - Duplicate Group Card

    private func duplicateGroupCard(group: DuplicateGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // Group Header
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(group.title)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if !group.artist.isEmpty && group.artist != "Unknown Artist" {
                        Text(group.artist)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                // Match reason badge
                reasonBadge(reason: group.matchReason)

                // Reclaimable space badge
                if group.reclaimableBytes > 0 {
                    Text("+\(group.formattedReclaimableSpace)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.green.opacity(0.12))
                        .clipShape(Capsule())
                }
            }
            .padding(.bottom, 2)

            Divider().opacity(0.4)

            // Items in group (Keeper + Duplicates)
            VStack(spacing: 6) {
                ForEach(group.items) { item in
                    trackItemRow(item: item, group: group)
                }
            }
        }
        .padding(12)
        .background(Color.primary.opacity(0.035))
        .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.containerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: MonoPodTheme.containerRadius, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    // MARK: - Track Item Row

    private func trackItemRow(item: DuplicateTrackItem, group: DuplicateGroup) -> some View {
        HStack(spacing: 10) {
            if item.isKeeper {
                // Shield / Lock indicating preserved original
                Image(systemName: "checkmark.shield.fill")
                    .foregroundStyle(.green)
                    .font(.system(size: 14))
                    .frame(width: 18)
            } else {
                // Checkbox toggle for deletion
                Button {
                    appState.toggleDuplicateSelection(groupID: group.id, trackID: item.id)
                } label: {
                    Image(systemName: item.isSelectedForRemoval ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(item.isSelectedForRemoval ? .red : .secondary)
                        .font(.system(size: 14))
                }
                .buttonStyle(.plain)
                .frame(width: 18)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.track.album.isEmpty ? (item.track.title) : item.track.album)
                        .font(.system(size: 12, weight: item.isKeeper ? .semibold : .regular))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if item.isKeeper {
                        Text(appState.loc.tr(.keeperBadge))
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(.green)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.green.opacity(0.14))
                            .clipShape(Capsule())
                    } else if item.isSelectedForRemoval {
                        Text(appState.loc.tr(.duplicateBadge))
                            .font(.system(size: 9, weight: .medium, design: .rounded))
                            .foregroundStyle(.red)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.red.opacity(0.12))
                            .clipShape(Capsule())
                    }
                }

                // Audio Technical Details: Bitrate, Format, Duration, Size, Path
                HStack(spacing: 6) {
                    Text(item.qualityBadge)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)

                    Text("•").foregroundStyle(.secondary.opacity(0.4)).font(.system(size: 9))

                    Text(item.track.formattedDuration)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)

                    Text("•").foregroundStyle(.secondary.opacity(0.4)).font(.system(size: 9))

                    Text(item.formattedSize)
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(.secondary)

                    if !item.track.ipodPath.isEmpty {
                        Text("•").foregroundStyle(.secondary.opacity(0.4)).font(.system(size: 9))
                        Text(item.track.ipodPath)
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(.secondary.opacity(0.7))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }

            Spacer()

            // If not keeper, show swap button to set this version as the keeper
            if !item.isKeeper {
                Button {
                    appState.setKeeperTrack(groupID: group.id, trackID: item.id)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "star")
                            .font(.system(size: 9))
                        Text(isPortuguese ? "Manter Esta" : "Keep This")
                            .font(.system(size: 10, weight: .medium))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Color.primary.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.badgeRadius, style: .continuous))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help(appState.loc.tr(.swapKeeperTooltip))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(item.isKeeper ? Color.green.opacity(0.06) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous))
    }

    private func reasonBadge(reason: DuplicateMatchReason) -> some View {
        HStack(spacing: 4) {
            Image(systemName: reason.isIdenticalFile ? "doc.on.doc.fill" : "waveform")
                .font(.system(size: 9))
            Text(reason.label(loc: appState.loc))
                .font(.system(size: 10, weight: .medium, design: .rounded))
        }
        .foregroundStyle(reason.isIdenticalFile ? .teal : .blue)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background((reason.isIdenticalFile ? Color.teal : Color.blue).opacity(0.12))
        .clipShape(Capsule())
    }

    // MARK: - Completed State

    private func completedView(result: DuplicateRemovalResult) -> some View {
        VStack(spacing: 20) {
            Spacer()

            ZStack {
                Circle()
                    .fill(Color.green.opacity(0.15))
                    .frame(width: 80, height: 80)

                Image(systemName: "sparkles")
                    .font(.system(size: 40))
                    .foregroundStyle(.green)
            }

            VStack(spacing: 8) {
                Text(isPortuguese ? "Limpeza Concluída com Sucesso!" : "Cleanup Completed Successfully!")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)

                Text(isPortuguese
                    ? "\(result.removedTrackCount) faixas duplicadas foram excluídas e \(result.formattedFreedBytes) foram liberados no iPod."
                    : "\(result.removedTrackCount) duplicate tracks were removed and \(result.formattedFreedBytes) freed on the iPod.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }

            Button {
                appState.closeDuplicateCleanerModal()
            } label: {
                Text(appState.loc.tr(.done))
                    .frame(minWidth: 100)
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
            .padding(.top, 12)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Footer

    @ViewBuilder
    private var footerView: some View {
        if appState.isScanningDuplicates {
            Button(appState.loc.tr(.cancel)) {
                appState.cancelDuplicateScan()
            }
            .buttonStyle(LiquidGlassButton(isDestructive: false))

            Spacer()
        } else if appState.duplicateRemovalResult != nil {
            Spacer()

            Button(appState.loc.tr(.done)) {
                appState.closeDuplicateCleanerModal()
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
        } else if appState.duplicateGroups.isEmpty {
            Spacer()

            Button(appState.loc.tr(.done)) {
                appState.closeDuplicateCleanerModal()
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
        } else {
            Button(appState.loc.tr(.cancel)) {
                appState.closeDuplicateCleanerModal()
            }
            .buttonStyle(LiquidGlassButton(isDestructive: false))

            Spacer()

            // 1-Click Clean button
            let count = appState.totalDuplicatesSelectedCount
            let space = appState.formattedTotalDuplicatesSelectedSpace

            Button {
                appState.confirmExecuteDuplicateRemoval()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "trash.fill")
                    Text(appState.loc.tr(.cleanDuplicatesButton(count, space)))
                }
            }
            .buttonStyle(LiquidGlassButton(isProminent: true, isDestructive: true))
            .disabled(count == 0 || appState.isRemovingDuplicates)
        }
    }

    // MARK: - Filter Logic

    private var filteredGroups: [DuplicateGroup] {
        appState.duplicateGroups.filter { group in
            // Filter by Mode
            switch filterMode {
            case .all:
                break
            case .identicalOnly:
                guard group.matchReason.isIdenticalFile else { return false }
            case .metadataOnly:
                guard !group.matchReason.isIdenticalFile else { return false }
            }

            // Filter by Search Query
            guard !searchText.isEmpty else { return true }
            let query = searchText.lowercased()
            return group.title.lowercased().contains(query) || group.artist.lowercased().contains(query)
        }
    }
}

public enum DuplicateFilterMode: String, CaseIterable, Identifiable, Sendable {
    case all
    case identicalOnly
    case metadataOnly

    public var id: String { rawValue }
}
