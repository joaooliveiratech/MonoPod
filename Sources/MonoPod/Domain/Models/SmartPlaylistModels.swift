import Foundation

public enum SmartPlaylistPreset: String, CaseIterable, Identifiable, Sendable, Codable {
    case recentlyAdded = "recently_added"
    case mostPlayed = "most_played"
    case fiveStars = "five_stars"
    case eightiesNineties = "eighties_nineties"
    case custom = "custom"

    public var id: String { rawValue }

    public func defaultName(isPortuguese: Bool) -> String {
        switch self {
        case .recentlyAdded:
            return isPortuguese ? "Adicionadas Recentemente" : "Recently Added"
        case .mostPlayed:
            return isPortuguese ? "As Mais Tocadas (Top 50)" : "Top 50 Most Played"
        case .fiveStars:
            return isPortuguese ? "Favoritas (5 Estrelas)" : "5-Star Favorites"
        case .eightiesNineties:
            return isPortuguese ? "Flashback dos Anos 80 e 90" : "80s & 90s Flashback"
        case .custom:
            return isPortuguese ? "Lista Inteligente Personalizada" : "Custom Smart Playlist"
        }
    }

    public func defaultDescription(isPortuguese: Bool) -> String {
        switch self {
        case .recentlyAdded:
            return isPortuguese ? "Músicas adicionadas nos últimos 30 dias" : "Songs added in the last 30 days"
        case .mostPlayed:
            return isPortuguese ? "As 50 faixas mais reproduzidas no iPod" : "Top 50 most played tracks on iPod"
        case .fiveStars:
            return isPortuguese ? "Músicas com classificação máxima de 5 estrelas" : "Tracks rated with 5 stars"
        case .eightiesNineties:
            return isPortuguese ? "Grandes clássicos lançados entre 1980 e 1999" : "Great hits released between 1980 and 1999"
        case .custom:
            return isPortuguese ? "Regras dinâmicas configuradas manualmente" : "Custom dynamic rules"
        }
    }

    public var systemImage: String {
        switch self {
        case .recentlyAdded: return "clock.arrow.circlepath"
        case .mostPlayed: return "flame.fill"
        case .fiveStars: return "star.fill"
        case .eightiesNineties: return "sparkles"
        case .custom: return "slider.horizontal.3"
        }
    }
}

public enum SmartRuleField: String, CaseIterable, Identifiable, Sendable, Codable {
    case title
    case artist
    case album
    case genre
    case year
    case rating
    case playCount
    case dateAddedDays

    public var id: String { rawValue }

    public func localizedLabel(isPortuguese: Bool) -> String {
        switch self {
        case .title: return isPortuguese ? "Título" : "Title"
        case .artist: return isPortuguese ? "Artista" : "Artist"
        case .album: return isPortuguese ? "Álbum" : "Album"
        case .genre: return isPortuguese ? "Gênero" : "Genre"
        case .year: return isPortuguese ? "Ano" : "Year"
        case .rating: return isPortuguese ? "Classificação" : "Rating"
        case .playCount: return isPortuguese ? "Reproduções" : "Plays"
        case .dateAddedDays: return isPortuguese ? "Adicionadas nos Últimos (Dias)" : "Added in Last (Days)"
        }
    }
}

public enum SmartRuleOperator: String, CaseIterable, Identifiable, Sendable, Codable {
    case contains
    case equals
    case greaterThanOrEqual
    case lessThanOrEqual
    case inRange

    public var id: String { rawValue }

    public func localizedLabel(isPortuguese: Bool) -> String {
        switch self {
        case .contains: return isPortuguese ? "contém" : "contains"
        case .equals: return isPortuguese ? "é igual a" : "is"
        case .greaterThanOrEqual: return isPortuguese ? "é maior ou igual a" : "is at least"
        case .lessThanOrEqual: return isPortuguese ? "é menor ou igual a" : "is at most"
        case .inRange: return isPortuguese ? "está no intervalo" : "is in range"
        }
    }
}

public struct SmartRule: Identifiable, Sendable, Hashable, Codable {
    public var id: UUID
    public var field: SmartRuleField
    public var op: SmartRuleOperator
    public var stringValue: String
    public var intValue: Int
    public var intValueSecondary: Int

    public init(
        id: UUID = UUID(),
        field: SmartRuleField,
        op: SmartRuleOperator,
        stringValue: String = "",
        intValue: Int = 0,
        intValueSecondary: Int = 0
    ) {
        self.id = id
        self.field = field
        self.op = op
        self.stringValue = stringValue
        self.intValue = intValue
        self.intValueSecondary = intValueSecondary
    }

    public func matches(track: iPodTrack, referenceDate: Date = Date()) -> Bool {
        switch field {
        case .title:
            return matchString(track.title)
        case .artist:
            return matchString(track.artist)
        case .album:
            return matchString(track.album)
        case .genre:
            return matchString(track.genre)
        case .year:
            return matchInt(track.year)
        case .rating:
            return matchInt(track.rating)
        case .playCount:
            return matchInt(track.playCount)
        case .dateAddedDays:
            let seconds = Double(intValue) * 24 * 3600
            let cutoff = referenceDate.addingTimeInterval(-seconds)
            return track.dateAdded >= cutoff
        }
    }

    private func matchString(_ target: String) -> Bool {
        let needle = stringValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let haystack = target.lowercased()
        switch op {
        case .contains:
            return haystack.contains(needle)
        case .equals:
            return haystack == needle
        default:
            return haystack.contains(needle)
        }
    }

