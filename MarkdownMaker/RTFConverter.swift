import Foundation
import AppKit

enum RTFConverter {
    static func convert(data: Data, isRTFD: Bool) -> String {
        let docType: NSAttributedString.DocumentType = isRTFD ? .rtfd : .rtf
        guard let attr = try? NSAttributedString(
            data: data,
            options: [.documentType: docType],
            documentAttributes: nil
        ) else {
            return String(data: data, encoding: .utf8) ?? ""
        }
        return AttributedStringToMarkdown.convert(attr)
    }

    static func convertRTFD(at url: URL) -> String {
        if let attr = try? NSAttributedString(
            url: url,
            options: [.documentType: NSAttributedString.DocumentType.rtfd],
            documentAttributes: nil
        ) {
            return AttributedStringToMarkdown.convert(attr)
        }
        return ""
    }
}
