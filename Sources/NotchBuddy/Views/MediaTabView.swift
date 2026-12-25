import SwiftUI

struct MediaTabView: View {
    @ObservedObject var mediaManager: MediaManager
    let isVisible: Bool

    var body: some View {
        let track = mediaManager.nowPlaying

        if track.hasTrack {
            HStack(spacing: 12) {
                // Album / Equalizer badge
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.14),
                                    Color.white.opacity(0.05)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.75)
                        )

                    EqualizerVisualizerView(isAnimating: track.isPlaying && isVisible)
                }
                .frame(width: 48, height: 48)

                // Track info
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(track.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        if !track.sourceName.isEmpty {
                            Text(track.sourceName)
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.65))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(Color.white.opacity(0.10)))
                        }
                    }

                    Text(track.artist.isEmpty ? "Unknown Artist" : track.artist)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(Color.white.opacity(0.62))
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Text(track.isPlaying ? "Playing" : "Paused")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(track.isPlaying ? Color.green.opacity(0.85) : Color.white.opacity(0.4))
                }

                Spacer(minLength: 4)

                // Playback controls
                HStack(spacing: 6) {
                    MediaControlButton(systemName: "backward.fill", size: 12) {
                        mediaManager.previousTrack()
                    }
                    MediaControlButton(
                        systemName: track.isPlaying ? "pause.fill" : "play.fill",
                        size: 14,
                        isPrimary: true
                    ) {
                        mediaManager.togglePlayPause()
                    }
                    MediaControlButton(systemName: "forward.fill", size: 12) {
                        mediaManager.nextTrack()
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color.white.opacity(0.055))
            )
        } else {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                    Image(systemName: "music.note")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.35))
                }
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Nothing Playing")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.85))
                    Text("Play audio in Music, Spotify, or your browser")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color.white.opacity(0.45))
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                HStack(spacing: 5) {
                    MediaControlButton(systemName: "backward.fill", size: 11) {
                        mediaManager.previousTrack()
                    }
                    MediaControlButton(systemName: "play.fill", size: 13, isPrimary: true) {
                        mediaManager.togglePlayPause()
                    }
                    MediaControlButton(systemName: "forward.fill", size: 11) {
                        mediaManager.nextTrack()
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color.white.opacity(0.045))
            )
        }
    }
}

@MainActor
private final class ControlHoverState: ObservableObject {
    @Published var isHovered: Bool = false
}

private struct MediaControlButton: View {
    let systemName: String
    let size: CGFloat
    var isPrimary: Bool = false
    let action: () -> Void

    @StateObject private var hoverState = ControlHoverState()

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(isPrimary ? Color.black : Color.white.opacity(hoverState.isHovered ? 1.0 : 0.8))
                .frame(width: isPrimary ? 32 : 26, height: isPrimary ? 32 : 26)
                .background(
                    Circle()
                        .fill(
                            isPrimary
                                ? Color.white.opacity(hoverState.isHovered ? 1.0 : 0.92)
                                : Color.white.opacity(hoverState.isHovered ? 0.16 : 0.08)
                        )
                )
        }
        .buttonStyle(.plain)
        .onHover { hoverState.isHovered = $0 }
    }
}

@MainActor
private final class EqualizerController: ObservableObject {
    @Published var heights: [CGFloat] = [0.35, 0.72, 0.50, 0.85, 0.42]
    private var timer: Timer?

    deinit {
        timer?.invalidate()
    }

    func setAnimating(_ active: Bool) {
        if active {
            startTimer()
        } else {
            stopTimer()
        }
    }

    private func startTimer() {
        guard timer == nil else { return }
        let t = Timer.scheduledTimer(withTimeInterval: 0.24, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.heights = (0..<5).map { _ in CGFloat.random(in: 0.22...1.0) }
            }
        }
        t.tolerance = 0.05
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
}

struct EqualizerVisualizerView: View {
    let isAnimating: Bool

    @StateObject private var controller = EqualizerController()

    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(0..<5, id: \.self) { idx in
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.40, green: 0.84, blue: 1.0),
                                Color(red: 0.56, green: 0.48, blue: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 3.5, height: isAnimating ? max(5, controller.heights[idx] * 24) : 4.5)
                    .animation(.easeInOut(duration: 0.22), value: controller.heights[idx])
                    .animation(.easeInOut(duration: 0.25), value: isAnimating)
            }
        }
        .frame(height: 24, alignment: .bottom)
        .onAppear {
            controller.setAnimating(isAnimating)
        }
        .onChange(of: isAnimating) { _, newValue in
            controller.setAnimating(newValue)
        }
        .onDisappear {
            controller.setAnimating(false)
        }
    }
}
