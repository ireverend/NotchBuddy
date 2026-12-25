import AppKit
import CoreGraphics
import SwiftUI

final class NotchPanel: NSPanel {
    /// Prevent AppKit from silently clamping the panel below the menu bar (`visibleFrame.maxY`),
    /// pinning it strictly flush against `screen.frame.maxY` (top ceiling/bezel).
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        return frameRect
    }

    /// Allow key-window focus when the user clicks into the Quick Notes scratchpad.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
        ignoresMouseEvents = true
        appearance = NSAppearance(named: .darkAqua)

        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        // Start without .fullScreenAuxiliary; NotchWindowController sets the exact behavior from settings
        collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .ignoresCycle
        ]
    }
}

/// Custom NSHostingView with 100% transparent backing layer and native NSDraggingDestination
/// so Finder/app file drops land reliably inside the non-activating notch panel.
final class NotchHostingView<Content: View>: NSHostingView<Content> {
    var onDragEntered: (() -> Void)?
    var onDragExited: (() -> Void)?
    var onFilesDropped: (([URL]) -> Void)?
    var onCollapsedClick: (() -> Bool)?

    required init(rootView: Content) {
        super.init(rootView: rootView)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.isOpaque = false
        registerForDraggedTypes([.fileURL])
    }

    @objc required dynamic init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isOpaque: Bool { false }

    override func mouseDown(with event: NSEvent) {
        if let onCollapsedClick, onCollapsedClick() {
            return
        }
        super.mouseDown(with: event)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard extractFileURLs(from: sender).isEmpty == false else { return [] }
        onDragEntered?()
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard extractFileURLs(from: sender).isEmpty == false else { return [] }
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        onDragExited?()
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = extractFileURLs(from: sender)
        guard !urls.isEmpty else { return false }
        onFilesDropped?(urls)
        return true
    }

    private func extractFileURLs(from info: NSDraggingInfo) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let objects = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options)
        return (objects as? [URL]) ?? []
    }
}

@MainActor
final class NotchWindowController {
    private let appState: AppState
    private let panel: NotchPanel
    private let hostingView: NotchHostingView<NotchRootView>

    private var activeScreenFrame: NSRect = .zero
    private var activeScreenID: CGDirectDisplayID = 0
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var observers: [NSObjectProtocol] = []
    private var fullScreenCheckTimer: Timer?

    private var hoverExpandWorkItem: DispatchWorkItem?
    private var hoverCollapseWorkItem: DispatchWorkItem?
    private var clickThroughWorkItem: DispatchWorkItem?

    private var idleDragPasteboardCount: Int = NSPasteboard(name: .drag).changeCount
    private var isExternalFileDragActive: Bool = false
    private var isInFullScreenSpace: Bool = false
    private var isPanelOrderedOut: Bool = true
    private var lastPetTrackTime: TimeInterval = 0
    private var hotkeyManager: GlobalHotkeyManager?

    init(appState: AppState) {
        self.appState = appState

        let initialRect = NSRect(
            x: 0,
            y: 0,
            width: NotchGeometry.panelWidth,
            height: NotchGeometry.panelHeight
        )
        self.panel = NotchPanel(contentRect: initialRect)
        self.hostingView = NotchHostingView(rootView: NotchRootView(appState: appState))
        self.hostingView.sizingOptions = []
        self.hostingView.wantsLayer = true
        self.hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        self.hostingView.layer?.isOpaque = false
        self.hostingView.autoresizingMask = [.width, .height]
        self.panel.contentView = hostingView

        configureHandlers()
        setupGlobalHotkey()
        repositionPanelToTargetScreen(pointerLocation: NSEvent.mouseLocation)
        installEventMonitors()
        observeSystemChanges()
        startFullScreenMonitor()
        applyDisplayModeAndFullScreenState()
    }

