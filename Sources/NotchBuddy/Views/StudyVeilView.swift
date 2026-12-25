import AppKit
import SwiftUI

struct StudyVeilView: View {
    @ObservedObject var manager: StudyVeilManager

    private var effectiveOpacity: Double {
        manager.isPeeking ? 0.08 : manager.opacity
    }

    var body: some View {
        ZStack(alignment: .top) {
            // Veil Body
            veilSurface
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(borderColor, lineWidth: manager.isHovering ? 1.2 : 0.75)
                )

            // Subtle floating mini-toolbar on hover at the top edge
            if manager.isHovering {
                miniToolbar
                    .padding(.top, 7)
                    .padding(.horizontal, 10)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            // Subtle corner resize hint when hovering
            if manager.isHovering {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(manager.style == .white ? Color.black.opacity(0.35) : Color.white.opacity(0.35))
                            .padding(6)
                            .allowsHitTesting(false)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.16)) {
                manager.isHovering = hovering
                if !hovering {
                    manager.isPeeking = false
                }
            }
        }
    }

    @ViewBuilder
    private var veilSurface: some View {
        switch manager.style {
        case .black:
            Color.black
                .opacity(effectiveOpacity)
                .animation(.easeInOut(duration: 0.14), value: effectiveOpacity)

        case .white:
            Color.white
                .opacity(effectiveOpacity)
                .animation(.easeInOut(duration: 0.14), value: effectiveOpacity)

        case .blur:
            ZStack {
                VisualEffectBlurView(material: .fullScreenUI, blendingMode: .behindWindow)
                    .opacity(manager.isPeeking ? 0.05 : min(1.0, max(0.35, manager.opacity)))
                Color.black
                    .opacity(manager.isPeeking ? 0.03 : max(0.0, (manager.opacity - 0.55) * 0.75))
            }
            .animation(.easeInOut(duration: 0.14), value: effectiveOpacity)
        }
    }

    private var borderColor: Color {
        switch manager.style {
        case .white:
            return Color.black.opacity(manager.isHovering ? 0.24 : 0.12)
        case .black, .blur:
            return Color.white.opacity(manager.isHovering ? 0.28 : 0.12)
        }
    }

    private var miniToolbar: some View {
        HStack(spacing: 6) {
            // Style switcher: Black / White / Blur
            HStack(spacing: 2) {
                ForEach(StudyVeilStyle.allCases) { styleOption in
                    let isSelected = manager.style == styleOption
                    Button {
                        manager.style = styleOption
                    } label: {
                        Text(styleOption.title)
                            .font(.system(size: 9.5, weight: isSelected ? .bold : .medium))
                            .foregroundStyle(isSelected ? Color.black : Color.white.opacity(0.82))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(
                                Capsule().fill(isSelected ? Color.white : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(Capsule().fill(Color.white.opacity(0.10)))

            // Opacity / Blur intensity slider
            Slider(value: $manager.opacity, in: 0.20...1.0, step: 0.02)
                .controlSize(.mini)
                .tint(.white)
                .frame(width: 72)
                .help("Adjust Opacity / Blur Intensity")

            // Press-and-hold Quick Peek button
            PeekHoldButton(isPeeking: $manager.isPeeking)
                .frame(width: 58, height: 22)

            // Close button
            Button {
                manager.hide()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.85))
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Color.white.opacity(0.14)))
            }
            .buttonStyle(.plain)
            .help("Close Study Veil")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(Color.black.opacity(0.84))
                .overlay(
                    Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75)
                )
        )
    }
}

/// Native NSVisualEffectView wrapper for frosted-glass Blur mode.
struct VisualEffectBlurView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.isEmphasized = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = .active
    }
}

/// Press-and-hold Quick Peek button implemented in AppKit so mouseDown/mouseUp responds instantaneously
/// without conflicting with isMovableByWindowBackground.
struct PeekHoldButton: NSViewRepresentable {
    @Binding var isPeeking: Bool

    func makeNSView(context: Context) -> PeekHoldButtonNSView {
        let view = PeekHoldButtonNSView()
        view.onPeekChange = { peeking in
            withAnimation(.easeInOut(duration: 0.12)) {
                isPeeking = peeking
            }
        }
        view.updateStyle(peeking: isPeeking)
        return view
    }

    func updateNSView(_ nsView: PeekHoldButtonNSView, context: Context) {
        nsView.onPeekChange = { peeking in
            withAnimation(.easeInOut(duration: 0.12)) {
                isPeeking = peeking
            }
        }
        nsView.updateStyle(peeking: isPeeking)
    }
}

final class PeekHoldButtonNSView: NSView {
    var onPeekChange: ((Bool) -> Void)?

    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "Peek")

    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 11

        iconView.translatesAutoresizingMaskIntoConstraints = false
        if let sym = NSImage(systemSymbolName: "eye.fill", accessibilityDescription: "Peek") {
            let cfg = NSImage.SymbolConfiguration(pointSize: 9.5, weight: .bold)
            iconView.image = sym.withSymbolConfiguration(cfg)
        }

        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = .systemFont(ofSize: 9.5, weight: .semibold)

        addSubview(iconView)
        addSubview(label)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 12),
            iconView.heightAnchor.constraint(equalToConstant: 12),

            label.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 4),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
            label.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])

        toolTip = "Click and hold (or hold Option) to peek under the veil"
        updateStyle(peeking: false)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateStyle(peeking: Bool) {
        layer?.backgroundColor = peeking
            ? NSColor.systemCyan.cgColor
            : NSColor.white.withAlphaComponent(0.14).cgColor
        iconView.contentTintColor = peeking ? .black : .white
        label.textColor = peeking ? .black : .white
    }

    override func mouseDown(with event: NSEvent) {
        updateStyle(peeking: true)
        onPeekChange?(true)
    }

    override func mouseUp(with event: NSEvent) {
        updateStyle(peeking: false)
        onPeekChange?(false)
    }
}
