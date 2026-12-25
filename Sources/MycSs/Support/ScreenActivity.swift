import AppKit
import Observation

/// Whether anybody can see what the app draws, and whether the Mac is saving power (spec 027).
///
/// With every display asleep, or another user's session in front, the visual clock, the
/// readings of the players and the timers stop; they start again when a display wakes.
/// The notifications of the system are the signal, and `check()` (called now and then by
/// the app's loop) reads the real state, so a notification that never came cannot leave
/// the app stopped.
@MainActor
@Observable
final class ScreenActivity {

    static let shared = ScreenActivity()

    /// Some display is on and this session is the one in front.
    private(set) var isAwake = true
    /// The Low Power Mode of macOS: slower animations, no glows and no blurs.
    private(set) var savesPower = DemoFlags.lowPower || ProcessInfo.processInfo.isLowPowerModeEnabled

    /// Called when `isAwake` changes.
    @ObservationIgnored private var listeners: [(Bool) -> Void] = []
    /// Called when the Mac or the displays wake up, or the displays change.
    @ObservationIgnored private var refreshers: [(String) -> Void] = []

    @ObservationIgnored private var displaysAsleep = false
    @ObservationIgnored private var sessionInFront = true
    @ObservationIgnored private var started = false

    func onChange(_ listener: @escaping (Bool) -> Void) { listeners.append(listener) }
    func onDisplaysReturned(_ refresher: @escaping (String) -> Void) { refreshers.append(refresher) }

    func start() {
        guard !started else { return }
        started = true
        let workspace = NSWorkspace.shared.notificationCenter
        func observe(_ name: Notification.Name, _ body: @escaping @MainActor () -> Void) {
            workspace.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated(body)
            }
        }
        observe(NSWorkspace.screensDidSleepNotification) { [weak self] in self?.set(displaysAsleep: true) }
        observe(NSWorkspace.screensDidWakeNotification) { [weak self] in
            self?.set(displaysAsleep: false)
            self?.displaysReturned("the displays woke up")
        }
        observe(NSWorkspace.didWakeNotification) { [weak self] in
            self?.check()
            self?.displaysReturned("the Mac woke up")
        }
        observe(NSWorkspace.sessionDidResignActiveNotification) { [weak self] in self?.set(sessionInFront: false) }
        observe(NSWorkspace.sessionDidBecomeActiveNotification) { [weak self] in self?.set(sessionInFront: true) }

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.displaysReturned("the displays changed") }
        }
        NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.readPowerState() }
        }
    }

    /// Reads the real state, in case a notification was missed.
    func check() {
        displaysAsleep = Self.allDisplaysAsleep()
        if !sessionInFront { sessionInFront = Self.sessionIsOnConsole() }
        publish()
    }

    private func set(displaysAsleep: Bool? = nil, sessionInFront: Bool? = nil) {
        if let displaysAsleep { self.displaysAsleep = displaysAsleep }
        if let sessionInFront { self.sessionInFront = sessionInFront }
        publish()
    }

    private func publish() {
        let awake = !displaysAsleep && sessionInFront
        guard awake != isAwake else { return }
        isAwake = awake
        Log.line("screens: \(awake ? "on, working again" : "off, everything stops")")
        for listener in listeners { listener(awake) }
    }

    private func readPowerState() {
        let saves = DemoFlags.lowPower || ProcessInfo.processInfo.isLowPowerModeEnabled
        guard saves != savesPower else { return }
        savesPower = saves
        Log.line("power: Low Power Mode \(saves ? "on: fewer frames, no glows" : "off")")
    }

    /// Several of these arrive together (waking, and then every display saying it is
    /// there), and the frames settle a moment later: one call, half a second after the last.
    @ObservationIgnored private var returnTask: Task<Void, Never>?

    private func displaysReturned(_ why: String) {
        returnTask?.cancel()
        returnTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled, let self else { return }
            for refresher in self.refreshers { refresher(why) }
        }
    }

    // MARK: - Frames

    /// The time between two frames of a background, in seconds.
    var backgroundFrame: TimeInterval { savesPower ? 1.0 / 10.0 : 1.0 / 15.0 }

    /// The frames a second a repeating animation of a layer asks for (spec 027). Without a
    /// limit it asks for the display's own rate, 120 on some, for a picture of 20 points.
    func frameRate(small: Bool) -> CAFrameRateRange {
        let wanted: Float = savesPower ? 15 : small ? 30 : 60
        return CAFrameRateRange(minimum: min(wanted, 10), maximum: wanted, preferred: wanted)
    }

    // MARK: - The real state

    private static func allDisplaysAsleep() -> Bool {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &count) == .success, count > 0 else { return false }
        return ids.prefix(Int(count)).allSatisfy { CGDisplayIsAsleep($0) != 0 }
    }

    private static func sessionIsOnConsole() -> Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?["kCGSSessionOnConsoleKey"] as? Bool ?? true
    }
}
