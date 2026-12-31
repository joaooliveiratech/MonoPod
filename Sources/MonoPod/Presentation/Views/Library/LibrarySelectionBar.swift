import SwiftUI

struct LibrarySelectionBar: View {
    let appState: AppState

    var body: some View {
        let loc = appState.loc
        let selectedIDs = appState.selectedTrackIDs
        let visibleTracks = appState.currentDisplayedTracks
        let hasUnselected = visibleTracks.contains { !selectedIDs.contains($0.id) }

        HStack(spacing: 8) {
            Button {
                withAnimation(MonoPodTheme.Motion.quick) { appState.clearTrackSelection() }
            } label: {
                Label(
                    loc.count(
                        selectedIDs.count,
                        english: ("selected", "selected"),
                        portuguese: ("selecionada", "selecionadas")
                    ),
                    systemImage: hasUnselected ? "minus.circle.fill" : "checkmark.circle.fill"
                )
            }
            .help(loc.english("Click to clear selection", portuguese: "Clique para desmarcar seleção"))

            if hasUnselected {
                Button {
                    withAnimation(MonoPodTheme.Motion.quick) { appState.selectAllTracks() }
                } label: {
                    Text(loc.english("Select all (\(visibleTracks.count))", portuguese: "Selecionar todas (\(visibleTracks.count))"))
                }
            }

            Spacer(minLength: 8)

            Button(action: editSelection) {
                Label(loc.english("Edit", portuguese: "Editar"), systemImage: "pencil")
            }

            Button {
                appState.openConvertModal()
            } label: {
                Label(loc.english("Convert", portuguese: "Converter"), systemImage: "arrow.triangle.2.circlepath")
            }

            Button {
                appState.openReverseSyncModal(for: selectedTracks)
            } label: {
                Label(loc.english("Export", portuguese: "Exportar"), systemImage: "arrow.down.to.line.compact")
            }

            Button {
                appState.confirmDeleteSelectedTracks()
            } label: {
                Label(loc.english("Delete (\(selectedIDs.count))", portuguese: "Apagar (\(selectedIDs.count))"), systemImage: "trash")
            }
            .buttonStyle(MonoPodToolbarButtonStyle(isDestructive: true))
        }
        .buttonStyle(MonoPodToolbarButtonStyle())
        .padding(.horizontal, LibraryLayout.pagePadding)
        .frame(height: 48)
    }

    private var selectedTracks: [iPodTrack] {
        appState.currentDisplayedTracks.filter { appState.selectedTrackIDs.contains($0.id) }
    }

    private func editSelection() {
        let selected = selectedTracks
        if selected.count == 1 {
            appState.openEditModal(for: selected[0])
        } else if !selected.isEmpty {
            appState.openBatchEditModal(for: selected)
        }
    }
}
