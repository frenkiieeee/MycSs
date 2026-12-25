import Foundation

/// When the notch steps aside, what the fingers do on it (spec 029), its shortcuts page and
/// the focus cycles (spec 030). None of these is part of a style.
extension AppSettings {

    // MARK: - Full screen and apps

    /// What the notch does on a display that an app fills.
    enum NotchFullScreen: String, CaseIterable {
        case visible
        /// Nothing at rest; it opens when pointed at, and still tells what happens.
        case onHover
        case hidden

        var title: String {
            switch self {
            case .visible: return tr("Visible")
            case .onHover: return tr("Solo al señalar")
            case .hidden: return tr("Oculto")
            }
        }
    }

    var notchFullScreen: NotchFullScreen {
        get { NotchFullScreen(rawValue: defaults.string(forKey: SettingKey.notchFullScreen) ?? "") ?? .onHover }
        set { defaults.set(newValue.rawValue, forKey: SettingKey.notchFullScreen) }
    }

    /// The bundle identifiers of the apps that send the notch away while they are in front.
    var notchExcludedApps: [String] {
        get { defaults.object(forKey: SettingKey.notchExcludedApps) as? [String] ?? [] }
        set { defaults.set(newValue, forKey: SettingKey.notchExcludedApps) }
    }

    // MARK: - Gestures

    /// Two fingers to the sides.
    enum NotchSwipeSides: String, CaseIterable {
        case song, player, nothing

        var title: String {
            switch self {
            case .song: return tr("Cambiar de canción")
            case .player: return tr("Cambiar de reproductor")
            case .nothing: return tr("Nada")
            }
        }
    }

    /// Two fingers up and down.
    enum NotchSwipeUpDown: String, CaseIterable {
        case volume, brightness, nothing

        var title: String {
            switch self {
            case .volume: return tr("Volumen")
            case .brightness: return tr("Brillo")
            case .nothing: return tr("Nada")
            }
        }
    }

    var notchSwipeSides: NotchSwipeSides {
        get { NotchSwipeSides(rawValue: defaults.string(forKey: SettingKey.notchSwipeSides) ?? "") ?? .song }
        set { defaults.set(newValue.rawValue, forKey: SettingKey.notchSwipeSides) }
    }

    var notchSwipeUpDown: NotchSwipeUpDown {
        get { NotchSwipeUpDown(rawValue: defaults.string(forKey: SettingKey.notchSwipeUpDown) ?? "") ?? .volume }
        set { defaults.set(newValue.rawValue, forKey: SettingKey.notchSwipeUpDown) }
    }

    // MARK: - The shortcuts page

    var notchActionsTab: Bool {
        get { defaults.object(forKey: SettingKey.notchActionsTab) as? Bool ?? true }
        set { defaults.set(newValue, forKey: SettingKey.notchActionsTab) }
    }

    /// In the order the user put them.
    var notchActions: [QuickAction] {
        get { QuickAction.decode(defaults.object(forKey: SettingKey.notchActions) as? Data) ?? QuickAction.standard }
        set { defaults.set(try? JSONEncoder().encode(Array(newValue.prefix(QuickAction.limit))), forKey: SettingKey.notchActions) }
    }

    // MARK: - Focus

    var focusPlan: FocusPlan {
        get {
            func value(_ key: String, _ usual: Int, _ range: ClosedRange<Int>) -> Int {
                min(max(defaults.object(forKey: key) as? Int ?? usual, range.lowerBound), range.upperBound)
            }
            let usual = FocusPlan()
            return FocusPlan(
                work: value(SettingKey.focusWork, usual.work, 1...180), rest: value(SettingKey.focusRest, usual.rest, 1...60),
                longRest: value(SettingKey.focusLongRest, usual.longRest, 1...120), rounds: value(SettingKey.focusRounds, usual.rounds, 1...12)
            )
        }
        set {
            defaults.set(newValue.work, forKey: SettingKey.focusWork)
            defaults.set(newValue.rest, forKey: SettingKey.focusRest)
            defaults.set(newValue.longRest, forKey: SettingKey.focusLongRest)
            defaults.set(newValue.rounds, forKey: SettingKey.focusRounds)
        }
    }

    /// Whether what arrives waits for the rest.
    var focusQuiet: Bool {
        get { defaults.object(forKey: SettingKey.focusQuiet) as? Bool ?? true }
        set { defaults.set(newValue, forKey: SettingKey.focusQuiet) }
    }

    /// The Shortcuts to run when the work starts and when it stops. Empty for none.
    var focusShortcutWork: String {
        get { defaults.string(forKey: SettingKey.focusShortcutWork) ?? "" }
        set { defaults.set(newValue, forKey: SettingKey.focusShortcutWork) }
    }
    var focusShortcutRest: String {
        get { defaults.string(forKey: SettingKey.focusShortcutRest) ?? "" }
        set { defaults.set(newValue, forKey: SettingKey.focusShortcutRest) }
    }

    /// The stretches finished today (`FocusDay`).
    var focusToday: String? {
        get { defaults.string(forKey: SettingKey.focusToday) }
        set { defaults.set(newValue, forKey: SettingKey.focusToday) }
    }
}
