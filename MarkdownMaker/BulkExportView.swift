import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct BulkExportView: View {
    @Environment(ConversionStore.self) private var store
    let isStandaloneWindow: Bool
    @State private var previewItem: BulkItem?
    @State private var previewMarkdown: String = ""

    var body: some View {
        @Bindable var store = store

        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                stepDrop
                outputModePicker
                stepFolder
                stepConvert
                fileListSection
            }
            .padding(.horizontal, Space.xxl)
            .padding(.top, Space.xxl)
            .padding(.bottom, Space.xl)
            .frame(maxWidth: 980, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onReceive(NotificationCenter.default.publisher(for: .mmRequestFolderPicker)) { _ in
            openFolderPanel()
        }
        .sheet(item: $previewItem) { item in
            BulkPreviewSheet(item: item, markdown: previewMarkdown) {
                previewItem = nil
            }
        }
    }

    // MARK: - Step 1: Drop

    private var stepDrop: some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: Space.s) {
            stepLabel(number: "1", title: "Drop files or folders")

            DropZone(
                title: store.bulkFiles.isEmpty
                    ? "Drop files here"
                    : "\(store.bulkFiles.count) file\(store.bulkFiles.count == 1 ? "" : "s") lined up",
                subtitle: store.bulkOutputMode == .combined
                    ? "Whole folders and ZIPs work too. Drag in Markdown and PDF files."
                    : "Whole folders work too. Drag in PDFs, DOCX, RTF, HTML, TXT.",
                systemImage: "tray.and.arrow.down.fill",
                isCompact: false,
                isHighlighted: !store.bulkFiles.isEmpty
            ) { urls in
                store.addBulkFiles(urls, allowedExtensions: allowedExtensionsForCurrentMode)
            } onChoose: {
                openFilePanel()
            }
            .frame(height: 130)
            .accessibilityIdentifier("bulk.dropzone")
        }
    }

    private var outputModePicker: some View {
        @Bindable var store = store
        return HStack(spacing: Space.s) {
            Picker("Output", selection: $store.bulkOutputMode) {
                Text("Separate files").tag(BulkOutputMode.separate)
                Text("One Markdown").tag(BulkOutputMode.combined)
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 360)
            .disabled(store.isBulkProcessing)

            Spacer()

            if store.bulkOutputMode == .combined, let error = store.combinedError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(TypeScale.captionMedium)
                    .foregroundStyle(.orange)
                    .lineLimit(1)
            }
        }
        .padding(Space.m)
        .cardSurface()
    }

    // MARK: - Step 2: Folder

    private var stepFolder: some View {
        @Bindable var store = store
        let folder = store.bulkOutputFolder
        return VStack(alignment: .leading, spacing: Space.s) {
            stepLabel(number: "2", title: store.bulkOutputMode == .combined ? "Pick where to save it" : "Pick where to save them")

            HStack(spacing: Space.s) {
                ZStack {
                    RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                        .fill((folder == nil ? Color.orange : Color.accentColor).opacity(0.16))
                    Image(systemName: folder == nil ? "questionmark.folder.fill" : "folder.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(folder == nil ? Color.orange : Color.accentColor)
                }
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 1) {
                    if let folder {
                        Text(displayPath(for: folder))
                            .font(TypeScale.bodySemibold)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(store.bulkOutputMode == .combined ? "The combined Markdown file will land here." : "Markdown files will land here.")
                            .font(TypeScale.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("No folder picked yet")
                            .font(TypeScale.bodySemibold)
                            .foregroundStyle(.orange)
                        Text("Pick once now and never think about it again.")
                            .font(TypeScale.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: Space.s)

                Button(folder == nil ? "Pick folder" : "Change") {
                    openFolderPanel()
                }
                .controlSize(.regular)
                .accessibilityIdentifier("bulk.chooseOutput")
            }
            .padding(Space.m)
            .cardSurface()
        }
    }

    // MARK: - Step 3: Convert

    private var stepConvert: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            stepLabel(number: "3", title: store.bulkOutputMode == .combined ? "Combine" : "Convert")

            HStack(spacing: Space.s) {
                progressBlock

                Spacer(minLength: Space.s)

                if store.bulkOutputMode == .combined, let outputURL = store.combinedOutputURL {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([outputURL])
                    } label: {
                        Label("Show", systemImage: "folder")
                    }
                    .controlSize(.regular)

                    Button {
                        NSWorkspace.shared.open(outputURL)
                    } label: {
                        Label("Open", systemImage: "doc.text")
                    }
                    .controlSize(.regular)
                }

                if store.isBulkProcessing {
                    Button {
                        store.cancelBulk()
                    } label: {
                        Label("Stop", systemImage: "stop.fill").bold()
                    }
                    .controlSize(.regular)
                    .accessibilityIdentifier("bulk.stop")
                } else {
                    Button {
                        store.processBulk()
                    } label: {
                        HStack(spacing: Space.xs) {
                            Text(primaryButtonLabel).bold()
                            if !primaryButtonDisabled {
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 11, weight: .heavy))
                            }
                        }
                        .frame(minWidth: 140)
                    }
                    .keyboardShortcut(.return)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.regular)
                    .disabled(primaryButtonDisabled)
                    .help(primaryButtonHelp)
                    .accessibilityIdentifier("bulk.convertAll")
                }
            }
            .padding(Space.m)
            .cardSurface()
        }
    }

    private var progressBlock: some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            HStack(spacing: Space.xs) {
                Text(progressTitle)
                    .font(TypeScale.bodySemibold)
                if failedCount > 0 {
                    Text("·").foregroundStyle(.tertiary)
                    Text("\(failedCount) need another try")
                        .font(TypeScale.body)
                        .foregroundStyle(.red)
                }
            }
            .monospacedDigit()
            ProgressView(value: progressValue)
                .frame(maxWidth: 320)
                .tint(failedCount > 0 ? .orange : .accentColor)
        }
    }

    private var progressTitle: String {
        let total = store.bulkFiles.count
        if total == 0 { return "Drop files to begin." }
        if let name = store.combinedOutputName, store.bulkOutputMode == .combined { return "Saved \(name)." }
        if store.isBulkProcessing {
            return store.bulkOutputMode == .combined
                ? "Combining \(min(store.bulkProgress.done + 1, total)) of \(total)…"
                : "Converting \(completedCount + 1) of \(total)…"
        }
        if store.bulkOutputMode == .combined, store.combinedError != nil { return "Could not combine files." }
        if completedCount == total { return store.bulkOutputMode == .combined ? "Ready to combine again." : "All \(total) done." }
        return "\(completedCount) of \(total) done"
    }

    private var primaryButtonLabel: String {
        if store.bulkFiles.isEmpty { return "Drop files first" }
        if store.bulkOutputFolder == nil { return "Pick a folder first" }
        if hasFailedItems { return "Try again" }
        return store.bulkOutputMode == .combined ? "Combine into one" : "Convert all"
    }

    private var primaryButtonDisabled: Bool {
        store.bulkFiles.isEmpty || store.bulkOutputFolder == nil
    }

    private var primaryButtonHelp: String {
        if store.bulkFiles.isEmpty { return "Drop some files into the zone above." }
        if store.bulkOutputFolder == nil { return "Choose where Markdown files should be saved." }
        return store.bulkOutputMode == .combined ? "Create one Markdown file (⏎)" : "Start converting (⏎)"
    }

    // MARK: - File list section

    @ViewBuilder
    private var fileListSection: some View {
        if !store.bulkFiles.isEmpty {
            VStack(alignment: .leading, spacing: Space.s) {
                HStack(alignment: .firstTextBaseline) {
                    SectionHeading("Queue", subtitle: "\(store.bulkFiles.count) source file\(store.bulkFiles.count == 1 ? "" : "s")")
                    Spacer()
                    Menu("More") {
                        Button("Clear all", role: .destructive) {
                            store.clearBulk()
                        }
                        .disabled(store.isBulkProcessing)
                        Button("Clear completed") {
                            store.clearCompleted()
                        }
                        .disabled(!hasCompleted)
                        Divider()
                        Button("Show output folder in Finder") {
                            if let folder = store.bulkOutputFolder {
                                NSWorkspace.shared.open(folder)
                            }
                        }
                        .disabled(store.bulkOutputFolder == nil)
                    }
                    .menuStyle(.borderlessButton)
                    .controlSize(.small)
                    .fixedSize()
                }

                VStack(spacing: 0) {
                    ForEach(store.bulkFiles) { item in
                        BulkRow(
                            item: item,
                            onRemove: { store.removeBulkItem(item.id) },
                            onPreview: { md in
                                self.previewMarkdown = md
                                self.previewItem = item
                            }
                        )
                        if item.id != store.bulkFiles.last?.id {
                            Rectangle()
                                .fill(Surface.separator.opacity(0.4))
                                .frame(height: 0.5)
                                .padding(.leading, 56)
                        }
                    }
                }
                .cardSurface()
            }
        }
    }

    // MARK: - Helpers

    @ViewBuilder
    private func stepLabel(number: String, title: String) -> some View {
        HStack(spacing: Space.xs) {
            Text(number)
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(Circle().fill(Color.accentColor))
            Text(title)
                .font(TypeScale.bodySemibold)
                .foregroundStyle(.primary)
            Spacer()
        }
    }

    private var completedCount: Int { store.bulkFiles.filter { $0.status == .completed }.count }
    private var failedCount: Int { store.bulkFiles.filter { $0.status == .failed }.count }
    private var hasCompleted: Bool { completedCount > 0 }
    private var hasFailedItems: Bool { failedCount > 0 }
    private var allowedExtensionsForCurrentMode: Set<String>? {
        store.bulkOutputMode == .combined ? ConversionStore.combinableInputExtensions : nil
    }

    private var progressValue: Double {
        let total = store.bulkFiles.count
        if total == 0 { return 0 }
        let processed = store.bulkFiles.filter { $0.status == .completed || $0.status == .failed || $0.status == .cancelled }.count
        return Double(processed) / Double(total)
    }

    private func displayPath(for url: URL) -> String {
        let path = url.path(percentEncoded: false)
        let home = NSHomeDirectory()
        let withTilde = path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
        let parts = withTilde.split(separator: "/")
        if parts.count > 3 {
            return ".../" + parts.suffix(3).joined(separator: "/")
        }
        return withTilde
    }

    private func openFilePanel() {
        @Bindable var store = store
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.title = store.bulkOutputMode == .combined ? "Choose Markdown, PDF, or ZIP files" : "Choose files or folders"
        if store.bulkOutputMode == .combined {
            panel.allowedContentTypes = [
                UTType(filenameExtension: "md") ?? .text,
                UTType(filenameExtension: "markdown") ?? .text,
                UTType(filenameExtension: "pdf") ?? .text,
                UTType(filenameExtension: "zip") ?? .data
            ]
        }
        if panel.runModal() == .OK {
            store.addBulkFiles(panel.urls, allowedExtensions: allowedExtensionsForCurrentMode)
        }
    }

    private func openFolderPanel() {
        @Bindable var store = store
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.title = "Choose output folder"
        if panel.runModal() == .OK {
            store.bulkOutputFolder = panel.url
        }
    }
}

