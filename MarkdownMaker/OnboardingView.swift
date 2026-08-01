import SwiftUI
import AppKit

struct OnboardingView: View {
    @Environment(ConversionStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: Step = .welcome
    @State private var isFinishing = false

    enum Step: Int, CaseIterable, Identifiable {
        case welcome, tour, setup
        var id: Int { rawValue }
        var label: String {
            switch self {
            case .welcome: return "Welcome"
            case .tour: return "How it works"
            case .setup: return "Quick setup"
            }
        }
    }

    var body: some View {
        ZStack {
            background

            VStack(spacing: 0) {
                topBar

                Group {
                    if isFinishing {
                        completionCard
                            .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    } else {
                        switch step {
                        case .welcome: WelcomeCard()
                        case .tour: TourCard()
                        case .setup: SetupCard()
                        }
                    }
                }
                .id(isFinishing ? "done" : "step-\(step.rawValue)")
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if !isFinishing { footer }
            }
        }
        .frame(width: 540, height: 480)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.5)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Welcome to Markdown Maker, step \(step.rawValue + 1) of \(Step.allCases.count)")
        .onExitCommand {
            finish(skipped: true)
        }
        .background(
            KeyEventCatcher { event in
                if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers == "[" {
                    if step != .welcome { goBack() }
                    return true
                }
                return false
            }
        )
    }

    private var background: some View {
        ZStack {
            Rectangle().fill(.regularMaterial)
            LinearGradient(
                colors: hueColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .opacity(0.35)
            .animation(.easeInOut(duration: reduceMotion ? 0 : 0.6), value: step)
        }
        .ignoresSafeArea()
    }

    private var hueColors: [Color] {
        switch step {
        case .welcome: return [Color.accentColor, Color.purple.opacity(0.5)]
        case .tour: return [Color.teal.opacity(0.6), Color.accentColor.opacity(0.6)]
        case .setup: return [Color.accentColor.opacity(0.5), Color.green.opacity(0.5)]
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                finish(skipped: true)
            } label: {
                ZStack {
                    Circle()
                        .fill(Color(nsColor: .windowBackgroundColor).opacity(0.7))
                        .frame(width: 22, height: 22)
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            .help("Close (Esc)")
            .accessibilityLabel("Close welcome tour")
            .accessibilityIdentifier("onboarding.close")

            Spacer()

            // Step counter for screen readers and as a small affordance.
            Text("\(step.rawValue + 1) of \(Step.allCases.count)")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color(nsColor: .windowBackgroundColor).opacity(0.6)))
                .accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
    }

    private var footer: some View {
        VStack(spacing: 14) {
            stepDots
            actionRow
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 24)
    }

    private var stepDots: some View {
        HStack(spacing: 8) {
            ForEach(Step.allCases) { s in
                Circle()
                    .fill(s == step ? Color.accentColor : Color(nsColor: .tertiaryLabelColor))
                    .frame(width: 6, height: 6)
                    .scaleEffect(s == step ? 1.15 : 1.0)
                    .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.75), value: step)
                    .accessibilityHidden(true)
            }
        }
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            // Back is its own slot and never replaces Skip; Skip lives in the top bar.
            Button {
                goBack()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Back")
                }
            }
            .controlSize(.large)
            .buttonStyle(.borderless)
            .opacity(step == .welcome ? 0 : 1)
            .disabled(step == .welcome)
            .keyboardShortcut("[", modifiers: [.command])
            .accessibilityIdentifier("onboarding.back")

            Spacer()

            Button {
                advance()
            } label: {
                Text(primaryLabel)
                    .frame(width: 220)
                    .fontWeight(.semibold)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.return)
            .accessibilityIdentifier("onboarding.primary")
        }
    }

    private var completionCard: some View {
        VStack(spacing: 14) {
            Spacer()
            ZStack {
                Circle().fill(Color.green.opacity(0.18)).frame(width: 72, height: 72)
                Image(systemName: "checkmark")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(Color.green)
            }
            Text("You are set.")
                .font(.system(size: 22, weight: .bold))

            HStack(spacing: 8) {
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.tint)
                Text("Look top right of your screen.")
                    .font(.system(size: 13, weight: .semibold))
            }

            Text("Markdown Maker lives in your menu bar as the **M** icon. We are pulsing it now so you can spot it. Click it any time.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()
        }
        .padding(.horizontal, 36)
    }

    private var primaryLabel: String {
        if isFinishing { return "Done" }
        switch step {
        case .welcome: return "Show me how"
        case .tour: return "One more thing"
        case .setup: return "Start using Markdown Maker"
        }
    }

    private func advance() {
        if step == .setup {
            finish(skipped: false)
        } else {
            withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.85)) {
                step = Step(rawValue: step.rawValue + 1) ?? .setup
            }
            playFeedback()
        }
    }

    private func goBack() {
        guard step != .welcome else { return }
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.85)) {
            step = Step(rawValue: step.rawValue - 1) ?? .welcome
        }
        playFeedback()
    }

    private func finish(skipped: Bool) {
        if skipped {
            store.dismissWelcome()
            NotificationCenter.default.post(name: .mmDismissOnboarding, object: nil)
            // Pulse so the user can find the icon even if they skipped.
            NotificationCenter.default.post(name: .mmPulseMenuBar, object: nil)
            return
        }
        // Success path: brief celebration with menu bar pulse, then auto-close.
        playFeedback(.alignment)
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            isFinishing = true
        }
        // Start pulsing the menu bar icon as soon as the completion card lands,
        // so the user has time to look up and spot it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            NotificationCenter.default.post(name: .mmPulseMenuBar, object: nil)
        }
        let delay: TimeInterval = reduceMotion ? 0.6 : 1.8
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            store.dismissWelcome()
            NotificationCenter.default.post(name: .mmDismissOnboarding, object: nil)
            // One more pulse just after the window closes so the user's eye
            // is drawn straight to the menu bar.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                NotificationCenter.default.post(name: .mmPulseMenuBar, object: nil)
            }
        }
    }

    private func playFeedback(_ pattern: NSHapticFeedbackManager.FeedbackPattern = .alignment) {
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }
}

