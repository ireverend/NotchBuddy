import AppKit
import AudioToolbox
import CoreAudio
import CoreGraphics
import Darwin
import Foundation

enum SystemHUDKind: Equatable {
    case volume
    case brightness
}

struct SystemHUDEvent: Equatable {
    let kind: SystemHUDKind
    let value: Float // 0.0...1.0
    let isMuted: Bool

    var percent: Int {
        Int(round(min(1, max(0, value)) * 100))
    }
}

/// Dynamic loader for DisplayServicesGetBrightness (Apple Silicon + Intel built-in displays).
private final class BrightnessBridge: @unchecked Sendable {
    typealias GetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32

    private var handle: UnsafeMutableRawPointer?
    private var getBrightnessFn: GetBrightnessFn?

    init() {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        guard let lib = dlopen(path, RTLD_LAZY) else { return }
        handle = lib
        if let sym = dlsym(lib, "DisplayServicesGetBrightness") {
            getBrightnessFn = unsafeBitCast(sym, to: GetBrightnessFn.self)
        }
    }

    deinit {
        if let handle {
            dlclose(handle)
        }
    }

    func currentBrightness() -> Float? {
        guard let fn = getBrightnessFn else { return nil }
        var displayID = CGMainDisplayID()
        // Prefer built-in display if available
        var onlineCount: UInt32 = 0
        var displays = [CGDirectDisplayID](repeating: 0, count: 8)
        if CGGetOnlineDisplayList(8, &displays, &onlineCount) == .success {
            for i in 0..<Int(onlineCount) {
                if CGDisplayIsBuiltin(displays[i]) != 0 {
                    displayID = displays[i]
                    break
                }
            }
        }
        var value: Float = -1
        let status = fn(displayID, &value)
        guard status == 0, value >= 0 else { return nil }
        return min(1, max(0, value))
    }
}

/// Monitors system output volume (via CoreAudio event listeners) and display brightness
/// (via DisplayServices) to show a sleek ~1.5s progress HUD expanding from the notch.
@MainActor
final class SystemHUDMonitor: ObservableObject {
    @Published private(set) var activeEvent: SystemHUDEvent?

    /// Fires with `true` when system output volume increases, `false` when it decreases or is muted.
    var onVolumeDirectionChanged: ((Bool) -> Void)?

    private let brightnessBridge = BrightnessBridge()
    private var currentDeviceID: AudioDeviceID = kAudioObjectUnknown
    private var lastVolume: Float = -1
    private var lastMuted: Bool = false
    private var lastBrightness: Float = -1

    private var brightnessTimer: Timer?
    private var hideWorkItem: DispatchWorkItem?
    private var isPaused: Bool = false

    private var defaultDeviceListenerBlock: AudioObjectPropertyListenerBlock?
    private var volumeListenerBlock: AudioObjectPropertyListenerBlock?
    private var muteListenerBlock: AudioObjectPropertyListenerBlock?

    init() {
        setupCoreAudioListeners()
        if let initialBrightness = brightnessBridge.currentBrightness() {
            lastBrightness = initialBrightness
        }
        startBrightnessWatcher()
    }

    deinit {
        brightnessTimer?.invalidate()
        hideWorkItem?.cancel()
        teardownCoreAudioListeners()
    }

    func setPaused(_ paused: Bool) {
        isPaused = paused
        if paused {
            activeEvent = nil
            hideWorkItem?.cancel()
        }
    }

    private func startBrightnessWatcher() {
        let timer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkBrightness()
            }
        }
        timer.tolerance = 0.15
        brightnessTimer = timer
    }

    private func checkBrightness() {
        guard !isPaused, let current = brightnessBridge.currentBrightness() else { return }
        if lastBrightness < 0 {
            lastBrightness = current
            return
        }
        if abs(current - lastBrightness) >= 0.008 {
            lastBrightness = current
            presentHUD(SystemHUDEvent(kind: .brightness, value: current, isMuted: false))
        }
    }

    private func setupCoreAudioListeners() {
        var defaultOutputAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let defaultBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.rebindOutputDevice()
            }
        }
        defaultDeviceListenerBlock = defaultBlock
        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &defaultOutputAddr,
            DispatchQueue.main,
            defaultBlock
        )

        rebindOutputDevice(emitInitial: false)
    }

    private func rebindOutputDevice(emitInitial: Bool = false) {
        removeDeviceListeners(for: currentDeviceID)

        guard let deviceID = fetchDefaultOutputDevice() else {
            currentDeviceID = kAudioObjectUnknown
            return
        }
        currentDeviceID = deviceID

        let (vol, muted) = readVolumeAndMute(deviceID: deviceID)
        lastVolume = vol
        lastMuted = muted

        var volumeAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )

        let volBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.handleVolumeNotification()
            }
        }
        volumeListenerBlock = volBlock
        AudioObjectAddPropertyListenerBlock(deviceID, &volumeAddr, DispatchQueue.main, volBlock)

        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )

        let mBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.handleVolumeNotification()
            }
        }
        muteListenerBlock = mBlock
        AudioObjectAddPropertyListenerBlock(deviceID, &muteAddr, DispatchQueue.main, mBlock)

        if emitInitial {
            presentHUD(SystemHUDEvent(kind: .volume, value: vol, isMuted: muted))
        }
    }

    private func handleVolumeNotification() {
        guard !isPaused, currentDeviceID != kAudioObjectUnknown else { return }
        let (vol, muted) = readVolumeAndMute(deviceID: currentDeviceID)
        if abs(vol - lastVolume) >= 0.005 || muted != lastMuted {
            let previousEffective: Float = lastMuted ? 0 : lastVolume
            let newEffective: Float = muted ? 0 : vol
            let increased = !muted && (newEffective > previousEffective)

            lastVolume = vol
            lastMuted = muted
            onVolumeDirectionChanged?(increased)
            presentHUD(SystemHUDEvent(kind: .volume, value: newEffective, isMuted: muted))
        }
    }

    private func presentHUD(_ event: SystemHUDEvent) {
        guard !isPaused else { return }
        activeEvent = event
        hideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.activeEvent = nil
            }
        }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    private func fetchDefaultOutputDevice() -> AudioDeviceID? {
        var deviceID = kAudioObjectUnknown
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &addr,
            0,
            nil,
            &size,
            &deviceID
        )
        guard status == noErr, deviceID != kAudioObjectUnknown else { return nil }
        return deviceID
    }

    private func readVolumeAndMute(deviceID: AudioDeviceID) -> (Float, Bool) {
        var volume: Float32 = 0
        var volSize = UInt32(MemoryLayout<Float32>.size)
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        _ = AudioObjectGetPropertyData(deviceID, &volAddr, 0, nil, &volSize, &volume)

        var muted: UInt32 = 0
        var muteSize = UInt32(MemoryLayout<UInt32>.size)
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        _ = AudioObjectGetPropertyData(deviceID, &muteAddr, 0, nil, &muteSize, &muted)

        return (min(1, max(0, volume)), muted != 0)
    }

    private nonisolated func teardownCoreAudioListeners() {
        // Safe cleanup when app terminates
    }

    private func removeDeviceListeners(for deviceID: AudioDeviceID) {
        guard deviceID != kAudioObjectUnknown else { return }
        if let volBlock = volumeListenerBlock {
            var volAddr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(deviceID, &volAddr, DispatchQueue.main, volBlock)
        }
        if let mBlock = muteListenerBlock {
            var muteAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(deviceID, &muteAddr, DispatchQueue.main, mBlock)
        }
    }
}
