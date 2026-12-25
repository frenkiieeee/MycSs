import Foundation

/// An event being written or edited (spec 025). Pure, so its rules can be tried.
struct EventDraft: Equatable {

    enum Repetition: String, CaseIterable {
        case none, daily, weekly, biweekly, monthly, yearly

        var title: String {
            switch self {
            case .none: return tr("No se repite")
            case .daily: return tr("Cada día")
            case .weekly: return tr("Cada semana")
            case .biweekly: return tr("Cada dos semanas")
            case .monthly: return tr("Cada mes")
            case .yearly: return tr("Cada año")
            }
        }
    }

    enum Alert: Int, CaseIterable {
        case none = -1, atTime = 0, fiveMinutes = 5, quarter = 15, halfHour = 30, hour = 60, day = 1440

        var title: String {
            switch self {
            case .none: return tr("Sin aviso")
            case .atTime: return tr("A la hora")
            case .fiveMinutes: return tr("5 min antes")
            case .quarter: return tr("15 min antes")
            case .halfHour: return tr("30 min antes")
            case .hour: return tr("1 h antes")
            case .day: return tr("1 día antes")
            }
        }
    }

    var title = ""
    var calendarID = ""
    var allDay = false
    private(set) var start: Date
    private(set) var end: Date
    var location = ""
    var repetition = Repetition.none
    var alert = Alert.none
    var link = ""
    var notes = ""

    init(start: Date, end: Date? = nil) {
        self.start = start
        self.end = max(end ?? start.addingTimeInterval(3600), start)
    }

    /// The end keeps its distance from the start.
    mutating func move(to newStart: Date) {
        let length = end.timeIntervalSince(start)
        start = newStart
        end = newStart.addingTimeInterval(length)
    }

    /// The end can never be before the start.
    mutating func setEnd(_ newEnd: Date) {
        end = max(newEnd, start)
    }

    /// The day changes, the hours stay (also across a change of the clock).
    mutating func move(toDay day: Date, calendar: Calendar = .current) {
        let time = calendar.dateComponents([.hour, .minute], from: start)
        let moved = calendar.date(bySettingHour: time.hour ?? 9, minute: time.minute ?? 0, second: 0, of: day) ?? day
        move(to: moved)
    }

    /// The events that share time with this one. All day events do not clash.
    func clashes(with events: [AgendaEvent], ignoring id: String? = nil) -> [AgendaEvent] {
        guard !allDay else { return [] }
        return events.filter { !$0.isAllDay && $0.id != id && $0.start < end && $0.end > start }
    }
}

/// The days of a month as a grid that starts on the first day of the week, with the days
/// of the neighbouring months filling the first and last rows.
enum MonthGrid {
    static func days(of month: Date, calendar: Calendar = .current) -> [Date] {
        guard let interval = calendar.dateInterval(of: .month, for: month) else { return [] }
        let first = interval.start
        let lead = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        let count = calendar.range(of: .day, in: .month, for: month)?.count ?? 30
        let cells = Int((Double(lead + count) / 7).rounded(.up)) * 7
        return (0..<cells).compactMap { calendar.date(byAdding: .day, value: $0 - lead, to: first) }
    }
}

/// Reads a day and an hour out of what is typed ("Comida con Marta mañana 14:00"), in
/// Spanish and English. What it does not understand stays in the title.
enum QuickTextParser {

    struct Result: Equatable {
        var title: String
        var day: Date?
        var hour: Int?
        var minute: Int = 0
    }

    private static let weekdays: [String: Int] = [
        "domingo": 1, "lunes": 2, "martes": 3, "miércoles": 4, "miercoles": 4, "jueves": 5, "viernes": 6,
        "sábado": 7, "sabado": 7, "sunday": 1, "monday": 2, "tuesday": 3, "wednesday": 4, "thursday": 5,
        "friday": 6, "saturday": 7,
    ]

    private static let months = [
        "enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre",
        "octubre", "noviembre", "diciembre",
    ]

    private static let englishMonths = [
        "january", "february", "march", "april", "may", "june", "july", "august", "september",
        "october", "november", "december",
    ]

