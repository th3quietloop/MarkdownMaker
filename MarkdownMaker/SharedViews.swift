import SwiftUI
import AppKit

// MARK: - ActionFeedbackButton

enum ActionFeedback {
    enum State: Equatable { case idle, success }
}

struct ActionFeedbackButton: View {
    @Binding var state: ActionFeedback.State
    let idleLabel: String
    let busyLabel: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button {
            action()
            withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) {
                state = .success
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                withAnimation(.easeOut(duration: 0.2)) {
                    state = .idle
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: state == .success ? "checkmark.circle.fill" : systemImage)
                    .foregroundStyle(state == .success ? .green : .primary)
                    .symbolEffect(.bounce, value: state)
                Text(state == .success ? busyLabel : idleLabel)
            }
            .font(.system(size: 11))
            .frame(minWidth: 60)
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
    }
}

// MARK: - MarkdownPreview

struct MarkdownPreview: View {
    let markdown: String
    let placeholder: String

    var body: some View {
        ScrollView {
            HStack(alignment: .top, spacing: 0) {
                if markdown.isEmpty {
                    Text(placeholder)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                } else {
                    HighlightedMarkdownText(text: markdown)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                }
            }
        }
    }
}

// Lightweight markdown source highlighter. Colorizes headers, emphasis, code, links, lists.
struct HighlightedMarkdownText: View {
    let text: String

    var body: some View {
        Text(buildAttributed(text))
            .font(.system(size: 12, design: .monospaced))
            .textSelection(.enabled)
            .lineSpacing(2)
    }

    private struct StyleSpan {
        let nsRange: NSRange
        let style: Style
    }

    private enum Style {
        case header
        case bold
        case italic
        case code
        case link
        case listMarker
        case quote
        case fence
    }

    private func buildAttributed(_ source: String) -> AttributedString {
        var spans: [StyleSpan] = []

        spans += match(source, pattern: #"(?m)^(#{1,6})\s+.+$"#, style: .header)
        spans += match(source, pattern: #"(?m)^```[a-zA-Z0-9_-]*$"#, style: .fence)
        spans += match(source, pattern: #"\*\*[^\*\n]+\*\*"#, style: .bold)
        spans += match(source, pattern: #"(?<!\*)\*[^\*\n]+\*(?!\*)"#, style: .italic)
        spans += match(source, pattern: #"`[^`\n]+`"#, style: .code)
        spans += match(source, pattern: #"\[[^\]\n]+\]\([^)\n]+\)"#, style: .link)
        spans += match(source, pattern: #"(?m)^(\s*[-*]|\s*\d+\.)\s"#, style: .listMarker)
        spans += match(source, pattern: #"(?m)^>\s.*$"#, style: .quote)

        var attr = AttributedString(source)
        attr.foregroundColor = .primary

        for span in spans {
            guard let stringRange = Range(span.nsRange, in: source) else { continue }
            guard let attrRange = Range<AttributedString.Index>(NSRange(stringRange, in: source), in: attr) else { continue }
            apply(span.style, to: &attr, range: attrRange)
        }
        return attr
    }

    private func apply(_ style: Style, to attr: inout AttributedString, range: Range<AttributedString.Index>) {
        switch style {
        case .header:
            attr[range].foregroundColor = .accentColor
            attr[range].font = .system(size: 12, weight: .bold, design: .monospaced)
        case .bold:
            attr[range].font = .system(size: 12, weight: .bold, design: .monospaced)
        case .italic:
            attr[range].font = .system(size: 12, design: .monospaced).italic()
        case .code:
            attr[range].foregroundColor = .pink
        case .link:
            attr[range].foregroundColor = .accentColor
        case .listMarker:
            attr[range].foregroundColor = .accentColor
        case .quote:
            attr[range].foregroundColor = .secondary
        case .fence:
            attr[range].foregroundColor = .secondary
        }
    }

    private func match(_ source: String, pattern: String, style: Style) -> [StyleSpan] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return [] }
        let nsString = source as NSString
        let matches = regex.matches(in: source, range: NSRange(location: 0, length: nsString.length))
        return matches.map { StyleSpan(nsRange: $0.range, style: style) }
    }
}
