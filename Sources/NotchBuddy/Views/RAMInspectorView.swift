import AppKit
import SwiftUI

struct RAMInspectorView: View {
    @ObservedObject var memoryMonitor: ProcessMemoryMonitor
    @ObservedObject var statsMonitor: SystemStatsMonitor
    let onClose: () -> Void

    private var maxBytes: UInt64 {
        max(1, memoryMonitor.topApps.first?.bytes ?? 1)
    }

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "memorychip")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.cyan)

                Text("Memory Breakdown")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white)

                Text(String(format: "• %.1f / %.0f GB", statsMonitor.ramUsedGB, statsMonitor.ramTotalGB))
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.55))

                Spacer()

                Button {
                    memoryMonitor.refreshNow()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(memoryMonitor.isScanning ? 0.35 : 0.78))
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Color.white.opacity(0.09)))
                }
                .buttonStyle(.plain)
                .help("Refresh RAM Usage")

                Button(action: onClose) {
                    Text("Done")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.white))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 2)

            if memoryMonitor.topApps.isEmpty {
                VStack(spacing: 4) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Measuring physical memory footprint…")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color.white.opacity(0.55))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 4.5) {
                        ForEach(memoryMonitor.topApps) { app in
                            RAMAppRowView(
                                app: app,
                                fraction: Double(app.bytes) / Double(maxBytes),
                                onQuit: { memoryMonitor.quitApp(app, force: false) },
                                onForceQuit: { memoryMonitor.quitApp(app, force: true) }
                            )
                        }
                    }
                }
                .clipped()

                Text("Right-click an app to Quit or Force Quit")
                    .font(.system(size: 9))
                    .foregroundStyle(Color.white.opacity(0.38))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 2)
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.white.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(Color.cyan.opacity(0.22), lineWidth: 0.75)
                )
        )
    }
}

private struct RAMAppRowView: View {
    let app: AppMemoryUsage
    let fraction: Double
    let onQuit: () -> Void
    let onForceQuit: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: app.icon)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 17, height: 17)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(app.name)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if app.processCount > 1 {
                        Text("\(app.processCount)")
                            .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.45))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 0.5)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                    }
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.08))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [.cyan, Color(red: 0.45, green: 0.65, blue: 1.0)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(4, proxy.size.width * CGFloat(min(1, max(0, fraction)))))
                    }
                }
                .frame(height: 3)
            }

            Spacer(minLength: 4)

            Text(app.formattedMemory)
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.88))
                .frame(minWidth: 56, alignment: .trailing)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4.5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.045))
        )
        .contentShape(Rectangle())
        .contextMenu {
            if !app.isProtectedProcess {
                Button {
                    onQuit()
                } label: {
                    Label("Quit \(app.name)", systemImage: "xmark.circle")
                }

                Button(role: .destructive) {
                    onForceQuit()
                } label: {
                    Label("Force Quit \(app.name)", systemImage: "bolt.slash.circle.fill")
                }
            }
        }
    }
}