// MARK: - Bulk row

struct BulkRow: View {
    let item: BulkItem
    let onRemove: () -> Void
    let onPreview: (String) -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: Space.s) {
            ZStack {
                RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                    .fill(iconBackground.opacity(0.16))
                Image(systemName: SupportedFormat.icon(for: item.url))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(iconBackground)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.url.lastPathComponent)
                    .font(TypeScale.body)
                    .lineLimit(1)
                Text(secondaryLine)
                    .font(TypeScale.caption)
                    .foregroundStyle(secondaryColor)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            statusIcon
                .frame(width: 22, alignment: .center)

            Group {
                if isHovered, item.status != .processing {
                    HStack(spacing: Space.xxs) {
                        if item.status == .completed, let outURL = item.outputURL {
                            Button {
                                if let md = try? String(contentsOf: outURL, encoding: .utf8) {
                                    onPreview(md)
                                }
                            } label: {
                                Image(systemName: "eye")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Preview Markdown")
                        }
                        Button {
                            onRemove()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        .help("Remove")
                    }
                } else {
                    Color.clear
                }
            }
            .frame(width: 48, alignment: .trailing)
        }
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.s)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .background(isHovered ? Color.gray.opacity(0.06) : Color.clear)
        .contextMenu {
            if let outURL = item.outputURL {
                Button("Show Markdown in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([outURL])
                }
                Button("Open Markdown") {
                    NSWorkspace.shared.open(outURL)
                }
                Divider()
            }
            Button("Show Source in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            }
            Divider()
            Button("Remove from Queue", role: .destructive) {
                onRemove()
            }
        }
    }

    private var iconBackground: Color {
        switch item.status {
        case .completed: return .green
        case .failed: return .red
        case .processing: return .accentColor
        case .pending: return .secondary
        case .cancelled: return .secondary
        }
    }

    private var secondaryLine: String {
        if let err = item.errorMessage { return err }
        if let outURL = item.outputURL { return "Saved as " + outURL.lastPathComponent }
        let parent = item.url.deletingLastPathComponent().lastPathComponent
        let size = ByteCountFormatter.string(fromByteCount: item.bytes, countStyle: .file)
        if item.bytes > 0 { return "\(parent) · \(size)" }
        return parent
    }

    private var secondaryColor: Color {
        if item.errorMessage != nil { return .red }
        if item.status == .completed { return .green }
        return .secondary
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch item.status {
        case .pending:
            Image(systemName: "circle")
                .foregroundStyle(.tertiary)
                .font(.system(size: 13))
        case .processing:
            ProgressView()
                .controlSize(.small)
                .scaleEffect(0.6)
        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .font(.system(size: 15))
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .font(.system(size: 13))
        case .cancelled:
            Image(systemName: "minus.circle")
                .foregroundStyle(.secondary)
                .font(.system(size: 13))
        }
    }
}

