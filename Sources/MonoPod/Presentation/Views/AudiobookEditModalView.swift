import SwiftUI

public struct AudiobookEditModalView: View {
    public let track: iPodTrack
    @ObservedObject var appState: AppState

    @State private var title: String
    @State private var author: String
    @State private var narrator: String
    @State private var series: String
    @State private var genre: String
    @State private var yearString: String
    @State private var isBookmarkReset = false
    @State private var selectedTab: EditorTab = .details
    @StateObject private var artwork = EditorArtworkModel()

    private static let defaultGenre = "Audiobook"
    private static let genreSuggestions = [
        "Audiobook",
        "Biography",
        "Business",
        "Classic",
        "Fantasy",
        "Fiction",
        "History",
        "Non-Fiction",
        "Philosophy",
        "Science",
        "Sci-Fi",
        "Self-Help"
    ]

    public init(track: iPodTrack, appState: AppState) {
        self.track = track
        self.appState = appState
        _title = State(initialValue: track.title)
        _author = State(initialValue: track.artist)
        _narrator = State(initialValue: track.albumArtist)
        _series = State(initialValue: track.album)
        _genre = State(initialValue: track.genre.isEmpty ? Self.defaultGenre : track.genre)
        _yearString = State(initialValue: track.year > 0 ? "\(track.year)" : "")
    }

    private var loc: LocalizationManager { appState.loc }
    private var isPortuguese: Bool { loc.language == .portuguese }
    private var hasBookmark: Bool { !isBookmarkReset && track.bookmarkTimeMs > 0 }

    public var body: some View {
        MonoPodSheet(
            title: loc.tr(.editAudiobookTitle),
            subtitle: loc.tr(.editAudiobookSubtitle),
            systemImage: "book.closed.fill",
            size: .large,
            height: EditorLayout.sheetHeight,
            scrolls: true
        ) {
            VStack(alignment: .leading, spacing: MonoPodTheme.sheetSpacing) {
                EditorTabPicker(selection: $selectedTab, tabs: [.details, .playback], loc: loc)

                switch selectedTab {
                case .playback: playback
                default: details
                }
            }
        } footer: {
            Button(role: .destructive) {
                appState.confirmDeleteTrack(track: track)
            } label: {
                Label(loc.tr(.deleteAudiobook), systemImage: "trash")
            }
            .buttonStyle(LiquidGlassButton(isDestructive: true))

            Spacer()

            Button(loc.tr(.cancel)) {
                appState.closeEditModal()
            }
            .buttonStyle(LiquidGlassButton())
            .keyboardShortcut(.cancelAction)

            Button(loc.tr(.saveChanges)) {
                save()
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
            .keyboardShortcut(.defaultAction)
            .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .task {
            await artwork.loadExisting(for: track, appState: appState)
        }
        .onDisappear {
            artwork.cancel()
        }
    }

    private var details: some View {
        EditorDetailsLayout {
            EditorArtworkPanel(model: artwork, loc: loc, placeholderSymbol: "book.closed", onSearch: searchOnlineArtwork)
        } form: {
            Grid(alignment: .leading, horizontalSpacing: EditorLayout.columnSpacing, verticalSpacing: EditorLayout.rowSpacing) {
                GridRow {
                    EditorTextField(label: loc.tr(.bookTitle), text: $title)
                    EditorTextField(label: loc.tr(.author), text: $author)
                }
                GridRow {
                    EditorTextField(label: loc.tr(.narrator), text: $narrator)
                    EditorTextField(label: loc.tr(.seriesOrCollection), text: $series)
                }
                GridRow {
                    EditorGenreField(
                        label: loc.tr(.trackGenre),
                        text: $genre,
                        suggestions: Self.genreSuggestions,
                        menuHelp: isPortuguese ? "Escolher um gênero" : "Choose a genre"
                    )
                    EditorYearField(label: loc.tr(.trackYear), text: $yearString, isPortuguese: isPortuguese)
                }
            }
        }
    }

    private var playback: some View {
        MonoPodSection(
            isPortuguese ? "Marcador" : "Bookmark",
            footnote: loc.tr(.audiobookFeaturesNote)
        ) {
            MonoPodRow(
                systemImage: "bookmark.fill",
                tint: Color(nsColor: .systemBlue),
                title: isPortuguese ? "Marcador Atual" : "Current Bookmark",
                subtitle: bookmarkSummary
            ) {
                if hasBookmark {
                    Button {
                        isBookmarkReset = true
                    } label: {
                        Label(loc.tr(.resetBookmark), systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(LiquidGlassButton())
                }
            }
        }
    }

    private var bookmarkSummary: String {
        guard hasBookmark else {
            return isPortuguese ? "Livro não iniciado" : "Not started"
        }
        let percent = track.bookmarkProgress.formatted(.percent.precision(.fractionLength(0)))
        return "\(track.formattedBookmark) · \(percent)"
    }

    private func searchOnlineArtwork() {
        let album = series
        let artist = author
        let title = title
        artwork.searchOnline {
            await ArtworkSearchService.shared.searchArtwork(
                album: album,
                artist: artist,
                title: title,
                isAudiobook: true
            )
        }
    }

    private func save() {
        artwork.cancel()
        var updated = artwork.isRemoved ? track.clearingArtwork() : track
        updated.title = title.trimmingCharacters(in: .whitespaces)
        updated.artist = author.trimmingCharacters(in: .whitespaces)
        updated.albumArtist = narrator.trimmingCharacters(in: .whitespaces)
        updated.album = series.trimmingCharacters(in: .whitespaces)
        updated.genre = genre.trimmingCharacters(in: .whitespaces)
        updated.year = Int(yearString) ?? 0
        updated.mediaType = 0x08
        updated.rememberPlaybackPosition = true
        updated.skipWhenShuffling = true
        if isBookmarkReset {
            updated.bookmarkTimeMs = 0
        }

        appState.saveEditedTrack(
            original: track,
            updated: updated,
            newArtworkImage: artwork.replacementImage,
            removeArtwork: artwork.isRemoved,
            newLyrics: nil
        )
    }
}
