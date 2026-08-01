import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct QuickPasteView: View {
    @Environment(ConversionStore.self) private var store
    @State private var copyState: ActionFeedback.State = .idle
    @State private var saveState: ActionFeedback.State = .idle

    var body: some View {
        @Bindable var store = store

        VStack(spacing: 0) {
            VSplitView {
                sourcePane
                    .frame(minHeight: 180, idealHeight: 280)

                outputPane
                    .frame(minHeight: 220, idealHeight: 320)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .mmRequestPasteFromClipboard)) { _ in
            store.pasteFromClipboard()
        }
    }

    private var sourcePane: some View {
        @Bindable var store = store
        return VStack(spacing: 0) {
            PaneHeader(title: "Source", icon: "doc.on.clipboard") {
                Button {
                    store.pasteFromClipboard()
                } label: {
                    Label("Paste from Clipboard", systemImage: "doc.on.clipboard.fill")
                        .font(TypeScale.caption)
                }
                .buttonStyle(.borderless)
                .controlSize(.small)
                .keyboardShortcut("v", modifiers: [.command, .shift])
                .help("Paste & convert from clipboard (⇧⌘V)")
                .accessibilityIdentifier("paste.fromClipboard")

                if !store.pasteInput.isEmpty || !store.pasteOutput.isEmpty {
                    Button {
                        store.clearPaste()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear")
                    .accessibilityIdentifier("paste.clear")
                }
            }

            ZStack(alignment: .topLeading) {
                TextEditor(text: $store.pasteInput)
                    .font(TypeScale.mono)
                    .scrollContentBackground(.hidden)
                    .background(Color(nsColor: .textBackgroundColor))
                    .padding(Space.s)
                    .focusable()
                    .accessibilityIdentifier("paste.input")
                    .onChange(of: store.pasteInput) { _, _ in
                        store.schedulePasteConversion()
                    }

                if store.pasteInput.isEmpty {
                    VStack(alignment: .leading, spacing: Space.s) {
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            Text("Paste here")
                                .font(TypeScale.subtitle)
                            Text("Anything formatted gets cleaned up automatically.")
                                .font(TypeScale.body)
                                .foregroundStyle(.secondary)
                        }
                        Button {
                            store.pasteFromClipboard()
                        } label: {
                            HStack(spacing: Space.xs) {
                                Image(systemName: "doc.on.clipboard.fill")
                                Text("Paste from clipboard")
                                    .font(TypeScale.bodyMedium)
                                Spacer()
                                Text("⇧⌘V")
                                    .font(TypeScale.captionMono)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, Space.s)
                            .padding(.vertical, Space.xs)
                            .frame(maxWidth: 320)
                            .background(
                                RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                                    .fill(Color.accentColor.opacity(0.16))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                                    .strokeBorder(Color.accentColor.opacity(0.45), lineWidth: 0.5)
                            )
                            .foregroundStyle(Color.accentColor)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, Space.l)
                    .padding(.vertical, Space.l)
                }
            }
            .background(Color(nsColor: .textBackgroundColor))
        }
    }

    private var outputPane: some View {
        VStack(spacing: 0) {
            PaneHeader(title: "Markdown", icon: "text.alignleft") {
                if store.isPasteConverting {
                    ProgressView().controlSize(.small).scaleEffect(0.7)
                }
                if let err = store.pasteError {
                    Text(err)
                        .font(TypeScale.caption)
                        .foregroundStyle(.red)
                        .lineLimit(1)
                }

                Spacer(minLength: Space.xs)

                ActionFeedbackButton(state: $copyState, idleLabel: "Copy", busyLabel: "Copied", systemImage: "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(store.pasteOutput, forType: .string)
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(store.pasteOutput.isEmpty)
                .help("Copy markdown (⇧⌘C)")
                .accessibilityIdentifier("paste.copy")

                ActionFeedbackButton(state: $saveState, idleLabel: "Save", busyLabel: "Saved", systemImage: "square.and.arrow.down") {
                    save()
                }
                .keyboardShortcut("s", modifiers: [.command])
                .disabled(store.pasteOutput.isEmpty)
                .help("Save as .md (⌘S)")
                .accessibilityIdentifier("paste.save")
            }

            MarkdownPreview(markdown: store.pasteOutput, placeholder: "Your clean Markdown shows up here, ready to copy.")
                .background(Color(nsColor: .textBackgroundColor))
        }
    }

    private func save() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .text]
        panel.title = "Save Markdown"
        panel.prompt = "Save"
        panel.nameFieldStringValue = MarkdownFileNaming.suggestedMarkdownFileName(from: store.pasteOutput)
        panel.isExtensionHidden = false
        panel.canCreateDirectories = true
        if let folder = store.defaultOutputFolder {
            panel.directoryURL = folder
        }
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try store.pasteOutput.write(to: MarkdownFileNaming.markdownURL(for: url), atomically: true, encoding: .utf8)
                saveState = .success
            } catch {
                NSSound.beep()
                saveState = .idle
            }
        }
    }
}
