import AppKit
import Observation

/// The focus: cycles of work and rest counted with the notch's own timer (spec 030).
///
/// While the user works, what other apps say is kept and told together at the rest. macOS
/// does not let an app turn on its Focus modes, so the user can choose a Shortcut of theirs
/// that does it.
@MainActor
@Observable
final class FocusModel {

    private(set) var cycle: FocusCycle?
    /// The stretches of work finished today.
    private(set) var today: Int
    /// What arrived while working.
    private(set) var held: [NotchNotification] = []

    /// Something to say in the notch: a new stretch, or what arrived.
    @ObservationIgnored var onNotice: ((NotchNotification) -> Void)?
    /// Runs one of the user's Shortcuts. The demo and the tests only write down which.
    @ObservationIgnored var runShortcut: (String) -> Void
    @ObservationIgnored private let timer: TimerModel
    @ObservationIgnored private let isDemo: Bool
    @ObservationIgnored private var day: FocusDay { didSet { today = day.count } }

    init(timer: TimerModel, demo: Bool = false) {
        self.timer = timer
        isDemo = demo
        let stored = FocusDay(stored: demo ? nil : AppSettings.shared.focusToday)
        day = stored
        today = stored.count
        runShortcut = demo ? { _ in } : { MacShortcuts.run($0) }
        timer.onReset = { [weak self] in self?.end(stopping: false) }
    }

    var isActive: Bool { cycle != nil }
    var isWorking: Bool { cycle?.phase == .work }

    // MARK: - Control

    func start() {
        refreshDay()
        held = []
        let cycle = FocusCycle(plan: AppSettings.shared.focusPlan)
        self.cycle = cycle
        begin(cycle)
        Log.line("focus: started")
    }

    /// On to the next stretch, without waiting for the time. Work cut short is not counted.
    func skip() { advance() }

    func stop() { end(stopping: true) }

    /// The countdown reached zero. Returns whether it was the focus's.
    func timerFinished() -> Bool {
        guard let cycle else { return false }
        if cycle.phase == .work {
            refreshDay()
            day.count += 1
            if !isDemo { AppSettings.shared.focusToday = day.stored }
        }
        advance()
        return true
    }

    private func advance() {
        guard var next = cycle else { return }
        let wasWorking = next.phase == .work
        guard let phase = next.next() else {
            onNotice?(notice(tr("Ciclo terminado"), tr("Hoy llevas \(today)"), "checkmark.circle.fill", "green"))
            end(stopping: true)
            return
        }
        cycle = next
        begin(next)
        let body = phase == .work
            ? tr("Ronda \(next.round) de \(next.plan.rounds) · \(next.minutes) min") : tr("\(next.minutes) min")
        onNotice?(notice(phase.title, body, phase.symbol, phase.isRest ? "green" : nil))
        if wasWorking { tellHeld() }
    }

    private func begin(_ cycle: FocusCycle) {
        timer.start(minutes: cycle.minutes)
        let settings = AppSettings.shared
        run(cycle.phase == .work ? settings.focusShortcutWork : settings.focusShortcutRest)
    }

    private func end(stopping: Bool) {
        guard let last = cycle else { return }
        cycle = nil
        if stopping { timer.reset() }
        // What the first Shortcut turned on is turned off.
        if last.phase == .work { run(AppSettings.shared.focusShortcutRest) }
        tellHeld()
        Log.line("focus: ended")
    }

    private func run(_ shortcut: String) {
        if !shortcut.isEmpty { runShortcut(shortcut) }
    }

    /// Past midnight the count starts again.
    func refreshDay() { day = FocusDay(stored: day.stored) }

    // MARK: - What arrives meanwhile

    /// Keeps a notification of another app while the user works. Returns whether it did.
    func holds(_ notification: NotchNotification) -> Bool {
        guard isWorking, AppSettings.shared.focusQuiet else { return false }
        held.append(notification)
        return true
    }

    /// Whether something the Mac says can wait for ever: all but a battery running out.
    func silences(_ event: NotchNotification) -> Bool {
        isWorking && AppSettings.shared.focusQuiet && event.kind != "battery"
    }

    private func tellHeld() {
        guard !held.isEmpty else { return }
        let list = held
        held = []
        onNotice?(Self.summary(of: list))
    }

    /// «3 avisos guardados», «Mensajes (2), Mail».
    nonisolated static func summary(of list: [NotchNotification]) -> NotchNotification {
        var order: [String] = [], counts: [String: Int] = [:]
        for item in list {
            if counts[item.appName] == nil { order.append(item.appName) }
            counts[item.appName, default: 0] += 1
        }
        let apps = order.map { name in counts[name] == 1 ? name : "\(name) (\(counts[name] ?? 0))" }
        return NotchNotification(
            id: Int64(Date().timeIntervalSince1970 * 1000), bundleID: "com.mycss.lyrics",
            title: list.count == 1 ? tr("1 aviso guardado") : tr("\(list.count) avisos guardados"),
            subtitle: "", body: apps.joined(separator: ", "), date: Date(),
            symbolName: "tray.full.fill", accessory: "\(list.count)", tint: "blue", kind: "focusHeld"
        )
    }

    private func notice(_ title: String, _ body: String, _ symbol: String, _ tint: String?) -> NotchNotification {
        NotchNotification(
            id: Int64(Date().timeIntervalSince1970 * 1000), bundleID: "com.mycss.lyrics",
            title: title, subtitle: "", body: body, date: Date(), symbolName: symbol, tint: tint, kind: "focus"
        )
    }
}
