import Foundation
import AppKit
import Observation

@MainActor
@Observable
final class ConversionStore {
    var pasteInput: String = ""
    var pasteOutput: String = ""
    var pasteError: String?
    var isPasteConverting: Bool = false

    var bulkFiles: [BulkItem] = []
    var isBulkProcessing: Bool = false
    var bulkProgress: (done: Int, total: Int) = (0, 0)
    var bulkConcurrency: Int = 4
    var bulkOutputMode: BulkOutputMode = .separate {
        didSet {
            guard bulkOutputMode != oldValue else { return }
            clearCombinedOutput()
            resetBulkStatuses()
        }
    }
    var combinedOutputURL: URL?
    var combinedOutputName: String?
    var combinedError: String?

    static let combinableExtensions: Set<String> = ["md", "markdown", "mdown", "mkd", "pdf"]
    static let combinableInputExtensions: Set<String> = combinableExtensions.union(["zip"])

    // File-Convert pane state lives here so it survives sidebar switching
    // (SwiftUI re-creates the destination view, which loses local @State).
    var fileConvertURL: URL?
    var fileConvertResult: String = ""
    var fileConvertDisplayed: String = ""
    var fileConvertIsProcessing: Bool = false
    var fileConvertError: String?
    var fileConvertProgress: ConversionProgress?
    private var _fileConvertTask: Task<Void, Never>?
    private var _fileRevealTask: Task<Void, Never>?
    private var bulkExtractionRoots: [URL] = []

    var fileConvertCurrentName: String? {
        fileConvertURL?.deletingPathExtension().lastPathComponent
    }

    func fileConvertStart(_ url: URL, force: Bool = false, options: ConversionOptions = ConversionOptions(), bytes: Int64 = 0) {
        let realBytes = bytes > 0 ? bytes : (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        _fileConvertTask?.cancel()
        _fileRevealTask?.cancel()

        fileConvertURL = url
        fileConvertResult = ""
        fileConvertDisplayed = ""
        fileConvertError = nil
        fileConvertIsProcessing = true
        fileConvertProgress = nil

        _fileConvertTask = Task { [weak self] in
            // Use isolated capture so callbacks can write to self on the main actor.
            let result = await ConversionEngine.shared.convertFile(at: url, options: options) { [weak self] p in
                Task { @MainActor in self?.fileConvertProgress = p }
            }
            await MainActor.run {
                guard let self else { return }
                self.fileConvertIsProcessing = false
                self.fileConvertProgress = nil
                switch result {
                case .success(let text):
                    self.fileConvertResult = text
                    self.fileRevealStart(text)
                    if self.autoCopyOnConvert {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)
                    }
                    self.recordRecent(sourceURL: url, outputURL: nil, mode: .file, bytes: realBytes)
                case .failure(let error):
                    if case .cancelled = error { return }
                    self.fileConvertError = error.localizedDescription
                }
            }
        }
    }

    func fileConvertCancel() {
        _fileConvertTask?.cancel()
        _fileRevealTask?.cancel()
        fileConvertIsProcessing = false
        fileConvertProgress = nil
    }

    func fileConvertClear() {
        fileConvertCancel()
        fileConvertURL = nil
        fileConvertResult = ""
        fileConvertDisplayed = ""
        fileConvertError = nil
    }

