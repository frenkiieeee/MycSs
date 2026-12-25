import AppKit
import Observation
import SwiftUI

/// What the user is writing in the window that creates or edits an event, or creates a
/// reminder (spec 025).
@MainActor
@Observable
final class QuickAddModel {

    enum Kind: String, CaseIterable {
        case event, reminder
        var title: String { self == .event ? tr("Evento") : tr("Recordatorio") }
    }

    var kind: Kind = .event
    /// What is typed. A day and an hour written in it fill the fields below.
    var title = "" {
        didSet { if title != oldValue { readTitle() } }
    }
    var draft = EventDraft(start: Date())
    /// For a reminder: with an hour, or only the day.
    var withTime = true
    var listID = ""
    var priority = 0
    var showMore = false
    /// The month the small calendar shows.
    var month = Date()
    /// The event being edited; nil when creating one.
    private(set) var editing: AgendaEvent?
    /// «Eliminar» was pressed once: the second press deletes.
    var confirmingDelete = false
    /// What went wrong, shown in the window.
    var message: String?

    private(set) var calendars: [AgendaModel.CalendarOption] = []
    private(set) var lists: [(id: String, title: String)] = []

    /// Once the user picks a day or an hour by hand, what is typed no longer moves it.
    @ObservationIgnored private var pickedDay = false
    @ObservationIgnored private var pickedTime = false
    /// The title without the day and the hour it named.
    @ObservationIgnored private var understood = ""
    @ObservationIgnored private var defaultDay = Date()
    @ObservationIgnored private var defaultHour = 9

    var isEditing: Bool { editing != nil }
    var start: Date { draft.start }

    /// What was understood of the day and the hour, to show under the field.
    var reading: String? {
        guard !isEditing, understood != title.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        let day = draft.start.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Language.locale))
        let hour = (kind == .event ? draft.allDay : !withTime) ? "" : ", " + draft.start.formatted(date: .omitted, time: .shortened)
        return day + hour
    }

    /// A fresh form for a day. The hour suggested is the next one on the dot.
    func reset(for day: Date, agenda: AgendaModel, reminders: RemindersModel) {
        let calendar = Calendar.current
        editing = nil
        pickedDay = false
        pickedTime = false
        defaultDay = day
        defaultHour = (calendar.component(.hour, from: Date()) + 1) % 24
        draft = EventDraft(start: calendar.date(bySettingHour: defaultHour, minute: 0, second: 0, of: day) ?? day)
        calendars = agenda.writableCalendars
        draft.calendarID = agenda.defaultCalendarID
        lists = reminders.lists
        listID = reminders.defaultListID
        kind = .event
        withTime = true
        priority = 0
        showMore = false
        confirmingDelete = false
        message = nil
        month = day
        title = ""
        understood = ""
    }

    /// The form with what an event has.
    func edit(_ event: AgendaEvent, agenda: AgendaModel, reminders: RemindersModel) {
        reset(for: event.start, agenda: agenda, reminders: reminders)
        editing = event
        draft = agenda.draft(for: event)
        title = event.title
        showMore = !draft.location.isEmpty || !draft.notes.isEmpty || !draft.link.isEmpty
            || draft.alert != .none || draft.repetition != .none
    }

    private func readTitle() {
        guard !isEditing else {
            understood = title
            return
        }
        let calendar = Calendar.current
        let result = QuickTextParser.parse(title)
        understood = result.title
        if !pickedDay {
            draft.move(toDay: result.day ?? defaultDay)
            month = draft.start
        }
        if !pickedTime {
            let day = calendar.startOfDay(for: draft.start)
            draft.move(to: calendar.date(bySettingHour: result.hour ?? defaultHour, minute: result.hour == nil ? 0 : result.minute,
                                         second: 0, of: day) ?? draft.start)
        }
    }

    func pick(day: Date) {
        pickedDay = true
        draft.move(toDay: day)
        month = day
    }

    func pick(start: Date) {
        pickedTime = true
        draft.move(to: start)
    }

    /// Saves what was typed. Returns whether it worked; if not, `message` says why.
    func save(agenda: AgendaModel, reminders: RemindersModel) -> Bool {
        let typed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        // The day and the hour that were understood are not part of the name.
        let name = isEditing || understood.isEmpty ? typed : understood
        guard !name.isEmpty else {
            message = tr("Escribe un título")
            return false
        }
        let problem: String?
        switch kind {
        case .event:
            var event = draft
            event.title = name
            if event.allDay {
                let day = Calendar.current.startOfDay(for: event.start)
                let last = max(Calendar.current.startOfDay(for: event.end), day)
                event.move(to: day)
                event.setEnd(last)
            }
            problem = agenda.save(event, editing: editing)
            if problem != nil, agenda.access != .granted { agenda.requestAccess() }
        case .reminder:
            let due = withTime ? draft.start : Calendar.current.startOfDay(for: draft.start)
            problem = reminders.createReminder(title: name, due: due, withTime: withTime, listID: listID, priority: priority)
            if problem != nil, reminders.access != .granted { reminders.requestAccess() }
        }
        message = problem
        return problem == nil
    }

    /// The first press asks, the second deletes. Returns whether it was deleted.
    func delete(agenda: AgendaModel) -> Bool {
        guard let editing else { return false }
        guard confirmingDelete else {
            confirmingDelete = true
            return false
        }
        message = agenda.delete(editing)
        return message == nil
    }
}

