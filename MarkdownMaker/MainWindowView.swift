import SwiftUI
import AppKit

enum AppMetadata {
    static var versionLabel: String {
        versionLabel(for: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
    }

    static func versionLabel(for version: String?) -> String {
        guard let version, !version.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "Version unavailable"
        }

        return "Version \(version)"
    }
}

struct MainWindowView: View {
    @Environment(ConversionStore.self) private var store
    @Environment(\.openSettings) private var openSettings
    @AppStorage("MM_lastSidebarSelection") private var rawSelection: String = SidebarItem.paste.rawValue
    @State private var sidebarVisibility: NavigationSplitViewVisibility = .all

    private var selection: SidebarItem {
        SidebarItem(rawValue: rawSelection) ?? .paste
    }

    private func setSelection(_ item: SidebarItem) {
        withAnimation(.easeOut(duration: 0.22)) {
            rawSelection = item.rawValue
        }
    }

    enum SidebarItem: String, Hashable, Identifiable, CaseIterable {
        case paste, file, bulk, recents
        var id: String { rawValue }

        var label: String {
            switch self {
            case .paste: return "Quick Paste"
            case .file: return "Convert a File"
            case .bulk: return "Bulk Convert"
            case .recents: return "Recents"
            }
        }

        var icon: String {
            switch self {
            case .paste: return "doc.on.clipboard.fill"
            case .file: return "doc.text.fill"
            case .bulk: return "tray.and.arrow.down.fill"
            case .recents: return "clock.arrow.circlepath"
            }
        }

        var help: String {
            switch self {
            case .paste: return "Paste anything formatted, get clean Markdown"
            case .file: return "Drop one file, save as .md"
            case .bulk: return "Convert many files or whole folders"
            case .recents: return "Files you converted recently"
            }
        }

