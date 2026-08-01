import Foundation

enum DetectedFormat: Equatable {
    case plain, html, rtf, markdown
}

enum FormatDetector {
    static func detect(_ text: String) -> DetectedFormat {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .plain }

        if trimmed.hasPrefix("{\\rtf") || trimmed.hasPrefix("{\\rtfd") {
            return .rtf
        }

        let lower = trimmed.lowercased()
        let strongHTML = [
            "<!doctype html", "<html", "<head>", "<body", "<article", "<section",
            "<main", "<nav", "<header", "<footer"
        ]
        for indicator in strongHTML where lower.contains(indicator) {
            return .html
        }

        if let regex = try? NSRegularExpression(pattern: #"<[a-zA-Z][^<>]{0,200}>"#) {
            let range = NSRange(trimmed.startIndex..., in: trimmed)
            let matches = regex.matches(in: trimmed, range: range)
            let textLength = max(trimmed.count, 1)
            if matches.count >= 4 || (matches.count >= 2 && Double(matches.count) / Double(textLength) > 0.005) {
                return .html
            }
        }

        let markdownPatterns = [
            #"^#{1,6}\s"#,
            #"^[-*+]\s"#,
            #"^\d+\.\s"#,
            #"\*\*[^*\n]+\*\*"#,
            #"`[^`\n]+`"#,
            #"\[[^\]\n]+\]\([^)\n]+\)"#,
            #"^>\s"#,
            #"^```"#,
            #"^---$"#
        ]
        var hits = 0
        for pattern in markdownPatterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: .anchorsMatchLines) {
                let range = NSRange(trimmed.startIndex..., in: trimmed)
                if regex.firstMatch(in: trimmed, range: range) != nil {
                    hits += 1
                }
            }
        }
        if hits >= 2 {
            return .markdown
        }

        return .plain
    }
}
