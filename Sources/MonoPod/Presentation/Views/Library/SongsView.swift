import SwiftUI

struct SongsView: View {
    let appState: AppState

    var body: some View {
        let tracks = appState.currentDisplayedTracks
        if tracks.isEmpty {
            emptyState
        } else if appState.displayMode == .table {
            LibraryTable {
                TrackTableHeader(tracks: tracks, appState: appState)
            } rows: {
                TrackRows(tracks: tracks, appState: appState)
            }
        } else {
            ScrollView {
                TrackGrid(tracks: tracks, appState: appState)
            }
        }
    }

    private var emptyState: some View {
        let loc = appState.loc
        return LibraryEmptyState(
            appState: appState,
            systemImage: "music.note.list",
            title: loc.tr(.noSongsFound),
            message: loc.tr(.noSongsDetail),
            noMatches: ("No songs match", "Nenhuma música corresponde a")
        ) {
            Button {
                appState.isImportSheetPresented = true
            } label: {
                Label(loc.tr(.addSongs), systemImage: "plus")
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
        }
    }
}
