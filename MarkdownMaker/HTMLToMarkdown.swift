import Foundation
import AppKit

enum HTMLToMarkdown {
    static func convert(_ html: String, options: ConversionOptions = ConversionOptions()) -> String {
        var output = html

        // Pre-decode escaped entities for any tags that arrived already escaped (so we don't re-create real tags later).
        // We do entity decoding LAST, on text content only, so escaped <script> in source stays escaped after we strip.

        output = stripBlock(output, tag: "script")
        output = stripBlock(output, tag: "style")
        output = stripBlock(output, tag: "head")
        output = stripBlock(output, tag: "noscript")
        output = stripBlock(output, tag: "iframe")
        output = stripBlock(output, tag: "svg")

        output = output.replacingOccurrences(of: #"<!--[\s\S]*?-->"#, with: "", options: .regularExpression)

        output = convertTables(output)
        output = convertCodeBlocks(output)
        output = convertHeadings(output)
        output = convertLists(output)

        output = replace(output, pattern: #"<blockquote\b[^>]*>([\s\S]*?)</blockquote>"#) { groups in
            var inner = groups[1]
            inner = inner.replacingOccurrences(of: #"<p\b[^>]*>"#, with: "", options: .regularExpression)
            inner = inner.replacingOccurrences(of: "</p>", with: "\n")
            inner = inner.replacingOccurrences(of: #"<br\b[^>]*/?>"#, with: "\n", options: .regularExpression)
            inner = inner.trimmingCharacters(in: .whitespacesAndNewlines)
            let quoted = inner.split(separator: "\n", omittingEmptySubsequences: false)
                .map { line in line.isEmpty ? ">" : "> \(line)" }
                .joined(separator: "\n")
            return "\n\n\(quoted)\n\n"
        }

        output = output.replacingOccurrences(
            of: #"<(strong|b)\b[^>]*>([\s\S]*?)</\1>"#,
            with: "**$2**",
            options: .regularExpression
        )

        output = output.replacingOccurrences(
            of: #"<(em|i)\b[^>]*>([\s\S]*?)</\1>"#,
            with: "*$2*",
            options: .regularExpression
        )

        output = output.replacingOccurrences(
            of: #"<(s|del|strike)\b[^>]*>([\s\S]*?)</\1>"#,
            with: "~~$2~~",
            options: .regularExpression
        )

        output = output.replacingOccurrences(
            of: #"<code\b[^>]*>([\s\S]*?)</code>"#,
            with: "`$1`",
            options: .regularExpression
        )

        output = replace(output, pattern: #"<a\b([^>]*?)>([\s\S]*?)</a>"#) { groups in
            let attrs = groups[1]
            let label = stripInnerTags(groups[2]).trimmingCharacters(in: .whitespacesAndNewlines)
            let href = firstAttribute(in: attrs, name: "href") ?? unquotedHref(in: attrs) ?? ""
            if href.isEmpty { return label }
            if label.isEmpty { return "<\(href)>" }
            return "[\(label)](\(href))"
        }

        if options.preserveImages {
            output = replace(output, pattern: #"<img\b[^>]*>"#) { groups in
                let tag = groups[0]
                let src = firstAttribute(in: tag, name: "src") ?? ""
                let alt = firstAttribute(in: tag, name: "alt") ?? ""
                let title = firstAttribute(in: tag, name: "title")
                if src.isEmpty { return "" }
                let titlePart = title.map { " \"\($0)\"" } ?? ""
                return "![\(alt)](\(src)\(titlePart))"
            }
        } else {
            output = output.replacingOccurrences(of: #"<img\b[^>]*>"#, with: "", options: .regularExpression)
        }

        output = output.replacingOccurrences(of: #"<hr\b[^>]*/?>"#, with: "\n\n---\n\n", options: .regularExpression)
        output = output.replacingOccurrences(of: #"<br\b[^>]*/?>"#, with: "  \n", options: .regularExpression)

        output = output.replacingOccurrences(of: #"<p\b[^>]*>"#, with: "\n\n", options: .regularExpression)
        output = output.replacingOccurrences(of: "</p>", with: "\n\n")

        output = output.replacingOccurrences(of: #"<div\b[^>]*>"#, with: "\n", options: .regularExpression)
        output = output.replacingOccurrences(of: "</div>", with: "\n")

        output = output.replacingOccurrences(of: #"<(span|font)\b[^>]*>"#, with: "", options: .regularExpression)
        output = output.replacingOccurrences(of: #"</(span|font)>"#, with: "", options: .regularExpression)

        output = output.replacingOccurrences(of: #"<u\b[^>]*>"#, with: "", options: .regularExpression)
        output = output.replacingOccurrences(of: "</u>", with: "")

        output = output.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)

        // Decode entities AFTER all tag processing. This is text content now, so any &lt;...&gt;
        // here becomes literal < > characters (which is correct and won't reintroduce tags).
        output = decodeEntities(output)

        output = output.replacingOccurrences(of: #"[ \t]{2,}"#, with: " ", options: .regularExpression)
        output = output.replacingOccurrences(of: #"\n[ \t]+"#, with: "\n", options: .regularExpression)
        output = output.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)

        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func stripBlock(_ text: String, tag: String) -> String {
        text.replacingOccurrences(
            of: "<\(tag)\\b[^>]*>[\\s\\S]*?</\(tag)>",
            with: "",
            options: .regularExpression
        )
    }

    private static func convertHeadings(_ text: String) -> String {
        var result = text
        for level in (1...6).reversed() {
            let prefix = String(repeating: "#", count: level)
            let pattern = "<h\(level)\\b[^>]*>([\\s\\S]*?)</h\(level)>"
            result = replace(result, pattern: pattern) { groups in
                let inner = stripInnerTags(groups[1])
                let collapsed = inner.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return "\n\n\(prefix) \(collapsed)\n\n"
            }
        }
        return result
    }

    private static func convertLists(_ text: String) -> String {
        var result = text
        result = replace(result, pattern: #"<ol\b[^>]*>([\s\S]*?)</ol>"#) { groups in
            return "\n\n" + renderListItems(groups[1], ordered: true) + "\n\n"
        }
        result = replace(result, pattern: #"<ul\b[^>]*>([\s\S]*?)</ul>"#) { groups in
            return "\n\n" + renderListItems(groups[1], ordered: false) + "\n\n"
        }
        return result
    }

    private static func renderListItems(_ inner: String, ordered: Bool) -> String {
        var items: [String] = []
        let pattern = #"<li\b[^>]*>([\s\S]*?)</li>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return inner
        }
        let nsString = inner as NSString
        let range = NSRange(location: 0, length: nsString.length)
        let matches = regex.matches(in: inner, range: range)
        for (idx, match) in matches.enumerated() {
            guard match.numberOfRanges > 1, let r = Range(match.range(at: 1), in: inner) else { continue }
            var content = String(inner[r])
            content = content.replacingOccurrences(of: #"<p\b[^>]*>"#, with: "", options: .regularExpression)
            content = content.replacingOccurrences(of: "</p>", with: "")
            content = stripInnerTags(content)
            content = content.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            content = content.trimmingCharacters(in: .whitespacesAndNewlines)
            let prefix = ordered ? "\(idx + 1). " : "- "
            items.append(prefix + content)
        }
        return items.joined(separator: "\n")
    }

    private static func convertCodeBlocks(_ text: String) -> String {
        replace(text, pattern: #"<pre\b[^>]*>([\s\S]*?)</pre>"#) { groups in
            var inner = groups[1]
            var language = ""
            if let codeOpen = firstMatch(in: inner, pattern: #"<code\b[^>]*>"#) {
                if let cls = firstAttribute(in: codeOpen, name: "class") {
                    for part in cls.split(separator: " ") {
                        if part.hasPrefix("language-") {
                            language = String(part.dropFirst("language-".count))
                            break
                        }
                        if part.hasPrefix("lang-") {
                            language = String(part.dropFirst("lang-".count))
                            break
                        }
                    }
                }
            }
            inner = inner.replacingOccurrences(of: #"<code\b[^>]*>"#, with: "", options: .regularExpression)
            inner = inner.replacingOccurrences(of: "</code>", with: "")
            inner = inner.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
            inner = decodeEntities(inner)
            inner = inner.trimmingCharacters(in: .whitespacesAndNewlines)
            return "\n\n```\(language)\n\(inner)\n```\n\n"
        }
    }

    private static func convertTables(_ text: String) -> String {
        replace(text, pattern: #"<table\b[^>]*>([\s\S]*?)</table>"#) { groups in
            let body = groups[1]
            var rows: [[String]] = []
            let rowRegex = try? NSRegularExpression(pattern: #"<tr\b[^>]*>([\s\S]*?)</tr>"#, options: .caseInsensitive)
            let rowMatches = rowRegex?.matches(in: body, range: NSRange(body.startIndex..., in: body)) ?? []
            for match in rowMatches {
                guard let r = Range(match.range(at: 1), in: body) else { continue }
                let rowContent = String(body[r])
                let cellRegex = try? NSRegularExpression(pattern: #"<(th|td)\b[^>]*>([\s\S]*?)</\1>"#, options: .caseInsensitive)
                let cellMatches = cellRegex?.matches(in: rowContent, range: NSRange(rowContent.startIndex..., in: rowContent)) ?? []
                var row: [String] = []
                for c in cellMatches {
                    guard let cr = Range(c.range(at: 2), in: rowContent) else { continue }
                    var cell = String(rowContent[cr])
                    cell = stripInnerTags(cell)
                        .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                        .replacingOccurrences(of: "|", with: "\\|")
                        .trimmingCharacters(in: .whitespaces)
                    row.append(cell)
                }
                if !row.isEmpty { rows.append(row) }
            }
            guard !rows.isEmpty else { return "" }
            let columnCount = rows.map { $0.count }.max() ?? 0
            var output = "\n\n"
            output += "| " + rows[0].padded(to: columnCount).joined(separator: " | ") + " |\n"
            output += "| " + Array(repeating: "---", count: columnCount).joined(separator: " | ") + " |\n"
            for row in rows.dropFirst() {
                output += "| " + row.padded(to: columnCount).joined(separator: " | ") + " |\n"
            }
            return output + "\n"
        }
    }

    private static func stripInnerTags(_ text: String) -> String {
        var result = text
        result = result.replacingOccurrences(
            of: #"<(strong|b)\b[^>]*>([\s\S]*?)</\1>"#,
            with: "**$2**",
            options: .regularExpression
        )
        result = result.replacingOccurrences(
            of: #"<(em|i)\b[^>]*>([\s\S]*?)</\1>"#,
            with: "*$2*",
            options: .regularExpression
        )
        result = result.replacingOccurrences(of: #"<code\b[^>]*>([\s\S]*?)</code>"#, with: "`$1`", options: .regularExpression)
        result = result.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        return decodeEntities(result).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func unquotedHref(in attrs: String) -> String? {
        let pattern = #"href\s*=\s*([^\s"'>]+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        let nsString = attrs as NSString
        guard let match = regex.firstMatch(in: attrs, range: NSRange(location: 0, length: nsString.length)),
              match.numberOfRanges > 1 else { return nil }
        return nsString.substring(with: match.range(at: 1))
    }

    private static func firstMatch(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        let nsString = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: nsString.length)) else { return nil }
        return nsString.substring(with: match.range)
    }

    private static func replace(_ text: String, pattern: String, transform: ([String]) -> String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            return text
        }
        let nsString = text as NSString
        let range = NSRange(location: 0, length: nsString.length)
        let matches = regex.matches(in: text, range: range)
        var result = text
        for match in matches.reversed() {
            var groups: [String] = []
            for i in 0..<match.numberOfRanges {
                let r = match.range(at: i)
                if r.location == NSNotFound {
                    groups.append("")
                } else {
                    groups.append(nsString.substring(with: r))
                }
            }
            let replacement = transform(groups)
            let nsResult = result as NSString
            result = nsResult.replacingCharacters(in: match.range, with: replacement)
        }
        return result
    }

    private static func firstAttribute(in tag: String, name: String) -> String? {
        let pattern = "\(name)\\s*=\\s*[\"']([^\"']*)[\"']"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        let nsString = tag as NSString
        guard let match = regex.firstMatch(in: tag, range: NSRange(location: 0, length: nsString.length)),
              match.numberOfRanges > 1 else { return nil }
        return nsString.substring(with: match.range(at: 1))
    }

    private static func decodeEntities(_ text: String) -> String {
        var result = text
        let entities: [(String, String)] = [
            ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"),
            ("&quot;", "\""), ("&apos;", "'"), ("&#39;", "'"),
            ("&nbsp;", " "), ("&mdash;", "—"), ("&ndash;", "–"),
            ("&hellip;", "…"), ("&laquo;", "«"), ("&raquo;", "»"),
            ("&copy;", "©"), ("&reg;", "®"), ("&trade;", "™"),
            ("&lsquo;", "‘"), ("&rsquo;", "’"),
            ("&ldquo;", "“"), ("&rdquo;", "”"),
            ("&bull;", "•"), ("&middot;", "·"),
            ("&times;", "×"), ("&divide;", "÷"),
            ("&deg;", "°"), ("&plusmn;", "±"),
            ("&larr;", "←"), ("&rarr;", "→"),
            ("&uarr;", "↑"), ("&darr;", "↓"),
            ("&harr;", "↔"), ("&euro;", "€"),
            ("&pound;", "£"), ("&yen;", "¥"),
            ("&cent;", "¢"), ("&sect;", "§"),
            ("&para;", "¶"), ("&dagger;", "†"),
            ("&Dagger;", "‡"), ("&permil;", "‰"),
            ("&prime;", "′"), ("&Prime;", "″"),
            ("&infin;", "∞"), ("&ne;", "≠"),
            ("&le;", "≤"), ("&ge;", "≥"),
            ("&sum;", "∑"), ("&prod;", "∏"),
            ("&radic;", "√"), ("&pi;", "π"),
            ("&micro;", "µ"), ("&alpha;", "α"),
            ("&beta;", "β"), ("&gamma;", "γ"),
            ("&delta;", "δ"), ("&Omega;", "Ω")
        ]
        for (entity, replacement) in entities {
            result = result.replacingOccurrences(of: entity, with: replacement)
        }
        if let regex = try? NSRegularExpression(pattern: #"&#(\d+);"#) {
            let nsString = result as NSString
            let matches = regex.matches(in: result, range: NSRange(location: 0, length: nsString.length))
            for match in matches.reversed() {
                guard let range = Range(match.range(at: 1), in: result),
                      let codepoint = UInt32(result[range]),
                      let scalar = Unicode.Scalar(codepoint) else { continue }
                let nsResult = result as NSString
                result = nsResult.replacingCharacters(in: match.range, with: String(Character(scalar)))
            }
        }
        if let regex = try? NSRegularExpression(pattern: #"&#x([0-9A-Fa-f]+);"#) {
            let nsString = result as NSString
            let matches = regex.matches(in: result, range: NSRange(location: 0, length: nsString.length))
            for match in matches.reversed() {
                guard let range = Range(match.range(at: 1), in: result),
                      let codepoint = UInt32(result[range], radix: 16),
                      let scalar = Unicode.Scalar(codepoint) else { continue }
                let nsResult = result as NSString
                result = nsResult.replacingCharacters(in: match.range, with: String(Character(scalar)))
            }
        }
        return result
    }
}

private extension Array where Element == String {
    func padded(to count: Int) -> [String] {
        if self.count >= count { return self }
        return self + Array(repeating: "", count: count - self.count)
    }
}
