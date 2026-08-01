import SwiftUI
import AppKit

struct SettingsView: View {
    @Environment(ConversionStore.self) private var store

    var body: some View {
        @Bindable var store = store

        Form {
            Section {
                Toggle(isOn: $store.autoCopyOnConvert) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Copy Markdown to clipboard automatically")
                        Text("Skip the Copy button. Paste straight into wherever you are working.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                Toggle(isOn: $store.preserveImages) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Keep image links from the original")
                        Text("Off if you only want the words.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                Toggle(isOn: $store.includeFrontmatter) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Add a metadata header to every file")
                        Text("Handy for static site generators like Hugo, Jekyll, or Astro.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("How conversions work")
            }

            Section {
                Stepper(value: $store.bulkConcurrency, in: 1...8) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("How many files at a time")
                            Text("Higher is faster, but uses more of your CPU.")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(store.bulkConcurrency)")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            } header: {
                Text("Bulk")
            }

            Section {
                folderRow(label: "Default save folder", help: "Where the Save button starts when you save one file.", value: store.defaultOutputFolder) {
                    chooseFolder { url in store.defaultOutputFolder = url }
                }
                folderRow(label: "Bulk save folder", help: "Where Convert All writes every Markdown file at once.", value: store.bulkOutputFolder) {
                    chooseFolder { url in store.bulkOutputFolder = url }
                }
            } header: {
                Text("Where files go")
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func folderRow(label: String, help: String, value: URL?, action: @escaping () -> Void) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                Text(help)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let value {
                Text(displayPath(for: value))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(value.path(percentEncoded: false))
            } else {
                Text("Not set yet").foregroundStyle(.tertiary)
            }
            Button("Change", action: action)
        }
    }

    private func displayPath(for url: URL) -> String {
        let path = url.path(percentEncoded: false)
        let home = NSHomeDirectory()
        if path.hasPrefix(home) { return "~" + path.dropFirst(home.count) }
        return path
    }

    private func chooseFolder(completion: (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            completion(url)
        }
    }
}
