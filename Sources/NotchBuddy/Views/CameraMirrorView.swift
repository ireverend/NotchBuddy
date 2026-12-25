import SwiftUI

struct CameraMirrorView: View {
    @ObservedObject var cameraManager: CameraMirrorManager
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                switch cameraManager.status {
                case .running:
                    CameraPreviewRepresentable(session: cameraManager.session)
                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
                        )

                case .requestingPermission, .idle:
                    VStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Starting camera mirror…")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.7))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.white.opacity(0.05)))

                case .denied:
                    VStack(spacing: 5) {
                        Image(systemName: "video.slash.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(.orange)
                        Text("Camera Access Required")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("Enable NotchBuddy in System Settings → Privacy & Security → Camera")
                            .font(.system(size: 9.5))
                            .foregroundStyle(Color.white.opacity(0.55))
                            .multilineTextAlignment(.center)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.white.opacity(0.05)))

                case .unavailable:
                    VStack(spacing: 5) {
                        Image(systemName: "camera.metering.unknown")
                            .font(.system(size: 18))
                            .foregroundStyle(Color.white.opacity(0.45))
                        Text("No Camera Detected")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.8))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.white.opacity(0.05)))
                }
            }

            // Floating Live + Close pill
            HStack(spacing: 6) {
                if cameraManager.status == .running {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 6, height: 6)
                        Text("MIRROR")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.black.opacity(0.65)))
                }

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color.black.opacity(0.65)))
                }
                .buttonStyle(.plain)
                .help("Stop Camera Mirror")
            }
            .padding(8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