    private func fileRevealStart(_ text: String) {
        let cap = 150_000
        let endIndex = text.index(text.startIndex, offsetBy: min(cap, text.count))
        let revealable = String(text[text.startIndex..<endIndex])
        let remainder = String(text[endIndex..<text.endIndex])
        _fileRevealTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let totalDuration: Double = 0.25
            let chunks = max(20, min(60, revealable.count / 200))
            let chunkSize = max(1, revealable.count / max(chunks, 1))
            let interval = totalDuration / Double(max(chunks, 1))
            var idx = revealable.startIndex
            self.fileConvertDisplayed = ""
            while idx < revealable.endIndex {
                if Task.isCancelled { self.fileConvertDisplayed = text; return }
                let next = revealable.index(idx, offsetBy: chunkSize, limitedBy: revealable.endIndex) ?? revealable.endIndex
                self.fileConvertDisplayed.append(contentsOf: revealable[idx..<next])
                idx = next
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            }
            self.fileConvertDisplayed = revealable + remainder
        }
    }

    private var pasteDebounceTask: Task<Void, Never>?
    private var bulkProcessingTask: Task<Void, Never>?

    var autoCopyOnConvert: Bool = false {
        didSet { UserDefaults.standard.set(autoCopyOnConvert, forKey: Keys.autoCopy) }
    }
    var preserveImages: Bool = true {
        didSet { UserDefaults.standard.set(preserveImages, forKey: Keys.preserveImages) }
    }
    var includeFrontmatter: Bool = false {
        didSet { UserDefaults.standard.set(includeFrontmatter, forKey: Keys.frontmatter) }
    }
    var defaultOutputFolderPath: String? {
        didSet { UserDefaults.standard.set(defaultOutputFolderPath, forKey: Keys.outputFolder) }
    }
    var bulkOutputFolderPath: String? {
        didSet { UserDefaults.standard.set(bulkOutputFolderPath, forKey: Keys.bulkOutputFolder) }
    }
    var hasSeenWelcome: Bool = false {
        didSet { UserDefaults.standard.set(hasSeenWelcome, forKey: Keys.welcome) }
    }
    func dismissWelcome() { hasSeenWelcome = true }

    var recents: [RecentItem] = [] {
        didSet { persistRecents() }
    }

    private static let recentsLimit = 50

    func recordRecent(sourceURL: URL, outputURL: URL?, mode: RecentItem.RecentMode, bytes: Int64 = 0) {
        let item = RecentItem(sourceURL: sourceURL, outputURL: outputURL, date: Date(), mode: mode, bytes: bytes)
        recents.insert(item, at: 0)
        if recents.count > Self.recentsLimit {
            recents.removeLast(recents.count - Self.recentsLimit)
        }
    }

    func removeRecent(id: UUID) {
        recents.removeAll { $0.id == id }
    }

    /// If a recent for this source already exists, attach the output URL.
    /// Avoids creating duplicate "saved" entries for the same conversion.
    func updateRecentOutput(forSource sourceURL: URL, outputURL: URL, bytes: Int64) {
        if let idx = recents.firstIndex(where: { $0.sourceURL == sourceURL && $0.outputURL == nil }) {
            var item = recents[idx]
            item = RecentItem(
                id: item.id,
                sourceURL: item.sourceURL,
                outputURL: outputURL,
                date: item.date,
                mode: item.mode,
                bytes: max(item.bytes, bytes)
            )
            recents[idx] = item
        } else {
            recordRecent(sourceURL: sourceURL, outputURL: outputURL, mode: .file, bytes: bytes)
        }
    }

    func clearRecents() {
        recents.removeAll()
    }

    private func persistRecents() {
        guard let data = try? JSONEncoder().encode(recents) else { return }
        UserDefaults.standard.set(data, forKey: Keys.recents)
    }

    private func loadRecents() {
        guard let data = UserDefaults.standard.data(forKey: Keys.recents),
              let decoded = try? JSONDecoder().decode([RecentItem].self, from: data) else { return }
        recents = decoded
    }

    var defaultOutputFolder: URL? {
        get {
            if let p = defaultOutputFolderPath { return URL(filePath: p) }
            return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        }
        set { defaultOutputFolderPath = newValue?.path(percentEncoded: false) }
    }

    var bulkOutputFolder: URL? {
        get {
            if let p = bulkOutputFolderPath { return URL(filePath: p) }
            return defaultOutputFolder
        }
        set { bulkOutputFolderPath = newValue?.path(percentEncoded: false) }
    }

    init() {
        let d = UserDefaults.standard
        self.autoCopyOnConvert = d.bool(forKey: Keys.autoCopy)
        self.preserveImages = d.object(forKey: Keys.preserveImages) as? Bool ?? true
        self.includeFrontmatter = d.bool(forKey: Keys.frontmatter)
        self.defaultOutputFolderPath = d.string(forKey: Keys.outputFolder)
        self.bulkOutputFolderPath = d.string(forKey: Keys.bulkOutputFolder)
        self.hasSeenWelcome = d.bool(forKey: Keys.welcome)
        loadRecents()
    }

    enum Keys {
        static let outputFolder = "MM_defaultOutputFolder"
        static let bulkOutputFolder = "MM_bulkOutputFolder"
        static let autoCopy = "MM_autoCopyOnConvert"
        static let preserveImages = "MM_preserveImages"
        static let frontmatter = "MM_frontmatter"
        static let welcome = "MM_hasSeenWelcome"
        static let recents = "MM_recents"
    }

    // MARK: - Quick paste

    func schedulePasteConversion() {
        pasteDebounceTask?.cancel()
        pasteDebounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(220))
            if Task.isCancelled { return }
            await self?.convertPasteInput()
        }
    }

    func convertPasteInput() async {
        let input = pasteInput
        if input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pasteOutput = ""
            pasteError = nil
            return
        }
        isPasteConverting = true
        pasteError = nil
        let result = await ConversionEngine.shared.convertText(input, options: currentOptions())
        isPasteConverting = false
        switch result {
        case .success(let markdown):
            pasteOutput = markdown
            if autoCopyOnConvert {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(markdown, forType: .string)
            }
        case .failure(let error):
            pasteError = error.localizedDescription
            pasteOutput = ""
        }
    }

    func clearPaste() {
        pasteDebounceTask?.cancel()
        pasteInput = ""
        pasteOutput = ""
        pasteError = nil
    }

    func pasteFromClipboard() {
        let pb = NSPasteboard.general

        if let rtfData = pb.data(forType: .rtf),
           let attr = try? NSAttributedString(
            data: rtfData,
            options: [.documentType: NSAttributedString.DocumentType.rtf],
            documentAttributes: nil
           ) {
            let md = AttributedStringToMarkdown.convert(attr)
            pasteInput = attr.string
            pasteOutput = md
            return
        }
        if let html = pb.string(forType: .html), !html.isEmpty {
            pasteInput = html
            schedulePasteConversion()
            return
        }
        if let str = pb.string(forType: .string) {
            pasteInput = str
            schedulePasteConversion()
        }
    }

    // MARK: - Bulk

    func addBulkFiles(_ urls: [URL], allowedExtensions: Set<String>? = nil) {
        let expanded = expandFolders(urls, allowedExtensions: allowedExtensions)
        let existing = Set(bulkFiles.map { $0.url })
        for url in expanded where !existing.contains(url) {
            var item = BulkItem(url: url)
            if let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) {
                item.bytes = bytes
            }
            bulkFiles.append(item)
        }
    }

    private func expandFolders(_ urls: [URL], allowedExtensions: Set<String>? = nil) -> [URL] {
        var output: [URL] = []
        for url in urls {
            if isZipArchive(url) {
                output.append(contentsOf: expandZipArchive(url, allowedExtensions: allowedExtensions))
                continue
            }

            if SupportedFormat.isPackageButTreatAsFile(url) {
                if isAllowedBulkURL(url, allowedExtensions: allowedExtensions) {
                    output.append(url)
                }
                continue
            }
            if SupportedFormat.isWalkableDirectory(url) {
                let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .isApplicationKey, .fileSizeKey]
                let opts: FileManager.DirectoryEnumerationOptions = [.skipsHiddenFiles]
                guard let enumerator = FileManager.default.enumerator(
                    at: url,
                    includingPropertiesForKeys: keys,
                    options: opts,
                    errorHandler: { _, _ in true }
                ) else { continue }
                for case let fileURL as URL in enumerator {
                    if fileURL.lastPathComponent == "__MACOSX" {
                        enumerator.skipDescendants()
                        continue
                    }
                    if fileURL.pathComponents.contains("__MACOSX") { continue }
                    if isZipArchive(fileURL) {
                        output.append(contentsOf: expandZipArchive(fileURL, allowedExtensions: allowedExtensions))
                        continue
                    }

                    if SupportedFormat.isPackageButTreatAsFile(fileURL) {
                        if isAllowedBulkURL(fileURL, allowedExtensions: allowedExtensions) {
                            output.append(fileURL)
                        }
                        enumerator.skipDescendants()
                        continue
                    }
                    let rv = try? fileURL.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .isApplicationKey])
                    if rv?.isApplication == true || rv?.isPackage == true {
                        enumerator.skipDescendants()
                        continue
                    }
                    if rv?.isDirectory == true { continue }
                    if isAllowedBulkURL(fileURL, allowedExtensions: allowedExtensions) {
                        output.append(fileURL)
                    }
                }
            } else if isAllowedBulkURL(url, allowedExtensions: allowedExtensions) {
                output.append(url)
            }
        }
        return output
    }

    private func isAllowedBulkURL(_ url: URL, allowedExtensions: Set<String>?) -> Bool {
        let ext = url.pathExtension.lowercased()
        if let allowedExtensions {
            return allowedExtensions.contains(ext)
        }
        return SupportedFormat.all.contains(ext)
    }

    private func isZipArchive(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "zip"
    }

    private func expandZipArchive(_ url: URL, allowedExtensions: Set<String>?) -> [URL] {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "MarkdownMakerZipImports", directoryHint: .isDirectory)
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let folderName = CombinedMarkdownNamer.sectionTitle(for: url)
        let destination = root.appending(path: folderName, directoryHint: .isDirectory)

        do {
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

            let process = Process()
            process.executableURL = URL(filePath: "/usr/bin/ditto")
            process.arguments = ["-x", "-k", url.path(percentEncoded: false), destination.path(percentEncoded: false)]
            try process.run()
            process.waitUntilExit()

            guard process.terminationStatus == 0 else {
                try? FileManager.default.removeItem(at: root)
                return []
            }

            bulkExtractionRoots.append(root)
            return expandFolders([destination], allowedExtensions: allowedExtensions)
        } catch {
            try? FileManager.default.removeItem(at: root)
            return []
        }
    }

    func clearBulk() {
        cancelBulk()
        bulkFiles.removeAll()
        bulkProgress = (0, 0)
        clearCombinedOutput()
        cleanupTemporaryFiles()
    }

    func clearCompleted() {
        bulkFiles.removeAll { $0.status == .completed }
        if bulkFiles.isEmpty { clearCombinedOutput() }
    }

    func removeBulkItem(_ id: UUID) {
        bulkFiles.removeAll { $0.id == id }
        if bulkFiles.isEmpty { clearCombinedOutput() }
    }

    func cancelBulk() {
        bulkProcessingTask?.cancel()
    }

    func processBulk() {
        guard let folder = bulkOutputFolder else { return }
        guard !isBulkProcessing else { return }
        bulkProcessingTask?.cancel()
        bulkProcessingTask = Task { [weak self] in
            guard let self else { return }
            switch self.bulkOutputMode {
            case .separate:
                await self.runBulk(outputFolder: folder)
            case .combined:
                await self.runCombinedBulk(outputFolder: folder)
            }
        }
    }

    private func runBulk(outputFolder: URL) async {
        isBulkProcessing = true
        defer { isBulkProcessing = false }
        clearCombinedOutput()

        let options = currentOptions()

        // Snapshot the work BEFORE handing off to the unstructured task group.
        // Anything that mutates bulkFiles after this is fine. We resolve by id.
        var pending: [(UUID, URL)] = []
        for item in bulkFiles where item.status != .completed {
            pending.append((item.id, item.url))
        }
        bulkProgress = (0, pending.count)

        for id in pending.map(\.0) {
            updateStatus(id: id, to: .processing, errorMessage: nil)
        }

        let workItems = pending
        let concurrency = options.concurrency

        await withTaskGroup(of: (UUID, Result<URL, ConversionError>).self) { group in
            var index = 0

            @Sendable func task(for id: UUID, url: URL) async -> (UUID, Result<URL, ConversionError>) {
                if Task.isCancelled {
                    return (id, .failure(.cancelled))
                }
                let result = await ConversionEngine.shared.convertFile(at: url, options: options)
                switch result {
                case .success(let markdown):
                    do {
                        let written = try await Self.writeAtomically(
                            markdown: markdown,
                            in: outputFolder,
                            baseName: url.deletingPathExtension().lastPathComponent
                        )
                        return (id, .success(written))
                    } catch {
                        return (id, .failure(.conversionFailed(error.localizedDescription)))
                    }
                case .failure(let err):
                    return (id, .failure(err))
                }
            }

            while index < workItems.count && index < concurrency {
                let (id, url) = workItems[index]
                group.addTask { await task(for: id, url: url) }
                index += 1
            }

            while let outcome = await group.next() {
                switch outcome.1 {
                case .success(let url):
                    markCompleted(id: outcome.0, outputURL: url)
                case .failure(let err):
                    if err == .cancelled {
                        updateStatus(id: outcome.0, to: .cancelled, errorMessage: nil)
                    } else {
                        updateStatus(id: outcome.0, to: .failed, errorMessage: err.localizedDescription)
                    }
                }
                bulkProgress.done += 1
                if Task.isCancelled { break }
                if index < workItems.count {
                    let (id, url) = workItems[index]
                    group.addTask { await task(for: id, url: url) }
                    index += 1
                }
            }

            if Task.isCancelled {
                group.cancelAll()
                while await group.next() != nil { }
            }
        }
    }

    private func runCombinedBulk(outputFolder: URL) async {
        isBulkProcessing = true
        defer { isBulkProcessing = false }

        clearCombinedOutput()
        let workItems = bulkFiles.map { (id: $0.id, url: $0.url, bytes: $0.bytes) }
        bulkProgress = (0, workItems.count)
        guard !workItems.isEmpty else { return }

        var options = currentOptions()
        options.includeFrontmatter = false
        var parts: [CombinedMarkdownPart] = []
        var combinedBytes: Int64 = 0

        for item in workItems {
            if Task.isCancelled {
                updateStatus(id: item.id, to: .cancelled, errorMessage: nil)
                bulkProgress.done += 1
                continue
            }

            guard Self.combinableExtensions.contains(item.url.pathExtension.lowercased()) else {
                updateStatus(
                    id: item.id,
                    to: .failed,
                    errorMessage: "Combined output supports Markdown and PDF files."
                )
                bulkProgress.done += 1
                continue
            }

            updateStatus(id: item.id, to: .processing, errorMessage: nil)
            let result = await ConversionEngine.shared.convertFile(at: item.url, options: options)

            switch result {
            case .success(let markdown):
                parts.append(CombinedMarkdownPart(
                    id: item.id,
                    url: item.url,
                    title: CombinedMarkdownNamer.sectionTitle(for: item.url),
                    markdown: markdown
                ))
                combinedBytes += item.bytes
                updateStatus(id: item.id, to: .completed, errorMessage: nil)
            case .failure(let error):
                if error == .cancelled {
                    updateStatus(id: item.id, to: .cancelled, errorMessage: nil)
                } else {
                    updateStatus(id: item.id, to: .failed, errorMessage: error.localizedDescription)
                }
            }

            bulkProgress.done += 1
        }

        guard !Task.isCancelled else { return }
        guard !parts.isEmpty else {
            combinedError = "No Markdown could be combined."
            return
        }

        let baseName = CombinedMarkdownNamer.suggestedBaseName(for: workItems.map(\.url))
        let markdown = Self.combinedMarkdown(title: baseName, parts: parts)

        do {
            let written = try await Self.writeAtomically(markdown: markdown, in: outputFolder, baseName: baseName)
            combinedOutputURL = written
            combinedOutputName = written.lastPathComponent
            attachCombinedOutput(written, to: parts.map(\.id))
            if let first = parts.first {
                recordRecent(sourceURL: first.url, outputURL: written, mode: .bulk, bytes: combinedBytes)
            }
        } catch {
            combinedError = error.localizedDescription
            for part in parts {
                updateStatus(id: part.id, to: .failed, errorMessage: error.localizedDescription)
            }
        }
    }

    private func updateStatus(id: UUID, to status: BulkStatus, errorMessage: String?) {
        guard let idx = bulkFiles.firstIndex(where: { $0.id == id }) else { return }
        bulkFiles[idx].status = status
        bulkFiles[idx].errorMessage = errorMessage
        if status != .completed {
            bulkFiles[idx].outputURL = nil
        }
    }

    private func markCompleted(id: UUID, outputURL: URL) {
        guard let idx = bulkFiles.firstIndex(where: { $0.id == id }) else { return }
        bulkFiles[idx].status = .completed
        bulkFiles[idx].outputURL = outputURL
        bulkFiles[idx].errorMessage = nil
        recordRecent(sourceURL: bulkFiles[idx].url, outputURL: outputURL, mode: .bulk, bytes: bulkFiles[idx].bytes)
    }

    private func attachCombinedOutput(_ outputURL: URL, to ids: [UUID]) {
        let idSet = Set(ids)
        for idx in bulkFiles.indices where idSet.contains(bulkFiles[idx].id) {
            bulkFiles[idx].status = .completed
            bulkFiles[idx].outputURL = outputURL
            bulkFiles[idx].errorMessage = nil
        }
    }

    private func clearCombinedOutput() {
        combinedOutputURL = nil
        combinedOutputName = nil
        combinedError = nil
    }

    func cleanupTemporaryFiles() {
        for root in bulkExtractionRoots {
            try? FileManager.default.removeItem(at: root)
        }
        bulkExtractionRoots.removeAll()
    }

    private func resetBulkStatuses() {
        guard !isBulkProcessing else { return }
        for idx in bulkFiles.indices {
            bulkFiles[idx].status = .pending
            bulkFiles[idx].outputURL = nil
            bulkFiles[idx].errorMessage = nil
        }
        bulkProgress = (0, bulkFiles.count)
    }

    private static func combinedMarkdown(title: String, parts: [CombinedMarkdownPart]) -> String {
        var sections: [String] = ["# \(title)"]

        for part in parts {
            let body = part.markdown.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !body.isEmpty else { continue }
            sections.append("## \(part.title)\n\n\(body)")
        }

        return sections.joined(separator: "\n\n---\n\n") + "\n"
    }

    private static func writeAtomically(markdown: String, in folder: URL, baseName: String) async throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var attempt = 0
        while attempt < 1000 {
            let candidate: URL = attempt == 0
                ? folder.appending(path: "\(baseName).md", directoryHint: .notDirectory)
                : folder.appending(path: "\(baseName) \(attempt + 1).md", directoryHint: .notDirectory)
            do {
                try markdown.data(using: .utf8)?
                    .write(to: candidate, options: [.atomic, .withoutOverwriting])
                let coordinator = NSFileCoordinator(filePresenter: nil)
                var coordinationError: NSError?
                coordinator.coordinate(writingItemAt: candidate, options: [.forReplacing], error: &coordinationError) { _ in
                    // No-op; ensures sync engines are notified.
                }
                return candidate
            } catch CocoaError.fileWriteFileExists {
                attempt += 1
                continue
            } catch {
                throw error
            }
        }
        throw ConversionError.conversionFailed("Could not find a free filename in \(folder.lastPathComponent).")
    }

    private func currentOptions() -> ConversionOptions {
        ConversionOptions(
            preserveImages: preserveImages,
            includeFrontmatter: includeFrontmatter,
            concurrency: max(1, min(bulkConcurrency, 8))
        )
    }
}

