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
                    .padding(.leading, 10)
                    .padding(.trailing, 38)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            // Dedicated top-right Move / Drag Handle (always subtly accessible, brightens on hover)
            VStack {
                HStack {
                    Spacer()
                    VeilMoveHandle(
                        isLightSurface: manager.style == .white,
                        isVeilHovering: manager.isHovering,
                        onDragMove: { origin in
                            manager.movePanel(to: origin)
                        },
                        onDragEnd: {
                            manager.finishInteractiveMove()
                        }
                    )
                    .frame(width: 24, height: 24)
                    .padding(.top, 7)
                    .padding(.trailing, 7)
                }
                Spacer()
            }

            // Subtle bottom-right corner resize hint when hovering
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
                if let mosaic = manager.mosaicImage {
                    Image(decorative: mosaic, scale: 1.0)
                        .interpolation(.none)
                        .resizable()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .opacity(manager.isPeeking ? 0.06 : 1.0)
                } else {
                    // Graceful fallback when Screen Recording permission is unavailable:
                    // frosted glass + subtle pixel-grid mosaic pattern scaled by the slider.
                    ZStack {
                        VisualEffectBlurView(material: .fullScreenUI, blendingMode: .behindWindow)
                        PixelGridFallbackOverlay(blockSize: manager.pixelBlockSize)
                    }
                    .opacity(manager.isPeeking ? 0.06 : 1.0)
                }
            }
            .animation(.easeInOut(duration: 0.14), value: manager.isPeeking)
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

            // Opacity (Black/White) or Pixel Block Size (6px–40px in Blur mode) slider
            Slider(value: $manager.opacity, in: 0.20...1.0, step: 0.02)
                .controlSize(.mini)
                .tint(.white)
                .frame(width: 72)
                .help(
                    manager.style == .blur
                        ? "Mosaic Pixel Size (\(Int(manager.pixelBlockSize))px)"
                        : "Adjust Opacity"
                )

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

/// Subtle pixel-grid checkerboard overlay rendered over `NSVisualEffectView` when Screen Recording permission is unavailable.
private struct PixelGridFallbackOverlay: View {
    let blockSize: CGFloat

