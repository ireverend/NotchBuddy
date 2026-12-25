import SwiftUI

struct NotchRootView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var hudMonitor: SystemHUDMonitor
    @ObservedObject var focusTimer: FocusTimerManager
    @ObservedObject var ocrManager: QuickOCRManager
    @ObservedObject var settings: NotchSettings

    init(appState: AppState) {
        self.appState = appState
        self.hudMonitor = appState.hudMonitor
        self.focusTimer = appState.focusTimer
        self.ocrManager = appState.ocrManager
        self.settings = appState.settings
    }

    private var hasPhysicalNotch: Bool {
        appState.geometry.hasPhysicalNotch
    }

    private var isShowingHUD: Bool {
        !appState.isExpanded && hudMonitor.activeEvent != nil
    }

    private var hasLiveActivityBadge: Bool {
        focusTimer.isSessionActive || appState.chargingBanner != nil || ocrManager.toastMessage != nil
    }

    private var collapsedWidth: CGFloat {
        let base = max(appState.geometry.notchWidth, hasPhysicalNotch ? 196 : 168)
        if isShowingHUD {
            return max(base, 268)
        }
        if hasLiveActivityBadge {
            return max(base + 56, 252)
        }
        if !settings.isPetEnabled {
            return hasPhysicalNotch ? appState.geometry.notchWidth : 122
        }
        return base
    }

    private var collapsedHeight: CGFloat {
        if isShowingHUD {
            return hasPhysicalNotch ? (appState.geometry.notchHeight + 34) : 38
        }
        if !settings.isPetEnabled && !hasLiveActivityBadge {
            return hasPhysicalNotch ? (appState.geometry.notchHeight + 4) : 22
        }
        return appState.geometry.collapsedTotalHeight
    }

    private var pillWidth: CGFloat {
        appState.isExpanded ? NotchGeometry.expandedWidth : collapsedWidth
    }

    private var pillHeight: CGFloat {
        appState.isExpanded ? appState.geometry.expandedHeight : collapsedHeight
    }

    /// Flat top edge (radius 0) on notched displays so it merges seamlessly into the top bezel.
    /// Rounded top corners only on external non-notched displays.
    private var topCornerRadius: CGFloat {
        hasPhysicalNotch ? 0 : (appState.isExpanded ? 14 : 12)
    }

    private var bottomCornerRadius: CGFloat {
        hasPhysicalNotch ? 22 : (appState.isExpanded ? 22 : 17)
    }

    var body: some View {
        ZStack(alignment: .top) {
            ZStack(alignment: .top) {
                UnevenRoundedRectangle(
                    topLeadingRadius: topCornerRadius,
                    bottomLeadingRadius: bottomCornerRadius,
                    bottomTrailingRadius: bottomCornerRadius,
                    topTrailingRadius: topCornerRadius,
                    style: .continuous
                )
                .fill(Color.black)
                .overlay(
                    UnevenRoundedRectangle(
                        topLeadingRadius: topCornerRadius,
                        bottomLeadingRadius: bottomCornerRadius,
                        bottomTrailingRadius: bottomCornerRadius,
                        topTrailingRadius: topCornerRadius,
                        style: .continuous
                    )
                    .strokeBorder(
                        Color.white.opacity(appState.isExpanded ? 0.12 : (hasPhysicalNotch ? 0.0 : 0.10)),
                        lineWidth: 0.75
                    )
                )

                if appState.isExpanded {
                    ExpandedNotchContentView(appState: appState)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                } else if let hudEvent = hudMonitor.activeEvent {
                    VolumeBrightnessHUDView(
                        event: hudEvent,
                        topInset: hasPhysicalNotch ? appState.geometry.notchHeight : 0
                    )
                    .transition(.opacity)
                } else {
                    CollapsedNotchBarView(
                        appState: appState,
                        petEngine: appState.petEngine,
                        settings: settings,
                        focusTimer: focusTimer,
                        ocrManager: ocrManager
                    )
                    .transition(.opacity)
                }
            }
            .frame(width: pillWidth, height: pillHeight, alignment: .top)
            .clipped()
            .animation(.spring(response: 0.34, dampingFraction: 0.78), value: appState.isExpanded)
            .animation(.spring(response: 0.30, dampingFraction: 0.80), value: isShowingHUD)
            .animation(.spring(response: 0.30, dampingFraction: 0.80), value: hasLiveActivityBadge)
        }
        .frame(width: NotchGeometry.panelWidth, height: NotchGeometry.panelHeight, alignment: .top)
        .background(Color.clear)
        .ignoresSafeArea(.all)
    }
}