/// The window under the notch where an event or a reminder is written.
///
/// It is a window of its own because the notch is never the key window (so it
/// cannot take the focus from what the user is doing), and a text field needs one.
/// It can take the keyboard without making MycSs the active app.
///
/// It closes with Esc, with «Cancelar» or with a click outside it: not when it merely
/// loses the focus, which a menu of its own does.
@MainActor
final class QuickAddController {

    static let shared = QuickAddController()
    let model = QuickAddModel()
    private var panel: QuickAddPanel?
    private var services: NotchServices?
    private let outside = OutsideClicks()

    var isShown: Bool { panel?.isVisible ?? false }

    func present(day: Date, services: NotchServices) {
        model.reset(for: day, agenda: services.agenda, reminders: services.reminders)
        show(services)
        Log.line("quick add: shown for \(day.formatted(date: .abbreviated, time: .omitted))")
    }

    /// Opens an event of the widget to change or delete it.
    func present(editing event: AgendaEvent, services: NotchServices) {
        model.edit(event, agenda: services.agenda, reminders: services.reminders)
        show(services)
        Log.line("quick add: editing an event")
    }

    private func show(_ services: NotchServices) {
        self.services = services
        // A fresh view each time, so it comes in again and its height is measured again.
        panel?.orderOut(nil)
        let panel = self.panel ?? QuickAddPanel()
        self.panel = panel
        panel.onCancel = { [weak self] in self?.close() }
        let view = QuickAddView(
            model: model, agenda: services.agenda,
            save: { [weak self] in self?.save() },
            cancel: { [weak self] in self?.close() },
            delete: { [weak self] in self?.delete() },
            resized: { [weak self] height in self?.resize(to: height) }
        )
        .environment(\.locale, Language.locale)
        panel.contentView = NSHostingView(rootView: view)
        resize(to: panel.contentView?.fittingSize.height ?? 420)
        panel.placeUnderNotch()
        panel.makeKeyAndOrderFront(nil)
        outside.start(except: panel) { [weak self] in self?.close() }
    }

    func save() {
        guard let services else { return }
        if model.save(agenda: services.agenda, reminders: services.reminders) {
            Log.line("quick add: saved a \(model.kind.rawValue)")
            close()
        }
    }

    func delete() {
        guard let services else { return }
        if model.delete(agenda: services.agenda) { close() }
    }

    func close() {
        panel?.orderOut(nil)
        outside.stop()
    }

    /// Grows and shrinks downwards: the top stays where it is.
    private func resize(to height: CGFloat) {
        guard let panel, height > 50, abs(panel.frame.height - height) > 0.5 else { return }
        var frame = panel.frame
        frame.origin.y = frame.maxY - height
        frame.size.height = height
        if let screen = panel.screen { frame.origin.y = max(frame.origin.y, screen.frame.minY + 8) }
        panel.setFrame(frame, display: true)
    }

}

/// Hears the clicks outside a panel, which close it.
@MainActor
final class OutsideClicks {
    private var monitors: [Any] = []

    func start(except panel: NSPanel, close: @escaping @MainActor () -> Void) {
        stop()
        let down: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        // In other apps.
        if let global = NSEvent.addGlobalMonitorForEvents(matching: down, handler: { _ in
            MainActor.assumeIsolated { close() }
        }) { monitors.append(global) }
        // In MycSs's own windows: the notch and the settings, never the menus of this one.
        if let local = NSEvent.addLocalMonitorForEvents(matching: down, handler: { [weak panel] event in
            MainActor.assumeIsolated {
                if let window = event.window, window !== panel, window is NotchPanel || window.styleMask.contains(.titled) {
                    close()
                }
            }
            return event
        }) { monitors.append(local) }
    }

    func stop() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
    }
}

/// A window under the notch that can take the keyboard: the event form and the note.
final class QuickAddPanel: NSPanel {

    var onCancel: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: QuickAddView.width, height: 420),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isFloatingPanel = true
        isReleasedWhenClosed = false
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 4)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    }

    /// Centred under the open notch, on the screen that has it.
    func placeUnderNotch() {
        let notch = NSApp.windows.compactMap { $0 as? NotchPanel }.first
        guard let screen = notch?.screen ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let size = frame.size
        let midX = notch?.frame.midX ?? screen.frame.midX
        let top = (notch?.frame.maxY ?? screen.frame.maxY) - NotchGeometry.openSize.height - 10
        var origin = CGPoint(x: midX - size.width / 2, y: top - size.height)
        origin.x = min(max(origin.x, screen.frame.minX + 8), screen.frame.maxX - size.width - 8)
        origin.y = max(origin.y, screen.frame.minY + 8)
        setFrameOrigin(origin)
    }

    /// Esc.
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}
