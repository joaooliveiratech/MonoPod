import Foundation

/// Reason why tracks are considered duplicates of each other.
public enum DuplicateMatchReason: Sendable, Hashable {
    /// Byte-for-byte identical file in /iPod_Control/Music/ (matching file size and cryptographic hash).
    case identicalFile(hash: String)
    /// Tracks share the same normalized title and have approximate durations (within a small tolerance).
    case sameTitleAndDuration(durationDeltaMs: Int)

    public var isIdenticalFile: Bool {
        if case .identicalFile = self { return true }
        return false
    }

    @MainActor
    public func label(loc: LocalizationManager) -> String {
        switch self {
        case .identicalFile:
            return loc.tr(.identicalFileMatch)
        case .sameTitleAndDuration(let delta):
            let seconds = Double(delta) / 1000.0
            if loc.language == .portuguese {
                return String(format: "Mesmo Título & Duração (±%.1fs)", seconds)
            } else {
                return String(format: "Same Title & Duration (±%.1fs)", seconds)
            }
        }
    }
}

/// An individual track entry in a duplicate group.
public struct DuplicateTrackItem: Identifiable, Sendable, Hashable {
    public var id: UInt32 { track.id }
    public var track: iPodTrack
    public var fileURL: URL?
    public var isKeeper: Bool
    public var isSelectedForRemoval: Bool
    public var matchReason: DuplicateMatchReason

    public init(
        track: iPodTrack,
        fileURL: URL? = nil,
        isKeeper: Bool = false,
        isSelectedForRemoval: Bool = false,
        matchReason: DuplicateMatchReason
    ) {
        self.track = track
        self.fileURL = fileURL
        self.isKeeper = isKeeper
        self.isSelectedForRemoval = isSelectedForRemoval
        self.matchReason = matchReason
    }

    public var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(track.fileSize), countStyle: .file)
    }

    public var qualityBadge: String {
        var parts: [String] = []
        if track.bitrate > 0 {
            parts.append("\(track.bitrate) kbps")
        }
        parts.append(track.fileFormat.uppercased())
        return parts.joined(separator: " • ")
    }
}

/// A cluster of duplicate tracks sharing identical audio files or matching title & duration.
public struct DuplicateGroup: Identifiable, Sendable, Hashable {
    public let id: UUID
    public var title: String
    public var artist: String
    public var matchReason: DuplicateMatchReason
    public var items: [DuplicateTrackItem]

    public init(
        id: UUID = UUID(),
        title: String,
        artist: String,
        matchReason: DuplicateMatchReason,
        items: [DuplicateTrackItem]
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.matchReason = matchReason
        self.items = items
    }

    /// The track designated to be preserved.
    public var keeperItem: DuplicateTrackItem? {
        items.first(where: { $0.isKeeper }) ?? items.first
    }

    /// Duplicate items currently marked for deletion.
    public var duplicatesMarkedForRemoval: [DuplicateTrackItem] {
        items.filter { !$0.isKeeper && $0.isSelectedForRemoval }
    }

    /// Total space reclaimable in this group from selected duplicates.
    public var reclaimableBytes: Int64 {
        duplicatesMarkedForRemoval.reduce(Int64(0)) { $0 + Int64($1.track.fileSize) }
    }

    public var formattedReclaimableSpace: String {
        ByteCountFormatter.string(fromByteCount: reclaimableBytes, countStyle: .file)
    }

    public var totalCopiesCount: Int {
        items.count
    }
}

/// Summary of a duplicate scan across the iPod library.
public struct DuplicateScanSummary: Sendable {
    public var totalTracksScanned: Int
    public var groups: [DuplicateGroup]

    public init(totalTracksScanned: Int = 0, groups: [DuplicateGroup] = []) {
        self.totalTracksScanned = totalTracksScanned
        self.groups = groups
    }

    public var totalGroupsCount: Int {
        groups.count
    }

    public var totalDuplicatesCount: Int {
        groups.reduce(0) { $0 + $1.duplicatesMarkedForRemoval.count }
    }

    public var totalPotentialSavingsBytes: Int64 {
        groups.reduce(Int64(0)) { $0 + $1.reclaimableBytes }
    }

    public var formattedSavings: String {
        ByteCountFormatter.string(fromByteCount: totalPotentialSavingsBytes, countStyle: .file)
    }
}

/// Result of executing duplicate tracks removal.
public struct DuplicateRemovalResult: Sendable {
    public var removedTrackCount: Int
    public var freedBytes: Int64
    public var failedTracks: [(trackID: UInt32, error: String)]

    public init(
        removedTrackCount: Int = 0,
        freedBytes: Int64 = 0,
        failedTracks: [(trackID: UInt32, error: String)] = []
    ) {
        self.removedTrackCount = removedTrackCount
        self.freedBytes = freedBytes
        self.failedTracks = failedTracks
    }

    public var formattedFreedBytes: String {
        ByteCountFormatter.string(fromByteCount: freedBytes, countStyle: .file)
    }
}
