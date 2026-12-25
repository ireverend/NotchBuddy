import AppKit
import Darwin
import Foundation

struct AppMemoryUsage: Identifiable, Equatable {
    let id: String
    let name: String
    let bundleIdentifier: String?
    let bundleURL: URL?
    let bytes: UInt64
    let processCount: Int
    let pids: [pid_t]

    private static let protectedProcessNames: Set<String> = [
        "kernel_task",
        "windowserver",
        "window server",
        "launchd",
        "loginwindow",
        "windowmanager",
        "dock",
        "control center",
        "controlcenter",
        "systemuiserver",
        "finder",
        "mds",
        "mds_stores",
        "coreaudiod",
        "cfprefsd",
        "distnoted",
        "securityd",
        "trustd",
        "syspolicyd",
        "usereventagent",
        "fseventsd",
        "notifyd",
        "logd",
        "opendirectoryd",
        "powerd",
        "diskarbitrationd",
        "configd",
        "bluetoothd",
        "airportd",
        "watchdogd",
        "runningboardd"
    ]

    private static let protectedBundleIDs: Set<String> = [
        "com.apple.loginwindow",
        "com.apple.dock",
        "com.apple.WindowManager",
        "com.apple.controlcenter",
        "com.apple.systemuiserver",
        "com.apple.finder"
    ]

    /// True for NotchBuddy itself and critical macOS system processes that must never show Quit / Force Quit.
    var isProtectedProcess: Bool {
        let myPID = ProcessInfo.processInfo.processIdentifier
        if pids.contains(myPID) || pids.contains(where: { $0 <= 1 }) {
            return true
        }
        if let myBundle = Bundle.main.bundleIdentifier, bundleIdentifier == myBundle {
            return true
        }
        if let bid = bundleIdentifier, Self.protectedBundleIDs.contains(bid) {
            return true
        }
        let lowerName = name.lowercased()
        if lowerName == "notchbuddy" || Self.protectedProcessNames.contains(lowerName) {
            return true
        }
        return false
    }

    var formattedMemory: String {
        let mb = Double(bytes) / 1_048_576.0
        if mb >= 1024.0 {
            return String(format: "%.2f GB", mb / 1024.0)
        }
        return String(format: "%.0f MB", mb)
    }

    var icon: NSImage {
        if let bundleURL {
            let img = NSWorkspace.shared.icon(forFile: bundleURL.path)
            img.size = NSSize(width: 20, height: 20)
            return img
        }
        let img = NSImage(systemSymbolName: "gearshape.2.fill", accessibilityDescription: nil) ?? NSImage()
        img.size = NSSize(width: 18, height: 18)
        return img
    }
}

private struct RunningAppSnapshot: Sendable {
    let pid: pid_t
    let name: String
    let bundleID: String?
    let bundleURL: URL?
}

private struct RawProcessEntry: Sendable {
    let groupKey: String
    let displayName: String
    let bundleID: String?
    let bundleURL: URL?
    let bytes: UInt64
}

@MainActor
final class ProcessMemoryMonitor: ObservableObject {
    @Published private(set) var topApps: [AppMemoryUsage] = []
    @Published private(set) var isScanning: Bool = false

    private let scanQueue = DispatchQueue(label: "com.ireverend.notchbuddy.ramscan", qos: .utility)
    private var refreshTimer: Timer?
    private var isActive = false

    deinit {
        refreshTimer?.invalidate()
    }

