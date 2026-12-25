import AppKit

/// Checks of specs 029 and 030 that need no window, permission or network.
extension SelfTest {

    private static func check029(_ ok: Bool, _ what: String) {
        print(ok ? "  OK: \(what)" : "  !! FAIL: \(what)")
    }

    @MainActor
    static func testNotchUse() {
        testPresence()
        testSwipes()
        testActions()
        testFocus()
        testNote()
    }

    @MainActor
    private static func testPresence() {
        print("\n-- Full screen and apps (spec 029) --")
        func state(_ full: Bool, _ excluded: Bool, _ rule: AppSettings.NotchFullScreen) -> NotchPresence {
            NotchPresence(isFullScreen: full, isExcludedAppInFront: excluded, rule: rule)
        }
        check029(state(false, false, .hidden) == .shown, "without a full screen app the notch is there, whatever the rule")
        check029(state(true, false, .visible) == .shown && state(true, false, .onHover) == .quiet && state(true, false, .hidden) == .hidden,
                 "in full screen it follows the rule")
        check029(state(false, true, .visible) == .hidden, "an excluded app hides it always")

        // As the system tells it, with two displays: 4 is the Space of a full screen app.
        func entry(_ name: String, _ type: Int) -> [String: Any] {
            ["Display Identifier": name, "Current Space": ["id64": 7, "type": type], "Spaces": []]
        }
        let displays: [(CGDirectDisplayID, String)] = [(1, "AAA"), (2, "BBB")]
        check029(SkyLight.fullScreen(in: [entry("AAA", 0), entry("BBB", 4)], displays: displays) == [2],
                 "only the display with the full screen app counts")
        check029(SkyLight.fullScreen(in: [entry("Main", 4)], displays: displays) == [1, 2],
                 "without separate Spaces it is every display")
        check029(SkyLight.fullScreen(in: [["Display Identifier": "AAA"]], displays: displays).isEmpty,
                 "a list it does not understand hides nothing")

        // What it looks like.
        let notch = NotchModel()
        notch.isListening = true
        notch.quietDisplays = [1]
        for geometry in [NotchGeometry(notch: CGSize(width: 185, height: 32)), .plain()] {
            func layout(_ display: CGDirectDisplayID, timer: Bool = false) -> NotchLayout {
                NotchLayout(notch: notch, geometry: geometry, hasTrack: true, timerActive: timer, display: display)
            }
            let name = geometry.hasHardwareNotch ? "notch" : "island"
            check029(layout(1).kind == .idle && layout(1, timer: true).kind == .idle && layout(2).kind == .wings,
                     "\(name): the music and the timer hide only on that display")
            check029(layout(1).drawsBase == geometry.hasHardwareNotch, "\(name): at rest nothing is seen")
        }
        notch.showHUD(NotchHUD(kind: .volume, value: 0.5))
        check029(NotchLayout(notch: notch, geometry: .plain(), hasTrack: true, display: 1).kind == .hud,
                 "the volume still shows over a full screen app")
        notch.reset()
    }

