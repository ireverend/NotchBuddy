import AppKit
import Foundation
import Vision

enum QuickOCRFeedback: Equatable {
    case idle
    case copied
    case noText
    case failed
}

/// Captures an interactive screen region via `/usr/sbin/screencapture -i -x` and extracts text offline
/// using Apple's Vision framework (`VNRecognizeTextRequest`, `.accurate`), copying directly to clipboard.
@MainActor
final class QuickOCRManager: ObservableObject {
    @Published private(set) var isCapturing: Bool = false
    @Published private(set) var toastMessage: String?
    @Published private(set) var lastExtractedText: String?

    /// Collapses the notch if currently expanded and returns `true` when a collapse animation was triggered.
    var onRequestCollapseNotch: (() -> Bool)?
    /// Called immediately after OCR text is copied to `NSPasteboard.general` so Clipboard History stays in sync.
    var onTextCopied: ((String) -> Void)?
    /// Called whenever OCR feedback changes (used by the menu bar status item to flash a checkmark / "Copied" badge).
    var onFeedbackChanged: ((QuickOCRFeedback) -> Void)?
    /// Called when interactive OCR starts / finishes so the notch pet can pull out detective spectacles.
    var onOCRStarted: (() -> Void)?
    var onOCRFinished: ((Bool) -> Void)?

    private let workQueue = DispatchQueue(label: "com.ireverend.notchbuddy.ocr", qos: .userInitiated)
    private var toastResetWorkItem: DispatchWorkItem?

    deinit {
        toastResetWorkItem?.cancel()
    }

    func startInteractiveCapture() {
        guard !isCapturing else { return }
        isCapturing = true
        onOCRStarted?()
        let didCollapseNotch = onRequestCollapseNotch?() ?? false

        if didCollapseNotch {
            // Wait briefly for the notch collapse animation so the notch isn't captured in the screenshot
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { [weak self] in
                self?.runCaptureAndOCR()
            }
        } else {
            runCaptureAndOCR()
        }
    }

    func copyLastResult() {
        guard let text = lastExtractedText, !text.isEmpty else { return }
        writeToClipboard(text)
        finishWithToast("Text Copied", feedback: .copied)
    }

    private func writeToClipboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        onTextCopied?(text)
    }

    private func runCaptureAndOCR() {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("NotchBuddy-OCR-\(UUID().uuidString).png")

        workQueue.async { [weak self] in
            defer {
                try? FileManager.default.removeItem(at: tempURL)
            }

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = ["-i", "-x", tempURL.path]

            do {
                try process.run()
                process.waitUntilExit()
            } catch {
                Task { @MainActor [weak self] in
                    self?.finishWithToast("Capture failed", feedback: .failed)
                    self?.onOCRFinished?(false)
                }
                return
            }

            // User pressed Esc / cancelled capture
            guard process.terminationStatus == 0,
                  FileManager.default.fileExists(atPath: tempURL.path) else {
                Task { @MainActor [weak self] in
                    self?.isCapturing = false
                    self?.onOCRFinished?(false)
                }
                return
            }

            let extracted = Self.recognizeText(at: tempURL)

            Task { @MainActor [weak self] in
                guard let self else { return }
                if let text = extracted, !text.isEmpty {
                    self.lastExtractedText = text
                    self.writeToClipboard(text)
                    self.finishWithToast("Text Copied", feedback: .copied)
                    self.onOCRFinished?(true)
                } else {
                    self.finishWithToast("No Text Found", feedback: .noText)
                    self.onOCRFinished?(false)
                }
            }
        }
    }

    private func finishWithToast(_ message: String, feedback: QuickOCRFeedback) {
        isCapturing = false
        toastResetWorkItem?.cancel()
        toastMessage = message
        onFeedbackChanged?(feedback)

        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.toastMessage = nil
                self?.onFeedbackChanged?(.idle)
            }
        }
        toastResetWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: work)
    }

    private nonisolated static func recognizeText(at imageURL: URL) -> String? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true

        let handler = VNImageRequestHandler(url: imageURL, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }

        let observations = request.results ?? []
        let lines = observations.compactMap { $0.topCandidates(1).first?.string }
        let joined = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? nil : joined
    }
}
