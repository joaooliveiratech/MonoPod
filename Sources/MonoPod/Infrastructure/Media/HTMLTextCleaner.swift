import Foundation

public enum HTMLTextCleaner {
    private static let namedEntities: [String: String] = [
        "&amp;": "&",
        "&lt;": "<",
        "&gt;": ">",
        "&quot;": "\"",
        "&apos;": "'",
        "&#39;": "'",
        "&nbsp;": " ",
        "&mdash;": "—",
        "&ndash;": "–",
        "&hellip;": "…",
        "&lsquo;": "‘",
        "&rsquo;": "’",
        "&ldquo;": "“",
        "&rdquo;": "”",
        "&copy;": "©",
        "&reg;": "®",
        "&trade;": "™",
        "&bull;": "•"
    ]

    public static func clean(_ raw: String, preserveLineBreaks: Bool = true) -> String {
        guard !raw.isEmpty else { return "" }
        var text = raw

        if text.contains("<") && text.contains(">") {
            if preserveLineBreaks {
                text = text.replacingOccurrences(
                    of: #"(?i)<br\s*/?>"#,
                    with: "\n",
                    options: .regularExpression
                )
                text = text.replacingOccurrences(
                    of: #"(?i)</(p|div|li|h[1-6]|blockquote)>"#,
                    with: "\n",
                    options: .regularExpression
                )
                text = text.replacingOccurrences(
                    of: #"(?i)<li[^>]*>"#,
                    with: "• ",
                    options: .regularExpression
                )
            }
            text = text.replacingOccurrences(
                of: #"(?s)<(script|style)[^>]*>.*?</\1>"#,
                with: "",
                options: .regularExpression
            )
            text = text.replacingOccurrences(
                of: #"<[^>]+>"#,
                with: preserveLineBreaks ? "" : " ",
                options: .regularExpression
            )
        }

        if text.contains("&") {
            text = decodeEntities(in: text)
        }

        if preserveLineBreaks {
            text = text.replacingOccurrences(of: "\r\n", with: "\n")
            text = text.replacingOccurrences(of: "\r", with: "\n")
            let lines = text
                .components(separatedBy: "\n")
                .map { $0.replacingOccurrences(of: #"[ \t]+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
            var collapsed: [String] = []
            var previousEmpty = false
            for line in lines {
                if line.isEmpty {
                    if !previousEmpty && !collapsed.isEmpty {
                        collapsed.append("")
                    }
                    previousEmpty = true
                } else {
                    collapsed.append(line)
                    previousEmpty = false
                }
            }
            while collapsed.last?.isEmpty == true {
                collapsed.removeLast()
            }
            return collapsed.joined(separator: "\n")
        } else {
            return text
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    public static func stripSubtitleMarkup(_ raw: String) -> String {
        var text = raw.replacingOccurrences(
            of: #"\{\\[^}]*\}"#,
            with: "",
            options: .regularExpression
        )
        text = clean(text, preserveLineBreaks: true)
        return text
    }

    public static func decodeEntities(in input: String) -> String {
        var result = input
        for (entity, replacement) in namedEntities where result.contains(entity) {
            result = result.replacingOccurrences(of: entity, with: replacement)
        }

        guard result.contains("&#") else { return result }

        let pattern = #"&#(x[0-9A-Fa-f]+|\d+);"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return result }
        let ns = result as NSString
        let matches = regex.matches(in: result, range: NSRange(location: 0, length: ns.length))
        for match in matches.reversed() {
            let codeRange = match.range(at: 1)
            let codeStr = ns.substring(with: codeRange)
            let scalarValue: UInt32?
            if codeStr.hasPrefix("x") || codeStr.hasPrefix("X") {
                scalarValue = UInt32(codeStr.dropFirst(), radix: 16)
            } else {
                scalarValue = UInt32(codeStr, radix: 10)
            }
            if let value = scalarValue, let scalar = UnicodeScalar(value) {
                let swiftRange = Range(match.range, in: result)!
                result.replaceSubrange(swiftRange, with: String(scalar))
            }
        }
        return result
    }
}
