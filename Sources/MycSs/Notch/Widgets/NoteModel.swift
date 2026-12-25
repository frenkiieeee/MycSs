import AppKit
import Observation
import SwiftUI

/// One note, kept in a file of the user's that only they can read (spec 030). It saves itself.
@MainActor
@Observable
final class NoteModel {

    var text: String { didSet { if text != oldValue { scheduleSave() } } }
    @ObservationIgnored private let file: URL?
    @ObservationIgnored private var pending: Task<Void, Never>?

    /// The demo and the tests keep it in memory, or in the file they say.
    init(demo: Bool = false, file: URL? = nil) {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        self.file = file ?? (demo ? nil : folder?.appendingPathComponent("MycSs/note.txt"))
        text = self.file.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? (demo ? [tr("Llamar al taller"), tr("Ideas para el vídeo")].joined(separator: "\n") : "")
    }

    private func scheduleSave() {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    func save() {
        pending?.cancel()
        guard let file else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        } catch {
            Log.warn("note: could not save it: \(error.localizedDescription)")
        }
    }
}

/// The note on the right of the open notch. Pressing it opens the panel to write.
struct NoteWidget: View {
    @Bindable var note: NoteModel

    var body: some View {
        let isEmpty = note.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        Button {
            NotchHaptics.tick()
            NoteController.shared.present(note)
        } label: {
            Text(isEmpty ? tr("Pulsa para escribir…") : note.text)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white.opacity(isEmpty ? 0.38 : 0.88))
                .lineSpacing(1.5)
                .multilineTextAlignment(.leading)
                .lineLimit(5)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.08)))
        }
        .buttonStyle(NotchPress(scale: 0.97))
        .padding(.top, 2)
        .probe("note")
    }
}

/// The panel where the note is written: the notch itself can never take the keyboard.
@MainActor
final class NoteController {

    static let shared = NoteController()
    private var panel: QuickAddPanel?
    private var note: NoteModel?
    private let outside = OutsideClicks()

    var isShown: Bool { panel?.isVisible ?? false }

    func present(_ note: NoteModel) {
        self.note = note
        let panel = self.panel ?? QuickAddPanel()
        self.panel = panel
        panel.onCancel = { [weak self] in self?.close() }
        panel.contentView = NSHostingView(rootView: NoteEditor(note: note) { [weak self] in self?.close() })
        panel.setContentSize(NoteEditor.size)
        panel.placeUnderNotch()
        panel.makeKeyAndOrderFront(nil)
        outside.start(except: panel) { [weak self] in self?.close() }
    }

    func close() {
        note?.save()
        outside.stop()
        panel?.orderOut(nil)
        panel?.contentView = nil
    }
}

private struct NoteEditor: View {
    static let size = NSSize(width: 360, height: 280)

    @Bindable var note: NoteModel
    let done: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(tr("Nota")).font(.system(size: 13, weight: .bold))
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(note.text, forType: .string)
                } label: { Image(systemName: "doc.on.doc") }
                    .help(tr("Copiar todo"))
                    .disabled(note.text.isEmpty)
                Button(tr("Listo"), action: done).tint(brandYellow)
            }
            .controlSize(.small)
            TextEditor(text: $note.text)
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .focused($focused)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.09)))
        }
        .padding(14)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.black))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.14)))
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .onAppear { focused = true }
    }
}
