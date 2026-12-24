import AppKit
import ApplicationServices

/// Closes the system's banner of a notification that the notch already shows
/// (spec 012, ADR 003). Experimental.
///
/// macOS draws the banner in its `NotificationCenter` process and no app can stop
/// it from appearing; but with **Accessibility** another app can press the banner's
/// own «Close» action once it is there, which is what this does. The banner is
/// found by its subrole (`AXNotificationCenter…`) or by having a close action, and
/// is only closed when its text matches the notification, so another one that
/// happens to be on screen is left alone. It is looked for during a few seconds,
/// because the banner is drawn a moment after the notification is written.
///
/// Closing it also takes it out of Notification Centre; the notch keeps it in its
/// history. The tree of the banner changes between versions of macOS: every attempt
/// leaves a line in the log, and `--banner-probe` prints the tree to adjust it.
@MainActor
final class SystemBannerCloser {

    /// Words the close action is called by, in the languages a Mac is likely to use.
    nonisolated static let closeWords = ["close", "cerrar", "fermer", "schließen", "clear", "borrar", "chiudi", "fechar", "sluiten", "閉じる", "关闭", "닫기", "закрыть"]

    /// Each with the moment it stops being looked for.
    private var pending: [(notification: NotchNotification, until: Date)] = []
    private var task: Task<Void, Never>?

    /// How long the banner of each one is looked for.
    private static let patience: TimeInterval = 3

    /// Starts looking for the banner of a notification.
    func close(matching notification: NotchNotification) {
        guard AXIsProcessTrusted() else {
            Log.line("banner: cannot close the system's banner without Accessibility")
            return
        }
        pending.append((notification, Date().addingTimeInterval(Self.patience)))
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled, let self, !self.pending.isEmpty {
                // One closed: the others get their time again, since a stack shows them
                // one after another.
                if self.sweep() {
                    let until = Date().addingTimeInterval(Self.patience)
                    for index in self.pending.indices { self.pending[index].until = until }
                }
                let now = Date()
                for missed in self.pending where missed.until < now {
                    // What the Mac says itself may have no banner at all.
                    if missed.notification.symbolName == nil {
                        Log.line("banner: no banner found for \(missed.notification.appName) (run --banner-probe to see the tree)")
                    }
                }
                self.pending.removeAll { $0.until < now }
                try? await Task.sleep(nanoseconds: 80_000_000)
            }
            self?.task = nil
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        pending.removeAll()
    }

    // MARK: - Looking

    /// One look at the banners on screen; true when one was closed.
    private func sweep() -> Bool {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first
        else { return false }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.25)
        let windows = Self.children(root, kAXWindowsAttribute)
        var closedAny = false
        for window in windows {
            for banner in Self.banners(in: window, depth: 0) {
                let text = Self.text(of: banner).lowercased()
                guard let index = pending.firstIndex(where: { Self.matches($0.notification, text: text) }) else { continue }
                if Self.pressClose(banner) {
                    Log.line("banner: closed the system's banner of \(pending[index].notification.appName)")
                    pending.remove(at: index)
                    closedAny = true
                }
            }
        }
        return closedAny
    }

    /// Whether a banner's text is this notification's. One short fragment is not enough
    /// ("ok" is inside many texts): two of its fields, or one and the app's name, or one
    /// long enough to be its own.
    nonisolated static func matches(_ notification: NotchNotification, text: String) -> Bool {
        let fields = [notification.title, notification.body, notification.subtitle]
            .map { String($0.prefix(40)).lowercased().trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 2 }
        let hits = fields.filter { text.contains($0) }
        guard !hits.isEmpty else { return false }
        if hits.count >= 2 || hits.contains(where: { $0.count >= 8 }) { return true }
        if fields.count == 1, hits[0].count >= 4 { return true }
        let app = notification.appName.lowercased()
        return notification.symbolName == nil && app.count >= 3 && text.contains(app)
    }

    /// Whether an action name or its description says "close".
    nonisolated static func isClose(_ name: String, description: String) -> Bool {
        let haystack = (name + " " + description).lowercased()
        return closeWords.contains { haystack.contains($0) }
    }

    /// The elements that look like a banner: the `AXNotificationCenter…` subroles,
    /// or anything with a close action that is not a widget.
    private static func banners(in element: AXUIElement, depth: Int) -> [AXUIElement] {
        guard depth < 9 else { return [] }
        let subrole = string(element, kAXSubroleAttribute) ?? ""
        let identifier = string(element, kAXIdentifierAttribute) ?? ""
        if identifier.hasPrefix("widget-") { return [] }
        if subrole.hasPrefix("AXNotificationCenter") {
            // A collapsed stack of one app with its own close or clear action is closed
            // whole; otherwise what is inside it is looked at.
            if !subrole.hasSuffix("Stack") || closeAction(element) != nil { return [element] }
        }
        if closeAction(element) != nil, depth > 0 { return [element] }
        return children(element, kAXChildrenAttribute).flatMap { banners(in: $0, depth: depth + 1) }
    }

    private static func closeAction(_ element: AXUIElement) -> String? {
        var names: CFArray?
        guard AXUIElementCopyActionNames(element, &names) == .success, let list = names as? [String] else { return nil }
        for name in list {
            var description: CFString?
            AXUIElementCopyActionDescription(element, name as CFString, &description)
            if isClose(name, description: (description as String?) ?? "") { return name }
        }
        return nil
    }

    /// Presses the close action, or a close button inside the banner.
    private static func pressClose(_ banner: AXUIElement) -> Bool {
        if let action = closeAction(banner) {
            return AXUIElementPerformAction(banner, action as CFString) == .success
        }
        for child in children(banner, kAXChildrenAttribute) {
            let role = string(child, kAXRoleAttribute) ?? ""
            let label = [string(child, kAXDescriptionAttribute), string(child, kAXTitleAttribute)]
                .compactMap { $0 }.joined(separator: " ")
            if role == kAXButtonRole as String, isClose("", description: label) {
                return AXUIElementPerformAction(child, kAXPressAction as CFString) == .success
            }
            if pressClose(child) { return true }
        }
        return false
    }

    /// All the text of an element and what is inside it.
    private static func text(of element: AXUIElement, depth: Int = 0) -> String {
        guard depth < 6 else { return "" }
        var parts: [String] = []
        for attribute in [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute] {
            if let value = string(element, attribute), !value.isEmpty { parts.append(value) }
        }
        for child in children(element, kAXChildrenAttribute) {
            parts.append(text(of: child, depth: depth + 1))
        }
        return parts.joined(separator: " ")
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func children(_ element: AXUIElement, _ attribute: String) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return [] }
        return value as? [AXUIElement] ?? []
    }
}