    @MainActor
    private static func testSwipes() {
        print("\n-- Two fingers (spec 029) --")
        /// The moves that a series of (right, up) make, a hundredth of a second apart.
        func moves(_ steps: [(CGFloat, CGFloat)], began: Bool = true, gap: TimeInterval = 0.01) -> [SwipeTracker.Move] {
            var tracker = SwipeTracker()
            return steps.enumerated().compactMap { index, step in
                tracker.move(Fingers(right: step.0, up: step.1, began: began && index == 0, time: Double(index) * gap))
            }
        }
        check029(moves(Array(repeating: (-6, 1), count: 30)) == [.left], "a long swipe to the left is one step")
        check029(moves(Array(repeating: (6, 1), count: 30)) == [.right], "and to the right")
        check029(moves(Array(repeating: (3, 0), count: 6)).isEmpty, "a touch to the side does nothing")
        let up = moves(Array(repeating: (1, 5), count: 10))
        check029(up.count == 9 && up.allSatisfy { $0 == .level(5) }, "up and down follows the fingers")
        check029(!moves(Array(repeating: (0, 5), count: 4) + Array(repeating: (-30, 0), count: 6)).contains(.left),
                 "changing the volume never skips a song")
        check029(moves(Array(repeating: (-50, 0), count: 3), began: false, gap: 0.5) == [.left, .left, .left],
                 "a wheel makes another step after a pause")

        let gestures = NotchGestures(demo: true)
        let notch = NotchModel()
        let before = AppSettings.shared.notchSwipeUpDown
        SettingsOverride.values = [SettingKey.notchSwipeUpDown: "volume"]
        let model = LyricsViewModel()
        for index in 0..<27 {
            gestures.move(Fingers(right: 0, up: 5, began: index == 0, time: Double(index) * 0.01), notch: notch, model: model, display: 1)
        }
        let level = gestures.levels.get(.volume, 1) ?? 0
        check029(abs(level - 1) < 0.001 && notch.hud?.kind == .volume, "half the range up takes the volume from 50 to 100 %")
        SettingsOverride.values = [SettingKey.notchSwipeUpDown: "nothing"]
        for index in 0..<10 {
            gestures.move(Fingers(right: 0, up: -9, began: index == 0, time: 1 + Double(index) * 0.01), notch: notch, model: model, display: 1)
        }
        check029(gestures.levels.get(.volume, 1) == level, "turned off, it moves nothing")
        SettingsOverride.values = nil
        check029(AppSettings.shared.notchSwipeUpDown == before, "the setting is as it was")
        notch.reset()
    }

    // MARK: - Spec 030

    @MainActor
    private static func testActions() {
        print("\n-- The shortcuts page (spec 030) --")
        check029(QuickAction.link(from: " github.com/apple ") == "https://github.com/apple", "an address is made whole")
        check029(QuickAction.link(from: "http://localhost:3000") == "http://localhost:3000", "a local one is kept")
        let wrong = ["", "hola", "hola mundo.com", "file:///etc/hosts", "javascript:alert(1)", "applescript://x", "nadie-tiene-esto://a"]
        check029(wrong.allSatisfy { QuickAction.link(from: $0) == nil }, "what is not a web address is refused")

        let list = [
            QuickAction(kind: .app, value: "/System/Applications/Notes.app"), QuickAction(kind: .link, value: "https://www.github.com"),
            QuickAction(kind: .shortcut, value: "Luces; rm"), QuickAction(kind: .system, value: "lock"),
        ]
        let data = try? JSONEncoder().encode(list)
        check029(QuickAction.decode(data) == list, "they are saved and read in the same order")
        check029(QuickAction.decode(Data("{".utf8)) == nil, "a broken setting is not read")
        check029(list[1].title == "github.com" && list[3].title == "Bloquear" && !list[0].title.hasSuffix(".app"), "each has its name")

        SettingsOverride.values = [SettingKey.notchActions: nil]
        let first = AppSettings.shared.notchActions
        check029(first.count == 4 && first == AppSettings.shared.notchActions, "the ones it comes with are the same on each read")
        SettingsOverride.values = nil

        SettingsOverride.values = data.map { [SettingKey.notchActions: $0] }
        let model = ActionsModel(demo: true)
        check029(model.actions.count == (ScreenLock.isAvailable ? 4 : 3), "the page shows what this macOS can do")
        SettingsOverride.values = nil
        check029(model.run(list[1]) && !model.run(QuickAction(kind: .system, value: "keepAwake")),
                 "opening something closes the notch, and a switch leaves it open")
    }

