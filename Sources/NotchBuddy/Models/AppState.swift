import AppKit
import Foundation
import SwiftUI

enum NotchTab: String, CaseIterable, Identifiable {
    case media
    case shelf
    case clipboard
    case notes
    case timer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .media: return "Media"
        case .shelf: return "Shelf"
        case .clipboard: return "Clips"
        case .notes: return "Notes"
        case .timer: return "Timer"
        }
    }

    var systemImage: String {
        switch self {
        case .media: return "music.note"
        case .shelf: return "tray.and.arrow.down.fill"
        case .clipboard: return "doc.on.clipboard"
        case .notes: return "note.text"
        case .timer: return "timer"
        }
    }
}

enum NotchOverlay: Equatable {
    case none
    case ramInspector
    case settings
    case cameraMirror
}

struct ChargingBanner: Equatable {
    let isPluggedIn: Bool
    let batteryPercent: Int
}

struct NotchGeometry: Equatable {
    var notchWidth: CGFloat = 192
    var notchHeight: CGFloat = 32
    var hasPhysicalNotch: Bool = false

    static let expandedWidth: CGFloat = 474
    static let panelWidth: CGFloat = 486
    static let panelHeight: CGFloat = 344

    /// Always 0 so the panel sits flush against the very top ceiling (`screen.frame.maxY`).
    var floatingTopMargin: CGFloat { 0 }

    var expandedHeight: CGFloat {
        let topClearance = hasPhysicalNotch ? notchHeight : 8
        return topClearance + 262
    }

    var collapsedChinHeight: CGFloat {
        34
    }

    var collapsedTotalHeight: CGFloat {
        if hasPhysicalNotch {
            return notchHeight + collapsedChinHeight
        }
        return 38
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var isExpanded: Bool = false
    @Published var activeTab: NotchTab = .media {
        didSet {
            if activeTab != .notes && isTextInputFocused {
                setTextInputFocused(false)
            }
        }
    }
    @Published var activeOverlay: NotchOverlay = .none
    @Published var isPetPickerVisible: Bool = false
    @Published var isFileDragTargeted: Bool = false
    @Published var isOutboundDragging: Bool = false {
        didSet {
            if !oldValue && isOutboundDragging {
                petEngine.notifyDragFileOut()
            }
        }
    }
    @Published var isTextInputFocused: Bool = false
    @Published var isHiddenForFullScreen: Bool = false
    @Published var isFullScreenCollapsedOnly: Bool = false
    @Published var geometry: NotchGeometry = NotchGeometry()
    @Published var chargingBanner: ChargingBanner?

    let settings: NotchSettings
    let petEngine: PetStateEngine
    let statsMonitor: SystemStatsMonitor
    let processMemoryMonitor: ProcessMemoryMonitor
    let clipboardManager: ClipboardManager
    let shelfManager: ShelfManager
    let notesManager: NotesManager
    let mediaManager: MediaManager
    let focusTimer: FocusTimerManager
    let cameraManager: CameraMirrorManager
    let hudMonitor: SystemHUDMonitor
    let studyVeilManager: StudyVeilManager
    let keepAwakeManager: KeepAwakeManager
    let ocrManager: QuickOCRManager
    let ocrMenuBarController: OCRMenuBarController
    let systemEventMonitor: PetSystemEventMonitor

    var onRequestQuit: (() -> Void)?
    var onTextFocusReleased: (() -> Void)?

    private var chargingBannerWorkItem: DispatchWorkItem?

    init() {
        self.settings = NotchSettings()
        self.petEngine = PetStateEngine()
        self.statsMonitor = SystemStatsMonitor()
        self.processMemoryMonitor = ProcessMemoryMonitor()
        self.clipboardManager = ClipboardManager()
        self.shelfManager = ShelfManager()
        self.notesManager = NotesManager()
        self.mediaManager = MediaManager()
        self.focusTimer = FocusTimerManager()
        self.cameraManager = CameraMirrorManager()
        self.hudMonitor = SystemHUDMonitor()
        self.studyVeilManager = StudyVeilManager()
        self.keepAwakeManager = KeepAwakeManager()
        let ocrManager = QuickOCRManager()
        self.ocrManager = ocrManager
        self.ocrMenuBarController = OCRMenuBarController(ocrManager: ocrManager, settings: self.settings)
        self.systemEventMonitor = PetSystemEventMonitor()

        self.ocrManager.onTextCopied = { [weak self] text in
            self?.clipboardManager.recordCopiedText(text)
        }

        self.ocrManager.onOCRStarted = { [weak self] in
            self?.petEngine.notifyOCRStarted()
        }

        self.ocrManager.onOCRFinished = { [weak self] didCopy in
            self?.petEngine.notifyOCRFinished(didCopyText: didCopy)
        }

        self.clipboardManager.onCopyDetected = { [weak self] in
            self?.petEngine.notifyCopy()
        }

        self.hudMonitor.onVolumeDirectionChanged = { [weak self] increased in
            self?.petEngine.notifyVolumeChanged(increased: increased)
        }

        self.systemEventMonitor.onPasteDetected = { [weak self] in
            self?.petEngine.notifyPaste()
        }

        self.systemEventMonitor.onScreenshotDetected = { [weak self] in
            self?.petEngine.notifyScreenshot()
        }

        self.systemEventMonitor.onDeviceWake = { [weak self] in
            self?.petEngine.notifyDeviceWake()
        }

        self.systemEventMonitor.onDeviceSleep = { [weak self] in
            self?.petEngine.notifyDeviceSleep()
        }

        self.settings.onOCRMenuBarSettingChanged = { [weak self] in
            self?.ocrMenuBarController.syncVisibility()
        }

        self.statsMonitor.onChargerPluggedIn = { [weak self] in
            self?.petEngine.notifyChargerPluggedIn()
        }

        self.statsMonitor.onChargerDisconnected = { [weak self] in
            self?.petEngine.notifyChargerDisconnected()
        }

        self.statsMonitor.onPowerStateChanged = { [weak self] isPluggedIn, percent in
            self?.showChargingBanner(isPluggedIn: isPluggedIn, batteryPercent: percent)
        }

        self.focusTimer.onTimerFinished = { [weak self] in
            self?.petEngine.triggerReaction(.happy, duration: 3.0)
        }

        self.settings.onPetSettingsChanged = { [weak self] in
            self?.syncPetSettings()
        }

        syncPetSettings()
    }

    func setExpanded(_ expanded: Bool) {
        guard isExpanded != expanded else { return }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
            isExpanded = expanded
            if !expanded {
                isPetPickerVisible = false
                isFileDragTargeted = false
                isTextInputFocused = false
                setOverlay(.none)
            }
        }
        mediaManager.setExpanded(expanded)
        if expanded {
            petEngine.notifyHoverOrExpand()
        }
    }

