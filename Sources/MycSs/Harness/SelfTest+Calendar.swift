import AppKit
import Foundation

extension SelfTest {

    /// Spec 025: what is typed, the dates and the clashes. No calendar permission needed.
    static func testQuickAdd() {
        print("\n-- Quick add --")
        func report(_ ok: Bool, _ what: String) { print(ok ? "  OK: \(what)" : "  !! FAIL: \(what)") }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Madrid")!
        calendar.firstWeekday = 2
        func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
        }
        // A Thursday.
        let now = date(2026, 12, 24, 10)
        func parse(_ text: String) -> QuickTextParser.Result { QuickTextParser.parse(text, now: now, calendar: calendar) }

        var r = parse("Comida con Marta mañana 14:00")
        report(r.title == "Comida con Marta" && r.day == date(2026, 12, 25) && r.hour == 14 && r.minute == 0,
               "«Comida con Marta mañana 14:00»")
        r = parse("Dentista el lunes a las 9:30")
        report(r.title == "Dentista" && r.day == date(2026, 12, 28) && r.hour == 9 && r.minute == 30, "a weekday and an hour")
        r = parse("Call with Ann tomorrow at 3pm")
        report(r.title == "Call with Ann" && r.day == date(2026, 12, 25) && r.hour == 15, "in English, with pm")
        r = parse("Cumple 3 de enero")
        report(r.title == "Cumple" && r.day == date(2027, 1, 3) && r.hour == nil, "a date already past goes to next year")
        r = parse("Party on january 3rd")
        report(r.title == "Party" && r.day == date(2027, 1, 3), "an English date, month first")
        r = parse("Exam 5th of February at 9")
        report(r.title == "Exam" && r.day == date(2027, 2, 5) && r.hour == 9, "or the day first")
        r = parse("Reunión jueves")
        report(r.day == date(2026, 12, 31), "today's weekday means next week's")
        r = parse("Comprar 2 entradas")
        report(r.title == "Comprar 2 entradas" && r.day == nil && r.hour == nil, "a plain number stays in the title")

        var draft = EventDraft(start: date(2027, 3, 27, 10), end: date(2027, 3, 27, 11, 30))
        draft.move(to: date(2027, 3, 27, 16))
        report(draft.end == date(2027, 3, 27, 17, 30), "the end moves with the start")
        // The night the clocks go forward in Madrid.
        draft.move(toDay: date(2027, 3, 28), calendar: calendar)
        report(calendar.component(.hour, from: draft.start) == 16 && draft.end.timeIntervalSince(draft.start) == 5400,
               "across a change of the clock the hour and the length stay")
        draft.setEnd(date(2027, 3, 1))
        report(draft.end == draft.start, "the end never goes before the start")

        func event(_ id: String, _ from: Date, _ to: Date, allDay: Bool = false) -> AgendaEvent {
            AgendaEvent(id: id, title: id, start: from, end: to, isAllDay: allDay, color: .systemRed, calendar: "c")
        }
        let base = EventDraft(start: date(2027, 1, 5, 10), end: date(2027, 1, 5, 11))
        let events = [
            event("before", date(2027, 1, 5, 9), date(2027, 1, 5, 10)),
            event("over", date(2027, 1, 5, 10, 30), date(2027, 1, 5, 12)),
            event("day", date(2027, 1, 5), date(2027, 1, 6), allDay: true),
            event("self", date(2027, 1, 5, 10), date(2027, 1, 5, 11)),
        ]
        report(base.clashes(with: events, ignoring: "self").map(\.id) == ["over"],
               "only what shares time clashes")

        let grid = MonthGrid.days(of: date(2027, 2, 10), calendar: calendar)
        report(grid.count == 28 && grid.first == date(2027, 2, 1), "February 2027 is four full weeks")
        report(MonthGrid.days(of: date(2026, 12, 1), calendar: calendar).count % 7 == 0, "a month is whole weeks")
    }
}
