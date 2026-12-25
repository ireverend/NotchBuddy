import AppKit
import Foundation

struct ClipboardItem: Identifiable, Equatable {
    let id: UUID
    let text: String
    let copiedAt: Date

    init(id: UUID = UUID(), text: String, copiedAt: Date = Date()) {
        self.id = id
        self.text = text
        self.copiedAt = copiedAt
    }

    var singleLinePreview: String {
        text
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

@MainActor
final class ClipboardManager: ObservableObject {
    @Published private(set) var items: [ClipboardItem] = []
    @Published private(set) var recentlyCopiedID: UUID?

    var onCopyDetected: (() -> Void)?

    private let maxItems = 10
    private var lastChangeCount: Int
    private var timer: Timer?
    private var feedbackResetWorkItem: DispatchWorkItem?

    init() {
        lastChangeCount = NSPasteboard.general.changeCount
        if let initial = NSPasteboard.general.string(forType: .string) {
            recordSnippet(initial)
        }
        startPolling()
    }

    deinit {
        timer?.invalidate()
        feedbackResetWorkItem?.cancel()
    }

    func copyBack(_ item: ClipboardItem) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(item.text, forType: .string)
        lastChangeCount = pasteboard.changeCount

        // Move item to top with updated timestamp
        items.removeAll { $0.id == item.id }
        let refreshed = ClipboardItem(id: item.id, text: item.text, copiedAt: Date())
        items.insert(refreshed, at: 0)

        recentlyCopiedID = item.id
        feedbackResetWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.recentlyCopiedID == item.id {
                    self.recentlyCopiedID = nil
                }
            }
        }
        feedbackResetWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    func recordCopiedText(_ text: String) {
        lastChangeCount = NSPasteboard.general.changeCount
        recordSnippet(text)
    }

    func remove(_ item: ClipboardItem) {
        items.removeAll { $0.id == item.id }
    }

    func clearAll() {
        items.removeAll()
        recentlyCopiedID = nil
    }

    private func startPolling() {
        let newTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkPasteboard()
            }
        }
        newTimer.tolerance = 0.1
        timer = newTimer
    }

    private func checkPasteboard() {
        let pasteboard = NSPasteboard.general
        let currentCount = pasteboard.changeCount
        guard currentCount != lastChangeCount else { return }
        lastChangeCount = currentCount

        guard let text = pasteboard.string(forType: .string) else { return }
        recordSnippet(text)
        onCopyDetected?()
    }

    private func recordSnippet(_ rawText: String) {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        // Keep memory footprint tiny for giant accidental copies while preserving normal snippets
        let storedText = rawText.count > 10_000 ? String(rawText.prefix(10_000)) : rawText

        items.removeAll { $0.text == storedText }
        items.insert(ClipboardItem(text: storedText), at: 0)
        if items.count > maxItems {
            items = Array(items.prefix(maxItems))
        }
    }
}