private struct CombinedMarkdownPart {
    let id: UUID
    let url: URL
    let title: String
    let markdown: String
}

enum CombinedMarkdownNamer {
    private static let maxWords = 6
    private static let maxCharacters = 60
    private static let genericFolderNames: Set<String> = [
        "desktop", "documents", "downloads", "icloud drive", "markdownmaker"
    ]

    static func suggestedBaseName(for urls: [URL]) -> String {
        let stems = urls
            .map { cleanedTitle($0.deletingPathExtension().lastPathComponent) }
            .filter { !$0.isEmpty }
        guard let first = stems.first else { return "Combined Markdown" }

        if let commonPrefix = commonLeadingWords(in: stems) {
            return compact("\(commonPrefix) Combined")
        }

        if let folderName = sharedFolderName(for: urls) {
            return compact("\(folderName) Combined")
        }

        if stems.count == 1 {
            return compact(first)
        }

        return compact("\(first) + \(stems.count - 1) more")
    }

    static func sectionTitle(for url: URL) -> String {
        let title = cleanedTitle(url.deletingPathExtension().lastPathComponent)
        return title.isEmpty ? "Untitled" : title
    }

    private static func commonLeadingWords(in stems: [String]) -> String? {
        let tokenized = stems.map { $0.split(separator: " ").map(String.init) }
        guard let first = tokenized.first, !first.isEmpty else { return nil }

        var prefix: [String] = []
        for index in first.indices {
            let candidate = first[index]
            let lower = candidate.lowercased()
            guard tokenized.allSatisfy({ $0.indices.contains(index) && $0[index].lowercased() == lower }) else {
                break
            }
            prefix.append(candidate)
        }

        guard !prefix.isEmpty else { return nil }
        let joined = prefix.joined(separator: " ")
        if prefix.count >= 2 || joined.count >= 12 {
            return joined
        }
        return nil
    }

