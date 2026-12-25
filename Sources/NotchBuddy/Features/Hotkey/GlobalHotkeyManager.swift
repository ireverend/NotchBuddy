import Carbon
import Foundation

/// Registers a lightweight system-wide Carbon global hotkey (`Option + Space` by default)
/// to toggle NotchBuddy expanded/collapsed from anywhere on macOS.
@MainActor
final class GlobalHotkeyManager {
    private static let hotkeySignature: OSType = 0x4E42484B // 'NBHK'
    private static let toggleNotchID: UInt32 = 1

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var onToggleNotch: (() -> Void)?

    // Weak bridge pointer for C Carbon callback
    private static weak var sharedInstance: GlobalHotkeyManager?

    init(onToggleNotch: @escaping () -> Void) {
        self.onToggleNotch = onToggleNotch
        Self.sharedInstance = self
    }

    deinit {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }

    func setEnabled(_ enabled: Bool) {
        if enabled {
            register()
        } else {
            unregister()
        }
    }

    private func register() {
        guard hotKeyRef == nil else { return }

        if eventHandlerRef == nil {
            var eventType = EventTypeSpec(
                eventClass: OSType(kEventClassKeyboard),
                eventKind: UInt32(kEventHotKeyPressed)
            )
            let callback: EventHandlerUPP = { _, event, _ in
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                if status == noErr,
                   hotKeyID.signature == GlobalHotkeyManager.hotkeySignature,
                   hotKeyID.id == GlobalHotkeyManager.toggleNotchID {
                    Task { @MainActor in
                        GlobalHotkeyManager.sharedInstance?.onToggleNotch?()
                    }
                }
                return noErr
            }
            InstallEventHandler(GetApplicationEventTarget(), callback, 1, &eventType, nil, &eventHandlerRef)
        }

        let id = EventHotKeyID(signature: Self.hotkeySignature, id: Self.toggleNotchID)
        // Default: Option + Space (kVK_Space = 49, optionKey = 2048)
        RegisterEventHotKey(
            UInt32(kVK_Space),
            UInt32(optionKey),
            id,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
    }
}