    static func parse(_ text: String, now: Date = Date(), calendar: Calendar = .current) -> Result {
        var rest = " " + text + " "
        var result = Result(title: "")
        let today = calendar.startOfDay(for: now)

        /// That day of the month, this year or, if it has passed, the next.
        func dayOf(_ number: Int, month: Int) -> Date? {
            var parts = calendar.dateComponents([.year], from: today)
            parts.month = month
            parts.day = number
            guard let day = calendar.date(from: parts) else { return nil }
            return day < today ? calendar.date(byAdding: .year, value: 1, to: day) : day
        }

        /// Takes the first match of a pattern out of the text and gives its groups.
        func take(_ pattern: String) -> [String]? {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
            let range = NSRange(rest.startIndex..., in: rest)
            guard let match = regex.firstMatch(in: rest, range: range), let whole = Range(match.range, in: rest) else { return nil }
            let groups = (0..<match.numberOfRanges).map { index in
                Range(match.range(at: index), in: rest).map { String(rest[$0]) } ?? ""
            }
            rest.replaceSubrange(whole, with: " ")
            return groups
        }

        // The hour first, so "mañana a las 9" is not read as two days.
        if let g = take(#"(?<=\s)(?:a las|a la|at)\s+(\d{1,2})(?:[:.h](\d{2}))?\s*(am|pm)?(?=\s)"#)
            ?? take(#"(?<=\s)()(\d{1,2}):(\d{2})\s*(am|pm)?(?=\s)"#).map({ [$0[0], $0[2], $0[3], $0[4]] })
            ?? take(#"(?<=\s)(\d{1,2})()\s*(am|pm)(?=\s)"#) {
            var hour = Int(g[1]) ?? 0
            let half = g[3].lowercased()
            if half == "pm", hour < 12 { hour += 12 }
            if half == "am", hour == 12 { hour = 0 }
            if hour < 24, (Int(g[2]) ?? 0) < 60 {
                result.hour = hour
                result.minute = Int(g[2]) ?? 0
            }
        }

        let inEnglish = englishMonths.joined(separator: "|")
        if take(#"(?<=\s)(pasado mañana|day after tomorrow)(?=\s)"#) != nil {
            result.day = calendar.date(byAdding: .day, value: 2, to: today)
        } else if take(#"(?<=\s)(mañana|tomorrow)(?=\s)"#) != nil {
            result.day = calendar.date(byAdding: .day, value: 1, to: today)
        } else if take(#"(?<=\s)(hoy|today)(?=\s)"#) != nil {
            result.day = today
        } else if let g = take(#"(?<=\s)(?:el\s+)?(\d{1,2})\s+de\s+([a-záéíóú]+)(?=\s)"#),
                  let number = Int(g[1]), let month = months.firstIndex(of: g[2].lowercased()) {
            result.day = dayOf(number, month: month + 1)
        } else if let g = take(#"(?<=\s)(?:on\s+)?("# + inEnglish + #")\s+(\d{1,2})(?:st|nd|rd|th)?(?=\s)"#)
                    ?? take(#"(?<=\s)(?:on\s+)?(?:the\s+)?(\d{1,2})(?:st|nd|rd|th)?\s+(?:of\s+)?("# + inEnglish + #")(?=\s)"#)
                        .map({ [$0[0], $0[2], $0[1]] }),
                  let number = Int(g[2]), let month = englishMonths.firstIndex(of: g[1].lowercased()) {
            result.day = dayOf(number, month: month + 1)
        } else {
            let names = weekdays.keys.joined(separator: "|")
            if let g = take(#"(?<=\s)(?:el\s+|on\s+|next\s+)?("# + names + #")(?=\s)"#),
               let weekday = weekdays[g[1].lowercased()] {
                let current = calendar.component(.weekday, from: today)
                // The same weekday as today means next week's.
                let ahead = (weekday - current + 6) % 7 + 1
                result.day = calendar.date(byAdding: .day, value: ahead, to: today)
            }
        }

        result.title = rest
            .split(separator: " ").joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return result
    }
}