        var shortcutKey: String? {
            switch self {
            case .paste: return "1"
            case .file: return "2"
            case .bulk: return "3"
            case .recents: return "4"
            }
        }
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $sidebarVisibility) {
            sidebar
        } detail: {
            detail
        }
        .navigationSplitViewStyle(.balanced)
        .navigationTitle(navTitle)
        .navigationSubtitle(navSubtitle)
        .frame(minWidth: 940, minHeight: 620)
        .toolbar(id: "mm-toolbar") { toolbar }
        .onReceive(NotificationCenter.default.publisher(for: .mmSidebarSelect)) { note in
            if let raw = note.object as? String, let item = SidebarItem(rawValue: raw) {
                setSelection(item)
            }
        }
    }

    private var navTitle: String {
        switch selection {
        case .paste: return "Quick Paste"
        case .file: return store.fileConvertCurrentName ?? "Convert a File"
        case .bulk: return "Bulk Convert"
        case .recents: return "Recents"
        }
    }

    private var navSubtitle: String {
        switch selection {
        case .paste: return "Markdown Maker"
        case .file:
            return store.fileConvertCurrentName == nil ? "Markdown Maker" : "Markdown Maker"
        case .bulk:
            let total = store.bulkFiles.count
            if total == 0 { return "Drop files to begin" }
            let done = store.bulkFiles.filter { $0.status == .completed }.count
            return "\(done) of \(total) done"
        case .recents:
            let count = store.recents.count
            return count == 1 ? "1 conversion" : "\(count) conversions"
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        List(selection: Binding(
            get: { selection },
            set: { if let v = $0 { setSelection(v) } }
        )) {
            Section("Convert") {
                ForEach([SidebarItem.paste, .file, .bulk]) { item in
                    sidebarRow(item)
                }
            }

            Section("Library") {
                sidebarRow(.recents)
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 220, ideal: 240, max: 280)
        .safeAreaInset(edge: .bottom) {
            sidebarFooter
        }
    }

    @ViewBuilder
    private func sidebarRow(_ item: SidebarItem) -> some View {
        HStack(spacing: Space.xs) {
            Label(item.label, systemImage: item.icon)
            Spacer(minLength: Space.xs)
            if let key = item.shortcutKey {
                Text("⌘\(key)")
                    .font(TypeScale.captionMono)
                    .foregroundStyle(.tertiary)
                    .opacity(0.8)
            }
        }
        .tag(item)
        .help(item.help)
        .padding(.vertical, 1)
    }

    private var sidebarFooter: some View {
        Button {
            openSettings()
        } label: {
            HStack(spacing: Space.s) {
                ZStack {
                    RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                        .fill(LinearGradient(
                            colors: [.accentColor, .purple.opacity(0.85)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                    Text("M")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                }
                .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Settings")
                        .font(TypeScale.bodySemibold)
                    Text(AppMetadata.versionLabel)
                        .font(TypeScale.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, Space.s)
            .padding(.vertical, Space.s)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(.bar)
        .help("Settings (⌘,)")
        .keyboardShortcut(",", modifiers: [.command])
    }

    // MARK: - Detail

    @ViewBuilder
    private var detail: some View {
        Group {
            switch selection {
            case .paste:
                QuickPasteView()
            case .file:
                FileConvertView()
            case .bulk:
                BulkExportView(isStandaloneWindow: true)
            case .recents:
                RecentsView()
                    .environment(store)
            }
        }
        .id(selection)
        .transition(.asymmetric(
            insertion: .opacity.combined(with: .offset(y: 8)),
            removal: .opacity
        ))
    }

    // MARK: - Toolbar (file-level actions, not navigation)

    @ToolbarContentBuilder
    private var toolbar: some CustomizableToolbarContent {
        ToolbarItem(id: "paste-clip", placement: .secondaryAction) {
            Button {
                setSelection(.paste)
                NotificationCenter.default.post(name: .mmRequestPasteFromClipboard, object: nil)
            } label: {
                Label("Paste from Clipboard", systemImage: "doc.on.clipboard")
            }
            .help("Paste clipboard contents into Quick Paste (⇧⌘V)")
            .keyboardShortcut("v", modifiers: [.command, .shift])
        }

        ToolbarItem(id: "open-file", placement: .secondaryAction) {
            Button {
                setSelection(.file)
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: .mmRequestFilePicker, object: nil)
                }
            } label: {
                Label("Open File…", systemImage: "doc.badge.plus")
            }
            .help("Open a file to convert (⌘O)")
            .keyboardShortcut("o", modifiers: [.command])
        }

        ToolbarItem(id: "open-folder", placement: .secondaryAction) {
            Button {
                setSelection(.bulk)
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: .mmRequestFolderPicker, object: nil)
                }
            } label: {
                Label("Add Folder…", systemImage: "folder.badge.plus")
            }
            .help("Add a folder of files to convert in bulk (⇧⌘O)")
            .keyboardShortcut("o", modifiers: [.command, .shift])
        }

        ToolbarItem(id: "actions", placement: .primaryAction) {
            Menu {
                Button("Show Welcome Tour") {
                    NotificationCenter.default.post(name: .mmRequestOnboarding, object: nil)
                }
                Divider()
                Button("Show Output Folder in Finder") {
                    if let folder = store.bulkOutputFolder {
                        NSWorkspace.shared.open(folder)
                    }
                }
                .disabled(store.bulkOutputFolder == nil)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .help("More actions")
        }
    }
}

// MARK: - Recents

struct RecentsView: View {
    @Environment(ConversionStore.self) private var store
    @State private var selectedItem: RecentItem.ID?
    @State private var search: String = ""
    @State private var sortOrder: [KeyPathComparator<RecentItem>] = [
        KeyPathComparator(\.date, order: .reverse)
    ]

    var body: some View {
        Group {
            if store.recents.isEmpty {
                emptyState
            } else {
                listContent
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: Space.m) {
            Spacer()
            ZStack {
                Circle().fill(Color.accentColor.opacity(0.12)).frame(width: 72, height: 72)
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(Color.accentColor)
            }
            VStack(spacing: Space.xxs) {
                Text("Nothing here yet")
                    .font(TypeScale.subtitle)
                Text("Files you convert will show up here. Both single-file and bulk runs.")
                    .font(TypeScale.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
            }
            Button("Try Quick Paste") {
                NotificationCenter.default.post(name: .mmSidebarSelect, object: MainWindowView.SidebarItem.paste.rawValue)
            }
            .controlSize(.regular)
            .buttonStyle(.borderedProminent)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var filtered: [RecentItem] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        let matched = q.isEmpty ? store.recents : store.recents.filter {
            $0.sourceURL.lastPathComponent.lowercased().contains(q)
            || ($0.outputURL?.lastPathComponent.lowercased().contains(q) ?? false)
        }
        return matched.sorted(using: sortOrder)
    }

    private var listContent: some View {
        VStack(spacing: 0) {
            Table(filtered, selection: $selectedItem, sortOrder: $sortOrder) {
                TableColumn("File", value: \RecentItem.sourceName) { item in
                    HStack(spacing: Space.xs) {
                        Image(systemName: SupportedFormat.icon(for: item.sourceURL))
                            .foregroundStyle(.secondary)
                        Text(item.sourceURL.lastPathComponent)
                            .font(TypeScale.body)
                            .lineLimit(1)
                    }
                }
                .width(min: 200, ideal: 280)

                TableColumn("Saved as", value: \RecentItem.outputName) { item in
                    if let out = item.outputURL {
                        Text(out.lastPathComponent)
                            .font(TypeScale.body)
                            .lineLimit(1)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Not saved")
                            .font(TypeScale.body)
                            .foregroundStyle(.tertiary)
                    }
                }
                .width(min: 160, ideal: 220)

                TableColumn("Mode", value: \RecentItem.mode.rawValue) { item in
                    Text(item.mode.label)
                        .font(TypeScale.caption)
                        .foregroundStyle(.secondary)
                }
                .width(min: 70, ideal: 90)

                TableColumn("Date", value: \RecentItem.date) { item in
                    Text(item.date, style: .relative)
                        .font(TypeScale.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .width(min: 90, ideal: 130)
            }
            .contextMenu(forSelectionType: RecentItem.ID.self) { ids in
                let id = ids.first
                let item = store.recents.first { $0.id == id }
                if let outURL = item?.outputURL {
                    Button("Show Markdown in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([outURL])
                    }
                    Button("Open Markdown") {
                        NSWorkspace.shared.open(outURL)
                    }
                }
                if let sourceURL = item?.sourceURL {
                    Button("Show Source in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([sourceURL])
                    }
                }
                Divider()
                Button("Remove from Recents", role: .destructive) {
                    if let id { store.removeRecent(id: id) }
                }
            }
            .searchable(text: $search, placement: .toolbar, prompt: "Search by file name")

            HStack(spacing: Space.xs) {
                Text("\(filtered.count) of \(store.recents.count)")
                    .font(TypeScale.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                Spacer()
                Button("Clear all", role: .destructive) {
                    store.clearRecents()
                }
                .controlSize(.small)
            }
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.s)
            .background(.bar)
            .overlay(alignment: .top) {
                Rectangle().fill(Surface.separator.opacity(0.5)).frame(height: 0.5)
            }
        }
    }
}

extension RecentItem {
    var sourceName: String { sourceURL.lastPathComponent }
    var outputName: String { outputURL?.lastPathComponent ?? "" }
}

extension Notification.Name {
    static let mmRequestFilePicker = Notification.Name("mmRequestFilePicker")
    static let mmRequestFolderPicker = Notification.Name("mmRequestFolderPicker")
    static let mmRequestPasteFromClipboard = Notification.Name("mmRequestPasteFromClipboard")
    static let mmSidebarSelect = Notification.Name("mmSidebarSelect")
}
