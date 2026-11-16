import Foundation

public struct SubtitleCue: Sendable, Identifiable, Equatable {
    public let id: Int
    public let startTime: TimeInterval
    public let endTime: TimeInterval
    public let text: String

    public init(id: Int, startTime: TimeInterval, endTime: TimeInterval, text: String) {
        self.id = id
        self.startTime = startTime
        self.endTime = endTime
        self.text = text
    }
}

public enum SubtitleService {

    /// Finds candidate .srt subtitle files in the same directory as the video file
    public static func findMatchingSubtitles(for videoURL: URL) -> [URL] {
        let parentDir = videoURL.deletingLastPathComponent()
        let videoBaseName = videoURL.deletingPathExtension().lastPathComponent.lowercased()

        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: parentDir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        let srtFiles = contents.filter { $0.pathExtension.lowercased() == "srt" }

        // Sort by match relevance: exact match first, language variants next
        return srtFiles.filter { srtURL in
            let srtBase = srtURL.deletingPathExtension().lastPathComponent.lowercased()
            return srtBase == videoBaseName || srtBase.hasPrefix(videoBaseName)
        }.sorted { a, b in
            let aName = a.deletingPathExtension().lastPathComponent.lowercased()
            let bName = b.deletingPathExtension().lastPathComponent.lowercased()
            if aName == videoBaseName { return true }
            if bName == videoBaseName { return false }
            // Prefer Portuguese subtitles
            let aIsPt = aName.contains(".pt") || aName.contains(".pob") || aName.contains(".por")
            let bIsPt = bName.contains(".pt") || bName.contains(".pob") || bName.contains(".por")
            if aIsPt != bIsPt { return aIsPt }
            return aName < bName
        }
    }

    /// Parses an SRT file into an array of SubtitleCue
    public static func parseSRT(at url: URL) throws -> [SubtitleCue] {
        let data = try Data(contentsOf: url)
        let content: String
        if let utf8 = String(data: data, encoding: .utf8) {
            content = utf8
        } else if let latin1 = String(data: data, encoding: .isoLatin1) {
            content = latin1
        } else {
            content = String(decoding: data, as: UTF8.self)
        }

        return parseSRTString(content)
    }

    /// Parses SRT text content
    public static func parseSRTString(_ rawText: String) -> [SubtitleCue] {
        // Clean BOM and standardize line endings
        var cleaned = rawText.replacingOccurrences(of: "\u{FEFF}", with: "")
        cleaned = cleaned.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")

        let blocks = cleaned.components(separatedBy: "\n\n")
        var cues: [SubtitleCue] = []

        for block in blocks {
            let lines = block.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
            guard lines.count >= 2 else { continue }

            var timeLineIndex = 1
            var cueID = Int(lines[0].trimmingCharacters(in: .whitespaces)) ?? cues.count + 1

            if !lines[0].contains("-->") && lines.count >= 2 && lines[1].contains("-->") {
                timeLineIndex = 1
            } else if lines[0].contains("-->") {
                timeLineIndex = 0
                cueID = cues.count + 1
            } else {
                continue
            }

            let timeParts = lines[timeLineIndex].components(separatedBy: "-->")
            guard timeParts.count == 2 else { continue }

            guard let start = parseTimestamp(timeParts[0]),
                  let end = parseTimestamp(timeParts[1]) else {
                continue
            }

            let textLines = lines[(timeLineIndex + 1)...]
            let text = textLines.joined(separator: "\n")
            let strippedText = stripHTMLTags(text).trimmingCharacters(in: .whitespacesAndNewlines)

            guard !strippedText.isEmpty else { continue }

            cues.append(SubtitleCue(id: cueID, startTime: start, endTime: end, text: strippedText))
        }

        return cues
    }

    /// Parses HH:MM:SS,mmm or HH:MM:SS.mmm into TimeInterval
    public static func parseTimestamp(_ raw: String) -> TimeInterval? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.replacingOccurrences(of: ",", with: ".").components(separatedBy: ":")
        guard parts.count == 3 else { return nil }

        guard let hours = Double(parts[0]),
              let minutes = Double(parts[1]),
              let seconds = Double(parts[2]) else {
            return nil
        }

        return (hours * 3600.0) + (minutes * 60.0) + seconds
    }

    /// Strips HTML formatting tags like <i>, <b>, <u>, <font color="...">
    public static func stripHTMLTags(_ input: String) -> String {
        return input.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
    }
}