    deinit {
        fullScreenCheckTimer?.invalidate()
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        for obs in observers {
            NotificationCenter.default.removeObserver(obs)
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
    }

    func show() {
        updateCollectionBehavior()
        evaluateFullScreenState()
        applyDisplayModeAndFullScreenState()
    }

    private func configureHandlers() {
        appState.settings.onDisplaySettingsChanged = { [weak self] in
            self?.repositionPanelToTargetScreen(pointerLocation: NSEvent.mouseLocation)
            self?.evaluateFullScreenState()
            self?.applyDisplayModeAndFullScreenState()
        }

        appState.onTextFocusReleased = { [weak self] in
            guard let self else { return }
            if self.panel.firstResponder is NSTextView {
                self.panel.makeFirstResponder(nil)
            }
            self.scheduleCollapseIfPointerOutside()
        }

        appState.ocrManager.onRequestCollapseNotch = { [weak self] in
            guard let self else { return false }
            let wasExpanded = self.appState.isExpanded
            if wasExpanded {
                self.collapseNow()
            }
            return wasExpanded
        }

        appState.settings.onHotkeySettingChanged = { [weak self] in
            guard let self else { return }
            self.hotkeyManager?.setEnabled(self.appState.settings.isGlobalHotkeyEnabled)
        }

        hostingView.onCollapsedClick = { [weak self] in
            guard let self else { return false }
            guard !self.appState.isExpanded,
                  !self.appState.isHiddenForFullScreen,
                  !self.appState.isFullScreenCollapsedOnly,
                  self.appState.settings.displayMode == .click else {
                return false
            }
            self.expandImmediately()
            return true
        }

        hostingView.onDragEntered = { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, !self.appState.isHiddenForFullScreen, !self.appState.isFullScreenCollapsedOnly else { return }
                self.hoverCollapseWorkItem?.cancel()
                if !self.isExternalFileDragActive {
                    self.appState.petEngine.notifyDragFileIn()
                }
                self.isExternalFileDragActive = true
                self.appState.setOverlay(.none)
                self.appState.activeTab = .shelf
                self.appState.isFileDragTargeted = true
                self.expandImmediately()
            }
        }

        hostingView.onDragExited = { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isExternalFileDragActive = false
                self.appState.isFileDragTargeted = false
                self.scheduleCollapseIfPointerOutside()
            }
        }

