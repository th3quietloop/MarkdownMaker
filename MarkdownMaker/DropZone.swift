import SwiftUI
import UniformTypeIdentifiers

struct DropZone: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let isCompact: Bool
    let isHighlighted: Bool
    let onDrop: ([URL]) -> Void
    let onChoose: () -> Void

    @State private var isHovered = false
    @State private var isDropping = false

    var body: some View {
        Button(action: onChoose) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(isHighlighted || isDropping
                              ? Color.accentColor.opacity(0.18)
                              : Color.gray.opacity(0.12))
                    Image(systemName: systemImage)
                        .font(.system(size: isCompact ? 18 : 22, weight: .regular))
                        .foregroundStyle(isHighlighted || isDropping ? Color.accentColor : .secondary)
                }
                .frame(width: isCompact ? 36 : 46, height: isCompact ? 36 : 46)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: isCompact ? 12 : 13, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)

                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(6)
                    .background(Circle().fill(Color.gray.opacity(0.15)))
                    .help("Choose…")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(backgroundFill)
            .overlay(borderOverlay)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .focusable()
        .onHover { isHovered = $0 }
        .onDrop(of: [.fileURL], isTargeted: $isDropping) { providers in
            handle(providers: providers)
            return true
        }
        .animation(.easeInOut(duration: 0.15), value: isDropping)
        .animation(.easeInOut(duration: 0.15), value: isHovered)
        .accessibilityLabel(title)
        .accessibilityHint(subtitle)
    }

    private var backgroundFill: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(fillColor)
    }

    private var fillColor: some ShapeStyle {
        if isDropping {
            return AnyShapeStyle(Color.accentColor.opacity(0.12))
        }
        if isHovered {
            return AnyShapeStyle(.background.secondary)
        }
        return AnyShapeStyle(.background.tertiary)
    }

    private var borderOverlay: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(borderColor, style: StrokeStyle(lineWidth: 1.0, dash: [4, 4]))
    }

    private var borderColor: Color {
        if isDropping { return .accentColor }
        if isHighlighted { return Color.accentColor.opacity(0.6) }
        return Color.gray.opacity(0.4)
    }

    private func handle(providers: [NSItemProvider]) {
        Task {
            var urls: [URL] = []
            for provider in providers {
                if let url = await loadURL(from: provider) {
                    urls.append(url)
                }
            }
            await MainActor.run {
                if !urls.isEmpty { onDrop(urls) }
            }
        }
    }

    private func loadURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                if let data,
                   let url = URL(dataRepresentation: data, relativeTo: nil) {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}