    private static func sharedFolderName(for urls: [URL]) -> String? {
        guard let firstFolder = urls.first?.deletingLastPathComponent() else { return nil }
        guard urls.allSatisfy({ $0.deletingLastPathComponent() == firstFolder }) else { return nil }
        let folderName = cleanedTitle(firstFolder.lastPathComponent)
        guard !folderName.isEmpty else { return nil }
        guard !genericFolderNames.contains(folderName.lowercased()) else { return nil }
        return folderName
    }

    private static func cleanedTitle(_ raw: String) -> String {
        let invalidFilenameCharacters = CharacterSet(charactersIn: #"/:*?"<>|"#)
        return raw
            .replacingOccurrences(of: #"[_-]+"#, with: " ", options: .regularExpression)
            .components(separatedBy: invalidFilenameCharacters)
            .joined(separator: " ")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
    }

    private static func compact(_ raw: String) -> String {
        let normalized = cleanedTitle(raw)
        let words = normalized.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return "Combined Markdown" }

        let wordLimited = words.count > maxWords
            ? words.prefix(maxWords).joined(separator: " ")
            : normalized
        guard wordLimited.count > maxCharacters else { return wordLimited }

        var result = ""
        for word in words {
            let candidate = result.isEmpty ? word : "\(result) \(word)"
            if candidate.count > maxCharacters { break }
            result = candidate
        }
        return result.isEmpty ? String(wordLimited.prefix(maxCharacters)) : result
    }
}

enum MarkdownFileNaming {
    private static let fallbackBaseName = "Untitled"
    private static let maxTitleWords = 6
    private static let maxTitleCharacters = 60
    private static let markdownExtensions: Set<String> = ["md", "markdown", "mdown", "mkd"]

