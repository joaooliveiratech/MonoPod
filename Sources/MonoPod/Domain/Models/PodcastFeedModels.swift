import Foundation

public struct PodcastFeed: Identifiable, Sendable, Hashable {
    public let id: UUID
    public var title: String
    public var author: String
    public var feedDescription: String
    public var feedURL: URL
    public var artworkURL: URL?
    public var linkURL: URL?
    public var episodes: [PodcastEpisode]

    public init(
        id: UUID = UUID(),
        title: String = "",
        author: String = "",
        feedDescription: String = "",
        feedURL: URL,
        artworkURL: URL? = nil,
        linkURL: URL? = nil,
        episodes: [PodcastEpisode] = []
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.feedDescription = feedDescription
        self.feedURL = feedURL
        self.artworkURL = artworkURL
        self.linkURL = linkURL
        self.episodes = episodes
    }
}

public struct PodcastEpisode: Identifiable, Sendable, Hashable {
    public let id: String
    public var title: String
    public var episodeDescription: String
    public var pubDate: Date?
    public var durationMs: Int
    public var enclosureURL: URL
    public var enclosureLength: Int64
    public var enclosureMimeType: String
    public var artworkURL: URL?
    public var seasonNumber: Int
    public var episodeNumber: Int
    public var isVideo: Bool

    public init(
        id: String,
        title: String,
        episodeDescription: String = "",
        pubDate: Date? = nil,
        durationMs: Int = 0,
        enclosureURL: URL,
        enclosureLength: Int64 = 0,
        enclosureMimeType: String = "audio/mpeg",
        artworkURL: URL? = nil,
        seasonNumber: Int = 0,
        episodeNumber: Int = 0,
        isVideo: Bool = false
    ) {
        self.id = id
        self.title = title
        self.episodeDescription = episodeDescription
        self.pubDate = pubDate
        self.durationMs = durationMs
        self.enclosureURL = enclosureURL
        self.enclosureLength = enclosureLength
        self.enclosureMimeType = enclosureMimeType
        self.artworkURL = artworkURL
        self.seasonNumber = seasonNumber
        self.episodeNumber = episodeNumber
        self.isVideo = isVideo
    }

    public var formattedDuration: String {
        guard durationMs > 0 else { return "—" }
        let totalSeconds = durationMs / 1000
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        } else {
            return String(format: "%d:%02d", minutes, seconds)
        }
    }

    public var formattedSize: String {
        guard enclosureLength > 0 else { return "—" }
        return ByteCountFormatter.string(fromByteCount: enclosureLength, countStyle: .file)
    }

    public var formattedDate: String {
        guard let pubDate else { return "—" }
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: pubDate)
    }
}

public struct PodcastShowInfo: Identifiable, Sendable, Hashable {
    public var id: String { name }
    public let name: String
    public let author: String
    public let tracks: [iPodTrack]

    public init(name: String, author: String, tracks: [iPodTrack]) {
        self.name = name
        self.author = author
        self.tracks = tracks
    }

    public var artworkTrack: iPodTrack? {
        tracks.first(where: { $0.hasArtwork || $0.artworkID > 0 }) ?? tracks.first
    }

    public var unplayedCount: Int {
        tracks.filter { $0.isUnplayed }.count
    }

    public var totalEpisodes: Int {
        tracks.count
    }

    public var hasVideo: Bool {
        tracks.contains { $0.isVideoPodcast }
    }
}

public struct PodcastSubscription: Identifiable, Sendable, Hashable, Codable {
    public let id: UUID
    public var title: String
    public var author: String
    public var feedURL: URL
    public var artworkURL: URL?
    public var dateAdded: Date
    public var lastChecked: Date?

    public init(
        id: UUID = UUID(),
        title: String,
        author: String,
        feedURL: URL,
        artworkURL: URL? = nil,
        dateAdded: Date = Date(),
        lastChecked: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.feedURL = feedURL
        self.artworkURL = artworkURL
        self.dateAdded = dateAdded
        self.lastChecked = lastChecked
    }
}
