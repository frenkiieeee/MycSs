import AppKit

/// Which apps are open, without asking the system every time (spec 027).
///
/// A player that is closed is not asked anything: an Apple Event to find out that it is
/// closed costs as much as a real reading. The list is kept with the launches and exits
/// the system announces, and read again now and then in case one was missed.
final class RunningApps: @unchecked Sendable {

    static let shared = RunningApps()

    private let lock = NSLock()
    private var open: Set<String>
    private var readAt = Date()
    /// Called on the main thread with the bundle that opened or closed.
    private var listener: ((String) -> Void)?

    private init() {
        open = Self.read()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard let self else { return }
                self.refresh()
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                let listener = self.lock.withLock { self.listener }
                if let id = app?.bundleIdentifier { listener?(id) }
            }
        }
    }

    func onChange(_ listener: @escaping (String) -> Void) {
        lock.withLock { self.listener = listener }
    }

    func contains(_ bundleID: String) -> Bool {
        if lock.withLock({ Date().timeIntervalSince(readAt) > 20 }) { refresh() }
        return lock.withLock { open.contains(bundleID) }
    }

    private func refresh() {
        let now = Self.read()
        lock.withLock {
            open = now
            readAt = Date()
        }
    }

    private static func read() -> Set<String> {
        Set(NSWorkspace.shared.runningApplications.filter { !$0.isTerminated }.compactMap(\.bundleIdentifier))
    }
}
