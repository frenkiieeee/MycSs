import AppKit

/// One of the user's shortcuts in the notch (spec 030).
struct QuickAction: Codable, Identifiable, Equatable {

    enum Kind: String, Codable {
        case app, file, link
        /// One of the user's macOS Shortcuts.
        case shortcut
        /// Something MycSs does itself (`SystemAction`).
        case system
    }

    var id = UUID()
    var kind: Kind
    /// A path, an address, the name of the Shortcut or the `SystemAction`.
    var value: String

    var systemAction: SystemAction? { kind == .system ? SystemAction(rawValue: value) : nil }

    var title: String {
        switch kind {
        case .app, .file:
            return FileManager.default.displayName(atPath: value).replacingOccurrences(of: ".app", with: "")
        case .link:
            let host = URL(string: value)?.host ?? value
            return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        case .shortcut: return value
        case .system: return systemAction?.title ?? value
        }
    }

    /// What it is, under its name in the settings.
    var kindTitle: String {
        switch kind {
        case .app: return tr("App")
        case .file: return tr("Archivo o carpeta")
        case .link: return tr("Enlace")
        case .shortcut: return tr("Atajo")
        case .system: return tr("Del Mac")
        }
    }

    /// The symbol, for what has no icon of its own.
    var symbol: String {
        switch kind {
        case .app: return "app.fill"
        case .file: return "doc.fill"
        case .link: return "link"
        case .shortcut: return "square.stack.3d.up.fill"
        case .system: return systemAction?.symbol ?? "questionmark"
        }
    }

    /// A web address as it was typed, made whole. `nil` when it is not one, so that nothing
    /// else (a script, a file) can be kept as a link. Addresses of other apps are welcome.
    static func link(from text: String) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(where: \.isWhitespace) else { return nil }
        let whole = text.contains(":") ? text : "https://" + text
        guard let url = URL(string: whole), let scheme = url.scheme?.lowercased() else { return nil }
        switch scheme {
        case "http", "https":
            guard let host = url.host, host.contains(".") || host == "localhost" else { return nil }
            return whole
        case "file", "javascript", "data", "applescript":
            return nil
        default:
            return NSWorkspace.shared.urlForApplication(toOpen: url) == nil ? nil : whole
        }
    }

    // MARK: - Saved

    static let limit = 16
    /// The ones it comes with. Always the same identifiers: the list is made on each read
    /// until the user changes it, and removing or moving one looks for it by its own.
    static let standard: [QuickAction] = SystemAction.allCases.map { QuickAction(kind: .system, value: $0.rawValue) }

    static func decode(_ data: Data?) -> [QuickAction]? {
        data.flatMap { try? JSONDecoder().decode([QuickAction].self, from: $0) }
    }
}

/// What MycSs can do by itself from the shortcuts page.
enum SystemAction: String, CaseIterable, Codable {
    case screenshot, darkMode, lock, keepAwake

    var title: String {
        switch self {
        case .screenshot: return tr("Captura")
        case .darkMode: return tr("Modo oscuro")
        case .lock: return tr("Bloquear")
        case .keepAwake: return tr("Despierta")
        }
    }

    var symbol: String {
        switch self {
        case .screenshot: return "camera.viewfinder"
        case .darkMode: return "circle.lefthalf.filled"
        case .lock: return "lock.fill"
        case .keepAwake: return "cup.and.saucer.fill"
        }
    }

    /// Two of them are private calls of macOS: without them, they are not on offer.
    var isAvailable: Bool {
        switch self {
        case .screenshot, .keepAwake: return true
        case .darkMode: return Appearance.isAvailable
        case .lock: return ScreenLock.isAvailable
        }
    }
}
