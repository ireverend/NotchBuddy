import SwiftUI

struct FocusTimerTabView: View {
    @ObservedObject var timerManager: FocusTimerManager

    private let presets = [15, 25, 45]

    var body: some View {
        HStack(spacing: 14) {
            // Circular progress dial
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.10), lineWidth: 4.5)
                Circle()
                    .trim(from: 0, to: CGFloat(min(1, max(0, timerManager.progress))))
                    .stroke(
                        LinearGradient(
                            colors: [.orange, .pink],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 4.5, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.25), value: timerManager.progress)

                VStack(spacing: 1) {
                    Text(timerManager.formattedRemaining)
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                    Text(timerManager.isRunning ? "FOCUSING" : "READY")
                        .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(timerManager.isRunning ? .orange : Color.white.opacity(0.45))
                }
            }
            .frame(width: 78, height: 78)

            // Controls & Presets
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    ForEach(presets, id: \.self) { mins in
                        let selected = timerManager.totalSeconds == mins * 60
                        Button {
                            timerManager.selectPreset(minutes: mins)
                        } label: {
                            Text("\(mins)m")
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(selected ? .black : Color.white.opacity(0.75))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule().fill(selected ? Color.white : Color.white.opacity(0.09))
                                )
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        timerManager.adjustMinutes(by: -5)
                    } label: {
                        Text("-5")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.7))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)

                    Button {
                        timerManager.adjustMinutes(by: 5)
                    } label: {
                        Text("+5")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.7))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 8) {
                    Button {
                        timerManager.toggleStartPause()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: timerManager.isRunning ? "pause.fill" : "play.fill")
                                .font(.system(size: 10.5, weight: .bold))
                            Text(timerManager.isRunning ? "Pause" : "Start Focus")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(timerManager.isRunning ? Color.orange : Color.white))
                    }
                    .buttonStyle(.plain)

                    Button {
                        timerManager.reset()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 10, weight: .semibold))
                            Text("Reset")
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        .foregroundStyle(Color.white.opacity(0.8))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.white.opacity(0.10)))
                    }
                    .buttonStyle(.plain)
                }

                Text("Shows a live countdown badge beside the collapsed notch.")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Color.white.opacity(0.42))
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.white.opacity(0.045))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.75)
                )
        )
    }
}
