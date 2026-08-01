import SwiftUI
import AppKit

struct MenuBarPopoverView: View {
    @Environment(ConversionStore.self) private var store
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @State private var selectedTab: PopoverTab = .quick

    enum PopoverTab: String, CaseIterable, Identifiable {
        case quick, file, bulk
        var id: String { rawValue }
        var label: String {
            switch self {
            case .quick: return "Paste"
            case .file: return "One file"
            case .bulk: return "Many files"
            }
        }
        var icon: String {
            switch self {
            case .quick: return "doc.on.clipboard"
            case .file: return "doc.text"
            case .bulk: return "square.stack.3d.up"
            }
        }
        var help: String {
            switch self {
            case .quick: return "Paste anything formatted, get clean Markdown (⇧⌘V)"
            case .file: return "Drop one file, get one Markdown file back"
            case .bulk: return "Drop a whole folder, save everything at once"
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            tabPicker
            Divider()
            content
        }
        .background(.ultraThickMaterial)
    }

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(LinearGradient(
                        colors: [.accentColor.opacity(0.85), .accentColor.opacity(0.55)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                Text("M↓")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 0) {
                Text("Markdown Maker")
                    .font(.system(size: 14, weight: .semibold))
                Text(footerStatus)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                NotificationCenter.default.post(name: .mmRequestMainWindow, object: nil)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "macwindow")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Open app")
                        .font(.system(size: 11, weight: .semibold))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.accentColor.opacity(0.18))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.accentColor.opacity(0.4), lineWidth: 0.5)
                )
                .foregroundStyle(Color.accentColor)
            }
            .buttonStyle(.plain)
            .help("Open the full Markdown Maker window (⌘N)")
            .accessibilityIdentifier("popover.openMainWindow")

            Menu {
                Button("Open main window") {
                    NotificationCenter.default.post(name: .mmRequestMainWindow, object: nil)
                }
                .keyboardShortcut("n", modifiers: [.command])

                Button("Settings…") {
                    NotificationCenter.default.post(name: .mmRequestMainWindow, object: nil)
                    openSettings()
                }
                .keyboardShortcut(",", modifiers: [.command])

                Divider()

                Button("Show welcome tour again") {
                    NotificationCenter.default.post(name: .mmRequestOnboarding, object: nil)
                }

                Button("About Markdown Maker") {
                    NSApp.activate(ignoringOtherApps: true)
                    NSApp.orderFrontStandardAboutPanel(nil)
                }

                Button("Quit Markdown Maker") {
                    NSApp.terminate(nil)
                }
                .keyboardShortcut("q", modifiers: [.command])
            } label: {
                Image(systemName: "ellipsis.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 26)
            .help("More actions")
            .accessibilityIdentifier("menubar.more")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var footerStatus: String {
        if store.isBulkProcessing { return "Converting your files." }
        if store.isPasteConverting { return "Cleaning that up." }
        if !store.bulkFiles.isEmpty {
            let done = store.bulkFiles.filter { $0.status == .completed }.count
            let total = store.bulkFiles.count
            if done == total { return "All \(total) files saved as Markdown." }
            return "\(done) of \(total) files done."
        }
        return "Paste rich text, drop a file, or convert a folder."
    }

    private var tabPicker: some View {
        HStack(spacing: 4) {
            ForEach(PopoverTab.allCases) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.icon).font(.system(size: 12, weight: .semibold))
                        Text(tab.label).font(.system(size: 12, weight: .medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(selectedTab == tab ? Color.accentColor.opacity(0.22) : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(selectedTab == tab ? Color.accentColor.opacity(0.45) : .clear, lineWidth: 0.5)
                    )
                    .foregroundStyle(selectedTab == tab ? Color.primary : .secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(tab.help)
                .accessibilityIdentifier("popover.tab.\(tab.rawValue)")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var content: some View {
        ZStack {
            switch selectedTab {
            case .quick: QuickPasteView()
            case .file: FileConvertView()
            case .bulk: BulkExportView(isStandaloneWindow: false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
