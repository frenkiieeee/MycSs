import SwiftUI

/// The form (spec 025): the parts of Calendar's, on the notch's black with its accent.
struct QuickAddView: View {

    static let width: CGFloat = 340

    @Bindable var model: QuickAddModel
    @Bindable var agenda: AgendaModel
    let save: () -> Void
    let cancel: () -> Void
    let delete: () -> Void
    /// The height the form needs, so the window can follow it.
    let resized: (CGFloat) -> Void
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if model.isEditing {
                Text(tr("Editar evento")).font(.system(size: 13, weight: .bold))
            } else {
                Picker(tr("Tipo"), selection: $model.kind) {
                    ForEach(QuickAddModel.Kind.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            TextField(model.kind == .event ? tr("Comida con Marta mañana 14:00") : tr("Comprar pan mañana 9:00"), text: $model.title)
                .textFieldStyle(.plain)
                .font(.system(size: 15, weight: .semibold))
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(field)
                .focused($focused)
                .onSubmit(save)

            if let reading = model.reading {
                Label(reading, systemImage: "wand.and.stars")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(brandYellow)
            }

            MonthView(model: model, agenda: agenda)
                .padding(8)
                .background(field)

            times
            if model.kind == .event { eventFields } else { reminderFields }

            if let message = model.message {
                Text(message)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.red)
            }

            HStack {
                if model.isEditing {
                    Button(model.confirmingDelete ? tr("Confirmar borrado") : tr("Eliminar"), role: .destructive, action: delete)
                        .foregroundStyle(.red)
                }
                Spacer()
                Button(tr("Cancelar"), action: cancel)
                    .keyboardShortcut(.cancelAction)
                Button(model.isEditing ? tr("Guardar") : tr("Crear"), action: save)
                    .keyboardShortcut(.defaultAction)
                    .tint(brandYellow)
            }
        }
        .controlSize(.small)
        .font(.system(size: 12))
        .padding(14)
        .frame(width: Self.width, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.black))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.14)))
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { resized(proxy.size.height) }
                    .onChange(of: proxy.size.height) { _, height in resized(height) }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .onAppear { focused = true }
    }

    private var field: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.09))
    }

    private var times: some View {
        VStack(alignment: .leading, spacing: 6) {
            if model.kind == .event {
                Toggle(tr("Todo el día"), isOn: $model.draft.allDay)
                    .toggleStyle(.checkbox)
                if model.draft.allDay {
                    DatePicker(tr("Hasta"), selection: Binding(get: { model.draft.end }, set: { model.draft.setEnd($0) }),
                               displayedComponents: .date)
                } else {
                    HStack {
                        DatePicker(tr("Inicio"), selection: Binding(get: { model.draft.start }, set: { model.pick(start: $0) }),
                                   displayedComponents: .hourAndMinute)
                        Spacer()
                        DatePicker(tr("Fin"), selection: Binding(get: { model.draft.end }, set: { model.draft.setEnd($0) }),
                                   displayedComponents: [.date, .hourAndMinute])
                    }
                    clashNote
                }
            } else {
                HStack {
                    Toggle(tr("Con hora"), isOn: $model.withTime)
                        .toggleStyle(.checkbox)
                    if model.withTime {
                        DatePicker(tr("Hora"), selection: Binding(get: { model.draft.start }, set: { model.pick(start: $0) }),
                                   displayedComponents: .hourAndMinute)
                            .labelsHidden()
                    }
                }
            }
        }
    }

    /// The day as a strip, with what is already there, and a warning when it overlaps.
    @ViewBuilder
    private var clashNote: some View {
        let sameDay = agenda.events(on: model.draft.start)
        let clashes = model.draft.clashes(with: sameDay, ignoring: model.editing?.id)
        DayStrip(draft: model.draft, events: sameDay.filter { !$0.isAllDay && $0.id != model.editing?.id })
        if let first = clashes.first {
            Label(
                clashes.count == 1 ? tr("Se solapa con «\(first.title)»") : tr("Se solapa con \(clashes.count) eventos"),
                systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.orange)
                .lineLimit(1)
        }
    }

    private var eventFields: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker(tr("Calendario"), selection: $model.draft.calendarID) {
                ForEach(model.calendars) { calendar in
                    Label {
                        Text(calendar.title)
                    } icon: {
                        Image(nsImage: Self.dot(calendar.color))
                    }
                    .tag(calendar.id)
                }
            }
            Button {
                model.showMore.toggle()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: model.showMore ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                    Text(tr("Más opciones"))
                }
                .foregroundStyle(.white.opacity(0.7))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if model.showMore {
                line(tr("Lugar"), $model.draft.location)
                Picker(tr("Repetir"), selection: $model.draft.repetition) {
                    ForEach(EventDraft.Repetition.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker(tr("Aviso"), selection: $model.draft.alert) {
                    ForEach(EventDraft.Alert.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                line(tr("Enlace"), $model.draft.link)
                line(tr("Notas"), $model.draft.notes, lines: 3)
            }
        }
    }

    private var reminderFields: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker(tr("Lista"), selection: $model.listID) {
                ForEach(model.lists, id: \.id) { Text($0.title).tag($0.id) }
            }
            Picker(tr("Prioridad"), selection: $model.priority) {
                Text(tr("Ninguna")).tag(0)
                Text(tr("Baja")).tag(9)
                Text(tr("Media")).tag(5)
                Text(tr("Alta")).tag(1)
            }
        }
    }

    private func line(_ title: String, _ text: Binding<String>, lines: Int = 1) -> some View {
        TextField(title, text: text, axis: lines > 1 ? .vertical : .horizontal)
            .textFieldStyle(.plain)
            .lineLimit(lines...lines)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(field)
    }

    private static func dot(_ color: NSColor) -> NSImage {
        NSImage(size: NSSize(width: 9, height: 9), flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
    }
}

