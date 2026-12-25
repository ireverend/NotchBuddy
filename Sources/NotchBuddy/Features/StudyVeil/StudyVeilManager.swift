import AppKit
import CoreGraphics
import Foundation
import SwiftUI

enum StudyVeilStyle: String, CaseIterable, Identifiable {
    case black
    case white
    case blur

    var id: String { rawValue }

    var title: String {
        switch self {
        case .black: return "Black"
        case .white: return "White"
        case .blur: return "Blur"
        }
    }
}

final class StudyVeilPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        minSize = NSSize(width: 240, height: 76)
        acceptsMouseMovedEvents = true
    }
}

/// Manages the floating, resizable, always-on-top Study Veil answer blocker panel.
/// Persists style, opacity/pixel block size, and frame dimensions in UserDefaults.
@MainActor
final class StudyVeilManager: NSObject, ObservableObject, NSWindowDelegate {
    private enum Keys {
        static let style = "NotchBuddy.studyVeil.style"
        static let opacity = "NotchBuddy.studyVeil.opacity"
        static let frameX = "NotchBuddy.studyVeil.frameX"
        static let frameY = "NotchBuddy.studyVeil.frameY"
        static let frameW = "NotchBuddy.studyVeil.frameW"
        static let frameH = "NotchBuddy.studyVeil.frameH"
    }

    @Published private(set) var isVisible: Bool = false
    @Published var isHovering: Bool = false
    @Published var isPeeking: Bool = false {
        didSet {
            if isPeeking {
                stopMosaicTimer()
            } else if isVisible && style == .blur {
                startMosaicUpdates()
            }
        }
    }
    @Published private(set) var mosaicImage: CGImage?

    @Published var style: StudyVeilStyle {
        didSet {
            UserDefaults.standard.set(style.rawValue, forKey: Keys.style)
            syncMosaicCaptureState()
        }
    }

    /// Controls veil opacity in Black/White modes and maps to `pixelBlockSize` (6px...40px) in Blur mode.
    @Published var opacity: Double {
        didSet {
            UserDefaults.standard.set(opacity, forKey: Keys.opacity)
            if isVisible && style == .blur && !isPeeking {
                repixellateImmediately()
            }
        }
    }

    /// Pixel block size in points (6px to 40px) derived directly from the toolbar slider.
    var pixelBlockSize: CGFloat {
        let normalized = max(0.0, min(1.0, (opacity - 0.20) / 0.80))
        return round(6.0 + normalized * 34.0)
    }

    private var panel: StudyVeilPanel?
    private var keyMonitor: Any?

    private let mosaicCapturer = StudyVeilMosaicCapturer()
    private var mosaicTimer: Timer?
    private var isCaptureInFlight: Bool = false
    private var lastInteractiveCaptureTime: TimeInterval = 0

    override init() {
        let defaults = UserDefaults.standard
        if let raw = defaults.string(forKey: Keys.style), let saved = StudyVeilStyle(rawValue: raw) {
            self.style = saved
        } else {
            self.style = .blur
        }

        if defaults.object(forKey: Keys.opacity) != nil {
            self.opacity = min(1.0, max(0.20, defaults.double(forKey: Keys.opacity)))
        } else {
            self.opacity = 0.96
        }

        super.init()
    }

    deinit {
        mosaicTimer?.invalidate()
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
    }

    func toggle() {
        if isVisible {
            hide()
        } else {
            show()
        }
    }

    func show() {
        if panel == nil {
            createPanel()
        }
        guard let panel else { return }
        panel.orderFrontRegardless()
        isVisible = true
        isPeeking = false
        installPeekKeyMonitor()
        syncMosaicCaptureState()
    }

    func hide() {
        isVisible = false
        isPeeking = false
        isHovering = false
        removePeekKeyMonitor()
        stopMosaicTimer()
        mosaicImage = nil
        Task {
            await mosaicCapturer.invalidateCache()
        }
        panel?.orderOut(nil)
    }

    /// Called during interactive drag via the dedicated top-right move handle so the panel and mosaic update smoothly.
    func movePanel(to origin: NSPoint) {
        guard let panel else { return }
        panel.setFrameOrigin(origin)
        triggerInteractiveMosaicRefresh()
    }

    func finishInteractiveMove() {
        persistFrame()
        triggerInteractiveMosaicRefresh(force: true)
    }

    // MARK: - Pixelated Mosaic Capture Loop

    private func syncMosaicCaptureState() {
        guard isVisible, style == .blur, !isPeeking else {
            stopMosaicTimer()
            if style != .blur {
                mosaicImage = nil
            }
            return
        }
        startMosaicUpdates()
    }