struct BulkPreviewSheet: View {
    let item: BulkItem
    let markdown: String
    let onDismiss: () -> Void
    @State private var copyState: ActionFeedback.State = .idle

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Space.s) {
                ZStack {
                    RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                        .fill(Color.accentColor.opacity(0.16))
                    Image(systemName: SupportedFormat.icon(for: item.url))
                        .foregroundStyle(Color.accentColor)
                        .font(.system(size: 13, weight: .semibold))
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 1) {
                    Text(item.outputURL?.lastPathComponent ?? item.url.lastPathComponent)
                        .font(TypeScale.bodySemibold)
                    if let url = item.outputURL {
                        Text("Already saved at \(displayPath(for: url))")
                            .font(TypeScale.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    } else {
                        Text("Preview only")
                            .font(TypeScale.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let url = item.outputURL {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: {
                        Label("Show in Finder", systemImage: "folder")
                    }
                    .controlSize(.small)
                }
                ActionFeedbackButton(state: $copyState, idleLabel: "Copy", busyLabel: "Copied", systemImage: "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(markdown, forType: .string)
                }
                Button("Done") { onDismiss() }
                    .keyboardShortcut(.escape, modifiers: [])
            }
            .padding(Space.m)
            .background(.bar)

            Divider()

            MarkdownPreview(markdown: markdown, placeholder: "")
                .background(Color(nsColor: .textBackgroundColor))
        }
        .frame(width: 600, height: 520)
    }

    private func displayPath(for url: URL) -> String {
        let path = url.path(percentEncoded: false)
        let home = NSHomeDirectory()
        if path.hasPrefix(home) { return "~" + path.dropFirst(home.count) }
        return path
    }
}
