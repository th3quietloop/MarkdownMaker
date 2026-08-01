import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct FileConvertView: View {
    @Environment(ConversionStore.self) private var store
    @State private var copyState: ActionFeedback.State = .idle
    @State private var saveState: ActionFeedback.State = .idle
    @State private var pendingHazardousURL: URL?
    @State private var showHazardousConfirm: Bool = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                fileSection
                outputSection
            }
            .padding(.horizontal, Space.xxl)
            .padding(.top, Space.xxl)
            .padding(.bottom, Space.xl)
            .frame(maxWidth: 880, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onReceive(NotificationCenter.default.publisher(for: .mmRequestFilePicker)) { _ in
            openPanel()
        }
        .confirmationDialog(
            hazardousDialogTitle,
            isPresented: $showHazardousConfirm,
            titleVisibility: .visible,
            presenting: pendingHazardousURL
        ) { url in
            Button("Convert anyway") {
                pendingHazardousURL = nil
                store.fileConvertStart(url, force: true)
            }
            Button("Cancel", role: .cancel) {
                pendingHazardousURL = nil
                store.fileConvertClear()
            }
        } message: { url in
            let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
            let est = FileSizeGate.estimatedRAM(for: url, bytes: bytes)
            let total = FileSizeGate.physicalMemoryBytes()
            Text("\(url.lastPathComponent) is \(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)). Converting it could need around \(ByteCountFormatter.string(fromByteCount: est, countStyle: .memory)) of memory on your \(ByteCountFormatter.string(fromByteCount: total, countStyle: .memory)) Mac. The app may be unresponsive while it works. You can cancel anytime.")
        }
    }

    private var hazardousDialogTitle: String {
        guard let url = pendingHazardousURL else { return "" }
        return "\(url.lastPathComponent) is very large"
    }

    @ViewBuilder
    private var fileSection: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            SectionHeading("Source", subtitle: store.fileConvertURL == nil ? "Drop a file or click to choose. We will turn it into Markdown." : nil)

            if let url = store.fileConvertURL {
                loadedFileCard(url: url)
            } else {
                emptyDropCard
            }
        }
    }

    private var emptyDropCard: some View {
        DropZone(
            title: "Drop a file",
            subtitle: "PDF, DOC, DOCX, RTF, HTML, TXT, and more",
            systemImage: "doc.fill.badge.plus",
            isCompact: false,
            isHighlighted: false
        ) { urls in
            if let first = urls.first { process(first) }
        } onChoose: {
            openPanel()
        }
        .frame(height: 120)
        .accessibilityIdentifier("file.dropzone")
    }

    private func loadedFileCard(url: URL) -> some View {
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        let severity = FileSizeGate.severity(for: url, bytes: bytes)
        return HStack(alignment: .top, spacing: Space.m) {
            ZStack {
                RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                    .fill(Color.accentColor.opacity(0.16))
                Image(systemName: SupportedFormat.icon(for: url))
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
            }
            .frame(width: 52, height: 52)

            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(url.deletingPathExtension().lastPathComponent)
                    .font(TypeScale.bodySemibold)
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack(spacing: Space.xs) {
                    Text(url.pathExtension.uppercased())
                        .font(TypeScale.captionSemibold)
                        .foregroundStyle(.secondary)
                    Text("·").foregroundStyle(.tertiary)
                    Text(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                        .font(TypeScale.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    if let badge = severityBadge(severity) {
                        Text("·").foregroundStyle(.tertiary)
                        badge
                    }
                }
            }

            Spacer()

            HStack(spacing: Space.xs) {
                if store.fileConvertIsProcessing {
                    Button("Cancel") { store.fileConvertCancel() }
                        .controlSize(.small)
                } else if !store.fileConvertResult.isEmpty {
                    Button {
                        openPanel()
                    } label: {
                        Label("Replace", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .labelStyle(.titleOnly)
                    .controlSize(.small)
                    Button(role: .destructive) {
                        store.fileConvertClear()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .controlSize(.small)
                    .help("Clear")
                }
            }
        }
        .padding(Space.m)
        .cardSurface()
    }

    private func severityBadge(_ severity: FileSizeGate.Severity) -> AnyView? {
        switch severity {
        case .ok:
            return nil
        case .large:
            return AnyView(
                Label("Large file", systemImage: "info.circle.fill")
                    .labelStyle(.titleAndIcon)
                    .font(TypeScale.captionMedium)
                    .foregroundStyle(.orange)
                    .help("Above 300 MB. Conversion may take a minute.")
            )
        case .veryLarge:
            return AnyView(
                Label("Very large", systemImage: "exclamationmark.triangle.fill")
                    .labelStyle(.titleAndIcon)
                    .font(TypeScale.captionMedium)
                    .foregroundStyle(.red)
                    .help("Above 1 GB. Conversion may take several minutes.")
            )
        case .hazardous:
            let total = FileSizeGate.physicalMemoryBytes()
            return AnyView(
                Label("Could exceed RAM", systemImage: "memorychip.fill")
                    .labelStyle(.titleAndIcon)
                    .font(TypeScale.captionMedium)
                    .foregroundStyle(.red)
                    .help("This file may need more than half of your \(ByteCountFormatter.string(fromByteCount: total, countStyle: .memory)) of RAM during conversion.")
            )
        }
    }

    @ViewBuilder
    private var outputSection: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(alignment: .firstTextBaseline) {
                SectionHeading("Markdown", subtitle: outputSubtitle)
                Spacer()

                if !store.fileConvertResult.isEmpty && !store.fileConvertIsProcessing {
                    HStack(spacing: Space.xs) {
                        ActionFeedbackButton(state: $copyState, idleLabel: "Copy", busyLabel: "Copied", systemImage: "doc.on.doc") {
                            copyMarkdown()
                        }
                        .keyboardShortcut("c", modifiers: [.command, .shift])
                        ActionFeedbackButton(state: $saveState, idleLabel: "Save", busyLabel: "Saved", systemImage: "square.and.arrow.down") {
                            save()
                        }
                        .keyboardShortcut("s", modifiers: [.command])
                    }
                }
            }

            outputBody
                .frame(minHeight: 320)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardSurface()
        }
    }

    private var outputSubtitle: String? {
        if store.fileConvertError != nil { return nil }
        if store.fileConvertIsProcessing { return store.fileConvertProgress?.phaseLabel ?? "Converting…" }
        if store.fileConvertResult.isEmpty && store.fileConvertURL == nil { return "Your Markdown will land here." }
        if store.fileConvertResult.isEmpty { return nil }
        let lines = store.fileConvertResult.split(separator: "\n", omittingEmptySubsequences: false).count
        let words = store.fileConvertResult.split { $0.isWhitespace || $0.isNewline }.count
        return "\(words.formatted()) words · \(lines.formatted()) lines"
    }

    @ViewBuilder
    private var outputBody: some View {
        if let errorMessage = store.fileConvertError {
            errorState(errorMessage)
        } else if store.fileConvertIsProcessing {
            processingState
        } else if store.fileConvertResult.isEmpty {
            placeholderState
        } else {
            ScrollView {
                HStack(alignment: .top) {
                    HighlightedMarkdownText(text: store.fileConvertDisplayed)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Space.m)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var processingState: some View {
        let progress = store.fileConvertProgress
        return VStack(spacing: Space.m) {
            Spacer(minLength: Space.xxl)

            // Determinate ring + bar combo. The ring is the visual focus, the bar is the precision.
            ZStack {
                Circle()
                    .stroke(Color.gray.opacity(0.18), lineWidth: 6)
                    .frame(width: 88, height: 88)
                Circle()
                    .trim(from: 0, to: progress?.fraction ?? 0)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .frame(width: 88, height: 88)
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.2), value: progress?.fraction ?? 0)

                if let progress, progress.isDeterminate {
                    Text("\(Int(progress.fraction * 100))%")
                        .font(TypeScale.bodySemibold)
                        .monospacedDigit()
                } else {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(1.1)
                }
            }

            VStack(spacing: Space.xxs) {
                Text(progress?.phaseLabel ?? "Reading the file")
                    .font(TypeScale.bodyMedium)
                if let progress, progress.isDeterminate {
                    Text("Page \(progress.current) of \(progress.total)")
                        .font(TypeScale.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                } else {
                    Text("Large PDFs and DOCX files can take a moment.")
                        .font(TypeScale.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                if let eta = progress?.estimatedRemaining, eta > 1 {
                    Text("About \(formatETA(eta)) remaining")
                        .font(TypeScale.caption)
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                }
            }
            .frame(maxWidth: 360)

            // Long thin progress bar for those who want pixel-precise progress.
            if let progress, progress.isDeterminate {
                ProgressView(value: progress.fraction)
                    .frame(maxWidth: 320)
                    .tint(.accentColor)
            }

            Button("Cancel") { store.fileConvertCancel() }
                .controlSize(.regular)
                .keyboardShortcut(".", modifiers: [.command])
                .help("Cancel (⌘.)")

            Spacer(minLength: Space.xxl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func formatETA(_ seconds: TimeInterval) -> String {
        if seconds < 5 { return "a few seconds" }
        if seconds < 60 { return "\(Int(seconds))s" }
        let mins = Int(seconds / 60)
        let secs = Int(seconds.truncatingRemainder(dividingBy: 60))
        if mins < 5 { return "\(mins)m \(secs)s" }
        return "\(mins) min"
    }

    private var placeholderState: some View {
        VStack(spacing: Space.s) {
            Spacer(minLength: Space.xxl)
            Image(systemName: "tray.and.arrow.down")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.tertiary)
            Text("Waiting on a file")
                .font(TypeScale.bodySemibold)
                .foregroundStyle(.secondary)
            Text("Drop one above, or hit ⌘O to pick.")
                .font(TypeScale.caption)
                .foregroundStyle(.tertiary)
            Spacer(minLength: Space.xxl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorState(_ message: String) -> some View {
        VStack(spacing: Space.s) {
            Spacer(minLength: Space.xxl)
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 26))
                .foregroundStyle(.red)
            Text(friendlyError(for: message))
                .font(TypeScale.bodyMedium)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            Text("Try a different file, or drop another one above.")
                .font(TypeScale.caption)
                .foregroundStyle(.secondary)
            Button("Try another file") { openPanel() }
                .controlSize(.regular)
                .padding(.top, Space.xs)
            Spacer(minLength: Space.xxl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Actions

    private func process(_ url: URL) {
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        let severity = FileSizeGate.severity(for: url, bytes: bytes)
        if severity == .hazardous {
            store.fileConvertURL = url
            pendingHazardousURL = url
            showHazardousConfirm = true
            return
        }
        store.fileConvertStart(url, bytes: bytes)
    }

    private func copyMarkdown() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(store.fileConvertResult, forType: .string)
    }

    private func openPanel() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.title = "Choose a file to convert"
        if panel.runModal() == .OK, let url = panel.url {
            process(url)
        }
    }

    private func save() {
        guard !store.fileConvertResult.isEmpty else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .text]
        panel.title = "Save Markdown"
        panel.prompt = "Save"
        let baseName = store.fileConvertURL?.deletingPathExtension().lastPathComponent ?? "Untitled"
        panel.nameFieldStringValue = MarkdownFileNaming.suggestedMarkdownFileName(
            from: store.fileConvertResult,
            fallbackBaseName: baseName
        )
        panel.isExtensionHidden = false
        panel.canCreateDirectories = true
        if let folder = store.defaultOutputFolder {
            panel.directoryURL = folder
        }
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let outputURL = MarkdownFileNaming.markdownURL(for: url)
                try store.fileConvertResult.write(to: outputURL, atomically: true, encoding: .utf8)
                if let source = store.fileConvertURL {
                    let bytes = (try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
                    store.updateRecentOutput(forSource: source, outputURL: outputURL, bytes: bytes)
                }
            } catch {
                NSSound.beep()
            }
        }
    }

    private func friendlyError(for raw: String) -> String {
        let name = store.fileConvertURL?.lastPathComponent ?? "that file"
        let lower = raw.lowercased()
        if lower.contains("password") {
            return "We could not open \(name). It looks password protected."
        }
        if lower.contains("could not read") || lower.contains("read error") {
            return "We could not read \(name). It might be locked, corrupted, or in a format we do not handle yet."
        }
        if lower.contains("unsupported") {
            return "We do not handle this file type yet. PDF, DOC, DOCX, RTF, HTML, and TXT all work today."
        }
        if lower.contains("timed out") || lower.contains("timeout") {
            return "Converting \(name) took too long, so we stopped. Try a smaller or simpler version."
        }
        if lower.contains("textutil") {
            return "macOS could not parse \(name). Re-saving it from its original app often fixes this."
        }
        return raw
    }
}
