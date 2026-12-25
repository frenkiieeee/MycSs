import AppKit
import EventKit
import Observation

/// One event of the agenda, ready to draw.
struct AgendaEvent: Identifiable, Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let color: NSColor
    let calendar: String
}

/// The next events of the user's calendars, for the notch.
///
/// It reads them with EventKit, which asks for the Calendar permission the first
/// time the user opens the calendar tab (never before). Nothing is read until
/// that permission is granted, and nothing leaves the Mac.
@MainActor
@Observable
final class AgendaModel {

    enum Access {
        /// The user has not been asked yet.
        case notAsked
        case granted
        case denied
        /// This build cannot use the calendar (see `canUseEventKit`).
        case unavailable
    }

    private(set) var access: Access = .notAsked
    private(set) var events: [AgendaEvent] = []

    /// How many days each side of the selected one the strip shows.
    static let visibleSide = 3
    /// How far back and forward the user can go, and so how far events are read.
    static let fetchBefore = 14
    static let fetchAfter = 45

    /// The day selected in the strip, as an offset from today (0 is today). The
    /// strip is always centred on it.
    private(set) var selectedOffset = 0

    /// Selects a day, within the range that is read. Returns whether it changed.
    @discardableResult
    func select(_ offset: Int) -> Bool {
        let clamped = min(max(offset, -Self.fetchBefore), Self.fetchAfter)
        guard clamped != selectedOffset else { return false }
        selectedOffset = clamped
        return true
    }