    func setTextInputFocused(_ focused: Bool) {
        guard isTextInputFocused != focused else { return }
        isTextInputFocused = focused
        if !focused {
            onTextFocusReleased?()
        }
    }

    func toggleOverlay(_ target: NotchOverlay) {
        if activeOverlay == target {
            setOverlay(.none)
        } else {
            setOverlay(target)
        }
    }

    func setOverlay(_ overlay: NotchOverlay) {
        guard activeOverlay != overlay else { return }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
            activeOverlay = overlay
            if overlay != .none {
                isPetPickerVisible = false
                if isTextInputFocused {
                    isTextInputFocused = false
                    onTextFocusReleased?()
                }
            }
        }

        processMemoryMonitor.setActive(overlay == .ramInspector)
        if overlay == .cameraMirror {
            cameraManager.start()
        } else {
            cameraManager.stop()
        }
    }

    func setFullScreenState(hidden: Bool, collapsedOnly: Bool) {
        isHiddenForFullScreen = hidden
        isFullScreenCollapsedOnly = collapsedOnly
        hudMonitor.setPaused(hidden)
        if hidden {
            cameraManager.stop()
            processMemoryMonitor.setActive(false)
            isTextInputFocused = false
        }
        syncPetSettings()
    }

    func syncPetSettings() {
        let shouldPause = !settings.isPetEnabled || isHiddenForFullScreen
        petEngine.setPaused(shouldPause)
        petEngine.setInteractiveEnabled(settings.isInteractivePet)
    }

    func handleIncomingFileDrop(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        shelfManager.addFiles(urls)
        setOverlay(.none)
        activeTab = .shelf
        isFileDragTargeted = false
        petEngine.notifyDragFileIn()
    }

    func showChargingBanner(isPluggedIn: Bool, batteryPercent: Int) {
        chargingBannerWorkItem?.cancel()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
            chargingBanner = ChargingBanner(isPluggedIn: isPluggedIn, batteryPercent: batteryPercent)
        }
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                withAnimation(.easeInOut(duration: 0.25)) {
                    self?.chargingBanner = nil
                }
            }
        }
        chargingBannerWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: work)
    }

    func shutdownForTermination() {
        cameraManager.stop()
        processMemoryMonitor.setActive(false)
        petEngine.setPaused(true)
        keepAwakeManager.deactivate()
        studyVeilManager.hide()
        ocrMenuBarController.teardown()
        systemEventMonitor.teardown()
        statsMonitor.teardown()
    }

    func quitApp() {
        shutdownForTermination()
        onRequestQuit?()
    }
}
