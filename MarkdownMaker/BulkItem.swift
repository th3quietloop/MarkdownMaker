import Foundation

struct BulkItem: Identifiable, Equatable, Sendable {
    let id = UUID()
    let url: URL
    var status: BulkStatus = .pending
    var outputURL: URL? = nil
    var errorMessage: String? = nil
    var bytes: Int64 = 0
}

enum BulkStatus: Equatable, Sendable {
    case pending
    case processing
    case completed
    case failed
    case cancelled
}

enum BulkOutputMode: String, CaseIterable, Identifiable, Sendable {
    case separate
    case combined

    var id: String { rawValue }
}

enum SupportedFormat {
    static let textBased: Set<String> = [
        "txt", "md", "markdown", "mdown", "mkd",
        "html", "htm", "xhtml",
        "rtf",
        "json", "yaml", "yml", "csv", "tsv",
        "xml"
    ]

    static let bundleBased: Set<String> = ["rtfd", "docx", "pages", "key", "numbers", "app", "framework", "bundle"]
    static let documentBased: Set<String> = ["pdf", "doc", "odt", "epub"]

    static var all: Set<String> {
        textBased.union(bundleBased).union(documentBased).subtracting(["app", "framework", "bundle", "pages", "key", "numbers"])
    }

    static func isPackageButTreatAsFile(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return ext == "rtfd" || ext == "docx" || ext == "pages" || ext == "key" || ext == "numbers"
    }

    static func isWalkableDirectory(_ url: URL) -> Bool {
        guard let resourceValues = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .isApplicationKey])
        else { return false }
        if resourceValues.isApplication == true { return false }
        if resourceValues.isPackage == true { return false }
        return resourceValues.isDirectory == true
    }

    static func icon(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "pdf": return "doc.fill"
        case "html", "htm", "xhtml": return "chevron.left.forwardslash.chevron.right"
        case "rtf", "rtfd": return "doc.richtext"
        case "doc", "docx", "odt": return "doc.text"
        case "txt": return "doc.plaintext"
        case "md", "markdown", "mdown", "mkd": return "text.alignleft"
        case "epub": return "book.closed"
        case "json", "yaml", "yml", "xml": return "curlybraces"
        case "csv", "tsv": return "tablecells"
        default: return "doc"
        }
    }
}

struct ConversionOptions: Sendable {
    var preserveImages: Bool = true
    var includeFrontmatter: Bool = false
    var concurrency: Int = 4
    /// Base subprocess timeout. Effective timeout scales up with file size in
    /// ConversionEngine: +10s per 10 MB of input, capped at `subprocessTimeoutMax`.
    var subprocessTimeout: TimeInterval = 60
    var subprocessTimeoutMax: TimeInterval = 600
}

// MARK: - Conversion progress reporting

struct ConversionProgress: Sendable {
    enum Phase: Sendable, Equatable {
        case opening
        case parsing
        case formatting
        case finalizing
    }

    let phase: Phase
    let current: Int
    let total: Int
    let phaseLabel: String
    let startedAt: Date

    var fraction: Double {
        if total <= 0 { return 0 }
        return min(1.0, Double(current) / Double(total))
    }

    var isDeterminate: Bool { total > 0 }

    var elapsed: TimeInterval { Date().timeIntervalSince(startedAt) }

    /// Linear ETA based on elapsed and fraction. Returns nil before enough samples.
    var estimatedRemaining: TimeInterval? {
        guard isDeterminate, fraction > 0.05, elapsed > 0.5 else { return nil }
        let perUnit = elapsed / fraction
        let remaining = perUnit - elapsed
        return remaining > 0 ? remaining : 0
    }
}

typealias ConversionProgressHandler = @Sendable (ConversionProgress) -> Void

enum FileSizeGate {
    /// Below this size we say nothing. The badge only appears above 300 MB.
    static let largeWarningThreshold: Int64 = 300 * 1024 * 1024
    /// Above this we show a stronger warning. (1 GB)
    static let veryLargeWarningThreshold: Int64 = 1024 * 1024 * 1024

    /// Rough text-extraction RAM estimate. PDFs blow up to ~6x file size during parsing.
    static func estimatedRAM(for url: URL, bytes: Int64) -> Int64 {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "pdf": return bytes * 6
        case "doc", "docx", "odt": return bytes * 3
        case "rtf", "rtfd": return bytes * 4
        default: return bytes * 2
        }
    }

    /// Returns the amount of physical RAM on this Mac, or 8 GB as a conservative default.
    static func physicalMemoryBytes() -> Int64 {
        Int64(ProcessInfo.processInfo.physicalMemory)
    }

    /// True if the estimated parse RAM is more than half of installed memory.
    static func isHazardous(for url: URL, bytes: Int64) -> Bool {
        let est = estimatedRAM(for: url, bytes: bytes)
        let total = physicalMemoryBytes()
        return est > (total / 2)
    }

    enum Severity { case ok, large, veryLarge, hazardous }

    static func severity(for url: URL, bytes: Int64) -> Severity {
        if isHazardous(for: url, bytes: bytes) { return .hazardous }
        if bytes >= veryLargeWarningThreshold { return .veryLarge }
        if bytes >= largeWarningThreshold { return .large }
        return .ok
    }
}

struct RecentItem: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    let sourceURL: URL
    let outputURL: URL?
    let date: Date
    let mode: RecentMode
    let bytes: Int64

    enum RecentMode: String, Codable, Sendable {
        case paste
        case file
        case bulk

        var label: String {
            switch self {
            case .paste: return "Paste"
            case .file: return "File"
            case .bulk: return "Bulk"
            }
        }
    }
}

enum ConversionError: LocalizedError, Equatable, Sendable {
    case unsupportedFile(String)
    case readError(String)
    case conversionFailed(String)
    case timeout(String)
    case cancelled
    case empty

    var errorDescription: String? {
        switch self {
        case .unsupportedFile(let msg): return msg
        case .readError(let msg): return "Could not read file: \(msg)"
        case .conversionFailed(let msg): return "Conversion failed: \(msg)"
        case .timeout(let msg): return "Timed out: \(msg)"
        case .cancelled: return "Cancelled."
        case .empty: return "No content to convert."
        }
    }
}