    /// The date of an offset from today.
    static func date(forOffset offset: Int) -> Date {
        let calendar = Calendar.current
        return calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: Date())) ?? Date()
    }

    /// The events of the selected day. Today hides what is already over; the
    /// other days show everything.
    var eventsForSelectedDay: [AgendaEvent] {
        let calendar = Calendar.current
        guard let day = calendar.date(byAdding: .day, value: selectedOffset, to: calendar.startOfDay(for: Date()))
        else { return [] }
        let now = Date()
        return events.filter { event in
            let onThatDay = calendar.isDate(event.start, inSameDayAs: day)
                || (event.start < day && event.end > day)
            guard onThatDay else { return false }
            return selectedOffset != 0 || event.isAllDay || event.end > now
        }
    }

    @ObservationIgnored private var store: EKEventStore?
    @ObservationIgnored private var lastRefresh = Date.distantPast
    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored private let isDemo: Bool

    init(demo: Bool = DemoFlags.isDemo) {
        isDemo = demo
    }

    /// How many events fit under the strip.
    static let visibleCount = 2

    /// EventKit ends the app if it is used without the usage description in the
    /// `Info.plist`, and a plain `swift build` binary has no `Info.plist`. So the
    /// calendar is only used from the packaged app.
    private var canUseEventKit: Bool {
        Bundle.main.object(forInfoDictionaryKey: "NSCalendarsFullAccessUsageDescription") != nil
    }

    // MARK: - Access

    /// Reads the state of the permission **without asking**.
    func prepare() {
        if isDemo {
            access = .granted
            events = Self.demoEvents()
            return
        }
        guard canUseEventKit else {
            access = .unavailable
            return
        }
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess:
            access = .granted
            startObserving()
            refresh(force: true)
        case .notDetermined:
            access = .notAsked
        default:
            access = .denied
        }
    }

    /// Asks for the permission, or opens the system settings when it was refused.
    func requestAccess() {
        switch access {
        case .notAsked:
            // An app without a Dock icon has to come forward first, or the
            // system's permission dialog can fail to appear.
            NSApp.activate(ignoringOtherApps: true)
            let store = EKEventStore()
            self.store = store
            store.requestFullAccessToEvents { [weak self] granted, _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.access = granted ? .granted : .denied
                    if granted {
                        self.startObserving()
                        self.refresh(force: true)
                    }
                }
            }
        case .denied:
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                NSWorkspace.shared.open(url)
            }
        default:
            break
        }
    }

    // MARK: - Events

    /// Reads the events again, at most every twenty seconds unless forced.
    func refresh(force: Bool = false) {
        guard access == .granted, !isDemo else { return }
        guard force || Date().timeIntervalSince(lastRefresh) > 20 else { return }
        lastRefresh = Date()

        let store = self.store ?? EKEventStore()
        self.store = store

        let now = Date()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -Self.fetchBefore, to: today),
              let end = calendar.date(byAdding: .day, value: Self.fetchAfter + 1, to: today)
        else { return }

        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        events = store.events(matching: predicate)
            .sorted { ($0.startDate, $0.isAllDay ? 0 : 1) < ($1.startDate, $1.isAllDay ? 0 : 1) }
            .prefix(400)
            .map(Self.agendaEvent)
    }

    // MARK: - Writing (spec 025)

    /// A calendar events can be written to.
    struct CalendarOption: Identifiable, Equatable {
        let id: String
        let title: String
        let color: NSColor
    }

    private func readyStore() -> EKEventStore {
        let store = self.store ?? EKEventStore()
        self.store = store
        return store
    }

    var writableCalendars: [CalendarOption] {
        if isDemo {
            return [CalendarOption(id: "work", title: tr("Trabajo"), color: .systemOrange),
                    CalendarOption(id: "home", title: tr("Personal"), color: .systemTeal)]
        }
        guard access == .granted else { return [] }
        return readyStore().calendars(for: .event)
            .filter(\.allowsContentModifications)
            .map { CalendarOption(id: $0.calendarIdentifier, title: $0.title, color: NSColor(cgColor: $0.cgColor) ?? .systemBlue) }
            .sorted { $0.title < $1.title }
    }

    var defaultCalendarID: String {
        if isDemo { return "work" }
        guard access == .granted else { return "" }
        return readyStore().defaultCalendarForNewEvents?.calendarIdentifier ?? ""
    }

    /// The events that touch a day, also outside the range the widget reads.
    func events(on day: Date) -> [AgendaEvent] {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        return events(from: start, to: end)
    }

    func events(from start: Date, to end: Date) -> [AgendaEvent] {
        if isDemo { return events.filter { $0.start < end && $0.end > start } }
        guard access == .granted else { return [] }
        let store = readyStore()
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate).map(Self.agendaEvent)
    }

    private static func agendaEvent(_ event: EKEvent) -> AgendaEvent {
        AgendaEvent(
            id: event.eventIdentifier ?? UUID().uuidString,
            title: event.title ?? tr("Sin título"),
            start: event.startDate,
            end: event.endDate,
            isAllDay: event.isAllDay,
            color: event.calendar.cgColor.flatMap { NSColor(cgColor: $0) } ?? .systemBlue,
            calendar: event.calendar.title
        )
    }

    /// The very repetition that was pressed: a repeating event shares its identifier.
    private func find(_ event: AgendaEvent, in store: EKEventStore) -> EKEvent? {
        let predicate = store.predicateForEvents(
            withStart: event.start.addingTimeInterval(-60), end: max(event.end, event.start.addingTimeInterval(60)), calendars: nil)
        return store.events(matching: predicate).first { $0.eventIdentifier == event.id && $0.startDate == event.start }
            ?? store.event(withIdentifier: event.id)
    }

    /// What an event has now, to edit it.
    func draft(for event: AgendaEvent) -> EventDraft {
        var draft = EventDraft(start: event.start, end: event.end)
        draft.title = event.title
        draft.allDay = event.isAllDay
        if isDemo {
            draft.calendarID = writableCalendars.first { $0.title == event.calendar }?.id ?? defaultCalendarID
            return draft
        }
        guard access == .granted, let found = find(event, in: readyStore()) else { return draft }
        draft.calendarID = found.calendar.calendarIdentifier
        draft.location = found.location ?? ""
        draft.notes = found.notes ?? ""
        draft.link = found.url?.absoluteString ?? ""
        if let alarm = found.alarms?.first {
            draft.alert = EventDraft.Alert(rawValue: Int(-alarm.relativeOffset / 60)) ?? .none
        }
        if let rule = found.recurrenceRules?.first {
            switch (rule.frequency, rule.interval) {
            case (.daily, 1): draft.repetition = .daily
            case (.weekly, 1): draft.repetition = .weekly
            case (.weekly, 2): draft.repetition = .biweekly
            case (.monthly, 1): draft.repetition = .monthly
            case (.yearly, 1): draft.repetition = .yearly
            default: break
            }
        }
        return draft
    }

    private static func rule(_ repetition: EventDraft.Repetition) -> EKRecurrenceRule? {
        let parts: (EKRecurrenceFrequency, Int)?
        switch repetition {
        case .none: parts = nil
        case .daily: parts = (.daily, 1)
        case .weekly: parts = (.weekly, 1)
        case .biweekly: parts = (.weekly, 2)
        case .monthly: parts = (.monthly, 1)
        case .yearly: parts = (.yearly, 1)
        }
        return parts.map { EKRecurrenceRule(recurrenceWith: $0.0, interval: $0.1, end: nil) }
    }

    /// Saves a new event, or the changes to `editing`. Returns what went wrong, or nil.
    func save(_ draft: EventDraft, editing: AgendaEvent? = nil) -> String? {
        if isDemo {
            let calendar = writableCalendars.first { $0.id == draft.calendarID }
            if let editing { events.removeAll { $0.id == editing.id } }
            events.append(AgendaEvent(
                id: editing?.id ?? UUID().uuidString, title: draft.title, start: draft.start, end: draft.end,
                isAllDay: draft.allDay, color: calendar?.color ?? .systemPurple, calendar: calendar?.title ?? tr("Demo")
            ))
            events.sort { $0.start < $1.start }
            return nil
        }
        guard access == .granted else { return tr("Falta el permiso del calendario") }
        let store = readyStore()
        let event: EKEvent
        if let editing {
            guard let found = find(editing, in: store) else { return tr("El evento ya no está") }
            event = found
        } else {
            event = EKEvent(eventStore: store)
        }
        guard let calendar = store.calendar(withIdentifier: draft.calendarID) ?? store.defaultCalendarForNewEvents
        else { return tr("No hay un calendario por defecto") }
        // What the form does not offer is left as it was: the rule and the alarms are only
        // written when they changed.
        let before = editing.map { self.draft(for: $0) }
        event.calendar = calendar
        event.title = draft.title
        event.isAllDay = draft.allDay
        event.startDate = draft.start
        event.endDate = draft.allDay ? max(draft.start, draft.end) : max(draft.end, draft.start.addingTimeInterval(60))
        event.location = draft.location.isEmpty ? nil : draft.location
        event.notes = draft.notes.isEmpty ? nil : draft.notes
        event.url = draft.link.isEmpty ? nil : URL(string: draft.link.contains("://") ? draft.link : "https://" + draft.link)
        if before?.alert != draft.alert {
            event.alarms = draft.alert == .none ? nil : [EKAlarm(relativeOffset: -Double(draft.alert.rawValue) * 60)]
        }
        if before?.repetition != draft.repetition {
            event.recurrenceRules = Self.rule(draft.repetition).map { [$0] }
        }
        do {
            try store.save(event, span: .thisEvent, commit: true)
        } catch {
            Log.warn("calendar: could not save an event: \(error.localizedDescription)")
            return error.localizedDescription
        }
        Log.line("calendar: \(editing == nil ? "created" : "changed") an event")
        refresh(force: true)
        return nil
    }

    /// Deletes an event (only that repetition). Returns what went wrong, or nil.
    func delete(_ event: AgendaEvent) -> String? {
        if isDemo {
            events.removeAll { $0.id == event.id }
            return nil
        }
        guard access == .granted else { return tr("Falta el permiso del calendario") }
        let store = readyStore()
        guard let found = find(event, in: store) else { return tr("El evento ya no está") }
        do {
            try store.remove(found, span: .thisEvent, commit: true)
        } catch {
            Log.warn("calendar: could not delete an event: \(error.localizedDescription)")
            return error.localizedDescription
        }
        Log.line("calendar: deleted an event")
        refresh(force: true)
        return nil
    }

    private func startObserving() {
        guard observer == nil, let store else { return }
        observer = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh(force: true) }
        }
    }

    // MARK: - Demo

    private static func demoEvents() -> [AgendaEvent] {
        let now = Date()
        let calendar = Calendar.current
        func at(_ minutes: Double) -> Date { now.addingTimeInterval(minutes * 60) }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        return [
            AgendaEvent(id: "1", title: tr("Revisión de diseño"), start: at(25), end: at(70),
                        isAllDay: false, color: .systemOrange, calendar: tr("Trabajo")),
            AgendaEvent(id: "2", title: tr("Comida con Marta"), start: at(190), end: at(260),
                        isAllDay: false, color: .systemTeal, calendar: tr("Personal")),
            AgendaEvent(id: "3", title: tr("Entrega de MycSs"), start: tomorrow.addingTimeInterval(11 * 3600),
                        end: tomorrow.addingTimeInterval(12 * 3600),
                        isAllDay: false, color: .systemYellow, calendar: tr("Proyectos")),
        ]
    }
}
