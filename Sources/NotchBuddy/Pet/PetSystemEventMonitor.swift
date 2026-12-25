import AppKit
import Carbon.HIToolbox
import Darwin
import Foundation

/// Listens for macOS system-wide events (Device Wake/Sleep, Screenshot capture & Desktop file creation,
/// and Paste shortcut) to drive reactive pet animations with minimal overhead.
@MainActor
final class PetSystemEventMonitor {
    var onPasteDetected: (() -> Void)?
    var onScreenshotDetected: (() -> Void)?
    var onDeviceWake: (() -> Void)?
    var onDeviceSleep: (() -> Void)?

    private var workspaceObservers: [NSObjectProtocol] = []
    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?

    private var screenshotDirFD: Int32 = -1
    private var screenshotDirSource: DispatchSourceFileSystemObject?
    private var watchedDirectoryURL: URL?
    private var knownScreenshotFiles: Set<String> = []

    private var lastScreenshotTriggerTime: TimeInterval = 0
    private var lastWakeTriggerTime: TimeInterval = 0
    private var lastPasteTriggerTime: TimeInterval = 0

    init() {
        installWorkspaceObservers()
        installKeyMonitors()
        installScreenshotDirectoryWatcher()
    }

    func teardown() {
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        workspaceObservers.removeAll()

        if let globalKeyMonitor {
            NSEvent.removeMonitor(globalKeyMonitor)
            self.globalKeyMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }

        if let source = screenshotDirSource {
            source.cancel()
            screenshotDirSource = nil
        } else if screenshotDirFD >= 0 {
            close(screenshotDirFD)
            screenshotDirFD = -1
        }
    }

    // MARK: - NSWorkspace Notifications (Wake, Sleep, Screenshot UI)

    private func installWorkspaceObservers() {
        let nc = NSWorkspace.shared.notificationCenter

        let wakeObs = nc.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.emitWakeDebounced()
            }
        }

        let screenWakeObs = nc.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.emitWakeDebounced()
            }
        }

        let sleepObs = nc.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.onDeviceSleep?()
            }
        }

        let screenSleepObs = nc.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.onDeviceSleep?()
            }
        }

        let launchObs = nc.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let bundleID = app?.bundleIdentifier ?? ""
            guard bundleID == "com.apple.screencaptureui" || bundleID == "com.apple.screenshot.launcher" else {
                return
            }
            Task { @MainActor [weak self] in
                self?.emitScreenshotDebounced()
            }
        }

        workspaceObservers = [wakeObs, screenWakeObs, sleepObs, screenSleepObs, launchObs]
    }

    // MARK: - Paste (⌘V) & Screenshot Shortcut Key Monitors

    private func installKeyMonitors() {
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let keyCode = event.keyCode
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            Task { @MainActor [weak self] in
                self?.handleKeyDown(keyCode: keyCode, flags: flags)
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let keyCode = event.keyCode
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            Task { @MainActor [weak self] in
                self?.handleKeyDown(keyCode: keyCode, flags: flags)
            }
            return event
        }
    }

    private func handleKeyDown(keyCode: UInt16, flags: NSEvent.ModifierFlags) {
        let hasCmd = flags.contains(.command)
        let hasShift = flags.contains(.shift)
        let hasAlt = flags.contains(.option)
        let hasCtrl = flags.contains(.control)

        // Paste: Command + V (without Option/Control)
        if hasCmd && !hasAlt && !hasCtrl && keyCode == UInt16(kVK_ANSI_V) {
            let now = ProcessInfo.processInfo.systemUptime
            if now - lastPasteTriggerTime >= 0.45 {
                lastPasteTriggerTime = now
                onPasteDetected?()
            }
            return
        }

        // macOS Screenshot shortcuts: ⌘⇧3, ⌘⇧4, ⌘⇧5
        if hasCmd && hasShift && !hasAlt {
            if keyCode == UInt16(kVK_ANSI_3)
                || keyCode == UInt16(kVK_ANSI_4)
                || keyCode == UInt16(kVK_ANSI_5) {
                emitScreenshotDebounced()
            }
        }
    }

    // MARK: - Desktop / Screencapture Directory File Creation Watcher

    private func resolveScreenshotDirectory() -> URL {
        if let suite = UserDefaults(suiteName: "com.apple.screencapture"),
           let rawLocation = suite.string(forKey: "location"),
           !rawLocation.isEmpty {
            let expanded = (rawLocation as NSString).expandingTildeInPath
            let url = URL(fileURLWithPath: expanded, isDirectory: true)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop", isDirectory: true)
    }

    private func installScreenshotDirectoryWatcher() {
        let dirURL = resolveScreenshotDirectory()
        watchedDirectoryURL = dirURL
        knownScreenshotFiles = snapshotImageFiles(in: dirURL)

        let fd = open(dirURL.path, O_EVTONLY)
        guard fd >= 0 else { return }
        screenshotDirFD = fd

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename],
            queue: DispatchQueue.global(qos: .utility)
        )

        source.setEventHandler { [weak self] in
            Task { @MainActor [weak self] in
                self?.scanForNewScreenshot()
            }
        }

        source.setCancelHandler {
            close(fd)
        }

        screenshotDirSource = source
        source.resume()
    }

    private func snapshotImageFiles(in dirURL: URL) -> Set<String> {
        let allowedExts: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "gif"]
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: dirURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return Set(entries.compactMap { url in
            allowedExts.contains(url.pathExtension.lowercased()) ? url.lastPathComponent : nil
        })
    }

    private func scanForNewScreenshot() {
        guard let dirURL = watchedDirectoryURL else { return }
        let current = snapshotImageFiles(in: dirURL)
        let added = current.subtracting(knownScreenshotFiles)
        knownScreenshotFiles = current

        guard !added.isEmpty else { return }

        let now = Date()
        for name in added {
            let fileURL = dirURL.appendingPathComponent(name)
            if let values = try? fileURL.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey]) {
                let date = values.creationDate ?? values.contentModificationDate ?? .distantPast
                if abs(now.timeIntervalSince(date)) <= 8.0 {
                    emitScreenshotDebounced()
                    return
                }
            }
        }
    }

    private func emitScreenshotDebounced() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastScreenshotTriggerTime >= 1.8 else { return }
        lastScreenshotTriggerTime = now
        onScreenshotDetected?()
    }

    private func emitWakeDebounced() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastWakeTriggerTime >= 2.5 else { return }
        lastWakeTriggerTime = now
        onDeviceWake?()
    }
}