    func setActive(_ active: Bool) {
        guard isActive != active else { return }
        isActive = active
        if active {
            refreshNow()
            let t = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refreshNow()
                }
            }
            t.tolerance = 0.4
            refreshTimer = t
        } else {
            refreshTimer?.invalidate()
            refreshTimer = nil
        }
    }

    func quitApp(_ app: AppMemoryUsage, force: Bool) {
        guard !app.isProtectedProcess else { return }

        var matchedAppsByPID: [pid_t: NSRunningApplication] = [:]

        if let bundleID = app.bundleIdentifier {
            for running in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID) {
                matchedAppsByPID[running.processIdentifier] = running
            }
        }
        for pid in app.pids {
            if let running = NSRunningApplication(processIdentifier: pid) {
                matchedAppsByPID[running.processIdentifier] = running
            }
        }

        let myPID = ProcessInfo.processInfo.processIdentifier

        if force {
            for (pid, running) in matchedAppsByPID where pid != myPID && pid > 1 {
                _ = running.forceTerminate()
            }
            // Fallback SIGKILL for background / helper / non-GUI processes
            for pid in app.pids where pid != myPID && pid > 1 {
                _ = Darwin.kill(pid, SIGKILL)
            }
        } else {
            if !matchedAppsByPID.isEmpty {
                for (pid, running) in matchedAppsByPID where pid != myPID && pid > 1 {
                    _ = running.terminate()
                }
            } else {
                for pid in app.pids where pid != myPID && pid > 1 {
                    _ = Darwin.kill(pid, SIGTERM)
                }
            }
        }

        // Refresh ~0.5s after quitting so the user sees the app disappear and RAM drop right away
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            Task { @MainActor [weak self] in
                self?.refreshNow()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { [weak self] in
            Task { @MainActor [weak self] in
                self?.refreshNow()
            }
        }
    }

    func refreshNow() {
        guard !isScanning else { return }
        isScanning = true

        let runningApps: [RunningAppSnapshot] = NSWorkspace.shared.runningApplications.map { app in
            RunningAppSnapshot(
                pid: app.processIdentifier,
                name: app.localizedName ?? app.bundleURL?.deletingPathExtension().lastPathComponent ?? "App",
                bundleID: app.bundleIdentifier,
                bundleURL: app.bundleURL
            )
        }

        scanQueue.async { [weak self] in
            var appByPID: [pid_t: RunningAppSnapshot] = [:]
            var appByBundlePath: [String: RunningAppSnapshot] = [:]
            for app in runningApps {
                appByPID[app.pid] = app
                if let path = app.bundleURL?.path {
                    appByBundlePath[path] = app
                }
            }

            let pids = Self.listAllPIDs()
            var parentByPID: [pid_t: pid_t] = [:]
            parentByPID.reserveCapacity(pids.count)

            for pid in pids {
                var bsd = proc_bsdinfo()
                let size = MemoryLayout<proc_bsdinfo>.stride
                let ret = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsd, Int32(size))
                if ret == size {
                    parentByPID[pid] = pid_t(bsd.pbi_ppid)
                }
            }

            var grouped: [String: (name: String, bundleID: String?, bundleURL: URL?, bytes: UInt64, pids: [pid_t])] = [:]

            for pid in pids where pid > 0 {
                guard let footprint = Self.readPhysFootprint(pid: pid), footprint > 0 else { continue }

                let resolved = Self.resolveOwner(
                    pid: pid,
                    appByPID: appByPID,
                    appByBundlePath: appByBundlePath,
                    parentByPID: parentByPID
                )

                if var existing = grouped[resolved.groupKey] {
                    existing.bytes += footprint
                    existing.pids.append(pid)
                    grouped[resolved.groupKey] = existing
                } else {
                    grouped[resolved.groupKey] = (
                        name: resolved.displayName,
                        bundleID: resolved.bundleID,
                        bundleURL: resolved.bundleURL,
                        bytes: footprint,
                        pids: [pid]
                    )
                }
            }

            let sorted: [AppMemoryUsage] = grouped
                .map { key, val in
                    AppMemoryUsage(
                        id: key,
                        name: val.name,
                        bundleIdentifier: val.bundleID,
                        bundleURL: val.bundleURL,
                        bytes: val.bytes,
                        processCount: val.pids.count,
                        pids: val.pids
                    )
                }
                .sorted { $0.bytes > $1.bytes }
                .prefix(12)
                .map { $0 }

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.topApps = sorted
                self.isScanning = false
            }
        }
    }

    private nonisolated static func listAllPIDs() -> [pid_t] {
        let initialBytes = proc_listallpids(nil, 0)
        guard initialBytes > 0 else { return [] }
        let capacity = Int(initialBytes) / MemoryLayout<pid_t>.stride + 64
        var buffer = [pid_t](repeating: 0, count: capacity)
        let filledBytes = buffer.withUnsafeMutableBytes { rawBuf in
            proc_listallpids(rawBuf.baseAddress, Int32(rawBuf.count))
        }
        guard filledBytes > 0 else { return [] }
        let count = min(capacity, Int(filledBytes) / MemoryLayout<pid_t>.stride)
        return Array(buffer.prefix(count))
    }

    /// Reads Activity Monitor's exact physical memory footprint (`ri_phys_footprint`) using `proc_pid_rusage`.
    private nonisolated static func readPhysFootprint(pid: pid_t) -> UInt64? {
        var rusage = rusage_info_v4()
        let result: Int32 = withUnsafeMutablePointer(to: &rusage) { ptr in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { rebound in
                proc_pid_rusage(pid, RUSAGE_INFO_V4, rebound)
            }
        }
        guard result == 0 else { return nil }
        return rusage.ri_phys_footprint
    }

    private nonisolated static func resolveOwner(
        pid: pid_t,
        appByPID: [pid_t: RunningAppSnapshot],
        appByBundlePath: [String: RunningAppSnapshot],
        parentByPID: [pid_t: pid_t]
    ) -> RawProcessEntry {
        var cursor = pid
        var hops = 0
        while cursor > 1 && hops < 6 {
            if let app = appByPID[cursor] {
                return RawProcessEntry(
                    groupKey: app.bundleID ?? app.bundleURL?.path ?? app.name,
                    displayName: app.name,
                    bundleID: app.bundleID,
                    bundleURL: app.bundleURL,
                    bytes: 0
                )
            }
            guard let parent = parentByPID[cursor], parent != cursor else { break }
            cursor = parent
            hops += 1
        }

        let path = readProcessPath(pid: pid)
        if let appBundlePath = enclosingAppBundlePath(from: path) {
            if let app = appByBundlePath[appBundlePath] {
                return RawProcessEntry(
                    groupKey: app.bundleID ?? appBundlePath,
                    displayName: app.name,
                    bundleID: app.bundleID,
                    bundleURL: app.bundleURL,
                    bytes: 0
                )
            }
            let url = URL(fileURLWithPath: appBundlePath)
            let name = url.deletingPathExtension().lastPathComponent
            return RawProcessEntry(
                groupKey: appBundlePath,
                displayName: name,
                bundleID: nil,
                bundleURL: url,
                bytes: 0
            )
        }

        let fallbackName = readProcessName(pid: pid, fallbackPath: path)
        return RawProcessEntry(
            groupKey: "proc:\(fallbackName)",
            displayName: fallbackName,
            bundleID: nil,
            bundleURL: nil,
            bytes: 0
        )
    }

    private nonisolated static func readProcessPath(pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4096)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return String(cString: buffer)
    }

    private nonisolated static func readProcessName(pid: pid_t, fallbackPath: String?) -> String {
        var nameBuf = [CChar](repeating: 0, count: 256)
        let len = proc_name(pid, &nameBuf, UInt32(nameBuf.count))
        if len > 0 {
            let name = String(cString: nameBuf)
            if !name.isEmpty { return name }
        }
        if let fallbackPath {
            return URL(fileURLWithPath: fallbackPath).lastPathComponent
        }
        return "PID \(pid)"
    }

    private nonisolated static func enclosingAppBundlePath(from executablePath: String?) -> String? {
        guard let executablePath, let range = executablePath.range(of: ".app/") else { return nil }
        return String(executablePath[..<range.upperBound].dropLast())
    }
}