    static func suggestedMarkdownFileName(from markdown: String, fallbackBaseName: String = fallbackBaseName) -> String {
        let sourceTitle = titleCandidate(from: markdown) ?? fallbackBaseName
        let baseName = sanitizedBaseName(sourceTitle)
        return "\(baseName.isEmpty ? Self.fallbackBaseName : baseName).md"
    }

    static func markdownURL(for url: URL) -> URL {
        let ext = url.pathExtension.lowercased()
        if markdownExtensions.contains(ext) { return url }
        if ext.isEmpty { return url.appendingPathExtension("md") }
        return url.deletingPathExtension().appendingPathExtension("md")
    }

    private static func titleCandidate(from markdown: String) -> String? {
        let lines = markdown.components(separatedBy: .newlines)
        guard !lines.isEmpty else { return nil }

        var startIndex = 0
        if lines[0].trimmingCharacters(in: .whitespacesAndNewlines) == "---" {
            var frontmatterTitle: String?
            var closingIndex: Int?

            for index in lines.indices.dropFirst() {
                let line = lines[index].trimmingCharacters(in: .whitespacesAndNewlines)
                if line == "---" || line == "..." {
                    closingIndex = index
                    break
                }
                if line.lowercased().hasPrefix("title:") {
                    let rawTitle = line.dropFirst("title:".count)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    let cleaned = stripWrappingQuotes(String(rawTitle))
                    if !cleaned.isEmpty && cleaned.caseInsensitiveCompare(fallbackBaseName) != .orderedSame {
                        frontmatterTitle = cleaned
                    }
                }
            }

            if let frontmatterTitle { return frontmatterTitle }
            if let closingIndex { startIndex = closingIndex + 1 }
        }

        for line in lines.dropFirst(startIndex) {
            if let title = cleanedTitleLine(line) {
                return title
            }
        }

        return nil
    }

