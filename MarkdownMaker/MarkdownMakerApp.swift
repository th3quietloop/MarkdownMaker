import SwiftUI
import AppKit

@main
struct MarkdownMakerApp: App {
    @State private var store: ConversionStore

    init() {
        let store = ConversionStore()
        _store = State(initialValue: store)
        OnboardingCoordinator.shared.attach(store: store)
        OnboardingCoordinator.shared.installLifecycleHooks()
        ActivationPolicyManager.shared.install()
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarPopoverView()
                .environment(store)
                .frame(width: 480, height: 580)
        } label: {
            MenuBarIconLabel()
        }
        .menuBarExtraStyle(.window)

        Window("Markdown Maker", id: "main-window") {
            MainWindowView()
                .environment(store)
                .frame(minWidth: 880, minHeight: 580)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1040, height: 680)
        .defaultPosition(.center)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Markdown Maker") {
                    activateApp()
                    NSApp.orderFrontStandardAboutPanel(nil)
                }
            }
            CommandGroup(replacing: .newItem) {
                Button("Open Main Window") {
                    NotificationCenter.default.post(name: .mmRequestMainWindow, object: nil)
                }
                .keyboardShortcut("n", modifiers: [.command])
            }
        }

        Settings {
            SettingsView()
                .environment(store)
                .frame(width: 480, height: 360)
        }
    }
}

// MARK: - Activation policy management

@MainActor
final class ActivationPolicyManager: NSObject, NSApplicationDelegate {
    static let shared = ActivationPolicyManager()
    private var installed = false

    private override init() {}

    func install() {
        guard !installed else { return }
        installed = true
        NSApplication.shared.delegate = self

        let nc = NotificationCenter.default
        nc.addObserver(forName: NSWindow.didBecomeMainNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in Self.refreshPolicy() }
        }
        nc.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { _ in
            // Run on next runloop tick so the window actually leaves the list before we re-evaluate.
            DispatchQueue.main.async {
                Task { @MainActor in Self.refreshPolicy() }
            }
        }
        nc.addObserver(forName: .mmRequestMainWindow, object: nil, queue: .main) { _ in
            Task { @MainActor in Self.openMainWindow() }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !Self.hasVisibleContentWindow {
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .mmRequestMainWindow, object: nil)
            }
        }
        return true
    }

    static func refreshPolicy() {
        let target: NSApplication.ActivationPolicy = hasVisibleContentWindow ? .regular : .accessory
        if NSApp.activationPolicy() != target {
            NSApp.setActivationPolicy(target)
        }
    }

    private static var hasVisibleContentWindow: Bool {
        NSApp.windows.contains { window in
            // Only count real, visible content windows, not menu bar popover or status item.
            guard window.isVisible else { return false }
            let id = window.identifier?.rawValue ?? ""
            if id == "main-window" || id == "onboarding-window" { return true }
            // SwiftUI sometimes assigns no identifier; fall back on window title.
            if window.title == "Markdown Maker" || window.title == "Welcome to Markdown Maker" { return true }
            return false
        }
    }

    static func openMainWindow() {
        NSApp.setActivationPolicy(.regular)
        if let window = NSApp.windows.first(where: { $0.identifier?.rawValue == "main-window" || $0.title == "Markdown Maker" }) {
            activateApp()
            window.makeKeyAndOrderFront(nil)
            return
        }
        // Fall back to the standard Cocoa "open document/new window" path through SwiftUI.
        // We post a notification that the App scene's commands listen for, but as a
        // last resort we trigger the menu item directly.
        let action = #selector(NSDocumentController.newDocument(_:))
        if let target = NSApp.target(forAction: action) as? NSObject {
            _ = target.perform(action, with: nil)
        }
    }
}

// MARK: - Onboarding coordinator (unchanged from prior pass)

@MainActor
final class OnboardingCoordinator {
    static let shared = OnboardingCoordinator()

    private weak var onboardingWindow: NSWindow?
    private weak var onboardingWindowDelegate: OnboardingWindowDelegate?
    private weak var store: ConversionStore?

    private var didFinishObserver: NSObjectProtocol?
    private var willTerminateObserver: NSObjectProtocol?
    private var requestObserver: NSObjectProtocol?
    private var dismissObserver: NSObjectProtocol?
    private var hooksInstalled = false

    private init() {}

    func attach(store: ConversionStore) {
        self.store = store
    }

    func installLifecycleHooks() {
        guard !hooksInstalled else { return }
        hooksInstalled = true
        let nc = NotificationCenter.default

        didFinishObserver = nc.addObserver(
            forName: NSApplication.didFinishLaunchingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.applicationDidFinishLaunching() }
        }

