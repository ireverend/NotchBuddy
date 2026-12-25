import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: NotchSettings
    @ObservedObject var petEngine: PetStateEngine
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.85))
                Text("NotchBuddy Settings")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white)

                Spacer()

                Button(action: onClose) {
                    Text("Done")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.white))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 2)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 7) {
                    // Display Mode
                    settingsRow(title: "Display Mode") {
                        segmentedRow(
                            items: DisplayMode.allCases,
                            selected: settings.displayMode,
                            label: { $0.title },
                            onSelect: { settings.displayMode = $0 }
                        )
                    }

                    // Hover Delay Slider
                    VStack(spacing: 3) {
                        HStack {
                            Text("Hover Open Delay")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.75))
                            Spacer()
                            Text(settings.hoverDelay <= 0.01 ? "Instant" : String(format: "%.2fs", settings.hoverDelay))
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white)
                        }
                        Slider(value: $settings.hoverDelay, in: 0.0...1.0, step: 0.05)
                            .controlSize(.mini)
                            .tint(.white)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.05)))

                    // Full-Screen Behavior
                    settingsRow(title: "Full-Screen Apps") {
                        segmentedRow(
                            items: FullScreenBehavior.allCases,
                            selected: settings.fullScreenBehavior,
                            label: { $0.title },
                            onSelect: { settings.fullScreenBehavior = $0 }
                        )
                    }

                    // Monitor Placement
                    settingsRow(title: "Display Placement") {
                        segmentedRow(
                            items: ScreenFollowMode.allCases,
                            selected: settings.screenFollowMode,
                            label: { $0.title },
                            onSelect: { settings.screenFollowMode = $0 }
                        )
                    }

                    // Launch at Login (SMAppService.mainApp)
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Launch at Login")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.85))
                            Text("Start NotchBuddy automatically when you sign in")
                                .font(.system(size: 9))
                                .foregroundStyle(Color.white.opacity(0.45))
                                .lineLimit(1)
                        }
                        Spacer()
                        Toggle(
                            "",
                            isOn: Binding(
                                get: { settings.launchAtLogin },
                                set: { settings.setLaunchAtLogin($0) }
                            )
                        )
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .tint(.cyan)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5.5)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.05)))
                    .onAppear {
                        settings.refreshLaunchAtLoginStatus()
                    }

                    // Global Hotkey (Option + Space)
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Global Hotkey (⌥ Space)")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.85))
                            Text("Toggle NotchBuddy open/closed from any app")
                                .font(.system(size: 9))
                                .foregroundStyle(Color.white.opacity(0.45))
                                .lineLimit(1)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.isGlobalHotkeyEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            .tint(.cyan)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5.5)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.05)))

                    // Pin OCR to Menu Bar
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Pin OCR to Menu Bar")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.85))
                            Text("Show a Quick OCR icon in the macOS menu bar")
                                .font(.system(size: 9))
                                .foregroundStyle(Color.white.opacity(0.45))
                                .lineLimit(1)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.isOCRMenuBarPinned)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            .tint(.cyan)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5.5)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.05)))

                    // Interactive Pet Toggle
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Interactive Pet")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.85))
                            Text(settings.isInteractivePet ? "Tracks, chases & pounces near cursor" : "Passive mode — roams, eats & sleeps on its own")
                                .font(.system(size: 9))
                                .foregroundStyle(Color.white.opacity(0.45))
                                .lineLimit(1)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.isInteractivePet)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            .tint(.cyan)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5.5)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.05)))

                    // Pet Selector (10 Pixel Art Pets + None)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Notch Pet")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.75))

                        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 4)
                        LazyVGrid(columns: columns, spacing: 4) {
                            ForEach(PetType.allCases) { pet in
                                let isSelected = settings.isPetEnabled && petEngine.selectedPet == pet
                                Button {
                                    settings.isPetEnabled = true
                                    petEngine.selectedPet = pet
                                } label: {
                                    HStack(spacing: 2) {
                                        PetArtView(
                                            pet: pet,
                                            customColorHex: settings.petColorHex,
                                            activity: .idle,
                                            isBlinking: false,
                                            accentPhase: false,
                                            facingRight: true,
                                            eyeLookX: 0,
                                            eyeLookY: 0,
                                            reaction: .none,
                                            scale: 0.56,
                                            showStatusBadge: false
                                        )
                                        Text(pet.displayName)
                                            .font(.system(size: 9, weight: isSelected ? .bold : .medium))
                                            .foregroundStyle(isSelected ? .black : Color.white.opacity(0.82))
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.78)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4)
                                    .padding(.horizontal, 3)
                                    .background(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .fill(isSelected ? Color.white : Color.white.opacity(0.08))
                                    )
                                }
                                .buttonStyle(.plain)
                            }

                            Button {
                                settings.isPetEnabled = false
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "pawprint.slash")
                                        .font(.system(size: 8.5, weight: .semibold))
                                    Text("None")
                                        .font(.system(size: 9, weight: !settings.isPetEnabled ? .bold : .medium))
                                }
                                .foregroundStyle(!settings.isPetEnabled ? .black : Color.white.opacity(0.68))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(!settings.isPetEnabled ? Color.red.opacity(0.85) : Color.white.opacity(0.08))
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.05)))

                    // Pet Color Picker (Swatches + Custom ColorPicker)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Pet Color")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.75))
                            Spacer()
                            ColorPicker("", selection: settings.customColorBinding, supportsOpacity: false)
                                .labelsHidden()
                                .scaleEffect(0.82)
                                .frame(width: 24, height: 18)
                                .help("Custom Pet Color")
                        }

                        HStack(spacing: 7) {
                            ForEach(PetColorPreset.presets) { preset in
                                let isSelected = (settings.petColorHex == preset.hex)
                                    || (preset.hex == nil && (settings.petColorHex?.isEmpty ?? true))
                                Button {
                                    settings.petColorHex = preset.hex
                                } label: {
                                    ZStack {
                                        Circle()
                                            .fill(preset.previewColor)
                                            .frame(width: 18, height: 18)
                                        if preset.hex == nil {
                                            Image(systemName: "sparkles")
                                                .font(.system(size: 8.5, weight: .bold))
                                                .foregroundStyle(.white)
                                        }
                                        if isSelected {
                                            Circle()
                                                .strokeBorder(Color.white, lineWidth: 2)
                                                .frame(width: 22, height: 22)
                                        }
                                    }
                                    .frame(width: 22, height: 22)
                                }
                                .buttonStyle(.plain)
                                .help(preset.name)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.05)))
                }
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.white.opacity(0.045))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.75)
                )
        )
    }

    private func settingsRow<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.75))
                .frame(width: 104, alignment: .leading)
            content()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.05)))
    }

    private func segmentedRow<T: Identifiable & Equatable>(
        items: [T],
        selected: T,
        label: @escaping (T) -> String,
        onSelect: @escaping (T) -> Void
    ) -> some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                let isSelected = item == selected
                Button {
                    onSelect(item)
                } label: {
                    Text(label(item))
                        .font(.system(size: 9.5, weight: isSelected ? .bold : .medium))
                        .foregroundStyle(isSelected ? .black : Color.white.opacity(0.75))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                .fill(isSelected ? Color.white : Color.white.opacity(0.08))
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }
}
