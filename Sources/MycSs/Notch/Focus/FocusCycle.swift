import Foundation

/// The lengths of the focus, in minutes, and the rounds before the long rest (spec 030).
struct FocusPlan: Equatable {
    var work = 25
    var rest = 5
    var longRest = 15
    var rounds = 4
}

/// Where a focus cycle is: work, rest, work… and after the last round a long rest, which ends it.
struct FocusCycle: Equatable {

    enum Phase: Equatable {
        case work, rest, longRest

        var isRest: Bool { self != .work }

        var title: String {
            switch self {
            case .work: return tr("Enfoque")
            case .rest: return tr("Descanso")
            case .longRest: return tr("Descanso largo")
            }
        }

        var symbol: String { isRest ? "cup.and.saucer.fill" : "target" }
    }

    let plan: FocusPlan
    private(set) var phase: Phase = .work
    private(set) var round = 1

    init(plan: FocusPlan) { self.plan = plan }

    var minutes: Int {
        switch phase {
        case .work: return plan.work
        case .rest: return plan.rest
        case .longRest: return plan.longRest
        }
    }

    /// Goes to the next stretch. `nil` when the cycle is over.
    mutating func next() -> Phase? {
        switch phase {
        case .work:
            phase = round >= plan.rounds ? .longRest : .rest
        case .rest:
            round += 1
            phase = .work
        case .longRest:
            return nil
        }
        return phase
    }
}

/// How many stretches of work were finished today. Only today's are kept.
struct FocusDay: Equatable {
    var day: String
    var count: Int

    init(stored: String?, now: Date = Date(), calendar: Calendar = .current) {
        day = Self.name(now, calendar)
        let parts = (stored ?? "").split(separator: ":")
        count = parts.count == 2 && parts[0] == day ? Int(parts[1]) ?? 0 : 0
    }

    var stored: String { "\(day):\(count)" }

    private static func name(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
