import Foundation
import AppKit

enum AttributedStringToMarkdown {
    static func convert(_ attr: NSAttributedString) -> String {
        if attr.length == 0 { return "" }

        let bodyPointSize = inferredBodyPointSize(in: attr)
        let nsString = attr.string as NSString
        var paragraphRanges: [NSRange] = []
        nsString.enumerateSubstrings(in: NSRange(location: 0, length: nsString.length),
                                     options: [.byParagraphs, .substringNotRequired]) { _, range, _, _ in
            paragraphRanges.append(range)
        }

        var output: [String] = []

        for range in paragraphRanges {
            let para = attr.attributedSubstring(from: range)
            let rendered = renderParagraph(para, bodyPointSize: bodyPointSize)

            if rendered.isEmpty {
                output.append("")
                continue
            }

            if looksLikeList(rendered) {
                let stripped = stripBullet(rendered)
                let prefix: String
                if isOrderedListLine(rendered) {
                    let token = rendered.split(whereSeparator: { !$0.isNumber }).first ?? "1"
                    prefix = "\(token). "
                } else {
                    prefix = "- "
                }
                output.append(prefix + stripped)
            } else {
                output.append(rendered)
            }
        }

        var joined = output.joined(separator: "\n\n")
        joined = joined.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
        return joined.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func renderParagraph(_ para: NSAttributedString, bodyPointSize: CGFloat) -> String {
        let plain = para.string.trimmingCharacters(in: .newlines)
        if plain.isEmpty { return "" }

        let firstAttrs = para.attributes(at: 0, effectiveRange: nil)
        var headerLevel = 0
        if let font = firstAttrs[.font] as? NSFont {
            let traits = font.fontDescriptor.symbolicTraits
            let size = font.pointSize
            let ratio = size / max(bodyPointSize, 1)
            if ratio > 1.7 { headerLevel = 1 }
            else if ratio > 1.45 { headerLevel = 2 }
            else if ratio > 1.25 { headerLevel = 3 }
            else if ratio > 1.12 { headerLevel = 4 }
            else if traits.contains(.bold) && plain.count < 80 && !plain.hasSuffix(".") {
                let style = firstAttrs[.paragraphStyle] as? NSParagraphStyle
                if (style?.headIndent ?? 0) == 0 {
                    headerLevel = 4
                }
            }
        }

        let inline = renderInline(para)
        let trimmed = inline.trimmingCharacters(in: .whitespaces)
        if headerLevel > 0 {
            return "\(String(repeating: "#", count: min(headerLevel, 6))) \(trimmed)"
        }
        return trimmed
    }

    private static func renderInline(_ attr: NSAttributedString) -> String {
        var result = ""
        let fullRange = NSRange(location: 0, length: attr.length)
        attr.enumerateAttributes(in: fullRange) { attrs, range, _ in
            var text = (attr.string as NSString).substring(with: range)
            if text.isEmpty { return }

            var bold = false
            var italic = false
            if let font = attrs[.font] as? NSFont {
                let traits = font.fontDescriptor.symbolicTraits
                bold = traits.contains(.bold)
                italic = traits.contains(.italic)
            }

            let strike = (attrs[.strikethroughStyle] as? Int ?? 0) != 0
            let isCode: Bool = {
                if let font = attrs[.font] as? NSFont {
                    let name = font.fontName.lowercased()
                    return name.contains("mono") || name.contains("courier") || name.contains("menlo") || name.contains("consolas")
                }
                return false
            }()

            var url: URL?
            if let l = attrs[.link] as? URL {
                url = l
            } else if let l = attrs[.link] as? NSURL {
                url = l as URL
            } else if let s = attrs[.link] as? String, let u = URL(string: s) {
                url = u
            }

            text = text.replacingOccurrences(of: "\r", with: "")

            if isCode {
                text = "`\(text)`"
            } else {
                if strike { text = "~~\(text)~~" }
                if bold && italic { text = "***\(text)***" }
                else if bold { text = "**\(text)**" }
                else if italic { text = "*\(text)*" }
            }

            if let url {
                text = "[\(text)](\(url.absoluteString))"
            }

            result += text
        }
        return result
    }

    private static func inferredBodyPointSize(in attr: NSAttributedString) -> CGFloat {
        var counts: [CGFloat: Int] = [:]
        attr.enumerateAttribute(.font, in: NSRange(location: 0, length: attr.length)) { value, range, _ in
            guard let font = value as? NSFont else { return }
            counts[font.pointSize, default: 0] += range.length
        }
        if let mode = counts.max(by: { $0.value < $1.value })?.key {
            return mode
        }
        return NSFont.systemFontSize
    }

    private static func looksLikeList(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return false }
        let bulletChars: Set<Character> = ["•", "·", "●", "○", "▪", "▫", "◦", "‣", "⁃"]
        if let first = trimmed.first, bulletChars.contains(first) {
            return true
        }
        return isOrderedListLine(trimmed)
    }

    private static func isOrderedListLine(_ text: String) -> Bool {
        let pattern = #"^\d+[.)]\s"#
        return (try? NSRegularExpression(pattern: pattern))?
            .firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func stripBullet(_ text: String) -> String {
        var result = text
        let patterns = [
            #"^[•·●○▪▫◦‣⁃]\s*"#,
            #"^\d+[.)]\s*"#
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                result = regex.stringByReplacingMatches(in: result, range: NSRange(result.startIndex..., in: result), withTemplate: "")
                break
            }
        }
        return result
    }
}
