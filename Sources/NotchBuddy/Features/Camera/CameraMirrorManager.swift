import AppKit
@preconcurrency import AVFoundation
import Foundation
import SwiftUI

enum CameraMirrorStatus: Equatable {
    case idle
    case requestingPermission
    case running
    case denied
    case unavailable
}

/// Manages a lightweight AVCaptureSession for the one-click Camera Mirror.
/// Guarantees immediate stopRunning() + input removal when turned off or collapsed so the green LED turns off immediately.
@MainActor
final class CameraMirrorManager: ObservableObject {
    @Published private(set) var status: CameraMirrorStatus = .idle

    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.ireverend.notchbuddy.camera", qos: .userInitiated)
    private var isActive = false

    func start() {
        guard !isActive else { return }
        isActive = true

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            beginCaptureSession()
        case .notDetermined:
            status = .requestingPermission
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                Task { @MainActor [weak self] in
                    guard let self, self.isActive else { return }
                    if granted {
                        self.beginCaptureSession()
                    } else {
                        self.status = .denied
                    }
                }
            }
        case .denied, .restricted:
            status = .denied
        @unknown default:
            status = .unavailable
        }
    }

    func stop() {
        isActive = false
        status = .idle
        let captureSession = session
        sessionQueue.async {
            if captureSession.isRunning {
                captureSession.stopRunning()
            }
            captureSession.beginConfiguration()
            for input in captureSession.inputs {
                captureSession.removeInput(input)
            }
            captureSession.commitConfiguration()
        }
    }

    private func beginCaptureSession() {
        let captureSession = session
        sessionQueue.async { [weak self] in
            captureSession.beginConfiguration()
            captureSession.sessionPreset = .medium

            for input in captureSession.inputs {
                captureSession.removeInput(input)
            }

            let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
                ?? AVCaptureDevice.default(for: .video)

            guard let camera = device,
                  let input = try? AVCaptureDeviceInput(device: camera),
                  captureSession.canAddInput(input) else {
                captureSession.commitConfiguration()
                Task { @MainActor [weak self] in
                    self?.status = .unavailable
                }
                return
            }

            captureSession.addInput(input)
            captureSession.commitConfiguration()

            if !captureSession.isRunning {
                captureSession.startRunning()
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.isActive {
                    self.status = .running
                } else {
                    self.stop()
                }
            }
        }
    }
}

struct CameraPreviewRepresentable: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> CameraPreviewNSView {
        let view = CameraPreviewNSView()
        view.configure(with: session)
        return view
    }

    func updateNSView(_ nsView: CameraPreviewNSView, context: Context) {
        nsView.configure(with: session)
    }
}

final class CameraPreviewNSView: NSView {
    private let previewLayer = AVCaptureVideoPreviewLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        previewLayer.videoGravity = .resizeAspectFill
        // Horizontally mirrored so it acts like a true natural mirror
        previewLayer.setAffineTransform(CGAffineTransform(scaleX: -1, y: 1))
        layer?.addSublayer(previewLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with session: AVCaptureSession) {
        if previewLayer.session !== session {
            previewLayer.session = session
        }
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer.frame = bounds
        CATransaction.commit()
    }
}
