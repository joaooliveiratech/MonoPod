import Foundation

public struct VideoChapter: Sendable, Identifiable, Equatable {
    public let id: UUID
    public var title: String
    public var startTime: TimeInterval
    public var endTime: TimeInterval

    public init(id: UUID = UUID(), title: String, startTime: TimeInterval, endTime: TimeInterval) {
        self.id = id
        self.title = title
        self.startTime = startTime
        self.endTime = endTime
    }
}

public enum ChapterService {

    /// Generates automatic chapter markers at fixed intervals (e.g. every 5 or 10 minutes)
    public static func generateAutomaticChapters(
        totalDuration: TimeInterval,
        intervalMinutes: Int = 10,
        chapterPrefix: String = "Capítulo"
    ) -> [VideoChapter] {
        guard totalDuration > 60.0 else { return [] }

        let intervalSeconds = max(60.0, Double(intervalMinutes) * 60.0)
        var chapters: [VideoChapter] = []
        var currentTime: TimeInterval = 0.0
        var chapterIndex = 1

        while currentTime < totalDuration {
            let nextTime = min(totalDuration, currentTime + intervalSeconds)
            chapters.append(VideoChapter(
                title: "\(chapterPrefix) \(chapterIndex)",
                startTime: currentTime,
                endTime: nextTime
            ))
            currentTime = nextTime
            chapterIndex += 1
        }

        return chapters
    }

    public static func generateFFMetadata(chapters: [VideoChapter], title: String = "") -> String {
        var lines = [
            ";FFMETADATA1",
            "title=\(escapeFFMetadata(title))"
        ]

        for chapter in chapters {
            let startMs = Int(chapter.startTime * 1000.0)
            let endMs = Int(chapter.endTime * 1000.0)

            lines.append("")
            lines.append("[CHAPTER]")
            lines.append("TIMEBASE=1/1000")
            lines.append("START=\(startMs)")
            lines.append("END=\(endMs)")
            lines.append("title=\(escapeFFMetadata(chapter.title))")
        }

        return lines.joined(separator: "\n") + "\n"
    }

    private static func escapeFFMetadata(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "=", with: "\\=")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: "#", with: "\\#")
            .replacingOccurrences(of: "\n", with: "\\\n")
    }

    /// Parses text-based chapter markers (e.g. '00:00:00 Intro\n00:05:00 Chapter 2')
    public static func parseChaptersFromText(_ text: String, totalDuration: TimeInterval) -> [VideoChapter] {
        let lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        var parsed: [(time: TimeInterval, title: String)] = []

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let parts = trimmed.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            guard parts.count >= 2 else { continue }

            let timeStr = String(parts[0])
            let titleStr = String(parts[1]).trimmingCharacters(in: .whitespaces)

            if let time = SubtitleService.parseTimestamp(timeStr) {
                parsed.append((time, titleStr))
            }
        }

        guard !parsed.isEmpty else { return [] }

        // Sort by time
        parsed.sort { $0.time < $1.time }

        var chapters: [VideoChapter] = []
        for i in 0..<parsed.count {
            let start = parsed[i].time
            let end = (i + 1 < parsed.count) ? parsed[i + 1].time : totalDuration
            chapters.append(VideoChapter(
                title: parsed[i].title,
                startTime: start,
                endTime: max(start + 1.0, end)
            ))
        }

        return chapters
    }
}
