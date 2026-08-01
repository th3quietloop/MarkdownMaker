import SwiftUI
import AppKit

// MARK: - Spacing scale (8pt baseline + 4pt half-step)
//
// Single modular scale. Every padding, gap, and inset in the app pulls from here.
// Banned: literal spacing values that aren't on this scale.

enum Space {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let s: CGFloat = 12
    static let m: CGFloat = 16
    static let l: CGFloat = 20
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    static let xxxl: CGFloat = 48
}

// MARK: - Type scale (1.2 modular, SF Pro)
//
// Used by name everywhere. No inline `.font(.system(size: 13))` calls in views.

enum TypeScale {
    static let display = Font.system(size: 28, weight: .bold)
    static let title = Font.system(size: 23, weight: .semibold)
    static let subtitle = Font.system(size: 19, weight: .semibold)
    static let largeBody = Font.system(size: 16, weight: .regular)
    static let body = Font.system(size: 13, weight: .regular)
    static let bodyMedium = Font.system(size: 13, weight: .medium)
    static let bodySemibold = Font.system(size: 13, weight: .semibold)
    static let caption = Font.system(size: 11, weight: .regular)
    static let captionMedium = Font.system(size: 11, weight: .medium)
    static let captionSemibold = Font.system(size: 11, weight: .semibold)
    static let mono = Font.system(size: 12, design: .monospaced)
    static let captionMono = Font.system(size: 10, design: .monospaced)
}

// MARK: - Radii

enum Radius {
    static let xs: CGFloat = 4
    static let s: CGFloat = 7
    static let m: CGFloat = 10
    static let l: CGFloat = 14
    static let xl: CGFloat = 18
}

// MARK: - Surface tokens

enum Surface {
    static let separator = Color(nsColor: .separatorColor)

    @MainActor
    static func cardFill(elevated: Bool = false) -> some ShapeStyle {
        return elevated
            ? AnyShapeStyle(Color(nsColor: .controlBackgroundColor))
            : AnyShapeStyle(Color(nsColor: .controlBackgroundColor).opacity(0.5))
    }
}

// MARK: - Card view modifier

struct CardSurface: ViewModifier {
    var radius: CGFloat = Radius.l
    var elevated: Bool = true

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(elevated ? 1.0 : 0.5))
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Surface.separator.opacity(0.6), lineWidth: 0.5)
            )
    }
}

extension View {
    func cardSurface(radius: CGFloat = Radius.l, elevated: Bool = true) -> some View {
        modifier(CardSurface(radius: radius, elevated: elevated))
    }
}

// MARK: - Pane header (used by Quick Paste, File Convert, Bulk)

struct PaneHeader<Trailing: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: Space.xs) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(title)
                .font(TypeScale.captionSemibold)
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .tracking(0.6)
            Spacer(minLength: Space.xs)
            trailing()
        }
        .padding(.horizontal, Space.m)
        .frame(height: 36)
        .background(.bar)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Surface.separator.opacity(0.5)).frame(height: 0.5)
        }
    }
}

// MARK: - Section heading (used inside detail panes)

struct SectionHeading: View {
    let title: String
    let subtitle: String?

    init(_ title: String, subtitle: String? = nil) {
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(TypeScale.subtitle)
            if let subtitle {
                Text(subtitle)
                    .font(TypeScale.body)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