    private static func cleanedTitleLine(_ rawLine: String) -> String? {
        var title = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        guard !title.hasPrefix("```"), !title.hasPrefix("~~~"), !title.hasPrefix("<!--") else { return nil }

        while title.hasPrefix(">") {
            title.removeFirst()
            title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        title = title.replacingOccurrences(of: #"^#{1,6}\s+"#, with: "", options: .regularExpression)
        title = title.replacingOccurrences(of: #"^[-*+]\s+"#, with: "", options: .regularExpression)
        title = title.replacingOccurrences(of: #"^\d+[.)]\s+"#, with: "", options: .regularExpression)
        title = title.replacingOccurrences(of: #"^\[[ xX]\]\s+"#, with: "", options: .regularExpression)
        title = title.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)
        title = title.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        title = title.replacingOccurrences(of: #"[`*_~]+"#, with: "", options: .regularExpression)
        title = title.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        title = title.trimmingCharacters(in: .whitespacesAndNewlines)

        return title.isEmpty ? nil : title
    }

    private static func sanitizedBaseName(_ rawTitle: String) -> String {
        let trimmedTitle = compactTitle(rawTitle)
        let invalidFilenameCharacters = CharacterSet(charactersIn: #"/:*?"<>|"#)
        let trimmedCharacters = CharacterSet.whitespacesAndNewlines
            .union(invalidFilenameCharacters)
            .union(CharacterSet(charactersIn: "."))

        var baseName = trimmedTitle
            .components(separatedBy: invalidFilenameCharacters)
            .joined(separator: " ")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: trimmedCharacters)

        while baseName.contains("..") {
            baseName = baseName.replacingOccurrences(of: "..", with: ".")
        }

        return baseName
    }

    private static func compactTitle(_ rawTitle: String) -> String {
        let normalized = rawTitle
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let words = normalized.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return "" }

        let wordLimited = words.count > maxTitleWords
            ? words.prefix(maxTitleWords).joined(separator: " ")
            : normalized
        guard wordLimited.count > maxTitleCharacters else { return wordLimited }

        var compacted = ""
        for word in words {
            let candidate = compacted.isEmpty ? word : "\(compacted) \(word)"
            if candidate.count > maxTitleCharacters { break }
            compacted = candidate
        }

        if !compacted.isEmpty { return compacted }
        let endIndex = wordLimited.index(
            wordLimited.startIndex,
            offsetBy: min(maxTitleCharacters, wordLimited.count)
        )
        return String(wordLimited[..<endIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func stripWrappingQuotes(_ value: String) -> String {
        var result = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.count >= 2,
           let first = result.first,
           let last = result.last,
           (first == "\"" && last == "\"") || (first == "'" && last == "'") {
            result.removeFirst()
            result.removeLast()
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