        willTerminateObserver = nc.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.cleanup() }
        }

        requestObserver = nc.addObserver(forName: .mmRequestOnboarding, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.showOnboarding() }
        }
        dismissObserver = nc.addObserver(forName: .mmDismissOnboarding, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.dismissOnboarding(markSeen: true) }
        }
    }

    private func applicationDidFinishLaunching() {
        let hasSeen = UserDefaults.standard.bool(forKey: ConversionStore.Keys.welcome)
        guard !hasSeen else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            self?.showOnboarding()
        }
    }

    private func cleanup() {
        store?.cleanupTemporaryFiles()
        let nc = NotificationCenter.default
        for o in [didFinishObserver, willTerminateObserver, requestObserver, dismissObserver].compactMap({ $0 }) {
            nc.removeObserver(o)
        }
    }

    func showOnboarding() {
        if let window = onboardingWindow {
            activateApp()
            window.makeKeyAndOrderFront(nil)
            return
        }

        guard let store else { return }

        let savedFrame = OnboardingWindowDelegate.savedFrameString()
        let root = OnboardingView()
            .environment(store)

        let hosting = NSHostingController(rootView: root)
        hosting.sizingOptions = [.preferredContentSize]

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 540, height: 480),
            styleMask: [.borderless, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = hosting
        window.isMovableByWindowBackground = true
        window.tabbingMode = .disallowed
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.titleVisibility = .hidden
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isOpaque = false
        window.isReleasedWhenClosed = false
        window.identifier = NSUserInterfaceItemIdentifier("onboarding-window")
        window.setAccessibilityTitle("Welcome to Markdown Maker")
        window.setAccessibilityRole(.window)

        let delegate = OnboardingWindowDelegate { [weak self] in
            self?.onboardingWindow = nil
            self?.store?.dismissWelcome()
            ActivationPolicyManager.refreshPolicy()
        }
        window.delegate = delegate
        onboardingWindowDelegate = delegate

        if let savedFrame {
            window.setFrame(savedFrame, display: false)
        } else {
            DispatchQueue.main.async { window.center() }
        }

        onboardingWindow = window
        activateApp()
        window.makeKeyAndOrderFront(nil)
        ActivationPolicyManager.refreshPolicy()
    }

    func dismissOnboarding(markSeen: Bool) {
        if markSeen { store?.dismissWelcome() }
        onboardingWindow?.close()
        onboardingWindow = nil
        ActivationPolicyManager.refreshPolicy()
    }
}

private final class OnboardingWindowDelegate: NSObject, NSWindowDelegate {
    private static let frameKey = "MM_onboardingFrame"
    private let onClose: () -> Void

    init(onClose: @escaping () -> Void) {
        self.onClose = onClose
    }

    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow {
            UserDefaults.standard.set(NSStringFromRect(window.frame), forKey: Self.frameKey)
        }
        onClose()
    }

    func windowDidMove(_ notification: Notification) {
        if let window = notification.object as? NSWindow {
            UserDefaults.standard.set(NSStringFromRect(window.frame), forKey: Self.frameKey)
        }
    }

    static func savedFrameString() -> NSRect? {
        guard let s = UserDefaults.standard.string(forKey: frameKey) else { return nil }
        let rect = NSRectFromString(s)
        if rect == .zero { return nil }
        return rect
    }
}

extension Notification.Name {
    static let mmRequestOnboarding = Notification.Name("mmRequestOnboarding")
    static let mmDismissOnboarding = Notification.Name("mmDismissOnboarding")
    static let mmPulseMenuBar = Notification.Name("mmPulseMenuBar")
    static let mmRequestMainWindow = Notification.Name("mmRequestMainWindow")
}

@MainActor
func activateApp() {
    if #available(macOS 14, *) { NSApp.activate() }
    else { NSApp.activate(ignoringOtherApps: true) }
}

private struct MenuBarIconLabel: View {
    @Environment(\.openWindow) private var openWindow
    @State private var pulse = false
    @State private var didOpenMainWindowOnLaunch = false

    var body: some View {
        Image(systemName: "m.square.fill")
            .symbolRenderingMode(.hierarchical)
            .scaleEffect(pulse ? 1.18 : 1.0)
            .opacity(pulse ? 0.6 : 1.0)
            .accessibilityLabel("Markdown Maker")
            .onReceive(NotificationCenter.default.publisher(for: .mmPulseMenuBar)) { _ in
                runPulse()
            }
            .task {
                await openMainWindowOnLaunch()
            }
            .onReceive(NotificationCenter.default.publisher(for: .mmRequestMainWindow)) { _ in
                openMainWindow()
            }
    }

    private func openMainWindowOnLaunch() async {
        guard !didOpenMainWindowOnLaunch else { return }
        didOpenMainWindowOnLaunch = true
        try? await Task.sleep(for: .milliseconds(250))
        openMainWindow()
    }

    private func openMainWindow() {
        NSApp.setActivationPolicy(.regular)
        activateApp()
        openWindow(id: "main-window")
    }

    private func runPulse() {
        let cycles = 6
        for i in 0..<cycles {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.32) {
                withAnimation(.easeInOut(duration: 0.28)) {
                    pulse.toggle()
                }
            }
        }
    }
}