// MARK: - Sleek Volume & Brightness HUD

private struct VolumeBrightnessHUDView: View {
    let event: SystemHUDEvent
    let topInset: CGFloat

    private var iconName: String {
        switch event.kind {
        case .brightness:
            return event.value < 0.35 ? "sun.min.fill" : "sun.max.fill"
        case .volume:
            if event.isMuted || event.value <= 0.01 { return "speaker.slash.fill" }
            if event.value < 0.35 { return "speaker.wave.1.fill" }
            if event.value < 0.70 { return "speaker.wave.2.fill" }
            return "speaker.wave.3.fill"
        }
    }

    private var accentColor: Color {
        switch event.kind {
        case .brightness: return .yellow
        case .volume: return event.isMuted ? .red : .white
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if topInset > 0 {
                Spacer().frame(height: topInset)
            }
            HStack(spacing: 9) {
                Image(systemName: iconName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(accentColor)
                    .frame(width: 18)

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.16))
                        Capsule()
                            .fill(accentColor)
                            .frame(width: max(4, proxy.size.width * CGFloat(min(1, max(0, event.value)))))
                            .animation(.easeOut(duration: 0.12), value: event.value)
                    }
                }
                .frame(height: 5)

                Text(event.isMuted ? "Mute" : "\(event.percent)%")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.85))
                    .frame(width: 32, alignment: .trailing)
            }
            .padding(.horizontal, 14)
            .frame(maxHeight: .infinity)
        }
    }
}

// MARK: - Collapsed Bar (Hyper-Alive Pet + Live Activity Pill)

private struct CollapsedNotchBarView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var petEngine: PetStateEngine
    @ObservedObject var settings: NotchSettings
    @ObservedObject var focusTimer: FocusTimerManager
    @ObservedObject var ocrManager: QuickOCRManager

    var body: some View {
        VStack(spacing: 0) {
            if appState.geometry.hasPhysicalNotch {
                Spacer().frame(height: appState.geometry.notchHeight)
            }

            ZStack {
                if settings.isPetEnabled {
                    PetArtView(
                        pet: petEngine.selectedPet,
                        customColorHex: settings.petColorHex,
                        activity: petEngine.activity,
                        isBlinking: petEngine.isBlinking,
                        accentPhase: petEngine.accentPhase,
                        animStep: petEngine.animStep,
                        facingRight: petEngine.facingRight,
                        eyeLookX: petEngine.eyeLookX,
                        eyeLookY: petEngine.eyeLookY,
                        reaction: petEngine.reaction,
                        scale: 1.0,
                        showStatusBadge: true
                    )
                    .offset(x: effectivePetOffset)
                }

                HStack(spacing: 6) {
                    if let ocrToast = ocrManager.toastMessage {
                        LiveActivityBadge(
                            icon: ocrToast == "Text Copied" ? "checkmark.circle.fill" : "text.viewfinder",
                            text: ocrToast,
                            tint: ocrToast == "Text Copied" ? .green : .orange
                        )
                    } else if let charging = appState.chargingBanner {
                        LiveActivityBadge(
                            icon: charging.isPluggedIn ? "bolt.fill" : "battery.50",
                            text: charging.isPluggedIn ? "\(charging.batteryPercent)%" : "Battery",
                            tint: charging.isPluggedIn ? .yellow : .orange
                        )
                    }

                    Spacer(minLength: 4)

                    if focusTimer.isSessionActive {
                        LiveActivityBadge(
                            icon: focusTimer.isRunning ? "timer" : "pause.fill",
                            text: focusTimer.formattedRemaining,
                            tint: focusTimer.isRunning ? .orange : .white.opacity(0.75)
                        )
                    }
                }
                .padding(.horizontal, 10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var effectivePetOffset: CGFloat {
        let hasLeft = appState.chargingBanner != nil || ocrManager.toastMessage != nil
        let hasRight = focusTimer.isSessionActive
        if hasLeft && hasRight {
            return petEngine.walkOffset * 0.35
        }
        if hasLeft {
            return max(-12, petEngine.walkOffset * 0.85)
        }
        if hasRight {
            return min(12, petEngine.walkOffset * 0.85)
        }
        return petEngine.walkOffset
    }
}

private struct LiveActivityBadge: View {
    let icon: String
    let text: String
    let tint: Color

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 8.5, weight: .bold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.9))
                .lineLimit(1)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(Color.white.opacity(0.11)))
    }
}

