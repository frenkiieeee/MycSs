import Foundation

/// The parts of the notch's look that the island (a screen without a notch) can have its
/// own values for (spec 024). Everything else is the same on both.
enum NotchSection: String, CaseIterable {
    case look, content, motion

    var title: String {
        switch self {
        case .look: return tr("Aspecto")
        case .content: return tr("Contenido")
        case .motion: return tr("Movimiento")
        }
    }

    /// Whether the island has its own values for this part.
    var flag: String {
        switch self {
        case .look: return SettingKey.islandOwnLook
        case .content: return SettingKey.islandOwnContent
        case .motion: return SettingKey.islandOwnMotion
        }
    }

    var keys: [String] {
        switch self {
        case .look:
            return [
                SettingKey.notchSurface, SettingKey.notchGlass, SettingKey.notchCorner, SettingKey.notchAccent,
                SettingKey.notchColor, SettingKey.notchAccentColor, SettingKey.notchGradient,
                SettingKey.notchGradientColor, SettingKey.notchBorder, SettingKey.notchGlow,
                SettingKey.notchTexture, SettingKey.notchShadow,
            ]
        case .content:
            return [
                SettingKey.notchCoverShape, SettingKey.notchVisualizerStyle, SettingKey.notchMusicEntrance,
                SettingKey.notchLeadingContent, SettingKey.notchTrailingContent, SettingKey.notchTextSize,
            ]
        case .motion:
            return [
                SettingKey.notchMotion, SettingKey.notchOpenStyle, SettingKey.notchPeekStyle,
                SettingKey.notchPeekWidth, SettingKey.notchPeekDuration, SettingKey.notchPeekSeconds,
            ]
        }
    }

    /// Where the island's own value of a setting is kept.
    static func islandKey(_ key: String) -> String { "island." + key }

    static func of(_ key: String) -> NotchSection? { allCases.first { $0.keys.contains(key) } }
}
