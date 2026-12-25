import AppKit

@main
struct NotchBuddyLauncher {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var appState: AppState?
    private var notchWindowController: NotchWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ensure only a single instance of NotchBuddy runs at a time
        let currentPID = ProcessInfo.processInfo.processIdentifier
        let bundleID = Bundle.main.bundleIdentifier ?? "com.ireverend.NotchBuddy"
        for running in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID) where running.processIdentifier != currentPID {
            running.terminate()
        }

        let state = AppState()
        state.onRequestQuit = {
            NSApp.terminate(nil)
        }
        let controller = NotchWindowController(appState: state)
        controller.show()

        self.appState = state
        self.notchWindowController = controller
    }

    func applicationWillTerminate(_ notification: Notification) {
        appState?.shutdownForTermination()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
