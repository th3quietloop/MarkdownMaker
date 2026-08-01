import Foundation
import PDFKit
import AppKit

actor ConversionEngine {
    static let shared = ConversionEngine()

    private init() {}

    func convertText(_ text: String, options: ConversionOptions = ConversionOptions()) async -> Result<String, ConversionError> {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return .failure(.empty)
        }

        let detected = FormatDetector.detect(text)
        let markdown: String
        switch detected {
        case .markdown:
            markdown = text
        case .html:
            markdown = HTMLToMarkdown.convert(text, options: options)
        case .rtf:
            if let data = text.data(using: .utf8) {
                markdown = await MainActor.run {
                    guard let attr = try? NSAttributedString(
                        data: data,
                        options: [.documentType: NSAttributedString.DocumentType.rtf],
                        documentAttributes: nil
                    ) else {
                        return text
                    }
                    return AttributedStringToMarkdown.convert(attr)
                }
            } else {
                markdown = text
            }
        case .plain:
            markdown = text
        }

        return .success(applyFrontmatter(to: markdown, source: nil, options: options))
    }

    func convertFile(
        at url: URL,
        options: ConversionOptions = ConversionOptions(),
        progress: ConversionProgressHandler? = nil
    ) async -> Result<String, ConversionError> {
        let ext = url.pathExtension.lowercased()
        let started = Date()
        let report: ConversionProgressHandler = { p in progress?(p) }
        do {
            try Task.checkCancellation()
            report(ConversionProgress(phase: .opening, current: 0, total: 0, phaseLabel: "Opening file", startedAt: started))

            let markdown: String
            switch ext {
            case "txt":
                markdown = try Self.readUTF8(url: url)
            case "md", "markdown", "mdown", "mkd":
                markdown = try Self.readUTF8(url: url)
            case "pdf":
                // PDFKit's loader can take seconds for huge PDFs. Hop off the actor
                // so we don't pin the actor's queue, and check cancellation between phases.
                markdown = try await Self.extractPDF(at: url, started: started, progress: report)
            case "html", "htm", "xhtml":
                report(ConversionProgress(phase: .parsing, current: 0, total: 0, phaseLabel: "Parsing HTML", startedAt: started))
                let html = try Self.readUTF8(url: url)
                try Task.checkCancellation()
                report(ConversionProgress(phase: .formatting, current: 0, total: 0, phaseLabel: "Converting to Markdown", startedAt: started))
                markdown = HTMLToMarkdown.convert(html, options: options)
            case "rtf":
                report(ConversionProgress(phase: .parsing, current: 0, total: 0, phaseLabel: "Reading rich text", startedAt: started))
                let data = try Data(contentsOf: url)
                try Task.checkCancellation()
                markdown = await MainActor.run { RTFConverter.convert(data: data, isRTFD: false) }
            case "rtfd":
                report(ConversionProgress(phase: .parsing, current: 0, total: 0, phaseLabel: "Reading rich text bundle", startedAt: started))
                markdown = await MainActor.run { RTFConverter.convertRTFD(at: url) }
            case "doc", "docx", "odt":
                let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
                let scaledTimeout = Self.scaledTimeout(base: options.subprocessTimeout, max: options.subprocessTimeoutMax, bytes: bytes)
                report(ConversionProgress(phase: .parsing, current: 0, total: 0, phaseLabel: "Parsing Word document", startedAt: started))
                let html = try await TextUtilService.convert(url: url, to: .html, timeout: scaledTimeout)
                try Task.checkCancellation()
                report(ConversionProgress(phase: .formatting, current: 0, total: 0, phaseLabel: "Converting to Markdown", startedAt: started))
                markdown = HTMLToMarkdown.convert(html, options: options)
            case "json", "yaml", "yml", "xml", "csv", "tsv":
                let text = try Self.readUTF8(url: url)
                markdown = "```\(ext)\n\(text)\n```\n"
            default:
                if let text = try? Self.readUTF8(url: url) {
                    markdown = text
                } else {
                    return .failure(.unsupportedFile("Unsupported format: .\(ext)"))
                }
            }

            try Task.checkCancellation()
            return .success(applyFrontmatter(to: markdown, source: url, options: options))
        } catch is CancellationError {
            return .failure(.cancelled)
        } catch let error as ConversionError {
            return .failure(error)
        } catch {
            return .failure(.readError(error.localizedDescription))
        }
    }

    /// Adds 10 s for every 10 MB of input, on top of the base timeout, capped at `cap`.
    private static func scaledTimeout(base: TimeInterval, max cap: TimeInterval, bytes: Int64) -> TimeInterval {
        let mb = Double(bytes) / (1024 * 1024)
        let extra = (mb / 10.0) * 10.0
        return min(cap, base + extra)
    }

    private static func extractPDF(at url: URL, started: Date, progress: @escaping ConversionProgressHandler) async throws -> String {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<String, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                progress(ConversionProgress(phase: .opening, current: 0, total: 0, phaseLabel: "Opening PDF", startedAt: started))
                guard let doc = PDFDocument(url: url) else {
                    cont.resume(throwing: ConversionError.readError("PDF could not be opened."))
                    return
                }
                let total = doc.pageCount
                progress(ConversionProgress(phase: .parsing, current: 0, total: total, phaseLabel: "Reading PDF", startedAt: started))
                let text = PDFExtractor.extract(from: doc) { current, total in
                    // Throttle: only report every 4th page or last page so we don't spam the main actor
                    if current % 4 == 0 || current == total {
                        progress(ConversionProgress(phase: .parsing, current: current, total: total, phaseLabel: "Reading PDF", startedAt: started))
                    }
                }
                progress(ConversionProgress(phase: .formatting, current: 0, total: 0, phaseLabel: "Cleaning up", startedAt: started))
                cont.resume(returning: text)
            }
        }
    }

    private static func readUTF8(url: URL) throws -> String {
        let data = try Data(contentsOf: url)
        if let s = String(data: data, encoding: .utf8) { return s }
        if let s = String(data: data, encoding: .utf16) { return s }
        if let s = String(data: data, encoding: .isoLatin1) { return s }
        throw ConversionError.readError("Could not decode \(url.lastPathComponent) as text.")
    }

    private func applyFrontmatter(to markdown: String, source: URL?, options: ConversionOptions) -> String {
        guard options.includeFrontmatter else { return markdown }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        let date = formatter.string(from: Date())
        let title = source?.deletingPathExtension().lastPathComponent ?? "Untitled"
        let frontmatter = """
        ---
        title: \(escapeYAML(title))
        date: \(date)
        source: \(escapeYAML(source?.lastPathComponent ?? "clipboard"))
        ---

        """
        return frontmatter + markdown
    }

    private func escapeYAML(_ s: String) -> String {
        if s.contains(":") || s.contains("\"") || s.contains("'") || s.contains("\n") {
            let escaped = s.replacingOccurrences(of: "\"", with: "\\\"")
            return "\"\(escaped)\""
        }
        return s
    }
}
