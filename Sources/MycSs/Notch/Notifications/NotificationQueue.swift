import Foundation

/// The order in which the notch shows what arrives (spec 022). Pure: the time is always
/// given, so bursts can be tried without waiting.
///
/// Notifications of other apps are grouped by app. What the Mac itself says goes in its
/// own lane: it jumps ahead of the apps, and one of the same kind replaces the previous
/// one (the charger in and out is not two things to read).
struct NotificationQueue {

    struct Group: Equatable {
        var latest: NotchNotification
        var count: Int
        var duration: TimeInterval
        var isEvent: Bool { latest.symbolName != nil }

        /// What makes two arrivals the same thing on screen.
        var key: String {
            isEvent ? "event:" + (latest.kind ?? latest.symbolName ?? "") : "app:" + latest.bundleID
        }
    }

    /// How long one is shown when others are waiting behind it.
    static let minimum: TimeInterval = 1.8
    /// From this many of one app, they are summed up instead of read one by one.
    static let summarizeFrom = 4

    private(set) var shown: Group?
    private(set) var waiting: [Group] = []
    private var shownAt = Date.distantPast
    /// When the shown one leaves if nothing else arrives.
    private var until = Date.distantPast
    private var pausedAt: Date?

    /// Notifications (not groups) waiting behind the shown one.
    var waitingCount: Int { waiting.reduce(0) { $0 + $1.count } }
    var isPaused: Bool { pausedAt != nil }

    mutating func add(_ notification: NotchNotification, for duration: TimeInterval, now: Date) {
        let fresh = Group(latest: notification, count: 1, duration: duration)

        if var current = shown, current.key == fresh.key {
            if !current.isEvent, current.latest.id != notification.id { current.count += 1 }
            current.latest = notification
            current.duration = duration
            shown = current
            until = now.addingTimeInterval(duration)
            if pausedAt != nil { pausedAt = now }
            return
        }
        if let index = waiting.firstIndex(where: { $0.key == fresh.key }) {
            if !fresh.isEvent, waiting[index].latest.id != notification.id { waiting[index].count += 1 }
            waiting[index].latest = notification
            waiting[index].duration = duration
            return
        }
        guard shown != nil else {
            show(fresh, now: now)
            return
        }
        if fresh.isEvent {
            // Ahead of the apps, behind the other events: it is about right now.
            let index = waiting.firstIndex { !$0.isEvent } ?? waiting.count
            waiting.insert(fresh, at: index)
        } else {
            waiting.append(fresh)
        }
    }

    /// When the shown one has to leave.
    var deadline: Date? {
        guard shown != nil, pausedAt == nil else { return nil }
        guard !waiting.isEmpty else { return until }
        return min(until, shownAt.addingTimeInterval(Self.minimum))
    }

    /// Moves on if the time of the shown one is over. True when something changed.
    @discardableResult
    mutating func advance(now: Date) -> Bool {
        guard let deadline, now >= deadline else { return false }
        next(now: now)
        return true
    }

    /// The shown one was dealt with: the next comes at once.
    mutating func dismiss(now: Date) {
        pausedAt = nil
        next(now: now)
    }

    mutating func clear() {
        shown = nil
        waiting = []
        pausedAt = nil
    }

    /// The pointer resting on it stops the queue; on leaving it gets its time back.
    mutating func pause(_ paused: Bool, now: Date) {
        if paused {
            if pausedAt == nil, shown != nil { pausedAt = now }
        } else if let since = pausedAt {
            let held = now.timeIntervalSince(since)
            shownAt.addTimeInterval(held)
            until = max(until.addingTimeInterval(held), now.addingTimeInterval(1))
            pausedAt = nil
        }
    }

    private mutating func next(now: Date) {
        if waiting.isEmpty {
            shown = nil
        } else {
            show(waiting.removeFirst(), now: now)
        }
    }

    private mutating func show(_ group: Group, now: Date) {
        shown = group
        shownAt = now
        until = now.addingTimeInterval(group.duration)
    }
}
