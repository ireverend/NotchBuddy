import AppKit
import Foundation

/// Manages the independent, pinnable Quick OCR `NSStatusItem` in the macOS menu bar.
/// - Left-click immediately triggers interactive Quick OCR via the shared `QuickOCRManager`.
/// - Right-click (or Control-click) shows a compact menu with Capture, Copy Last Result, and Unpin.
@MainActor
final class OCRMenuBarController: NSObject, NSMenuDelegate {
    private let ocrManager: QuickOCRManager
    private let settings: NotchSettings

    private var statusItem: NSStatusItem?

    init(ocrManager: QuickOCRManager, settings: NotchSettings) {
        self.ocrManager = ocrManager
        self.settings = settings
        super.init()

        self.ocrManager.onFeedbackChanged = { [weak self] feedback in
            self?.applyFeedback(feedback)
        }

        syncVisibility()
    }

    func syncVisibility() {
        if settings.isOCRMenuBarPinned {
            installStatusItemIfNeeded()
        } else {
            removeStatusItem()
        }
    }

    func teardown() {
        ocrManager.onFeedbackChanged = nil
        removeStatusItem()
    }

    // MARK: - Status Item Lifecycle

    private func installStatusItemIfNeeded() {
        guard statusItem == nil else { return }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.target = self
            button.action = #selector(handleStatusItemClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "Quick OCR — Left-click to capture text, Right-click for options"
        }

        statusItem = item
        applyFeedback(.idle)
    }

    private func removeStatusItem() {
        guard let item = statusItem else { return }
        item.menu = nil
        NSStatusBar.system.removeStatusItem(item)
        statusItem = nil
    }

    // MARK: - Visual Feedback

    private func applyFeedback(_ feedback: QuickOCRFeedback) {
        guard let button = statusItem?.button else { return }

        switch feedback {
        case .idle:
            let config = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
            let image = NSImage(systemSymbolName: "text.viewfinder", accessibilityDescription: "Quick OCR")?
                .withSymbolConfiguration(config)
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageOnly
            button.attributedTitle = NSAttributedString(string: "")
            button.title = ""

        case .copied:
            let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
            let image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: "Copied")?
                .withSymbolConfiguration(config)
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageLeading
            button.attributedTitle = NSAttributedString(
                string: " Copied",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 11.5, weight: .medium)
                ]
            )

        case .noText:
            let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
            let image = NSImage(systemSymbolName: "text.viewfinder", accessibilityDescription: "No Text Found")?
                .withSymbolConfiguration(config)
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageLeading
            button.attributedTitle = NSAttributedString(
                string: " No Text",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 11.5, weight: .medium)
                ]
            )

        case .failed:
            let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
            let image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: "Capture Failed")?
                .withSymbolConfiguration(config)
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageOnly
            button.attributedTitle = NSAttributedString(string: "")
            button.title = ""
        }
    }

    // MARK: - Click Handling & Context Menu

    @objc private func handleStatusItemClick(_ sender: Any?) {
        let event = NSApp.currentEvent
        let isRightClick = event?.type == .rightMouseUp
            || event?.type == .rightMouseDown
            || (event?.modifierFlags.contains(.control) ?? false)

        if isRightClick {
            showContextMenu()
        } else {
            ocrManager.startInteractiveCapture()
        }
    }

    private func showContextMenu() {
        guard let item = statusItem, let button = item.button else { return }

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self

        let captureItem = NSMenuItem(
            title: "Capture Text (OCR)",
            action: #selector(menuCaptureOCR(_:)),
            keyEquivalent: ""
        )
        captureItem.target = self
        captureItem.isEnabled = !ocrManager.isCapturing
        captureItem.image = NSImage(systemSymbolName: "text.viewfinder", accessibilityDescription: nil)
        menu.addItem(captureItem)

        let copyLastItem = NSMenuItem(
            title: "Copy Last OCR Result",
            action: #selector(menuCopyLastResult(_:)),
            keyEquivalent: ""
        )
        copyLastItem.target = self
        copyLastItem.isEnabled = !(ocrManager.lastExtractedText?.isEmpty ?? true)
        copyLastItem.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: nil)
        menu.addItem(copyLastItem)

        menu.addItem(.separator())

        let unpinItem = NSMenuItem(
            title: "Unpin from Menu Bar",
            action: #selector(menuUnpinFromMenuBar(_:)),
            keyEquivalent: ""
        )
        unpinItem.target = self
        unpinItem.image = NSImage(systemSymbolName: "pin.slash", accessibilityDescription: nil)
        menu.addItem(unpinItem)

        item.menu = menu
        button.performClick(nil)
    }

    func menuDidClose(_ menu: NSMenu) {
        statusItem?.menu = nil
    }

    @objc private func menuCaptureOCR(_ sender: Any?) {
        ocrManager.startInteractiveCapture()
    }

    @objc private func menuCopyLastResult(_ sender: Any?) {
        ocrManager.copyLastResult()
    }

    @objc private func menuUnpinFromMenuBar(_ sender: Any?) {
        settings.isOCRMenuBarPinned = false
    }
}
