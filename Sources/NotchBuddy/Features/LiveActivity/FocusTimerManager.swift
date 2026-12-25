import AppKit
import Foundation

@MainActor
final class FocusTimerManager: ObservableObject {
    @Published private(set) var totalSeconds: Int = 25 * 60
    @Published private(set) var remainingSeconds: Int = 25 * 60
    @Published private(set) var isRunning: Bool = false

    var onTimerFinished: (() -> Void)?

    private var timer: Timer?

    deinit {
        timer?.invalidate()
    }

    /// True when the timer is actively counting down or paused mid-session (shown in Collapsed Live Activity Pill).
    var isSessionActive: Bool {
        isRunning || (remainingSeconds > 0 && remainingSeconds < totalSeconds)
    }

    var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        return 1.0 - (Double(remainingSeconds) / Double(totalSeconds))
    }

    var formattedRemaining: String {
        let mins = remainingSeconds / 60
        let secs = remainingSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    func selectPreset(minutes: Int) {
        stopTimer()
        totalSeconds = max(60, minutes * 60)
        remainingSeconds = totalSeconds
    }

    func adjustMinutes(by delta: Int) {
        let wasRunning = isRunning
        if wasRunning { stopTimer() }
        let newMinutes = max(1, min(180, (totalSeconds / 60) + delta))
        totalSeconds = newMinutes * 60
        remainingSeconds = totalSeconds
    }

    func toggleStartPause() {
        if isRunning {
            stopTimer()
        } else {
            if remainingSeconds <= 0 {
                remainingSeconds = totalSeconds
            }
            startTimer()
        }
    }

    func reset() {
        stopTimer()
        remainingSeconds = totalSeconds
    }

    private func startTimer() {
        isRunning = true
        timer?.invalidate()
        let t = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tick()
            }
        }
        t.tolerance = 0.15
        timer = t
    }

    private func stopTimer() {
        isRunning = false
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard remainingSeconds > 0 else {
            completeTimer()
            return
        }
        remainingSeconds -= 1
        if remainingSeconds == 0 {
            completeTimer()
        }
    }

    private func completeTimer() {
        stopTimer()
        NSSound(named: NSSound.Name("Glass"))?.play()
        onTimerFinished?()
    }
}
