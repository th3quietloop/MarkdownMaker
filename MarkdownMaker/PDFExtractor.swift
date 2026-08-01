import Foundation
import PDFKit

enum PDFExtractor {
    static func extract(from document: PDFDocument, progress: ((Int, Int) -> Void)? = nil) -> String {
        var output = ""
        let pageCount = document.pageCount

        for index in 0..<pageCount {
            guard let page = document.page(at: index) else {
                progress?(index + 1, pageCount)
                continue
            }
            if let text = page.string, !text.isEmpty {
                output += processPageText(text)
                if index < pageCount - 1 {
                    output += "\n\n"
                }
            }
            progress?(index + 1, pageCount)
        }

        output = collapseHyphenation(output)
        output = output.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
        output = output.replacingOccurrences(of: #"[ \t]{2,}"#, with: " ", options: .regularExpression)

        if let docTitle = document.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String,
           !docTitle.trimmingCharacters(in: .whitespaces).isEmpty {
            output = "# \(docTitle)\n\n" + output
        }

        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func processPageText(_ text: String) -> String {
        var lines = text.components(separatedBy: "\n")
        lines = lines.map { $0.trimmingCharacters(in: .whitespaces) }
        var output: [String] = []
        var paragraph: [String] = []

        for line in lines {
            if line.isEmpty {
                if !paragraph.isEmpty {
                    output.append(paragraph.joined(separator: " "))
                    paragraph.removeAll()
                }
                continue
            }

            if isLikelyHeading(line) {
                if !paragraph.isEmpty {
                    output.append(paragraph.joined(separator: " "))
                    paragraph.removeAll()
                }
                output.append(line)
                continue
            }

            if isListItem(line) {
                if !paragraph.isEmpty {
                    output.append(paragraph.joined(separator: " "))
                    paragraph.removeAll()
                }
                output.append(normalizeListItem(line))
                continue
            }

            paragraph.append(line)
        }
        if !paragraph.isEmpty {
            output.append(paragraph.joined(separator: " "))
        }

        return output.joined(separator: "\n\n")
    }

    private static func collapseHyphenation(_ text: String) -> String {
        text.replacingOccurrences(of: #"(\w)-\n(\w)"#, with: "$1$2", options: .regularExpression)
    }

    private static func isLikelyHeading(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty || trimmed.count > 80 { return false }
        if trimmed.hasSuffix(".") || trimmed.hasSuffix(",") || trimmed.hasSuffix(";") || trimmed.hasSuffix(":") { return false }

        // Latin-script ALL CAPS heading heuristic
        let letters = trimmed.filter { $0.isLetter }
        let cased = trimmed.filter { $0.isCased }
        if cased.count >= 3 {
            let uppers = cased.filter { $0.isUppercase }
            if uppers.count == cased.count && letters.count > 3 {
                return true
            }
        }

        // Numbered chapter / section headings (locale-agnostic prefix)
        if let regex = try? NSRegularExpression(pattern: #"^(Chapter|Section|Part|Appendix)\s+\w"#, options: .caseInsensitive),
           regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)) != nil {
            return true
        }
        // "1. Heading" or "1.2 Heading" with no trailing punctuation, short
        if let regex = try? NSRegularExpression(pattern: #"^\d+(\.\d+)*\.?\s+\S"#),
           regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)) != nil,
           trimmed.count < 60 {
            return true
        }
        return false
    }

    private static func isListItem(_ line: String) -> Bool {
        let patterns = [
            #"^[•·●○▪▫◦‣⁃]\s"#,
            #"^[-*]\s"#,
            #"^\d+[.)]\s"#,
            #"^[a-zA-Z][.)]\s"#
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern),
               regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil {
                return true
            }
        }
        return false
    }

    private static func normalizeListItem(_ line: String) -> String {
        var result = line
        if let regex = try? NSRegularExpression(pattern: #"^[•·●○▪▫◦‣⁃]\s*"#) {
            result = regex.stringByReplacingMatches(in: result, range: NSRange(result.startIndex..., in: result), withTemplate: "- ")
        }
        return result
    }
}

private extension Character {
    var isCased: Bool { self.isLetter && (self.isUppercase || self.isLowercase) }
}