// MARK: - Card 1: Welcome

private struct WelcomeCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasAnimated = false

    var body: some View {
        VStack(spacing: 22) {
            Spacer()

            BrandMark()
                .scaleEffect(hasAnimated ? 1.0 : 0.86)
                .opacity(hasAnimated ? 1.0 : 0.0)
                .onAppear {
                    if hasAnimated { return }
                    if reduceMotion {
                        hasAnimated = true
                    } else {
                        withAnimation(.spring(response: 0.62, dampingFraction: 0.55).delay(0.05)) {
                            hasAnimated = true
                        }
                    }
                }

            VStack(spacing: 8) {
                Text("Welcome to Markdown Maker")
                    .font(.system(size: 26, weight: .bold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text("A tiny menu bar app for turning anything you read, copy, or download into clean Markdown.")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()
        }
        .padding(.horizontal, 40)
    }
}

private struct BrandMark: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(
                    colors: [
                        Color.accentColor,
                        Color.purple.opacity(0.85),
                        Color.pink.opacity(0.7)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .frame(width: 96, height: 96)
                .shadow(color: Color.accentColor.opacity(0.30), radius: 18, y: 6)

            // Hand-composed M with descending stroke for the "down" cue (no Unicode arrow).
            HStack(alignment: .center, spacing: 2) {
                Text("M")
                    .font(.system(size: 44, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Image(systemName: "arrow.down")
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundStyle(.white.opacity(0.95))
                    .offset(y: 4)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Card 2: Tour

private struct TourCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasRevealed = false

    private struct TourLine: Identifiable {
        let id: Int
        let icon: String
        let title: String
        let body: String
        let tint: Color
    }

    private let lines: [TourLine] = [
        TourLine(id: 0, icon: "doc.on.clipboard.fill", title: "Paste",
                 body: "Hit ⇧⌘V or paste anything formatted. We strip the noise and hand back clean Markdown.",
                 tint: .blue),
        TourLine(id: 1, icon: "doc.text.fill", title: "One file",
                 body: "Drop a PDF, DOCX, RTF, or HTML file. Preview the result, then save it as a .md.",
                 tint: .purple),
        TourLine(id: 2, icon: "tray.and.arrow.down.fill", title: "Many files",
                 body: "Drop a whole folder. Pick where the Markdown should land. Hit Convert all.",
                 tint: .green)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Three things it does")
                    .font(.system(size: 22, weight: .bold))
                Text("Paste, convert, batch. All from the menu bar.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 18)

            VStack(spacing: 10) {
                ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                    TourRow(line: line)
                        .opacity(hasRevealed ? 1 : 0)
                        .offset(y: hasRevealed ? 0 : 8)
                        .animation(
                            reduceMotion ? nil :
                                .spring(response: 0.45, dampingFraction: 0.8).delay(Double(index) * 0.08),
                            value: hasRevealed
                        )
                }
            }

            Spacer()
        }
        .padding(.horizontal, 36)
        .padding(.top, 36)
        .onAppear {
            if reduceMotion { hasRevealed = true } else { hasRevealed = true }
        }
    }

    private struct TourRow: View {
        let line: TourLine

        var body: some View {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(line.tint.opacity(0.18))
                    Image(systemName: line.icon)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(line.tint)
                }
                .frame(width: 42, height: 42)

                VStack(alignment: .leading, spacing: 3) {
                    Text(line.title)
                        .font(.system(size: 14, weight: .semibold))
                    Text(line.body)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineSpacing(1.5)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(line.title). \(line.body)")
        }
    }
}

// MARK: - Card 3: Setup

private struct SetupCard: View {
    @Environment(ConversionStore.self) private var store

    var body: some View {
        @Bindable var store = store

        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Two quick choices")
                    .font(.system(size: 22, weight: .bold))
                Text("Skip if you want. You can change everything in Settings later.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 18)

            VStack(spacing: 10) {
                folderCard(store: $store)
                autoCopyCard(store: $store)
                frontmatterCard(store: $store)
            }

            Spacer()
        }
        .padding(.horizontal, 36)
        .padding(.top, 36)
    }

    @ViewBuilder
    private func folderCard(store: Bindable<ConversionStore>) -> some View {
        let folder = store.wrappedValue.bulkOutputFolder
        SetupCardRow(
            icon: "folder.fill",
            tint: folder == nil ? Color.orange : Color.accentColor,
            title: "Where bulk Markdown goes",
            subtitle: subtitleForFolder(folder),
            isHighlighted: folder == nil
        ) {
            Button(folder == nil ? "Pick folder" : "Change") {
                let panel = NSOpenPanel()
                panel.canChooseFiles = false
                panel.canChooseDirectories = true
                panel.canCreateDirectories = true
                panel.title = "Choose where Markdown files should be saved"
                if panel.runModal() == .OK {
                    store.wrappedValue.bulkOutputFolder = panel.url
                }
            }
            .controlSize(.regular)
            .accessibilityIdentifier("onboarding.pickFolder")
        }
    }

    @ViewBuilder
    private func autoCopyCard(store: Bindable<ConversionStore>) -> some View {
        SetupCardRow(
            icon: "doc.on.doc.fill",
            tint: Color.accentColor,
            title: "Copy Markdown automatically",
            subtitle: "Skip the Copy button when you paste or convert."
        ) {
            Toggle(isOn: store.autoCopyOnConvert) {
                Text("Copy Markdown automatically")
            }
            .toggleStyle(.switch)
            .labelsHidden()
            .accessibilityLabel("Copy Markdown to clipboard automatically")
        }
    }

    @ViewBuilder
    private func frontmatterCard(store: Bindable<ConversionStore>) -> some View {
        SetupCardRow(
            icon: "text.alignleft",
            tint: Color.accentColor,
            title: "Add a metadata header",
            subtitle: "Useful if you publish with Hugo, Jekyll, or Astro."
        ) {
            Toggle(isOn: store.includeFrontmatter) {
                Text("Add a metadata header")
            }
            .toggleStyle(.switch)
            .labelsHidden()
            .accessibilityLabel("Add a YAML metadata header to every file")
        }
    }

    private func subtitleForFolder(_ url: URL?) -> String {
        guard let url else { return "Pick once now and never think about it again." }
        let path = url.path(percentEncoded: false)
        let home = NSHomeDirectory()
        if path.hasPrefix(home) { return "Saving to ~" + path.dropFirst(home.count) }
        return "Saving to " + path
    }
}

private struct SetupCardRow<Trailing: View>: View {
    let icon: String
    let tint: Color
    let title: String
    let subtitle: String
    var isHighlighted: Bool = false
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(tint.opacity(0.18))
                Image(systemName: icon)
                    .foregroundStyle(tint)
                    .font(.system(size: 15, weight: .semibold))
            }
            .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            trailing()
        }
        .padding(13)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.85))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isHighlighted ? tint.opacity(0.55) : Color(nsColor: .separatorColor).opacity(0.4), lineWidth: isHighlighted ? 1.0 : 0.5)
        )
    }
}

// MARK: - Esc + ⌘[ catcher (allows OnboardingView to handle keys)

private struct KeyEventCatcher: NSViewRepresentable {
    let handler: (NSEvent) -> Bool

    func makeNSView(context: Context) -> NSView {
        let view = KeyView()
        view.handler = handler
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? KeyView)?.handler = handler
    }

    private final class KeyView: NSView {
        var handler: ((NSEvent) -> Bool)?
        override var acceptsFirstResponder: Bool { true }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.makeFirstResponder(self)
        }
        override func keyDown(with event: NSEvent) {
            if handler?(event) == true { return }
            super.keyDown(with: event)
        }
    }
}