    private func startMosaicUpdates() {
        stopMosaicTimer()
        guard isVisible, style == .blur, !isPeeking else { return }

        // Immediate initial frame
        requestMosaicCapture()

        // Lightweight ~10 fps refresh while stationary so underlying scrolling stays in sync with low CPU usage
        let timer = Timer.scheduledTimer(withTimeInterval: 0.10, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.requestMosaicCapture()
            }
        }
        timer.tolerance = 0.02
        mosaicTimer = timer
    }

    private func stopMosaicTimer() {
        mosaicTimer?.invalidate()
        mosaicTimer = nil
    }

    private func triggerInteractiveMosaicRefresh(force: Bool = false) {
        guard isVisible, style == .blur, !isPeeking else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard force || (now - lastInteractiveCaptureTime >= 0.033) else { return }
        lastInteractiveCaptureTime = now
        requestMosaicCapture()
    }

    private func repixellateImmediately() {
        let blockSize = pixelBlockSize
        Task { [weak self] in
            guard let self else { return }
            if let updated = await self.mosaicCapturer.repixellateLastFrame(blockSize: blockSize) {
                guard self.isVisible, self.style == .blur, !self.isPeeking else { return }
                self.mosaicImage = updated
            } else {
                self.requestMosaicCapture()
            }
        }
    }

    private func requestMosaicCapture() {
        guard isVisible, style == .blur, !isPeeking else { return }
        guard !isCaptureInFlight else { return }
        guard let panel, panel.windowNumber > 0 else { return }

        guard StudyVeilMosaicCapturer.hasScreenRecordingPermission() else {
            if mosaicImage != nil {
                mosaicImage = nil
            }
            return
        }

        let panelFrame = panel.frame
        guard let targetScreen = screenContaining(panelFrame) else { return }
        guard let screenNum = targetScreen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return
        }
        let displayID = CGDirectDisplayID(screenNum.uint32Value)
        let screenFrame = targetScreen.frame
        let windowID = CGWindowID(panel.windowNumber)
        let blockSize = pixelBlockSize

        isCaptureInFlight = true
        Task { [weak self] in
            guard let self else { return }
            let captured = await self.mosaicCapturer.captureAndPixellate(
                panelFrame: panelFrame,
                screenFrame: screenFrame,
                displayID: displayID,
                excludedWindowID: windowID,
                blockSize: blockSize
            )
            self.isCaptureInFlight = false
            guard self.isVisible, self.style == .blur, !self.isPeeking else { return }
            self.mosaicImage = captured
        }
    }

    private func screenContaining(_ rect: NSRect) -> NSScreen? {
        let center = NSPoint(x: rect.midX, y: rect.midY)
        if let match = NSScreen.screens.first(where: { $0.frame.contains(center) }) {
            return match
        }
        return panel?.screen ?? NSScreen.main ?? NSScreen.screens.first
    }

    // MARK: - Panel Setup & Persistence

    private func createPanel() {
        let frame = restoredFrame()
        let newPanel = StudyVeilPanel(contentRect: frame)
        newPanel.delegate = self

        let hosting = NSHostingView(rootView: StudyVeilView(manager: self))
        hosting.sizingOptions = []
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        hosting.layer?.isOpaque = false
        hosting.autoresizingMask = [.width, .height]

        newPanel.contentView = hosting
        panel = newPanel
    }

    private func restoredFrame() -> NSRect {
        let defaults = UserDefaults.standard
        let defaultW: CGFloat = 460
        let defaultH: CGFloat = 170

        let screen = NSScreen.main ?? NSScreen.screens.first
        let screenFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let savedW = defaults.double(forKey: Keys.frameW)
        let savedH = defaults.double(forKey: Keys.frameH)
        let w = savedW >= 240 ? CGFloat(savedW) : defaultW
        let h = savedH >= 76 ? CGFloat(savedH) : defaultH

        if defaults.object(forKey: Keys.frameX) != nil, defaults.object(forKey: Keys.frameY) != nil {
            let x = CGFloat(defaults.double(forKey: Keys.frameX))
            let y = CGFloat(defaults.double(forKey: Keys.frameY))
            let candidate = NSRect(x: x, y: y, width: w, height: h)
            // Ensure restored frame is still visible on at least one connected screen
            if NSScreen.screens.contains(where: { $0.frame.intersects(candidate) }) {
                return candidate
            }
        }

        let centeredX = round(screenFrame.midX - w / 2.0)
        let centeredY = round(screenFrame.midY - h / 2.0)
        return NSRect(x: centeredX, y: centeredY, width: w, height: h)
    }

    private func persistFrame() {
        guard let frame = panel?.frame else { return }
        let defaults = UserDefaults.standard
        defaults.set(Double(frame.origin.x), forKey: Keys.frameX)
        defaults.set(Double(frame.origin.y), forKey: Keys.frameY)
        defaults.set(Double(frame.size.width), forKey: Keys.frameW)
        defaults.set(Double(frame.size.height), forKey: Keys.frameH)
    }

    // Hold Option while hovering over the veil to Quick Peek at hidden answers
    private func installPeekKeyMonitor() {
        removePeekKeyMonitor()
        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let optionDown = event.modifierFlags.contains(.option)
            Task { @MainActor [weak self] in
                guard let self, self.isVisible, self.isHovering else { return }
                if self.isPeeking != optionDown {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        self.isPeeking = optionDown
                    }
                }
            }
        }
    }

    private func removePeekKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    func windowDidResize(_ notification: Notification) {
        persistFrame()
        triggerInteractiveMosaicRefresh()
    }

    func windowDidMove(_ notification: Notification) {
        persistFrame()
        triggerInteractiveMosaicRefresh()
    }
}
