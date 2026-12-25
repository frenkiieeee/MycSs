import Foundation

/// How often the app's own loop runs (spec 027).
///
/// It used to run a dozen times a second all day. Now it only does when something on
/// screen needs it; the rest of the time it runs twice a second as a safety net, and what
/// matters wakes it at once: a lock, a new song, a press of the mouse, a changed setting.
enum Beat: Equatable {
    /// The overlay follows the lock screen, the notch is open, the pointer is on it, or a
    /// button is down (files may be on their way to the shelf).
    case fast
    case calm
    /// No display is on: only to notice that one woke up without saying so.
    case asleep

    struct State {
        var isAwake = true
        var isLocked = false
        var closesOnInput = false
        var notchNeedsIt = false
        var buttonDown = false
    }

    init(_ state: State) {
        if !state.isAwake {
            self = .asleep
        } else if state.isLocked || state.closesOnInput || state.notchNeedsIt || state.buttonDown {
            self = .fast
        } else {
            self = .calm
        }
    }

    var interval: TimeInterval {
        switch self {
        case .fast: return 0.08
        case .calm: return 0.5
        case .asleep: return 5
        }
    }

    var tolerance: TimeInterval {
        switch self {
        case .fast: return 0.02
        case .calm: return 0.2
        case .asleep: return 2
        }
    }
}
