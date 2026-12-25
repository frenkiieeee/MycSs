import AppKit
import SwiftUI

/// The layers of the notch's look (spec 024): colour, gradient, border, glow, texture,
/// shadow, what goes on each side and the size of the text. All of them have the island's
/// own values when asked (`NotchSection`).
extension AppSettings {

    enum NotchGradient: String, CaseIterable {
        case none, album, duo

        var title: String {
            switch self {
            case .none: return tr("Ninguno")
            case .album: return tr("Del álbum")
            case .duo: return tr("Dos colores")
            }
        }
    }

    enum NotchBorder: String, CaseIterable {
        case none, thin, thick, neon

        var title: String {
            switch self {
            case .none: return tr("Ninguno")
            case .thin: return tr("Fino")
            case .thick: return tr("Grueso, del color de acento")
            case .neon: return tr("Neón")
            }
        }
    }

    enum NotchTexture: String, CaseIterable {
        case none, grain, lines

        var title: String {
            switch self {
            case .none: return tr("Ninguna")
            case .grain: return tr("Grano")
            case .lines: return tr("Líneas")
            }
        }
    }

    enum NotchShadow: String, CaseIterable {
        case auto, none, strong

        var title: String {
            switch self {
            case .auto: return tr("La de siempre")
            case .none: return tr("Ninguna")
            case .strong: return tr("Marcada")
            }
        }
    }

    /// What goes on a side of the closed notch while music plays.
    enum NotchSideContent: String, CaseIterable {
        case cover, visualizer, remaining, title, clock, battery, nothing

        var title: String {
            switch self {
            case .cover: return tr("Portada")
            case .visualizer: return tr("Visualizador")
            case .remaining: return tr("Tiempo que falta")
            case .title: return tr("Título")
            case .clock: return tr("Hora")
            case .battery: return tr("Batería")
            case .nothing: return tr("Nada")
            }
        }
    }

    private func choice<Value: RawRepresentable>(_ key: String, _ fallback: Value) -> Value where Value.RawValue == String {
        Value(rawValue: defaults.string(forKey: key) ?? "") ?? fallback
    }

    /// The colour of the grown notch, as "RRGGBB". Black is the notch of always.
    var notchColor: String {
        get { defaults.string(forKey: SettingKey.notchColor) ?? "000000" }
        set { defaults.set(newValue, forKey: SettingKey.notchColor) }
    }

    /// The accent, when the user picks their own.
    var notchAccentColor: String {
        get { defaults.string(forKey: SettingKey.notchAccentColor) ?? "FFD43B" }
        set { defaults.set(newValue, forKey: SettingKey.notchAccentColor) }
    }

    var notchGradient: NotchGradient {
        get { choice(SettingKey.notchGradient, .none) }
        set { defaults.set(newValue.rawValue, forKey: SettingKey.notchGradient) }
    }

    /// The second colour of the two colour gradient.
    var notchGradientColor: String {
        get { defaults.string(forKey: SettingKey.notchGradientColor) ?? "5B2A86" }
        set { defaults.set(newValue, forKey: SettingKey.notchGradientColor) }
    }

    var notchBorder: NotchBorder {
        get { choice(SettingKey.notchBorder, .none) }
        set { defaults.set(newValue.rawValue, forKey: SettingKey.notchBorder) }
    }

    /// A glow of the accent colour around the notch while music plays.
    var notchGlow: Bool {
        get { defaults.object(forKey: SettingKey.notchGlow) as? Bool ?? false }
        set { defaults.set(newValue, forKey: SettingKey.notchGlow) }
    }

    var notchTexture: NotchTexture {
        get { choice(SettingKey.notchTexture, .none) }
        set { defaults.set(newValue.rawValue, forKey: SettingKey.notchTexture) }
    }

    var notchShadow: NotchShadow {
        get { choice(SettingKey.notchShadow, .auto) }
        set { defaults.set(newValue.rawValue, forKey: SettingKey.notchShadow) }
    }

    var notchLeadingContent: NotchSideContent {
        get { choice(SettingKey.notchLeadingContent, .cover) }
        set { defaults.set(newValue.rawValue, forKey: SettingKey.notchLeadingContent) }
    }

    var notchTrailingContent: NotchSideContent {
        get { choice(SettingKey.notchTrailingContent, .visualizer) }
        set { defaults.set(newValue.rawValue, forKey: SettingKey.notchTrailingContent) }
    }

    /// How big the text of the closed notch is, as a multiple.
    var notchTextSize: Double {
        get { min(max(defaults.object(forKey: SettingKey.notchTextSize) as? Double ?? 1, 0.9), 1.2) }
        set { defaults.set(newValue, forKey: SettingKey.notchTextSize) }
    }

    // MARK: - The island's own values

    func islandHasOwn(_ section: NotchSection) -> Bool {
        UserDefaults.standard.bool(forKey: section.flag)
    }

    /// Turning it on copies what there is now, so nothing changes until the user changes
    /// it; turning it off goes back to following the notch.
    func setIslandOwn(_ section: NotchSection, _ own: Bool) {
        let store = UserDefaults.standard
        for key in section.keys {
            let islandKey = NotchSection.islandKey(key)
            if own, let value = store.object(forKey: key) {
                store.set(value, forKey: islandKey)
            } else {
                store.removeObject(forKey: islandKey)
            }
        }
        store.set(own, forKey: section.flag)
    }
}

/// Colours kept as "RRGGBB".
extension Color {
    init(hexString: String) {
        let value = UInt32(hexString, radix: 16) ?? 0
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255)
    }

    var hexString: String {
        let color = NSColor(self).usingColorSpace(.sRGB) ?? .black
        let parts = [color.redComponent, color.greenComponent, color.blueComponent]
        return parts.map { String(format: "%02X", Int((min(max($0, 0), 1) * 255).rounded())) }.joined()
    }

    /// Dark enough for white text on it: the background never goes past this brightness.
    static func notchBackground(_ hexString: String) -> Color {
        let base = NSColor(Color(hexString: hexString)).usingColorSpace(.sRGB) ?? .black
        return Color(nsColor: NSColor(
            hue: base.hueComponent, saturation: base.saturationComponent,
            brightness: min(base.brightnessComponent, 0.42), alpha: 1))
    }
}