// MARK: - Expanded HUD (Only Mounted When Open)

private struct ExpandedNotchContentView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var petEngine: PetStateEngine
    @ObservedObject var settings: NotchSettings
    @ObservedObject var shelfManager: ShelfManager
    @ObservedObject var clipboardManager: ClipboardManager
    @ObservedObject var notesManager: NotesManager
    @ObservedObject var focusTimer: FocusTimerManager
    @ObservedObject var studyVeilManager: StudyVeilManager
    @ObservedObject var keepAwakeManager: KeepAwakeManager
    @ObservedObject var ocrManager: QuickOCRManager

    init(appState: AppState) {
        self.appState = appState
        self.petEngine = appState.petEngine
        self.settings = appState.settings
        self.shelfManager = appState.shelfManager
        self.clipboardManager = appState.clipboardManager
        self.notesManager = appState.notesManager
        self.focusTimer = appState.focusTimer
        self.studyVeilManager = appState.studyVeilManager
        self.keepAwakeManager = appState.keepAwakeManager
        self.ocrManager = appState.ocrManager
    }

    private var topClearance: CGFloat {
        appState.geometry.hasPhysicalNotch ? appState.geometry.notchHeight : 8
    }

    var body: some View {
        VStack(spacing: 8) {
            Spacer().frame(height: topClearance)

            topBar

            switch appState.activeOverlay {
            case .ramInspector:
                RAMInspectorView(
                    memoryMonitor: appState.processMemoryMonitor,
                    statsMonitor: appState.statsMonitor,
                    onClose: { appState.setOverlay(.none) }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.98)))

            case .cameraMirror:
                CameraMirrorView(
                    cameraManager: appState.cameraManager,
                    onClose: { appState.setOverlay(.none) }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.98)))

            case .settings:
                SettingsView(
                    settings: settings,
                    petEngine: petEngine,
                    onClose: { appState.setOverlay(.none) }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.98)))

            case .none:
                if appState.isPetPickerVisible {
                    petPickerStrip
                        .transition(.move(edge: .top).combined(with: .opacity))
                } else {
                    tabSwitcher
                }

                activeTabContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
        .frame(width: NotchGeometry.expandedWidth, height: appState.geometry.expandedHeight, alignment: .top)
    }

    private var topBar: some View {
        HStack(spacing: 4) {
            Button {
                appState.setOverlay(.none)
                withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                    appState.isPetPickerVisible.toggle()
                }
            } label: {
                HStack(spacing: 2.5) {
                    if settings.isPetEnabled {
                        PetArtView(
                            pet: petEngine.selectedPet,
                            customColorHex: settings.petColorHex,
                            activity: .idle,
                            isBlinking: petEngine.isBlinking,
                            accentPhase: petEngine.accentPhase,
                            animStep: petEngine.animStep,
                            facingRight: true,
                            eyeLookX: 0,
                            eyeLookY: 0,
                            reaction: petEngine.reaction,
                            scale: 0.56,
                            showStatusBadge: false
                        )
                    } else {
                        Image(systemName: "pawprint.slash")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.6))
                    }
                    Image(systemName: appState.isPetPickerVisible ? "chevron.up" : "chevron.down")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.5))
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3.5)
                .background(
                    Capsule()
                        .fill(Color.white.opacity(appState.isPetPickerVisible ? 0.18 : 0.10))
                )
            }
            .buttonStyle(.plain)
            .help("Switch Notch Pet")

            Spacer(minLength: 2)

            StatsHUDRowView(
                statsMonitor: appState.statsMonitor,
                isRAMOpen: appState.activeOverlay == .ramInspector,
                onTapRAM: { appState.toggleOverlay(.ramInspector) }
            )

            // Study Veil (Answer Blocker)
            HeaderIconButton(
                systemName: "eye.slash.fill",
                isActive: studyVeilManager.isVisible,
                activeTint: Color(red: 0.65, green: 0.55, blue: 1.0),
                helpText: "Toggle Study Veil (Answer Blocker)"
            ) {
                studyVeilManager.toggle()
            }

            // Keep Awake (Caffeine)
            HeaderIconButton(
                systemName: "cup.and.saucer.fill",
                isActive: keepAwakeManager.isActive,
                activeTint: .orange,
                helpText: keepAwakeManager.isActive ? "Keep Awake: ON (click to allow display sleep)" : "Keep Awake (Prevent Display Sleep)"
            ) {
                keepAwakeManager.toggle()
            }

            // Quick OCR (Screen Text Grabber)
            HeaderIconButton(
                systemName: "text.viewfinder",
                isActive: ocrManager.isCapturing,
                activeTint: .cyan,
                helpText: "Quick OCR — Grab Text from Screen"
            ) {
                ocrManager.startInteractiveCapture()
            }

            HeaderIconButton(
                systemName: "video.fill",
                isActive: appState.activeOverlay == .cameraMirror,
                activeTint: .green,
                helpText: "Camera Mirror"
            ) {
                appState.toggleOverlay(.cameraMirror)
            }

            HeaderIconButton(
                systemName: "gearshape.fill",
                isActive: appState.activeOverlay == .settings,
                activeTint: .white,
                helpText: "Settings"
            ) {
                appState.toggleOverlay(.settings)
            }

            HeaderIconButton(
                systemName: "xmark",
                isActive: false,
                activeTint: .red,
                helpText: "Quit NotchBuddy"
            ) {
                appState.quitApp()
            }
        }
    }

    @ViewBuilder
    private var petPickerStrip: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 6)
        LazyVGrid(columns: columns, spacing: 4) {
            ForEach(PetType.allCases) { pet in
                let isSelected = settings.isPetEnabled && petEngine.selectedPet == pet
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                        settings.isPetEnabled = true
                        petEngine.selectedPet = pet
                        appState.isPetPickerVisible = false
                    }
                } label: {
                    HStack(spacing: 1.5) {
                        PetArtView(
                            pet: pet,
                            customColorHex: settings.petColorHex,
                            activity: .idle,
                            isBlinking: false,
                            accentPhase: petEngine.accentPhase,
                            facingRight: true,
                            eyeLookX: 0,
                            eyeLookY: 0,
                            reaction: isSelected ? .happy : .none,
                            scale: 0.52,
                            showStatusBadge: false
                        )
                        Text(pet.shortName)
                            .font(.system(size: 8.5, weight: isSelected ? .bold : .medium))
                            .foregroundStyle(isSelected ? Color.black : Color.white.opacity(0.85))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 3.5)
                    .padding(.horizontal, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                            .fill(isSelected ? pet.accentColor : Color.white.opacity(0.08))
                    )
                }
                .buttonStyle(.plain)
                .help(pet.displayName)
            }

            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                    settings.isPetEnabled = false
                    appState.isPetPickerVisible = false
                }
            } label: {
                Text("None")
                    .font(.system(size: 9, weight: !settings.isPetEnabled ? .bold : .medium))
                    .foregroundStyle(!settings.isPetEnabled ? .black : Color.white.opacity(0.65))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5.5)
                    .background(
                        RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                            .fill(!settings.isPetEnabled ? Color.red.opacity(0.85) : Color.white.opacity(0.08))
                    )
            }
            .buttonStyle(.plain)
        }
    }

    // Compact 5-tab row (Media, Shelf, Clips, Notes, Timer) fitting neatly on one row
    private var tabSwitcher: some View {
        HStack(spacing: 4) {
            ForEach(NotchTab.allCases) { tab in
                let isSelected = appState.activeTab == tab
                Button {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.8)) {
                        appState.activeTab = tab
                    }
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: tab.systemImage)
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(tab.title)
                            .font(.system(size: 10, weight: .semibold))
                            .lineLimit(1)

                        if tab == .shelf && !shelfManager.items.isEmpty {
                            countBadge(shelfManager.items.count, active: isSelected)
                        } else if tab == .clipboard && !clipboardManager.items.isEmpty {
                            countBadge(clipboardManager.items.count, active: isSelected)
                        } else if tab == .notes && !notesManager.savedNotes.isEmpty {
                            countBadge(notesManager.savedNotes.count, active: isSelected)
                        } else if tab == .timer && focusTimer.isRunning {
                            Circle()
                                .fill(Color.orange)
                                .frame(width: 5, height: 5)
                        }
                    }
                    .foregroundStyle(isSelected ? Color.black : Color.white.opacity(0.72))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5.5)
                    .padding(.horizontal, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                            .fill(isSelected ? Color.white : Color.white.opacity(0.07))
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var activeTabContent: some View {
        switch appState.activeTab {
        case .media:
            MediaTabView(
                mediaManager: appState.mediaManager,
                isVisible: appState.isExpanded && appState.activeTab == .media && appState.activeOverlay == .none
            )
        case .shelf:
            ShelfTabView(
                shelfManager: shelfManager,
                isDragTargeted: $appState.isFileDragTargeted,
                onOutboundDragChange: { dragging in
                    appState.isOutboundDragging = dragging
                }
            )
        case .clipboard:
            ClipboardTabView(clipboardManager: clipboardManager)
        case .notes:
            NotesTabView(
                notesManager: notesManager,
                isFocused: appState.isTextInputFocused,
                onFocusChange: { focused in
                    appState.setTextInputFocused(focused)
                }
            )
        case .timer:
            FocusTimerTabView(timerManager: focusTimer)
        }
    }

    private func countBadge(_ count: Int, active: Bool) -> some View {
        Text("\(count)")
            .font(.system(size: 8, weight: .bold, design: .monospaced))
            .foregroundStyle(active ? Color.white : Color.white.opacity(0.85))
            .padding(.horizontal, 3.5)
            .padding(.vertical, 1)
            .background(
                Capsule().fill(active ? Color.black.opacity(0.75) : Color.white.opacity(0.16))
            )
    }
}

