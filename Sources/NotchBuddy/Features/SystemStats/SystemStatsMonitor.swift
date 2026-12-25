import Darwin
import Foundation
import IOKit.ps

@MainActor
final class SystemStatsMonitor: ObservableObject {
    @Published private(set) var cpuUsagePercent: Double = 0
    @Published private(set) var ramUsedGB: Double = 0
    @Published private(set) var ramTotalGB: Double = 0
    @Published private(set) var batteryPercent: Int = 100
    @Published private(set) var hasBattery: Bool = false
    @Published private(set) var isCharging: Bool = false
    @Published private(set) var isPluggedIn: Bool = false

    var onChargerPluggedIn: (() -> Void)?
    var onChargerDisconnected: (() -> Void)?
    var onPowerStateChanged: ((Bool, Int) -> Void)?

    private var timer: Timer?
    private var powerRunLoopSource: CFRunLoopSource?
    private var previousCPUCounts: (active: UInt64, idle: UInt64)?
    private var lastKnownPluggedState: Bool?

    init() {
        ramTotalGB = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
        updateStats()
        startPolling()
        installPowerSourceObserver()
    }

    deinit {
        timer?.invalidate()
    }

    func teardown() {
        timer?.invalidate()
        timer = nil
        if let source = powerRunLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .defaultMode)
            powerRunLoopSource = nil
        }
    }

    private func installPowerSourceObserver() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            let monitor = Unmanaged<SystemStatsMonitor>.fromOpaque(ctx).takeUnretainedValue()
            Task { @MainActor in
                monitor.readBatteryState()
            }
        }, context)?.takeRetainedValue() else {
            return
        }
        powerRunLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
    }

    private func startPolling() {
        let newTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateStats()
            }
        }
        newTimer.tolerance = 0.4
        timer = newTimer
    }

    private func updateStats() {
        cpuUsagePercent = readCPUUsage()
        ramUsedGB = readRAMUsedGB()
        readBatteryState()
    }

    private func readCPUUsage() -> Double {
        var cpuCount: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCpuInfo: mach_msg_type_number_t = 0

        let result = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &cpuCount,
            &cpuInfo,
            &numCpuInfo
        )

        guard result == KERN_SUCCESS, let info = cpuInfo else {
            return cpuUsagePercent
        }

        defer {
            let size = vm_size_t(numCpuInfo) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        var totalActive: UInt64 = 0
        var totalIdle: UInt64 = 0

        let stride = Int(CPU_STATE_MAX)
        for core in 0..<Int(cpuCount) {
            let base = core * stride
            let user = UInt64(max(0, info[base + Int(CPU_STATE_USER)]))
            let system = UInt64(max(0, info[base + Int(CPU_STATE_SYSTEM)]))
            let nice = UInt64(max(0, info[base + Int(CPU_STATE_NICE)]))
            let idle = UInt64(max(0, info[base + Int(CPU_STATE_IDLE)]))

            totalActive += user + system + nice
            totalIdle += idle
        }

        defer {
            previousCPUCounts = (totalActive, totalIdle)
        }

        guard let prev = previousCPUCounts else {
            return 0
        }

        let deltaActive = totalActive >= prev.active ? totalActive - prev.active : 0
        let deltaIdle = totalIdle >= prev.idle ? totalIdle - prev.idle : 0
        let deltaTotal = deltaActive + deltaIdle
        guard deltaTotal > 0 else { return cpuUsagePercent }

        return min(100.0, max(0.0, (Double(deltaActive) / Double(deltaTotal)) * 100.0))
    }

    private func readRAMUsedGB() -> Double {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size
        )

        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
            }
        }

        guard result == KERN_SUCCESS else {
            return ramUsedGB
        }

        let pageSize = UInt64(vm_kernel_page_size)
        let internalPages = UInt64(stats.internal_page_count)
        let purgeablePages = UInt64(stats.purgeable_count)
        let appPages = internalPages > purgeablePages ? (internalPages - purgeablePages) : 0
        let wiredPages = UInt64(stats.wire_count)
        let compressedPages = UInt64(stats.compressor_page_count)

        let usedBytes = (appPages + wiredPages + compressedPages) * pageSize
        return Double(usedBytes) / 1_073_741_824.0
    }

    private func readBatteryState() {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef],
              !list.isEmpty else {
            hasBattery = false
            isPluggedIn = true
            isCharging = false
            return
        }

        for source in list {
            guard let description = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any],
                  let type = description[kIOPSTypeKey as String] as? String,
                  type == (kIOPSInternalBatteryType as String) else {
                continue
            }

            hasBattery = true
            let current = description[kIOPSCurrentCapacityKey as String] as? Int ?? 0
            let maxCap = description[kIOPSMaxCapacityKey as String] as? Int ?? 100
            if maxCap > 0 {
                batteryPercent = min(100, max(0, Int((Double(current) / Double(maxCap)) * 100.0)))
            }

            let charging = description[kIOPSIsChargingKey as String] as? Bool ?? false
            let powerSource = description[kIOPSPowerSourceStateKey as String] as? String
            let plugged = charging || (powerSource == (kIOPSACPowerValue as String))

            if let previousPlugged = lastKnownPluggedState, previousPlugged != plugged {
                if plugged {
                    onChargerPluggedIn?()
                } else {
                    onChargerDisconnected?()
                }
                onPowerStateChanged?(plugged, batteryPercent)
            }
            lastKnownPluggedState = plugged

            isCharging = charging
            isPluggedIn = plugged
            return
        }

        hasBattery = false
        isPluggedIn = true
        isCharging = false
    }
}