    @MainActor
    private static func testFocus() {
        print("\n-- The focus (spec 030) --")
        SettingsOverride.values = [
            SettingKey.focusWork: 25, SettingKey.focusRest: 5, SettingKey.focusLongRest: 15, SettingKey.focusRounds: 2,
            SettingKey.focusQuiet: true, SettingKey.focusShortcutWork: "On", SettingKey.focusShortcutRest: "Off",
        ]
        defer { SettingsOverride.values = nil }
        let timer = TimerModel()
        let focus = FocusModel(timer: timer, demo: true)
        var said: [NotchNotification] = [], ran: [String] = []
        focus.onNotice = { said.append($0) }
        focus.runShortcut = { ran.append($0) }
        func message(_ app: String) -> NotchNotification {
            NotchNotification(id: 1, bundleID: "com.example.\(app)", title: app, subtitle: "", body: "", date: Date())
        }
        check029(!focus.timerFinished() && !focus.holds(message("a")), "without a focus the timer and what arrives are as always")

        focus.start()
        check029(timer.state == .running && timer.total == 1500 && ran == ["On"], "it starts with the work, and runs the Shortcut")
        check029(focus.holds(message("a")) && focus.holds(message("b")) && focus.holds(message("a")), "what arrives is kept")
        let charger = NotchNotification(id: 2, bundleID: "", title: "", subtitle: "", body: "", date: Date(), kind: "power")
        let battery = NotchNotification(id: 2, bundleID: "", title: "", subtitle: "", body: "", date: Date(), kind: "battery")
        check029(focus.silences(charger) && !focus.silences(battery), "the Mac is quiet too, but not about its battery")

        check029(focus.timerFinished() && focus.cycle?.phase == .rest && timer.total == 300 && focus.today == 1, "then the rest, and one more today")
        check029(said.count == 2 && said.last?.kind == "focusHeld" && said.last?.accessory == "3" && focus.held.isEmpty,
                 "what arrived is told in one notice")
        check029(ran == ["On", "Off"] && !focus.holds(message("a")), "... and the rest is not quiet")
        _ = focus.timerFinished()
        check029(focus.cycle?.round == 2 && focus.isWorking, "the second round")
        _ = focus.timerFinished()
        check029(focus.cycle?.phase == .longRest && timer.total == 900, "after the last one, the long rest")
        _ = focus.timerFinished()
        check029(focus.cycle == nil && timer.state == .idle && focus.today == 2 && said.last?.kind == "focus", "and it ends")
        check029(ran == ["On", "Off", "On", "Off"], "each Shortcut ran once per stretch")

        focus.start()
        focus.skip()
        check029(focus.today == 2 && focus.cycle?.phase == .rest, "work cut short is not counted")
        focus.stop()
        focus.start()
        ran = []
        timer.reset()
        check029(focus.cycle == nil && ran == ["Off"], "stopping the timer stops the focus, and turns off what it turned on")

        let calendar = Calendar(identifier: .gregorian)
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        var day = FocusDay(stored: nil, now: now, calendar: calendar)
        day.count = 3
        check029(FocusDay(stored: day.stored, now: now, calendar: calendar).count == 3
                 && FocusDay(stored: day.stored, now: now.addingTimeInterval(86_400), calendar: calendar).count == 0
                 && FocusDay(stored: "x", now: now, calendar: calendar).count == 0, "the count is of today only")
        let one = FocusModel.summary(of: [message("Mail")])
        check029(one.title == "1 aviso guardado" && one.body == "com.example.Mail", "one alert is said in singular")
    }

    @MainActor
    private static func testNote() {
        print("\n-- The note (spec 030) --")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("mycss-note-\(UUID().uuidString)")
        let file = folder.appendingPathComponent("note.txt")
        defer { try? FileManager.default.removeItem(at: folder) }
        let note = NoteModel(file: file)
        check029(note.text.isEmpty, "it starts empty")
        note.text = "Comprar pan\nñandú 🎧"
        note.save()
        check029(NoteModel(file: file).text == note.text, "it is read back as it was written")
        let mode = (try? FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions]) as? Int
        check029(mode == 0o600, "only the user can read the file")
    }
}