        hostingView.onFilesDropped = { [weak self] urls in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isExternalFileDragActive = false
                self.appState.handleIncomingFileDrop(urls)
            }
        }
    }

    private func setupGlobalHotkey() {
        let manager = GlobalHotkeyManager { [weak self] in
            guard let self else { return }
            self.toggleNotchFromHotkey()
        }
        manager.setEnabled(appState.settings.isGlobalHotkeyEnabled)
        hotkeyManager = manager
    }

    private func toggleNotchFromHotkey() {
        if isPanelOrderedOut {
            panel.orderFrontRegardless()
            isPanelOrderedOut = false
        }
        if appState.isExpanded {
            collapseNow()
        } else {
            expandImmediately()
        }
    }

    private func observeSystemChanges() {
        let screenObs = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.repositionPanelToTargetScreen(pointerLocation: NSEvent.mouseLocation)
                self?.evaluateFullScreenState()
            }
        }

        let spaceObs = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluateFullScreenState()
            }
        }

        let appObs = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluateFullScreenState()
            }
        }

        observers = [screenObs, spaceObs, appObs]
    }

    private func startFullScreenMonitor() {
        // Lightweight 0.5s check alongside space/app notifications catches native Spaces + full-screen videos reliably
        let timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluateFullScreenState()
            }
        }
        timer.tolerance = 0.12
        fullScreenCheckTimer = timer
        evaluateFullScreenState()
    }

    // MARK: - Screen Detection & Exact Top-Ceiling Anchoring

    private func resolveTargetScreen(pointerLocation: NSPoint) -> NSScreen? {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return nil }

        switch appState.settings.screenFollowMode {
        case .builtInOnly:
            if let builtIn = screens.first(where: { screen in
                guard let id = displayID(for: screen) else { return false }
                return CGDisplayIsBuiltin(id) != 0
            }) {
                return builtIn
            }
            return screens.first(where: { $0.auxiliaryTopLeftArea != nil }) ?? NSScreen.main ?? screens.first

        case .followActive:
            if let underCursor = screens.first(where: { $0.frame.contains(pointerLocation) }) {
                return underCursor
            }
            return NSScreen.main ?? screens.first
        }
    }

    private func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber).map {
            CGDirectDisplayID($0.uint32Value)
        }
    }

    func repositionPanelToTargetScreen(pointerLocation: NSPoint) {
        guard let screen = resolveTargetScreen(pointerLocation: pointerLocation) else { return }
        let newID = displayID(for: screen) ?? 0

        let hasNotch = (screen.auxiliaryTopLeftArea != nil) && (screen.safeAreaInsets.top > 0)
        let notchWidth: CGFloat
        if hasNotch,
           let leftArea = screen.auxiliaryTopLeftArea,
           let rightArea = screen.auxiliaryTopRightArea {
            let computed = screen.frame.width - leftArea.width - rightArea.width
            notchWidth = max(140, min(260, computed))
        } else {
            notchWidth = 186
        }

        let notchHeight: CGFloat = hasNotch ? screen.safeAreaInsets.top : 28
        let newGeometry = NotchGeometry(
            notchWidth: notchWidth,
            notchHeight: notchHeight,
            hasPhysicalNotch: hasNotch
        )

        let roamHalfWidth = max(48, (max(notchWidth, 196) / 2.0) - 24.0)
        appState.petEngine.updateRoamLimit(roamHalfWidth)

        if activeScreenID == newID && activeScreenFrame == screen.frame && appState.geometry == newGeometry {
            return
        }

        activeScreenID = newID
        activeScreenFrame = screen.frame
        appState.geometry = newGeometry

        let panelWidth = NotchGeometry.panelWidth
        let panelHeight = NotchGeometry.panelHeight
        let originX = round(screen.frame.midX - panelWidth / 2.0)
        // Pin strictly to screen.frame.maxY (top ceiling/bezel) with zero gap
        let originY = screen.frame.maxY - panelHeight

        panel.setFrame(NSRect(x: originX, y: originY, width: panelWidth, height: panelHeight), display: true)
    }

    // MARK: - Reliable Full-Screen Detection & Native Space Behavior

    private func updateCollectionBehavior() {
        let desired: NSWindow.CollectionBehavior
        if appState.settings.fullScreenBehavior == .hide {
            // Omit .fullScreenAuxiliary so macOS natively keeps NotchBuddy out of green-button full-screen spaces
            desired = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        } else {
            desired = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        }
        if panel.collectionBehavior != desired {
            panel.collectionBehavior = desired
        }
    }

    private func evaluateFullScreenState() {
        // Never hide or toggle visibility mid-drag while the user is holding a mouse button
        if NSEvent.pressedMouseButtons != 0 || isExternalFileDragActive || appState.isFileDragTargeted || appState.isOutboundDragging {
            return
        }
        let detected = detectFullScreenOnActiveScreen()
        if detected != isInFullScreenSpace {
            isInFullScreenSpace = detected
            applyDisplayModeAndFullScreenState()
        } else if detected && appState.settings.fullScreenBehavior == .hide && !isPanelOrderedOut && appState.activeOverlay != .settings {
            applyDisplayModeAndFullScreenState()
        }
    }

    private func detectFullScreenOnActiveScreen() -> Bool {
        guard activeScreenFrame.width > 0, activeScreenFrame.height > 0 else { return false }
        guard let windowList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return false
        }

        let primaryMaxY = NSScreen.screens.first?.frame.maxY ?? activeScreenFrame.maxY
        let cgScreenRect = CGRect(
            x: activeScreenFrame.minX,
            y: primaryMaxY - activeScreenFrame.maxY,
            width: activeScreenFrame.width,
            height: activeScreenFrame.height
        )

        var menuBarVisibleOnScreen = false
        var hasFullScreenWindow = false
        let myPID = ProcessInfo.processInfo.processIdentifier
        let mainMenuLayer = Int(CGWindowLevelForKey(.mainMenuWindow)) // 24
        let statusLayer = Int(CGWindowLevelForKey(.statusWindow))     // 25

        for info in windowList {
            guard let boundsDict = info[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else {
                continue
            }

            let intersection = bounds.intersection(cgScreenRect)
            guard !intersection.isNull, intersection.width > 20, intersection.height > 4 else { continue }

            let layer = (info[kCGWindowLayer as String] as? Int) ?? 0
            let owner = (info[kCGWindowOwnerName as String] as? String) ?? ""
            let name = (info[kCGWindowName as String] as? String) ?? ""
            let ownerPID = (info[kCGWindowOwnerPID as String] as? pid_t) ?? 0
            let alpha = (info[kCGWindowAlpha as String] as? Double) ?? 1.0

            // (a) Check for standard macOS Menubar window at layer 24 (or Control Center status bar at layer 25)
            if layer == mainMenuLayer && (owner == "Window Server" || name == "Menubar" || bounds.minY <= cgScreenRect.minY + 4) {
                menuBarVisibleOnScreen = true
                continue
            }
            if layer == statusLayer
                && (owner == "Control Center" || owner == "SystemUIServer" || owner == "Window Server")
                && bounds.minY <= cgScreenRect.minY + 4
                && bounds.height <= 46 {
                menuBarVisibleOnScreen = true
                continue
            }

            // Exclude NotchBuddy, invisible helper/drag windows, and high overlay/drag layers (e.g. kCGDraggingWindowLevel = 500)
            if ownerPID == myPID || alpha <= 0.05 || layer < 0 || layer >= 20 { continue }
            if owner == "Dock"
                || owner == "Wallpaper"
                || owner == "Window Server"
                || owner == "WindowManager"
                || owner == "Control Center"
                || owner == "SystemUIServer" {
                continue
            }
            // Exclude Finder desktop backdrop if any slipped through
            if owner == "Finder" && name.isEmpty && layer == 0 && bounds == cgScreenRect {
                continue
            }

            // (b) Check if any normal visible app/video window covers the screen
            let safeTop = appState.geometry.hasPhysicalNotch ? appState.geometry.notchHeight : 0
            if bounds.width >= cgScreenRect.width - 2
                && bounds.height >= cgScreenRect.height - 40
                && bounds.minY <= cgScreenRect.minY + safeTop + 2 {
                hasFullScreenWindow = true
            }
        }

        // Full-screen if either the menu bar is hidden on this screen OR a visible full-screen app/video window covers it
        return !menuBarVisibleOnScreen || hasFullScreenWindow
    }

    private func applyDisplayModeAndFullScreenState() {
        updateCollectionBehavior()

        let behavior = appState.settings.fullScreenBehavior

        // Never hide while Settings is open or while a file drag-and-drop session is in progress
        let isDraggingFiles = isExternalFileDragActive || appState.isFileDragTargeted || appState.isOutboundDragging
        if isInFullScreenSpace && appState.activeOverlay != .settings && !isDraggingFiles {
            switch behavior {
            case .hide:
                hoverExpandWorkItem?.cancel()
                hoverExpandWorkItem = nil
                hoverCollapseWorkItem?.cancel()
                hoverCollapseWorkItem = nil
                clickThroughWorkItem?.cancel()
                clickThroughWorkItem = nil

                appState.setFullScreenState(hidden: true, collapsedOnly: false)
                if appState.isExpanded {
                    panel.makeFirstResponder(nil)
                    appState.setExpanded(false)
                }
                panel.ignoresMouseEvents = true
                if !isPanelOrderedOut {
                    panel.orderOut(nil)
                    isPanelOrderedOut = true
                }
                return

            case .collapsedOnly:
                appState.setFullScreenState(hidden: false, collapsedOnly: true)
                if isPanelOrderedOut {
                    panel.orderFrontRegardless()
                    isPanelOrderedOut = false
                }
                if appState.isExpanded {
                    collapseNow()
                }
                panel.ignoresMouseEvents = true
                return

            case .keepActive:
                appState.setFullScreenState(hidden: false, collapsedOnly: false)
                if isPanelOrderedOut {
                    panel.orderFrontRegardless()
                    isPanelOrderedOut = false
                }
            }
        } else {
            appState.setFullScreenState(hidden: false, collapsedOnly: false)
            if isPanelOrderedOut {
                panel.orderFrontRegardless()
                isPanelOrderedOut = false
            }
        }

        if appState.settings.displayMode == .pinned {
            expandImmediately()
        } else if appState.isExpanded && !appState.isTextInputFocused && !expandedHitRect.contains(NSEvent.mouseLocation) {
            scheduleCollapse()
        }
    }

    // MARK: - Pointer & Drag Monitors

    private func installEventMonitors() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseUp, .leftMouseDown]

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            let type = event.type
            let location = NSEvent.mouseLocation
            Task { @MainActor [weak self] in
                self?.handlePointerEvent(type: type, screenLocation: location, isGlobal: true)
            }
        }

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            let type = event.type
            let location = NSEvent.mouseLocation
            Task { @MainActor [weak self] in
                self?.handlePointerEvent(type: type, screenLocation: location, isGlobal: false)
            }
            return event
        }
    }

    private func handlePointerEvent(type: NSEvent.EventType, screenLocation: NSPoint, isGlobal: Bool) {
        if appState.settings.screenFollowMode == .followActive,
           !appState.isExpanded,
           !activeScreenFrame.contains(screenLocation) {
            repositionPanelToTargetScreen(pointerLocation: screenLocation)
            evaluateFullScreenState()
        }

        guard !appState.isHiddenForFullScreen else { return }

        switch type {
        case .mouseMoved:
            idleDragPasteboardCount = NSPasteboard(name: .drag).changeCount
            isExternalFileDragActive = false
            evaluatePointerMove(at: screenLocation)
            forwardCursorToInteractivePet(screenLocation: screenLocation)

        case .leftMouseDown:
            if isGlobal && appState.isExpanded && !expandedHitRect.contains(screenLocation) && !NSColorPanel.shared.isVisible {
                if appState.isTextInputFocused {
                    // Clicking outside while typing unfocuses Notes and restores normal hover collapse
                    panel.makeFirstResponder(nil)
                    appState.setTextInputFocused(false)
                    if appState.settings.displayMode != .pinned {
                        collapseNow()
                    }
                } else if appState.settings.displayMode == .click {
                    collapseNow()
                }
            }

        case .leftMouseDragged:
            evaluateFileDrag(at: screenLocation)

        case .leftMouseUp:
            idleDragPasteboardCount = NSPasteboard(name: .drag).changeCount
            if isExternalFileDragActive {
                isExternalFileDragActive = false
                appState.isFileDragTargeted = false
            }
            if appState.isExpanded && !appState.isOutboundDragging && !appState.isTextInputFocused && appState.settings.displayMode != .pinned {
                scheduleCollapseIfPointerOutside()
            }

        default:
            break
        }
    }

    private func forwardCursorToInteractivePet(screenLocation: NSPoint) {
        guard appState.settings.isPetEnabled,
              appState.settings.isInteractivePet,
              !appState.isExpanded else {
            return
        }

        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastPetTrackTime >= 0.085 else { return }

        let distanceFromTop = activeScreenFrame.maxY - screenLocation.y
        let relativeX = screenLocation.x - activeScreenFrame.midX

        if distanceFromTop >= -4 && distanceFromTop <= 170 && abs(relativeX) <= 260 {
            lastPetTrackTime = now
            let petCenterY = appState.geometry.collapsedTotalHeight - 14
            let relativeY = distanceFromTop - petCenterY
            appState.petEngine.handleCursorNearby(relativeX: relativeX, relativeY: relativeY)
        } else if appState.petEngine.isTrackingCursor {
            lastPetTrackTime = now
            appState.petEngine.handleCursorLeft()
        }
    }

    private func evaluatePointerMove(at point: NSPoint) {
        if appState.isFullScreenCollapsedOnly {
            panel.ignoresMouseEvents = true
            return
        }

        let mode = appState.settings.displayMode

        if mode == .pinned {
            if !appState.isExpanded {
                expandImmediately()
            }
            return
        }

        if appState.isExpanded {
            // Lock notch open while typing in Quick Notes or using NSColorPanel
            if expandedHitRect.contains(point) || appState.isTextInputFocused || NSColorPanel.shared.isVisible {
                hoverCollapseWorkItem?.cancel()
                hoverCollapseWorkItem = nil
            } else if !appState.isOutboundDragging && !isExternalFileDragActive {
                scheduleCollapse()
            }
            return
        }

        switch mode {
        case .hover:
            if collapsedTriggerRect.contains(point) {
                scheduleExpand()
            } else {
                hoverExpandWorkItem?.cancel()
                hoverExpandWorkItem = nil
            }

        case .click:
            panel.ignoresMouseEvents = !collapsedTriggerRect.contains(point)

        case .pinned:
            break
        }
    }

    private func evaluateFileDrag(at point: NSPoint) {
        guard !appState.isOutboundDragging, !appState.isFullScreenCollapsedOnly else { return }

        let dragPasteboard = NSPasteboard(name: .drag)
        let dragChanged = dragPasteboard.changeCount != idleDragPasteboardCount
        let hasFileURLs = dragPasteboard.canReadObject(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        )

        guard dragChanged && hasFileURLs else { return }

        if dragTriggerRect.contains(point) {
            hoverCollapseWorkItem?.cancel()
            if !isExternalFileDragActive {
                appState.petEngine.notifyDragFileIn()
            }
            isExternalFileDragActive = true
            appState.setOverlay(.none)
            appState.activeTab = .shelf
            appState.isFileDragTargeted = true
            expandImmediately()
        } else if appState.isExpanded && !expandedHitRect.contains(point) && appState.settings.displayMode != .pinned {
            isExternalFileDragActive = false
            appState.isFileDragTargeted = false
            scheduleCollapse()
        }
    }

    private var collapsedTriggerRect: NSRect {
        let geom = appState.geometry
        let width = max(geom.notchWidth, 210) + 16
        let height = geom.collapsedTotalHeight + 6
        return NSRect(
            x: activeScreenFrame.midX - width / 2.0,
            y: activeScreenFrame.maxY - height,
            width: width,
            height: height
        )
    }

    private var dragTriggerRect: NSRect {
        let geom = appState.geometry
        let width = max(geom.notchWidth, 210) + 96
        let height = geom.collapsedTotalHeight + 40
        return NSRect(
            x: activeScreenFrame.midX - width / 2.0,
            y: activeScreenFrame.maxY - height,
            width: width,
            height: height
        )
    }

    private var expandedHitRect: NSRect {
        let width = NotchGeometry.expandedWidth + 24
        let height = appState.geometry.expandedHeight + 20
        return NSRect(
            x: activeScreenFrame.midX - width / 2.0,
            y: activeScreenFrame.maxY - height,
            width: width,
            height: height
        )
    }

    private func scheduleExpand() {
        let delay = appState.settings.hoverDelay
        if delay <= 0.01 {
            expandImmediately()
            return
        }
        guard hoverExpandWorkItem == nil else { return }
        hoverCollapseWorkItem?.cancel()

        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.hoverExpandWorkItem = nil
                if self.collapsedTriggerRect.contains(NSEvent.mouseLocation) {
                    self.expandImmediately()
                }
            }
        }
        hoverExpandWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func expandImmediately() {
        hoverExpandWorkItem?.cancel()
        hoverExpandWorkItem = nil
        hoverCollapseWorkItem?.cancel()
        hoverCollapseWorkItem = nil
        clickThroughWorkItem?.cancel()
        clickThroughWorkItem = nil

        panel.ignoresMouseEvents = false
        panel.orderFrontRegardless()
        isPanelOrderedOut = false
        appState.setExpanded(true)
    }

    private func scheduleCollapseIfPointerOutside() {
        guard appState.settings.displayMode != .pinned, !appState.isTextInputFocused else { return }
        if !expandedHitRect.contains(NSEvent.mouseLocation) && !NSColorPanel.shared.isVisible {
            scheduleCollapse()
        }
    }

    private func scheduleCollapse() {
        guard appState.settings.displayMode != .pinned, !appState.isTextInputFocused else { return }
        guard hoverCollapseWorkItem == nil else { return }
        hoverExpandWorkItem?.cancel()
        hoverExpandWorkItem = nil

        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.hoverCollapseWorkItem = nil
                guard self.appState.settings.displayMode != .pinned,
                      !self.appState.isOutboundDragging,
                      !self.isExternalFileDragActive,
                      !self.appState.isTextInputFocused,
                      !NSColorPanel.shared.isVisible else { return }
                guard !self.expandedHitRect.contains(NSEvent.mouseLocation) else { return }
                self.collapseNow()
            }
        }
        hoverCollapseWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.26, execute: work)
    }

    private func collapseNow() {
        panel.makeFirstResponder(nil)
        appState.setExpanded(false)
        clickThroughWorkItem?.cancel()

        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, !self.appState.isExpanded else { return }
                self.panel.ignoresMouseEvents = true
            }
        }
        clickThroughWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28, execute: work)
    }
}