    private func matchInt(_ target: Int) -> Bool {
        switch op {
        case .equals:
            return target == intValue
        case .greaterThanOrEqual:
            return target >= intValue
        case .lessThanOrEqual:
            return target <= intValue
        case .inRange:
            return target >= intValue && target <= intValueSecondary
        default:
            return target == intValue
        }
    }
}

public enum SmartPlaylistSort: String, CaseIterable, Identifiable, Sendable, Codable {
    case mostPlayed = "most_played"
    case recentlyAdded = "recently_added"
    case title = "title"
    case artist = "artist"
    case year = "year"
    case rating = "rating"
    case random = "random"

    public var id: String { rawValue }

    public func localizedLabel(isPortuguese: Bool) -> String {
        switch self {
        case .mostPlayed: return isPortuguese ? "Mais Tocadas" : "Most Played"
        case .recentlyAdded: return isPortuguese ? "Mais Recentes" : "Recently Added"
        case .title: return isPortuguese ? "Título" : "Title"
        case .artist: return isPortuguese ? "Artista" : "Artist"
        case .year: return isPortuguese ? "Ano" : "Year"
        case .rating: return isPortuguese ? "Classificação" : "Rating"
        case .random: return isPortuguese ? "Aleatório" : "Random"
        }
    }
}

public struct SmartPlaylistDefinition: Identifiable, Sendable, Hashable, Codable {
    public var id: UInt32
    public var preset: SmartPlaylistPreset?
    public var matchAllRules: Bool
    public var rules: [SmartRule]
    public var limit: Int?
    public var sortBy: SmartPlaylistSort

    public init(
        id: UInt32,
        preset: SmartPlaylistPreset? = nil,
        matchAllRules: Bool = true,
        rules: [SmartRule] = [],
        limit: Int? = nil,
        sortBy: SmartPlaylistSort = .title
    ) {
        self.id = id
        self.preset = preset
        self.matchAllRules = matchAllRules
        self.rules = rules
        self.limit = limit
        self.sortBy = sortBy
    }

    /// Evaluates which track IDs match this definition.
    public func evaluate(against tracks: [iPodTrack], referenceDate: Date = Date()) -> [UInt32] {
        var matching: [iPodTrack] = []
        for track in tracks {
            // Exclude video files, audiobooks, and podcast episodes from music smart playlists
            if track.mediaType != 0x01 { continue }
            if track.movieFlag != 0 { continue }
            if track.bookmarkTimeMs != 0 { continue }

            if rules.isEmpty {
                matching.append(track)
                continue
            }

            let matchesRule: Bool
            if matchAllRules {
                matchesRule = rules.allSatisfy { $0.matches(track: track, referenceDate: referenceDate) }
            } else {
                matchesRule = rules.contains { $0.matches(track: track, referenceDate: referenceDate) }
            }

            if matchesRule {
                matching.append(track)
            }
        }

        switch sortBy {
        case .mostPlayed:
            matching.sort { a, b in
                if a.playCount != b.playCount {
                    return a.playCount > b.playCount
                }
                return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
            }
        case .recentlyAdded:
            matching.sort { a, b in a.dateAdded > b.dateAdded }
        case .title:
            matching.sort { a, b in a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending }
        case .artist:
            matching.sort { a, b in
                if a.artist != b.artist {
                    return a.artist.localizedCaseInsensitiveCompare(b.artist) == .orderedAscending
                }
                return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
            }
        case .year:
            matching.sort { a, b in
                if a.year != b.year {
                    return a.year < b.year
                }
                return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
            }
        case .rating:
            matching.sort { a, b in
                if a.rating != b.rating {
                    return a.rating > b.rating
                }
                return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
            }
        case .random:
            matching.shuffle()
        }

        if let limit = limit, limit > 0, matching.count > limit {
            matching = Array(matching.prefix(limit))
        }

        return matching.map { $0.id }
    }

    // MARK: - Factory Presets

    public static func recentlyAdded(id: UInt32, days: Int = 30, limit: Int? = 100) -> SmartPlaylistDefinition {
        SmartPlaylistDefinition(
            id: id,
            preset: .recentlyAdded,
            matchAllRules: true,
            rules: [
                SmartRule(field: .dateAddedDays, op: .lessThanOrEqual, intValue: days)
            ],
            limit: limit,
            sortBy: .recentlyAdded
        )
    }

    public static func mostPlayed(id: UInt32, limit: Int = 50) -> SmartPlaylistDefinition {
        SmartPlaylistDefinition(
            id: id,
            preset: .mostPlayed,
            matchAllRules: true,
            rules: [
                SmartRule(field: .playCount, op: .greaterThanOrEqual, intValue: 1)
            ],
            limit: limit,
            sortBy: .mostPlayed
        )
    }

    public static func fiveStars(id: UInt32) -> SmartPlaylistDefinition {
        SmartPlaylistDefinition(
            id: id,
            preset: .fiveStars,
            matchAllRules: true,
            rules: [
                SmartRule(field: .rating, op: .greaterThanOrEqual, intValue: 100)
            ],
            limit: nil,
            sortBy: .artist
        )
    }

    public static func eightiesNineties(id: UInt32, startYear: Int = 1980, endYear: Int = 1999) -> SmartPlaylistDefinition {
        SmartPlaylistDefinition(
            id: id,
            preset: .eightiesNineties,
            matchAllRules: true,
            rules: [
                SmartRule(field: .year, op: .inRange, intValue: startYear, intValueSecondary: endYear)
            ],
            limit: nil,
            sortBy: .year
        )
    }
}