    var body: some View {
        Canvas(opaque: false, rendersAsynchronously: false) { ctx, size in
            let step = max(6.0, min(40.0, blockSize))
            let cols = Int(ceil(size.width / step))
            let rows = Int(ceil(size.height / step))

            for row in 0..<rows {
                for col in 0..<cols {
                    let isAlt = (row + col).isMultiple(of: 2)
                    let cellRect = CGRect(
                        x: CGFloat(col) * step,
                        y: CGFloat(row) * step,
                        width: step,
                        height: step
                    )
                    let tint = isAlt ? Color.black.opacity(0.20) : Color.white.opacity(0.06)
                    ctx.fill(Path(cellRect), with: .color(tint))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Native NSVisualEffectView wrapper for frosted-glass fallback mode.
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

/// Dedicated top-right Move / Drag Handle with native open-hand / closed-hand cursors
/// and smooth direct `NSPanel` origin tracking.
struct VeilMoveHandle: NSViewRepresentable {
    let isLightSurface: Bool
    let isVeilHovering: Bool
    let onDragMove: (NSPoint) -> Void
    let onDragEnd: () -> Void

    func makeNSView(context: Context) -> VeilMoveHandleNSView {
        let view = VeilMoveHandleNSView()
        view.onDragMove = onDragMove
        view.onDragEnd = onDragEnd
        view.updateAppearance(isLightSurface: isLightSurface, isVeilHovering: isVeilHovering)
        return view
    }

    func updateNSView(_ nsView: VeilMoveHandleNSView, context: Context) {
        nsView.onDragMove = onDragMove
        nsView.onDragEnd = onDragEnd
        nsView.updateAppearance(isLightSurface: isLightSurface, isVeilHovering: isVeilHovering)
    }
}

final class VeilMoveHandleNSView: NSView {
    var onDragMove: ((NSPoint) -> Void)?
    var onDragEnd: (() -> Void)?

    private let iconView = NSImageView()
    private var trackingAreaRef: NSTrackingArea?
    private var isHandleHovered: Bool = false
    private var isDragging: Bool = false
    private var isLightSurface: Bool = false
    private var isVeilHovering: Bool = false

    private var dragStartMouseScreen: NSPoint = .zero
    private var dragStartWindowOrigin: NSPoint = .zero

    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.borderWidth = 0.75

        iconView.translatesAutoresizingMaskIntoConstraints = false
        if let sym = NSImage(
            systemSymbolName: "arrow.up.and.down.and.arrow.left.and.right",
            accessibilityDescription: "Move Study Veil"
        ) {
            let cfg = NSImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
            iconView.image = sym.withSymbolConfiguration(cfg)
        }
        addSubview(iconView)

        NSLayoutConstraint.activate([
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 13),
            iconView.heightAnchor.constraint(equalToConstant: 13)
        ])

        toolTip = "Drag to move Study Veil"
        applyStyle()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateAppearance(isLightSurface: Bool, isVeilHovering: Bool) {
        self.isLightSurface = isLightSurface
        self.isVeilHovering = isVeilHovering
        applyStyle()
    }

    private func applyStyle() {
        if isLightSurface {
            let bgAlpha: CGFloat = isDragging ? 0.24 : (isHandleHovered ? 0.16 : (isVeilHovering ? 0.10 : 0.06))
            let iconAlpha: CGFloat = isDragging ? 0.95 : (isHandleHovered ? 0.85 : (isVeilHovering ? 0.60 : 0.35))
            layer?.backgroundColor = NSColor.black.withAlphaComponent(bgAlpha).cgColor
            layer?.borderColor = NSColor.black.withAlphaComponent(isHandleHovered || isDragging ? 0.22 : 0.10).cgColor
            iconView.contentTintColor = NSColor.black.withAlphaComponent(iconAlpha)
        } else {
            let bgAlpha: CGFloat = isDragging ? 0.88 : (isHandleHovered ? 0.78 : (isVeilHovering ? 0.62 : 0.36))
            let iconAlpha: CGFloat = isDragging ? 1.0 : (isHandleHovered ? 0.95 : (isVeilHovering ? 0.78 : 0.45))
            layer?.backgroundColor = NSColor.black.withAlphaComponent(bgAlpha).cgColor
            layer?.borderColor = NSColor.white.withAlphaComponent(isHandleHovered || isDragging ? 0.32 : 0.14).cgColor
            iconView.contentTintColor = NSColor.white.withAlphaComponent(iconAlpha)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .cursorUpdate],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: isDragging ? .closedHand : .openHand)
    }

    override func cursorUpdate(with event: NSEvent) {
        (isDragging ? NSCursor.closedHand : NSCursor.openHand).set()
    }

    override func mouseEntered(with event: NSEvent) {
        isHandleHovered = true
        applyStyle()
        NSCursor.openHand.set()
    }

    override func mouseExited(with event: NSEvent) {
        isHandleHovered = false
        applyStyle()
        if !isDragging {
            NSCursor.arrow.set()
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        isDragging = true
        dragStartMouseScreen = NSEvent.mouseLocation
        dragStartWindowOrigin = window.frame.origin
        applyStyle()
        NSCursor.closedHand.push()
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragging else { return }
        let current = NSEvent.mouseLocation
        let dx = current.x - dragStartMouseScreen.x
        let dy = current.y - dragStartMouseScreen.y
        let newOrigin = NSPoint(
            x: round(dragStartWindowOrigin.x + dx),
            y: round(dragStartWindowOrigin.y + dy)
        )
        onDragMove?(newOrigin)
    }

    override func mouseUp(with event: NSEvent) {
        guard isDragging else { return }
        isDragging = false
        NSCursor.pop()
        applyStyle()
        if isHandleHovered {
            NSCursor.openHand.set()
        } else {
            NSCursor.arrow.set()
        }
        onDragEnd?()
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
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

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
