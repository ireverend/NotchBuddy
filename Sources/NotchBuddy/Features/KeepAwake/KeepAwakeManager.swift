import Foundation
import IOKit.pwr_mgt

/// Prevents macOS display sleep while active using native IOKit Power Management assertions.
@MainActor
final class KeepAwakeManager: ObservableObject {
    @Published private(set) var isActive: Bool = false

    private var assertionID: IOPMAssertionID = 0
    private var hasAssertion: Bool = false

    deinit {
        if hasAssertion {
            IOPMAssertionRelease(assertionID)
        }
    }

    func toggle() {
        if isActive {
            deactivate()
        } else {
            activate()
        }
    }

    func activate() {
        guard !hasAssertion else {
            isActive = true
            return
        }

        var id: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "NotchBuddy Keep Awake" as CFString,
            &id
        )

        if result == kIOReturnSuccess {
            assertionID = id
            hasAssertion = true
            isActive = true
        }
    }

    func deactivate() {
        guard hasAssertion else {
            isActive = false
            return
        }
        IOPMAssertionRelease(assertionID)
        assertionID = 0
        hasAssertion = false
        isActive = false
    }
}
