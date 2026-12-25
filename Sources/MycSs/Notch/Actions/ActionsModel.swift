import AppKit
import Observation

/// The shortcuts page of the notch: what is in it and what pressing each one does (spec 030).
@MainActor
@Observable
final class ActionsModel {

    /// The last one pressed, for the tests.
    private(set) var lastRun: QuickAction?
    @ObservationIgnored private let isDemo: Bool

    init(demo: Bool = false) { isDemo = demo }

    /// What is on offer: a system action this macOS does not have is left out.
    var actions: [QuickAction] {
        AppSettings.shared.notchActions.filter { $0.systemAction?.isAvailable ?? true }
    }

    /// Runs it, and says whether the notch should step out of the way. The ones that are
    /// switched on and off leave it open, to see them change.
    @discardableResult
    func run(_ action: QuickAction) -> Bool {
        lastRun = action
        Log.line("actions: \(action.kind.rawValue)")
        // The demo and the tests press the buttons without anything happening on the Mac.
        let leaves = action.systemAction != .keepAwake && action.systemAction != .darkMode
        guard !isDemo else { return leaves }
        switch action.kind {
        case .app, .file:
            NSWorkspace.shared.open(URL(fileURLWithPath: action.value))
        case .link:
            if let link = QuickAction.link(from: action.value), let url = URL(string: link) { NSWorkspace.shared.open(url) }
        case .shortcut:
            MacShortcuts.run(action.value)
        case .system:
            switch action.systemAction {
            case .screenshot:
                // The system's own tool, so MycSs needs no permission to record the screen.
                NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app"))
            case .darkMode: Appearance.setDark(!Appearance.isDark)
            case .lock: ScreenLock.lock()
            case .keepAwake: KeepAwake.shared.toggle()
            case nil: break
            }
        }
        return leaves
    }
}
