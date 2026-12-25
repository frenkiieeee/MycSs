import AppKit
import SwiftUI

/// The second half of the notch's own test, with the real window and real events: gestures and
/// full screen (spec 029); the shortcuts page, the focus, the note and the mirror (spec 030).
extension NotchController {

    func runUseSelfTest(prefix: String, completion: @escaping () -> Void) {
        isSelfTesting = true
        NotchProbe.isOn = true
        setvbuf(stdout, nil, _IOLBF, 0)
        var failures = 0
        func pause(_ seconds: Double) async {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        }
        func check(_ name: String, _ passed: Bool) {
            if !passed { failures += 1 }
            print("  \(passed ? "OK  " : "FAIL") \(name)")
        }

        Task { @MainActor in
            print("== Notch use self test ==")
            let settings = AppSettings.shared
            let keys = [
                SettingKey.notchFullScreen, SettingKey.notchSwipeSides, SettingKey.notchSwipeUpDown, SettingKey.notchActionsTab,
                SettingKey.notchActions, SettingKey.notchWidgets, SettingKey.notchWidgetSelected, SettingKey.focusWork,
                SettingKey.focusRest, SettingKey.focusLongRest, SettingKey.focusRounds, SettingKey.focusQuiet,
                SettingKey.focusShortcutWork, SettingKey.focusShortcutRest,
            ]
            // As they are saved: what was never chosen stays that way.
            let usual = keys.map { UserDefaults.standard.object(forKey: $0) }
            (settings.notchFullScreen, settings.notchSwipeSides, settings.notchSwipeUpDown) = (.onHover, .song, .volume)
            enable()
            await pause(1.2)
            guard let panel else {
                print("  FAIL the notch window was not created")
                completion()
                return
            }
            await testGestures(panel, prefix, check, pause)
            await testFullScreen(prefix, check, pause)
            await testActions(panel, prefix, check, pause)
            await testFocusNoteAndMirror(panel, prefix, check, pause)
            for (key, value) in zip(keys, usual) { UserDefaults.standard.set(value, forKey: key) }

            print(failures == 0 ? "== all passed ==" : "== \(failures) FAILED ==")
            completion()
        }
    }

    typealias Check = (String, Bool) -> Void
    typealias Pause = (Double) async -> Void

    private func testGestures(_ panel: NSPanel, _ prefix: String, _ check: Check, _ pause: Pause) async {
        notch.isListening = true
        notch.open()
        await pause(0.9)
        // A synthetic event says natural scrolling is off: its signs are the wheel's.
        await scroll("music", by: 96, in: panel)
        check("two fingers to the left over the music: the next song", model.lastCommand == .next)
        await pause(0.4)
        await scroll("music", by: -96, in: panel)
        check("to the right: the previous one", model.lastCommand == .previous)
        await pause(0.4)
        let day = agenda.selectedOffset
        let level = services.gestures.levels.get(.volume, 0) ?? 0
        await scroll("music", by: 90, vertical: true, in: panel)
        let louder = services.gestures.levels.get(.volume, 0) ?? 0
        check("up: the volume rises (\(Int(level * 100)) to \(Int(louder * 100)) %) and shows",
              louder > level + 0.15 && notch.hud?.kind == .volume)
        check("... and neither the song nor the day changes", model.lastCommand == .previous && agenda.selectedOffset == day)
        capture(panel, to: "\(prefix)-1-volume.png")
        await pause(0.4)
        notch.close()
        await pause(0.9)
        await scroll("notchBody", by: -90, vertical: true, in: panel)
        let quieter = services.gestures.levels.get(.volume, 0) ?? 0
        check("down over the closed notch: it drops (to \(Int(quieter * 100)) %)", quieter < louder - 0.15 && !notch.isOpen)
        for _ in 0..<30 where notch.hud != nil { await pause(0.1) }
    }