private struct HeaderIconButton: View {
    let systemName: String
    let isActive: Bool
    let activeTint: Color
    let helpText: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(isActive ? Color.black : Color.white.opacity(0.72))
                .frame(width: 22, height: 22)
                .background(
                    Circle().fill(isActive ? activeTint : Color.white.opacity(0.10))
                )
        }
        .buttonStyle(.plain)
        .help(helpText)
    }
}

private struct StatsHUDRowView: View {
    @ObservedObject var statsMonitor: SystemStatsMonitor
    let isRAMOpen: Bool
    let onTapRAM: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            StatPillView(
                icon: "cpu",
                text: String(format: "%.0f%%", statsMonitor.cpuUsagePercent),
                tint: cpuTint
            )

            Button(action: onTapRAM) {
                HStack(spacing: 3) {
                    Image(systemName: "memorychip")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(isRAMOpen ? .black : .cyan)
                    Text(String(format: "%.1f/%.0fG", statsMonitor.ramUsedGB, statsMonitor.ramTotalGB))
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(isRAMOpen ? .black : Color.white.opacity(0.90))
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(isRAMOpen ? Color.cyan : Color.white.opacity(0.10))
                )
            }
            .buttonStyle(.plain)
            .help("Inspect Per-App RAM Usage")

            StatPillView(
                icon: batteryIconName,
                text: statsMonitor.hasBattery ? "\(statsMonitor.batteryPercent)%" : "AC",
                tint: batteryTint
            )
        }
    }

    private var cpuTint: Color {
        if statsMonitor.cpuUsagePercent > 80 { return .red }
        if statsMonitor.cpuUsagePercent > 50 { return .orange }
        return .green
    }

    private var batteryIconName: String {
        if !statsMonitor.hasBattery { return "powerplug.fill" }
        if statsMonitor.isCharging { return "battery.100.bolt" }
        if statsMonitor.batteryPercent > 75 { return "battery.100" }
        if statsMonitor.batteryPercent > 45 { return "battery.75" }
        if statsMonitor.batteryPercent > 20 { return "battery.25" }
        return "battery.0"
    }

    private var batteryTint: Color {
        if statsMonitor.isCharging { return .yellow }
        if !statsMonitor.hasBattery { return .green }
        if statsMonitor.batteryPercent <= 20 { return .red }
        return .green
    }
}

private struct StatPillView: View {
    let icon: String
    let text: String
    let tint: Color

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.88))
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(
            Capsule().fill(Color.white.opacity(0.08))
        )
    }
}
