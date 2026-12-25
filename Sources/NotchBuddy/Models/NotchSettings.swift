import AppKit
import Foundation
import ServiceManagement
import SwiftUI

enum DisplayMode: String, CaseIterable, Identifiable {
    case hover
    case pinned
    case click

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hover: return "Hover"
        case .pinned: return "Pinned"
        case .click: return "Click"
        }
    }

    var description: String {
        switch self {
        case .hover: return "Expand on Hover"
        case .pinned: return "Always Expanded"
        case .click: return "Click to Expand"
        }
    }
}

enum FullScreenBehavior: String, CaseIterable, Identifiable {
    case hide
    case collapsedOnly
    case keepActive

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hide: return "Hide"
        case .collapsedOnly: return "Collapsed"
        case .keepActive: return "Active"
        }
    }
}

enum ScreenFollowMode: String, CaseIterable, Identifiable {
    case followActive
    case builtInOnly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .followActive: return "Follow Active"
        case .builtInOnly: return "Built-in Only"
        }
    }
}

struct PetColorPreset: Identifiable, Equatable {
    let id: String
    let name: String
    let hex: String? // nil = pet's natural default color

    var previewColor: Color {
        guard let hex else { return Color.white.opacity(0.25) }
        return Color(hexString: hex)
    }

    static let presets: [PetColorPreset] = [
        PetColorPreset(id: "default", name: "Default", hex: nil),
        PetColorPreset(id: "ginger", name: "Ginger", hex: "#FF9F43"),
        PetColorPreset(id: "snow", name: "Snow", hex: "#F4F6FA"),
        PetColorPreset(id: "midnight", name: "Midnight", hex: "#4B5563"),
        PetColorPreset(id: "sakura", name: "Sakura", hex: "#FF8FAB"),
        PetColorPreset(id: "sky", name: "Sky", hex: "#4CC9F0"),
        PetColorPreset(id: "mint", name: "Mint", hex: "#52E5A8"),
        PetColorPreset(id: "lavender", name: "Lavender", hex: "#B388FF")
    ]
}

@MainActor
final class NotchSettings: ObservableObject {
    private enum Keys {
        static let hoverDelay = "NotchBuddy.hoverDelay"
        static let displayMode = "NotchBuddy.displayMode"
        static let fullScreenBehavior = "NotchBuddy.fullScreenBehavior"
        static let screenFollowMode = "NotchBuddy.screenFollowMode"
        static let isPetEnabled = "NotchBuddy.isPetEnabled"
        static let isInteractivePet = "NotchBuddy.isInteractivePet"
        static let petColorHex = "NotchBuddy.petColorHex"
        static let isGlobalHotkeyEnabled = "NotchBuddy.isGlobalHotkeyEnabled"
        static let isOCRMenuBarPinned = "NotchBuddy.isOCRMenuBarPinned"
    }

    @Published var hoverDelay: Double {
        didSet {
            UserDefaults.standard.set(hoverDelay, forKey: Keys.hoverDelay)
        }
    }

    @Published var displayMode: DisplayMode {
        didSet {
            UserDefaults.standard.set(displayMode.rawValue, forKey: Keys.displayMode)
            onDisplaySettingsChanged?()
        }
    }

    @Published var fullScreenBehavior: FullScreenBehavior {
        didSet {
            UserDefaults.standard.set(fullScreenBehavior.rawValue, forKey: Keys.fullScreenBehavior)
            onDisplaySettingsChanged?()
        }
    }

    @Published var screenFollowMode: ScreenFollowMode {
        didSet {
            UserDefaults.standard.set(screenFollowMode.rawValue, forKey: Keys.screenFollowMode)
            onDisplaySettingsChanged?()
        }
    }

