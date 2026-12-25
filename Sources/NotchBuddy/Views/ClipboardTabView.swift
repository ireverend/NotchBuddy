import SwiftUI

struct ClipboardTabView: View {
    @ObservedObject var clipboardManager: ClipboardManager

    var body: some View {
        VStack(spacing: 6) {
            if clipboardManager.items.isEmpty {
                VStack(spacing: 5) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.4))
                    Text("Clipboard History Empty")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.7))
                    Text("Copied text snippets (up to 10) will appear here")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Color.white.opacity(0.4))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack {
                    Text("Last \(clipboardManager.items.count) copied snippets • click to copy")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.5))
                    Spacer()
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            clipboardManager.clearAll()
                        }
                    } label: {
                        Text("Clear")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.75))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(Color.white.opacity(0.10)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 2)

                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 4) {
                        ForEach(clipboardManager.items) { item in
                            ClipboardRowView(
                                item: item,
                                isCopied: clipboardManager.recentlyCopiedID == item.id,
                                onSelect: { clipboardManager.copyBack(item) },
                                onDelete: { clipboardManager.remove(item) }
                            )
                        }
                    }
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.white.opacity(0.045))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.75)
                )
        )
    }
}

@MainActor
private final class RowHoverState: ObservableObject {
    @Published var isHovered: Bool = false
}

private struct ClipboardRowView: View {
    let item: ClipboardItem
    let isCopied: Bool
    let onSelect: () -> Void
    let onDelete: () -> Void

    @StateObject private var hoverState = RowHoverState()

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isCopied ? "checkmark.circle.fill" : "text.alignleft")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(isCopied ? Color.green : Color.white.opacity(0.45))
                .frame(width: 14)

            Text(item.singleLinePreview)
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(Color.white.opacity(0.92))
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 6)

            if isCopied {
                Text("Copied")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.green))
                    .transition(.scale.combined(with: .opacity))
            } else if hoverState.isHovered {
                Button(action: onDelete) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.6))
                        .frame(width: 16, height: 16)
                        .background(Circle().fill(Color.white.opacity(0.10)))
                }
                .buttonStyle(.plain)
            } else {
                Text(relativeTimeString(from: item.copiedAt))
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.35))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5.5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isCopied ? Color.green.opacity(0.14) : Color.white.opacity(hoverState.isHovered ? 0.11 : 0.05))
        )
        .contentShape(Rectangle())
        .onHover { hoverState.isHovered = $0 }
        .onTapGesture {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                onSelect()
            }
        }
    }

    private func relativeTimeString(from date: Date) -> String {
        let elapsed = max(0, Int(Date().timeIntervalSince(date)))
        if elapsed < 60 { return "\(elapsed)s" }
        if elapsed < 3600 { return "\(elapsed / 60)m" }
        return "\(elapsed / 3600)h"
    }
}
