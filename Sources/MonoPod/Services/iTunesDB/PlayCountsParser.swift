import Foundation

public struct PlayCountEntry: Sendable {
    public let index: Int
    public let playCount: Int
    public let bookmarkTimeMs: Int
    public let rating: Int
    public let lastPlayedDate: Date?

    public init(
        index: Int,
        playCount: Int,
        bookmarkTimeMs: Int,
        rating: Int,
        lastPlayedDate: Date? = nil
    ) {
        self.index = index
        self.playCount = playCount
        self.bookmarkTimeMs = bookmarkTimeMs
        self.rating = rating
        self.lastPlayedDate = lastPlayedDate
    }
}

public enum PlayCountsParser {
    private static let minimumEntryLength = 12
    private static let ratingEntryLength = 16

    public static func parse(data: Data) -> [PlayCountEntry] {
        let reader = BinaryReader(data: data)

        guard let magic = try? reader.readFourCC(), magic == "mhdp",
              let headerLength = try? reader.readUInt32(),
              let entryCount = try? reader.readUInt32(),
              let entryLength = try? reader.readUInt32(),
              Int(entryLength) >= minimumEntryLength else {
            return []
        }

        reader.seek(to: Int(headerLength))
        let stride = Int(entryLength)
        let readableCount = min(Int(entryCount), reader.remainingBytes / stride)

        var entries: [PlayCountEntry] = []
        entries.reserveCapacity(readableCount)
        for index in 0..<readableCount {
            let entryStart = reader.offset
            guard let playCount = try? reader.readUInt32(),
                  let lastPlayedTimestamp = try? reader.readUInt32(),
                  let bookmarkTimeMs = try? reader.readUInt32() else { break }
            let rating = stride >= ratingEntryLength ? (try? reader.readUInt32()) ?? 0 : 0

            entries.append(PlayCountEntry(
                index: index,
                playCount: Int(playCount),
                bookmarkTimeMs: Int(bookmarkTimeMs),
                rating: Int(rating),
                lastPlayedDate: MacEpoch.date(fromTimestamp: lastPlayedTimestamp)
            ))
            reader.seek(to: entryStart + stride)
        }

        return entries
    }

    public static func parseFile(at url: URL) -> [PlayCountEntry] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return parse(data: data)
    }
}