    @Published var isPetEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isPetEnabled, forKey: Keys.isPetEnabled)
            onPetSettingsChanged?()
        }
    }

    @Published var isInteractivePet: Bool {
        didSet {
            UserDefaults.standard.set(isInteractivePet, forKey: Keys.isInteractivePet)
            onPetSettingsChanged?()
        }
    }

    /// Empty string or nil means use each pet's natural default color.
    @Published var petColorHex: String? {
        didSet {
            if let petColorHex, !petColorHex.isEmpty {
                UserDefaults.standard.set(petColorHex, forKey: Keys.petColorHex)
            } else {
                UserDefaults.standard.removeObject(forKey: Keys.petColorHex)
            }
        }
    }

    @Published var isGlobalHotkeyEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isGlobalHotkeyEnabled, forKey: Keys.isGlobalHotkeyEnabled)
            onHotkeySettingChanged?()
        }
    }

    @Published var isOCRMenuBarPinned: Bool {
        didSet {
            UserDefaults.standard.set(isOCRMenuBarPinned, forKey: Keys.isOCRMenuBarPinned)
            onOCRMenuBarSettingChanged?()
        }
    }

    @Published var launchAtLogin: Bool = false

    var onDisplaySettingsChanged: (() -> Void)?
    var onPetSettingsChanged: (() -> Void)?
    var onHotkeySettingChanged: (() -> Void)?
    var onOCRMenuBarSettingChanged: (() -> Void)?

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        } catch {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        }
    }

    func refreshLaunchAtLoginStatus() {
        launchAtLogin = (SMAppService.mainApp.status == .enabled)
    }

    init() {
        let defaults = UserDefaults.standard

        if defaults.object(forKey: Keys.hoverDelay) != nil {
            self.hoverDelay = min(1.0, max(0.0, defaults.double(forKey: Keys.hoverDelay)))
        } else {
            self.hoverDelay = 0.12
        }

        if let raw = defaults.string(forKey: Keys.displayMode), let mode = DisplayMode(rawValue: raw) {
            self.displayMode = mode
        } else {
            self.displayMode = .hover
        }

        if let raw = defaults.string(forKey: Keys.fullScreenBehavior), let behavior = FullScreenBehavior(rawValue: raw) {
            self.fullScreenBehavior = behavior
        } else {
            self.fullScreenBehavior = .hide
        }

        if let raw = defaults.string(forKey: Keys.screenFollowMode), let screenMode = ScreenFollowMode(rawValue: raw) {
            self.screenFollowMode = screenMode
        } else {
            self.screenFollowMode = .followActive
        }

        if defaults.object(forKey: Keys.isPetEnabled) != nil {
            self.isPetEnabled = defaults.bool(forKey: Keys.isPetEnabled)
        } else {
            self.isPetEnabled = true
        }

        if defaults.object(forKey: Keys.isInteractivePet) != nil {
            self.isInteractivePet = defaults.bool(forKey: Keys.isInteractivePet)
        } else {
            self.isInteractivePet = true
        }

        self.petColorHex = defaults.string(forKey: Keys.petColorHex)

        if defaults.object(forKey: Keys.isGlobalHotkeyEnabled) != nil {
            self.isGlobalHotkeyEnabled = defaults.bool(forKey: Keys.isGlobalHotkeyEnabled)
        } else {
            self.isGlobalHotkeyEnabled = true
        }

        if defaults.object(forKey: Keys.isOCRMenuBarPinned) != nil {
            self.isOCRMenuBarPinned = defaults.bool(forKey: Keys.isOCRMenuBarPinned)
        } else {
            self.isOCRMenuBarPinned = true
        }

        self.launchAtLogin = (SMAppService.mainApp.status == .enabled)
    }

    var customColorBinding: Binding<Color> {
        Binding<Color>(
            get: {
                if let hex = self.petColorHex, !hex.isEmpty {
                    return Color(hexString: hex)
                }
                return Color(red: 1.0, green: 0.67, blue: 0.32)
            },
            set: { newColor in
                self.petColorHex = newColor.toHexString()
            }
        )
    }
}

extension Color {
    init(hexString: String) {
        let cleaned = hexString.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: Double
        switch cleaned.count {
        case 6:
            r = Double((int >> 16) & 0xFF) / 255.0
            g = Double((int >> 8) & 0xFF) / 255.0
            b = Double(int & 0xFF) / 255.0
        default:
            r = 1.0
            g = 0.67
            b = 0.32
        }
        self.init(red: r, green: g, blue: b)
    }

    func toHexString() -> String {
        let nsColor = NSColor(self).usingColorSpace(.sRGB) ?? NSColor(red: 1, green: 0.67, blue: 0.32, alpha: 1)
        let r = Int(round(max(0, min(1, nsColor.redComponent)) * 255))
        let g = Int(round(max(0, min(1, nsColor.greenComponent)) * 255))
        let b = Int(round(max(0, min(1, nsColor.blueComponent)) * 255))
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    func darkened(by amount: Double = 0.20) -> Color {
        let nsColor = NSColor(self).usingColorSpace(.sRGB) ?? NSColor.gray
        return Color(
            red: max(0, Double(nsColor.redComponent) * (1.0 - amount)),
            green: max(0, Double(nsColor.greenComponent) * (1.0 - amount)),
            blue: max(0, Double(nsColor.blueComponent) * (1.0 - amount))
        )
    }

    func lightened(by amount: Double = 0.25) -> Color {
        let nsColor = NSColor(self).usingColorSpace(.sRGB) ?? NSColor.white
        return Color(
            red: min(1, Double(nsColor.redComponent) + (1.0 - Double(nsColor.redComponent)) * amount),
            green: min(1, Double(nsColor.greenComponent) + (1.0 - Double(nsColor.greenComponent)) * amount),
            blue: min(1, Double(nsColor.blueComponent) + (1.0 - Double(nsColor.blueComponent)) * amount)
        )
    }
}