/// A month, with a dot under the days that have something.
private struct MonthView: View {

    @Bindable var model: QuickAddModel
    @Bindable var agenda: AgendaModel

    var body: some View {
        let calendar = Calendar.current
        let days = MonthGrid.days(of: model.month)
        let busy: Set<Date> = days.first.flatMap { first in
            days.last.flatMap { calendar.date(byAdding: .day, value: 1, to: $0) }.map { end in
                Set(agenda.events(from: first, to: end).map { calendar.startOfDay(for: $0.start) })
            }
        } ?? []
        let symbols = {
            var named = calendar
            named.locale = Language.locale
            return named.veryShortStandaloneWeekdaySymbols
        }()

        VStack(spacing: 4) {
            HStack {
                Text(model.month.formatted(.dateTime.month(.wide).year().locale(Language.locale)))
                    .font(.system(size: 13, weight: .bold))
                Spacer()
                arrow("chevron.left", -1)
                arrow("chevron.right", 1)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) {
                ForEach(0..<7, id: \.self) { index in
                    Text(symbols[(calendar.firstWeekday - 1 + index) % 7].uppercased())
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.4))
                }
                ForEach(days, id: \.self) { day in
                    let chosen = calendar.isDate(day, inSameDayAs: model.draft.start)
                    let thisMonth = calendar.isDate(day, equalTo: model.month, toGranularity: .month)
                    Button {
                        model.pick(day: day)
                    } label: {
                        VStack(spacing: 1) {
                            Text("\(calendar.component(.day, from: day))")
                                .font(.system(size: 11.5, weight: chosen ? .bold : .medium, design: .rounded))
                                .foregroundStyle(chosen ? Color.black : .white.opacity(thisMonth ? 0.92 : 0.3))
                                .frame(width: 22, height: 20)
                                .background {
                                    if chosen {
                                        Circle().fill(brandYellow)
                                    } else if calendar.isDateInToday(day) {
                                        Circle().strokeBorder(brandYellow.opacity(0.8), lineWidth: 1.2)
                                    }
                                }
                            Circle()
                                .fill(.white.opacity(busy.contains(day) ? 0.6 : 0))
                                .frame(width: 3, height: 3)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func arrow(_ symbol: String, _ step: Int) -> some View {
        Button {
            model.month = Calendar.current.date(byAdding: .month, value: step, to: model.month) ?? model.month
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .frame(width: 22, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The hours around the event: what is taken in grey, this one in yellow.
private struct DayStrip: View {
    let draft: EventDraft
    let events: [AgendaEvent]

    /// From where to where of the strip, as fractions of its width.
    private struct Span: Identifiable {
        let id: String
        let x: Double
        let width: Double
    }

    /// From 7 to 23, or wider when the event is outside.
    private func span(_ id: String, _ start: Date, _ end: Date) -> Span {
        let calendar = Calendar.current
        let first = min(7, calendar.component(.hour, from: draft.start))
        let last = max(23, min(24, calendar.component(.hour, from: draft.end) + 1))
        let from = calendar.startOfDay(for: draft.start).addingTimeInterval(Double(first) * 3600)
        let length = Double(last - first) * 3600
        let x = min(max(start.timeIntervalSince(from) / length, 0), 1)
        return Span(id: id, x: x, width: max(min(max(end.timeIntervalSince(from) / length, 0), 1) - x, 0))
    }

    var body: some View {
        let taken = events.map { span($0.id, $0.start, $0.end) }
        let own = span("draft", draft.start, draft.end)

        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.1))
                ForEach(taken) { bar($0, .white.opacity(0.35), proxy.size) }
                bar(own, brandYellow.opacity(0.85), proxy.size)
            }
        }
        .frame(height: 6)
    }

    private func bar(_ span: Span, _ color: Color, _ size: CGSize) -> some View {
        Capsule().fill(color)
            .frame(width: max(size.width * span.width, 3), height: size.height)
            .offset(x: size.width * span.x)
    }
}