    private func testFullScreen(_ prefix: String, _ check: Check, _ pause: Pause) async {
        let settings = AppSettings.shared
        func layout() -> NotchLayout { NotchLayout(notch: notch, geometry: geometry, hasTrack: true, display: mainDisplay) }
        notch.isListening = true
        check("with music and no full screen app, its sides show", layout().kind == .wings)

        pretendFullScreen = [mainDisplay]
        updatePresence()
        await pause(0.7)
        check("a full screen app: nothing at rest", layout().kind == .idle && panel?.isVisible == true)
        if let panel { capture(panel, to: "\(prefix)-2-quiet.png") }
        notch.hover(true, display: mainDisplay)
        await pause(1.1)
        check("... and it opens when pointed at", notch.isOpen)
        notch.close()
        await pause(0.7)

        settings.notchFullScreen = .hidden
        updatePresence()
        await pause(0.4)
        check("hidden: there is no notch window", panel?.isVisible == false && isAway)
        check("... and what arrives is left to macOS", services.notifications.isNotchAway && !MediaKeyTap.shared.isInstalled)
        toggleFromMenu()
        await pause(0.9)
        check("the menu still opens it", notch.isOpen && panel?.isVisible == true)
        toggleFromMenu()
        await pause(0.7)
        check("... and it goes again when it closes", !notch.isOpen && panel?.isVisible == false)

        pretendFullScreen = []
        updatePresence()
        await pause(0.6)
        check("out of full screen it is back, on every desktop",
              panel.map { $0.isVisible && SkyLight.shared.spaces(of: $0).count == 1 } == true && !isAway && layout().kind == .wings)
        settings.notchFullScreen = .onHover
    }

    // MARK: - Spec 030

    /// In the demo a shortcut only writes down that it was pressed: nothing opens or locks.
    private func testActions(_ panel: NSPanel, _ prefix: String, _ check: Check, _ pause: Pause) async {
        let settings = AppSettings.shared
        settings.notchActionsTab = true
        settings.notchActions = [
            QuickAction(kind: .app, value: "/System/Applications/Notes.app"), QuickAction(kind: .link, value: "https://github.com"),
        ] + QuickAction.standard
        notch.open(tab: .home)
        await pause(0.9)
        await click("tab.actions", in: panel)
        await pause(0.5)
        check("the tab of the shortcuts", notch.tab == .actions)
        capture(panel, to: "\(prefix)-3-actions.png")
        await click("action.5", in: panel)
        await pause(0.4)
        check("a switch is pressed and the notch stays", services.actions.lastRun?.systemAction == .keepAwake && notch.isOpen)
        await click("action.1", in: panel)
        await pause(0.5)
        check("a link is pressed and the notch leaves", services.actions.lastRun?.kind == .link && !notch.isOpen)
        await pause(0.5)
    }

    private func testFocusNoteAndMirror(_ panel: NSPanel, _ prefix: String, _ check: Check, _ pause: Pause) async {
        let settings = AppSettings.shared
        settings.notchWidgets = [.calendar, .timer, .focus, .note, .mirror]
        settings.focusPlan = FocusPlan()
        settings.focusQuiet = true
        (settings.focusShortcutWork, settings.focusShortcutRest) = ("", "")
        let focus = services.focus
        services.timer.reset()
        notch.open(tab: .home)
        notch.widget = .focus
        await pause(0.9)
        capture(panel, to: "\(prefix)-4-focus.png")
        await click("focus.start", in: panel)
        await pause(0.5)
        check("the focus starts", focus.isWorking && services.timer.state == .running)
        capture(panel, to: "\(prefix)-5-focus-on.png")
        await click("focus.toggle", in: panel)
        check("... pauses", services.timer.state == .paused)
        await click("focus.toggle", in: panel)
        let message = NotchNotification(id: 9, bundleID: "com.apple.MobileSMS", title: "Marta", subtitle: "", body: "Hola", date: Date())
        services.notifications.onNotification?(message)
        await pause(0.2)
        check("a message waits", focus.held.count == 1 && notch.notification == nil)
        await click("focus.skip", in: panel)
        await pause(0.4)
        check("... until the rest", focus.cycle?.phase == .rest && focus.held.isEmpty && notch.notification != nil)
        capture(panel, to: "\(prefix)-6-rest.png")
        notch.dismissNotification()
        await pause(0.8)
        await click("focus.stop", in: panel)
        await pause(0.4)
        check("... and stops", !focus.isActive && services.timer.state == .idle)

        notch.widget = .note
        await pause(0.6)
        capture(panel, to: "\(prefix)-7-note.png")
        await click("note", in: panel)
        await pause(0.5)
        check("the note opens where it can be written", NoteController.shared.isShown)
        NoteController.shared.close()
        await pause(0.4)

        notch.open(tab: .home)
        notch.widget = .mirror
        await pause(0.8)
        check("the mirror waits to be pressed", services.mirror.state == .off)
        await click("mirror", in: panel)
        await pause(0.3)
        check("... turns on", services.mirror.state == .on)
        notch.close()
        await pause(0.8)
        check("... and off when the notch closes", services.mirror.state == .off)
    }
}
