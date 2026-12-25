import AppKit

/// Whether the notch shows on a display (spec 029).
enum NotchPresence: Equatable {
    case shown
    /// Nothing at rest: it opens when pointed at, and what happens (the volume, a
    /// notification) still shows for its moment.
    case quiet
    /// No notch at all.
    case hidden

    init(isFullScreen: Bool, isExcludedAppInFront: Bool, rule: AppSettings.NotchFullScreen) {
        if isExcludedAppInFront {
            self = .hidden
        } else if isFullScreen {
            switch rule {
            case .visible: self = .shown
            case .onHover: self = .quiet
            case .hidden: self = .hidden
            }
        } else {
            self = .shown
        }
    }
}

/// Says when another app comes to the front or another desktop shows, which is when an app
/// can have started or stopped filling a display. Nothing is asked in between.
@MainActor
final class FrontWatcher {

    var onChange: (() -> Void)?
    private var observers: [NSObjectProtocol] = []

    func start() {
        guard observers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.onChange?()
                    // The desktops may still be sliding: looked at once more when they are done.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self?.onChange?() }
                }
            })
        }
    }

    func stop() {
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        observers = []
    }
}
