import AppKit
import Observation
import SwiftUI

/// The parts of the notch settings about the shortcuts page and the focus (spec 030).
extension NotchSettingsPage {

    // MARK: - The shortcuts page

    var actionsPage: some View {
        Section(tr("Página de accesos")) {
            Toggle(tr("Mostrar la pestaña de accesos en el notch"), isOn: $settings.notchActionsTab)
            let list = settings.notchActions
            ForEach(Array(list.enumerated()), id: \.element.id) { index, action in
                actionRow(action, index, last: list.count - 1)
            }
            if list.count < QuickAction.limit {
                LabeledContent(tr("Añadir")) { addMenu(list) }
                AddLinkRow { add(QuickAction(kind: .link, value: $0)) }
            } else {
                Text(tr("Caben \(QuickAction.limit) accesos. Quita uno para añadir otro."))
                    .foregroundStyle(.secondary)
            }
            Text(tr("""
            Se abren con un clic desde el notch abierto. «Bloquear» y «Modo oscuro» no piden ningún permiso. \
            Los Atajos son los de la app Atajos de tu Mac.
            """))
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .onAppear { ShortcutNames.shared.load() }
    }

    private func actionRow(_ action: QuickAction, _ index: Int, last: Int) -> some View {
        HStack(spacing: 8) {
            ActionIcon(action: action, size: 22)
                .environment(\.colorScheme, .dark)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(action.kind == .app || action.kind == .file ? .clear : Color(white: 0.22)))
            VStack(alignment: .leading, spacing: 1) {
                Text(action.title).lineLimit(1)
                Text(action.kindTitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button { move(index, by: -1) } label: { Image(systemName: "chevron.up") }
                .disabled(index == 0)
                .help(tr("Mover arriba"))
            Button { move(index, by: 1) } label: { Image(systemName: "chevron.down") }
                .disabled(index == last)
                .help(tr("Mover abajo"))
            Button { settings.notchActions.removeAll { $0.id == action.id } } label: {
                Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
            }
            .help(tr("Quitar"))
        }
        .buttonStyle(.borderless)
    }

    private func addMenu(_ list: [QuickAction]) -> some View {
        HStack(spacing: 8) {
            AppPicker(title: tr("App")) { add(QuickAction(kind: .app, value: $0.path)) }
            Button(tr("Archivo o carpeta…")) {
                let panel = NSOpenPanel()
                panel.canChooseDirectories = true
                if panel.runModal() == .OK, let url = panel.url { add(QuickAction(kind: .file, value: url.path)) }
            }
            Menu(tr("Atajo")) {
                ShortcutButtons { add(QuickAction(kind: .shortcut, value: $0)) }
            }
            .fixedSize()
            let missing = SystemAction.allCases.filter { action in
                action.isAvailable && !list.contains { $0.systemAction == action }
            }
            if !missing.isEmpty {
                Menu(tr("Del Mac")) {
                    ForEach(missing, id: \.self) { action in
                        Button(action.title) { add(QuickAction(kind: .system, value: action.rawValue)) }
                    }
                }
                .fixedSize()
            }
        }
    }

    private func add(_ action: QuickAction) {
        guard !settings.notchActions.contains(where: { $0.kind == action.kind && $0.value == action.value }) else { return }
        settings.notchActions.append(action)
    }

    private func move(_ index: Int, by step: Int) {
        var list = settings.notchActions
        guard list.indices.contains(index), list.indices.contains(index + step) else { return }
        list.swapAt(index, index + step)
        settings.notchActions = list
    }

    // MARK: - Focus

    var focus: some View {
        Section(tr("Modo enfoque")) {
            let plan = settings.focusPlan
            minutes(tr("Trabajo"), plan.work, 5...180, step: 5) { settings.focusPlan.work = $0 }
            minutes(tr("Descanso"), plan.rest, 1...60, step: 1) { settings.focusPlan.rest = $0 }
            minutes(tr("Descanso largo"), plan.longRest, 5...120, step: 5) { settings.focusPlan.longRest = $0 }
            LabeledContent(tr("Rondas hasta el descanso largo")) {
                Stepper(value: Binding(get: { plan.rounds }, set: { settings.focusPlan.rounds = $0 }), in: 1...12) {
                    Text("\(plan.rounds)").monospacedDigit()
                }
            }
            Toggle(tr("Guardar los avisos mientras trabajo y enseñarlos en el descanso"), isOn: $settings.focusQuiet)
            shortcutPicker(tr("Atajo al empezar a trabajar"), $settings.focusShortcutWork)
            shortcutPicker(tr("Atajo al descansar o terminar"), $settings.focusShortcutRest)
            Text(tr("""
            Se empieza desde el widget «Enfoque». macOS no deja que otra app encienda su modo de \
            concentración: crea dos Atajos, uno que lo active y otro que lo desactive, y elígelos aquí.
            """))
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .onAppear { ShortcutNames.shared.load() }
    }

    private func minutes(
        _ title: String, _ value: Int, _ range: ClosedRange<Int>, step: Int, set: @escaping (Int) -> Void
    ) -> some View {
        LabeledContent(title) {
            Stepper(value: Binding(get: { value }, set: set), in: range, step: step) {
                Text(tr("\(value) min")).monospacedDigit()
            }
        }
    }

    private func shortcutPicker(_ title: String, _ selection: Binding<String>) -> some View {
        ShortcutPicker(title: title, selection: selection)
    }
}

/// The names of the user's Shortcuts, read once when a page needs them.
@MainActor
@Observable
final class ShortcutNames {
    static let shared = ShortcutNames()
    /// `nil` until they are read.
    private(set) var names: [String]?
    @ObservationIgnored private var isLoading = false

    func load() {
        guard !isLoading else { return }
        isLoading = true
        Task {
            names = await MacShortcuts.names()
            isLoading = false
        }
    }
}

private struct ShortcutButtons: View {
    @Bindable var shortcuts = ShortcutNames.shared
    let pick: (String) -> Void

    var body: some View {
        if let names = shortcuts.names, !names.isEmpty {
            ForEach(names, id: \.self) { name in Button(name) { pick(name) } }
        } else {
            Text(shortcuts.names == nil ? tr("Buscando…") : tr("No tienes ningún Atajo"))
        }
    }
}

private struct ShortcutPicker: View {
    let title: String
    @Binding var selection: String
    @Bindable var shortcuts = ShortcutNames.shared

    var body: some View {
        // One that was deleted stays on the list, so that the control shows what is chosen.
        let names = shortcuts.names ?? []
        Picker(title, selection: $selection) {
            Text(tr("Ninguno")).tag("")
            if !selection.isEmpty, !names.contains(selection) { Text(selection).tag(selection) }
            ForEach(names, id: \.self) { Text($0).tag($0) }
        }
    }
}

/// Where a link is typed. It is kept only when it is one.
private struct AddLinkRow: View {
    let add: (String) -> Void
    @Bindable private var draft = Draft()

    @MainActor
    @Observable
    final class Draft {
        var text = ""
        var isWrong = false
    }

    var body: some View {
        HStack {
            TextField(tr("Enlace"), text: $draft.text, prompt: Text(verbatim: "github.com"))
                .onSubmit(save)
                .onChange(of: draft.text) { draft.isWrong = false }
            if draft.isWrong {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .help(tr("No parece un enlace."))
            }
            Button(tr("Añadir"), action: save).disabled(draft.text.isEmpty)
        }
    }

    private func save() {
        guard let link = QuickAction.link(from: draft.text) else { draft.isWrong = !draft.text.isEmpty; return }
        add(link)
        draft.text = ""
    }
}
