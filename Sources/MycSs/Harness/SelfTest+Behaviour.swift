import SwiftUI
import AppKit
import JavaScriptCore

/// Checks of specs 012, 013 and 014 that need no player, permission or network:
/// the drag of files, the notification rules and the banner matching, the stale
/// cover URL, the order of the players, and the browser's page scripts, which run
/// here in JavaScriptCore against a page made of stubs.
extension SelfTest {

    private static func report(_ ok: Bool, _ what: String) {
        print(ok ? "  OK: \(what)" : "  !! FAIL: \(what)")
    }

    @MainActor
    static func testBehaviour() async {
        testDragTracker()
        testNotificationRules()
        await testStaleCover()
        testPlayerOrder()
        testBrowserScripts()
        testFirefoxFamily()
        testNotificationHistory()
        testNotchStartsAtTheBeginning()
        await testPlayModes()
        testSystemEvents()
        testClipboardImages()
        testTimerLayout()
        testSurfaces()
        testPlainScreens()
        await testSync()
        await testEnergy()
        testLanguage()
        testNotchUse()
        testNotificationQueue()
        testIslandSettings()
        testQuickAdd()
    }

    // MARK: - Spec 015

    @MainActor
    private static func testNotificationHistory() {
        print("\n-- Notification history (spec 015) --")
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("mycss-history-\(getpid()).json")
        NotificationHistoryStore.overrideURL = file
        defer { NotificationHistoryStore.overrideURL = nil; try? FileManager.default.removeItem(at: file) }

        let one = NotchNotification(id: 1, bundleID: "com.apple.MobileSMS", title: "Marta", subtitle: "", body: "Hola", date: Date())
        let two = NotchNotification(id: 2, bundleID: "com.apple.mail", title: "Factura", subtitle: "", body: "PDF", date: Date())
        NotificationHistoryStore.save([two, one])
        let back = NotificationHistoryStore.load()
        report(back.map(\.id) == [2, 1] && back.first?.body == "PDF", "the history is read back as it was saved")
        let mode = (try? FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int) ?? 0
        report(mode == 0o600, "the file can only be read by the user")

        let many = (0..<80).map { NotchNotification(id: Int64($0), bundleID: "x", title: "t", subtitle: "", body: "b", date: Date()) }
        NotificationHistoryStore.save(many)
        report(NotificationHistoryStore.load().count == NotificationHistoryStore.limit, "it keeps at most \(NotificationHistoryStore.limit)")

        let model = NotificationsModel()
        model.logsChanges = false
        NotificationHistoryStore.save([two, one])
        let defaults = UserDefaults.standard
        let keep = defaults.object(forKey: SettingKey.notchNotificationKeepHistory)
        defer { defaults.set(keep, forKey: SettingKey.notchNotificationKeepHistory) }
        defaults.removeObject(forKey: SettingKey.notchNotificationKeepHistory)
        model.start()
        report(model.history.map(\.id) == [2, 1], "starting brings the last ones back")
        model.open(two)
        report(model.history.map(\.id) == [1], "opening one takes it out of the history")
        model.remove(one)
        report(model.history.isEmpty, "one can be removed")
        model.stop()
        NotificationHistoryStore.erase()
        report(NotificationHistoryStore.load().isEmpty, "turning the memory off erases the file")
    }

    @MainActor
    private static func testNotchStartsAtTheBeginning() {
        print("\n-- The notch opens at the start (spec 018) --")
        let settings = AppSettings.shared
        let widgets = settings.notchWidgets
        let remembered = settings.notchWidgetSelected
        defer { settings.notchWidgetSelected = remembered }

        let notch = NotchModel()
        notch.tab = .shelf
        notch.widget = widgets.last ?? .calendar
        notch.open()
        report(notch.tab == .home, "it opens on the home page, not on the shelf it was left on")
        report(notch.widget == (widgets.first ?? .calendar), "and on the first widget")
        notch.close()
        notch.open(tab: .shelf)
        report(notch.tab == .shelf, "unless whoever opens it asks for another page")
        notch.close()
        notch.open()
        report(notch.tab == .home, "the next time it starts over again")
    }

    /// A player that only records what it is told, for the engine's switches.
    private final class RecordingPlayer: PlayerSource {
        var id: NowPlaying.Source { .spotify }
        var sent: [PlayerCommand] = []
        var modes = PlayModes()
        func readPosition(completion: @escaping (PlayerSnapshot) -> Void) {}
        func readTrack(completion: @escaping (PlayerTrackMetadata) -> Void) {}
        func artworkURL() -> String? { nil }
        func send(_ command: PlayerCommand) { sent.append(command) }
        func playModes() -> PlayModes? { modes }
    }

    @MainActor
    private static func testPlayModes() async {
        print("\n-- Shuffle and repeat --")
        var modes = PlayModes()
        report(modes.nextRepeat(supportsOne: false) == .all, "repeat goes from off to all")
        modes.repeatMode = .all
        report(modes.nextRepeat(supportsOne: false) == .off, "Spotify goes back to off (it has no repeat one)")
        report(modes.nextRepeat(supportsOne: true) == .one, "Music goes on to repeat one")
        modes.repeatMode = .one
        report(modes.nextRepeat(supportsOne: true) == .off, "and then back to off")

        let shuffleSpotify = AppleScriptValue.body(for: .toggleShuffle, app: "Spotify")
        let repeatMusic = AppleScriptValue.body(for: .toggleRepeat, app: "Music")
        report(shuffleSpotify == "set shuffling to not shuffling", "Spotify's shuffle is its own switch")
        report(repeatMusic.contains("song repeat") && repeatMusic.contains("one"), "Music's repeat cycles off, all and one")
        report(AppleScriptValue.body(for: .next, app: "Spotify") == "next track", "the other commands are as they were")

        let player = RecordingPlayer()
        let engine = SyncEngine(source: player)
        await engine.perform(.toggleShuffle)
        await engine.perform(.toggleRepeat)
        let moved = await engine.modes
        report(moved.shuffle && moved.repeatMode == .all, "pressing moves the switch at once, before the player answers")
        report(player.sent == [.toggleShuffle, .toggleRepeat], "and sends the command to the player")
    }

    @MainActor
    private static func testSystemEvents() {
        print("\n-- The Mac's own events (spec 019) --")
        let unplugged = PowerState(onAC: false, percent: 64, isCharging: false, isCharged: false, minutesToFull: nil)
        let plugged = PowerState(onAC: true, percent: 64, isCharging: true, isCharged: false, minutesToFull: 75)
        report(PowerWatcher.event(from: nil, to: plugged) == nil, "the first reading says nothing")
        let charging = PowerWatcher.event(from: unplugged, to: plugged)
        report(charging?.title == "Cargando" && charging?.accessory == "64 %" && charging?.symbolName == "bolt.fill",
               "plugging in says it is charging, with the percent")
        report(charging?.body == "Llena en 1 h 15 min", "and how long it takes: \(charging?.body ?? "-")")
        report(PowerWatcher.event(from: plugged, to: unplugged)?.title == "Sin cargador", "unplugging says so")
        var steady = plugged; steady.percent = 65
        report(PowerWatcher.event(from: plugged, to: steady) == nil, "a percent more is not an event")
        var full = plugged; full.percent = 100; full.isCharged = true
        report(PowerWatcher.event(from: plugged, to: full)?.title == "Batería cargada", "reaching full says so")
        report(PowerWatcher.event(from: unplugged, to: full)?.symbolName == "battery.100percent.bolt",
               "plugging in when it is already full does not say it is charging")

        let a = AudioDeviceWatcher.Device(uid: "a", name: "AirPods Pro de Frank")
        let b = AudioDeviceWatcher.Device(uid: "b", name: "JBL Flip")
        let change = AudioDeviceWatcher.difference(from: ["a": a], to: ["b": b])
        report(change.connected == [b] && change.gone == [a], "a device that came and one that went are told apart")
        report(AudioDeviceWatcher.difference(from: ["a": a], to: ["a": a]).connected.isEmpty, "no change, no event")

        report(BluetoothAccessory.guess(name: "AirPods Pro de Frank").symbol == "airpodspro", "AirPods Pro are known by name")
        report(BluetoothAccessory.guess(name: "AirPods Max").symbol == "airpodsmax", "so are the Max")
        report(BluetoothAccessory.guess(name: "JBL Flip 6").symbol == "hifispeaker.fill", "a speaker has its own symbol")
        report(BluetoothAccessory.guess(name: "WH-1000XM5").symbol == "headphones", "and any other headphones, the plain ones")

        let json = """
        {"SPBluetoothDataType":[{"device_connected":[{"AirPods de Frank":{"device_productID":"0x2013","device_vendorID":"0x004C",
        "device_batteryLevelLeft":"100%","device_batteryLevelRight":"96%","device_batteryLevelCase":"85%"}}]}]}
        """
        let found = BluetoothAccessory.parse(profiler: Data(json.utf8), name: "AirPods de Frank")
        report(found?.model == "AirPods (3.ª gen.)" && found?.symbol == "airpods.gen3", "the model comes from the system's report")
        report(found?.left == 100 && found?.right == 96 && found?.caseLevel == 85, "with the battery of each earbud and the case")
        report(found?.batteryText == "Izq. 100 % · Der. 96 % · Estuche 85 %", "written out: \(found?.batteryText ?? "-")")
        report(found?.lowest == 96, "the lowest one is the one the notch shows")
        report(BluetoothAccessory.parse(profiler: Data(json.utf8), name: "Otro") == nil, "a device that is not in the report is not made up")
        if let found {
            let event = SystemEventsModel.connectedEvent(for: found, id: 1)
            report(event.title == "AirPods de Frank" && event.body == "Izq. 100 % · Der. 96 % · Estuche 85 %" && event.accessory == "96 %" && event.tint == "blue",
                   "the connection event carries the name and the battery of each earbud and the case")
        }
        for symbol in ["airpods", "airpods.gen3", "airpods.gen4", "airpodspro", "airpodsmax", "bolt.fill", "bolt.slash.fill",
                       "battery.100percent.bolt", "hifispeaker.fill", "headphones", "homepod.fill", "beats.headphones", "car.fill"] {
            if NSImage(systemSymbolName: symbol, accessibilityDescription: nil) == nil { report(false, "the symbol \(symbol) exists") }
        }
        // What this Mac says right now, for whoever runs it.
        let battery = PowerWatcher.read()
        print("  (information) battery: \(battery.map { "\($0.percent) %, \($0.onAC ? "AC" : "battery")" } ?? "none")")
        print("  (information) Bluetooth audio devices: \(AudioDeviceWatcher.bluetoothOutputs().count)")
    }

    @MainActor
    private static func testClipboardImages() {
        print("\n-- Clipboard pictures --")
        let board = NSPasteboard(name: NSPasteboard.Name("mycss.selftest.\(getpid())"))
        defer { board.releaseGlobally() }
        let image = NSImage(size: NSSize(width: 40, height: 20), flipped: false) { rect in
            NSColor.systemPink.setFill(); rect.fill(); return true
        }
        board.clearContents()
        board.writeObjects([image])
        let entry = ClipboardModel.imageEntry(from: board)
        report(entry?.isImage == true, "a picture on the pasteboard becomes an entry")
        report(entry?.preview.hasPrefix("Imagen") == true, "its line says what it is: \(entry?.preview ?? "-")")
        report((entry?.thumbnail?.size.width ?? 999) <= 320, "the list and the preview get a smaller copy")

        board.clearContents()
        board.setString("https://example.com/a.png", forType: .string)
        report(ClipboardModel.imageEntry(from: board) == nil, "text alone is not a picture")

        let model = ClipboardModel(demo: false)
        if let entry { model.remember(entry); model.remember(entry) }
        report(model.entries.count == 1, "the same picture twice is kept once")
        model.remember(ClipboardModel.Entry(text: "hola"))
        report(model.entries.count == 2 && model.entries.first?.isImage == false, "text and pictures share the list")
        if let entry { model.hover(entry, true) }
        let shown = model.entries.first(where: \.isImage)
        if let shown { model.hover(shown, true) }
        report(model.hoveredImage?.isImage == true, "pointing at a picture asks for its preview")
        if let shown { model.hover(shown, false) }
        report(model.hoveredImage == nil, "moving away closes it")
        model.clear()
        report(model.entries.isEmpty, "«Limpiar» empties it")
    }

    @MainActor
    private static func testPlainScreens() {
        print("\n-- Screens without a notch (spec 017) --")
        let defaults = UserDefaults.standard
        let keys = StyleDomain.notch.keys
        let saved = keys.reduce(into: [String: Any]()) { if let v = defaults.object(forKey: $1) { $0[$1] = v } }
        defer { for key in keys { if let v = saved[key] { defaults.set(v, forKey: key) } else { defaults.removeObject(forKey: key) } } }
        for key in keys { defaults.removeObject(forKey: key) }
        let settings = AppSettings.shared
        let notch = NotchModel()

        let hardware = NotchGeometry(notch: CGSize(width: 185, height: 32))
        let pill = NotchGeometry.plain(menuBar: 24)
        report(hardware.hasHardwareNotch && !pill.hasHardwareNotch, "a screen with a cut-out is told from one without")
        report(!hardware.isRound && hardware.topInset == 0 && hardware.contentGap == 185,
               "a notch keeps its cut-out: not an island, no inset, the sides keep clear of it")

        // The default: a mini island inside the menu bar, visible at rest.
        report(pill.isPill && pill.isRound && !pill.isIsland && pill.contentGap == 22,
               "without a notch the default is a mini island")
        report(pill.topInset == 2 && pill.notch.height == 20 && pill.topInset + pill.notch.height <= pill.menuBar,
               "it sits inside the menu bar, not under it")
        report(pill.panelSize.height == hardware.panelSize.height + pill.topInset, "and needs no room under the bar")
        let resting = NotchLayout(notch: notch, geometry: pill, hasTrack: false)
        report(!pill.restsHidden && resting.kind == .idle && resting.body == CGSize(width: 110, height: 20) && resting.ear == 0,
               "it is visible at rest, a small round pill: \(Int(resting.body.width)) x \(Int(resting.body.height))")
        let pillMusic = NotchLayout(notch: { let n = NotchModel(); n.isListening = true; return n }(), geometry: pill, hasTrack: true)
        report(pillMusic.kind == .wings && pillMusic.body.height == 20 && pillMusic.body.width >= resting.body.width,
               "music keeps it at least as wide, and the cover and bars fit inside")
        let pillNotification = { () -> NotchLayout in
            let n = NotchModel()
            n.showNotification(NotchNotification(id: 1, bundleID: "x", title: "t", subtitle: "", body: "b", date: Date()), for: 30)
            return NotchLayout(notch: n, geometry: pill, hasTrack: false)
        }()
        report(pillNotification.kind == .notification && pillNotification.body.height > 20, "a notification drops it down into an island")

        // The island's outline: its radius is animated, and never beyond a capsule.
        var outline = IslandShape(radius: 24)
        let capsule = outline.path(in: CGRect(x: 0, y: 0, width: 110, height: 20)).boundingRect
        report(capsule.size == CGSize(width: 110, height: 20), "the island outline keeps the size it is given")
        outline.animatableData = 6
        report(outline.radius == 6, "and its corner radius is what the spring animates")
        report(IslandShape(radius: 24).path(in: CGRect(x: 0, y: 0, width: 110, height: 20)).boundingRect.height == 20,
               "a radius larger than the pill is held at a capsule, not a distorted shape")

        // Hanging from the top edge like a notch, when asked for.
        settings.notchPlainStyle = .attached
        settings.notchPlainRest = .hidden
        let attached = NotchGeometry.plain(menuBar: 24)
        report(!attached.isRound && attached.topInset == 0 && attached.notch.height == 24,
               "pegada arriba it has the height of the menu bar, like a notch")
        report(NotchLayout(notch: notch, geometry: attached, hasTrack: false).body == CGSize(width: 110, height: 24)
               && attached.restsHidden, "and it can rest hidden, with a zone in the bar to point at")

        // The floating island, when asked for.
        settings.notchPlainStyle = .island
        let island = NotchGeometry.plain(menuBar: 24)
        report(island.isIsland && island.topInset == 30, "the island hangs under the menu bar")
        let rest = NotchLayout(notch: notch, geometry: island, hasTrack: false)
        report(rest.kind == .idle && rest.body.height == 0, "hidden, it has no height: nothing under the bar to point at by mistake")
        let music = NotchLayout(notch: { let n = NotchModel(); n.isListening = true; return n }(), geometry: island, hasTrack: true)
        report(music.kind == .wings && music.body.width >= island.notch.width && music.body.width < 200
                && music.body.height == 30 && music.ear == 0,
               "music makes a compact island: \(Int(music.body.width)) x \(Int(music.body.height))")
        report(island.panelSize.height == hardware.panelSize.height + island.topInset, "the window has room for the gap under the bar")

        settings.notchPlainStyle = .attached
        settings.notchPlainRest = .visible
        report(NotchLayout(notch: notch, geometry: attached, hasTrack: false).body == attached.notch, "it can stay visible at rest")

        settings.notchPlainWidth = 10
        report(settings.notchPlainWidth == 70, "the zone keeps a usable width")
        report(Set(StyleDomain.notch.keys).isSuperset(of: [SettingKey.notchPlainStyle, SettingKey.notchPlainRest, SettingKey.notchPlainWidth]),
               "a custom style saves these too")
    }

    @MainActor
    private static func testSurfaces() {
        print("\n-- Notch surfaces (spec 016) --")
        let defaults = UserDefaults.standard
        let keys = StyleDomain.notch.keys
        let saved = keys.reduce(into: [String: Any]()) { if let v = defaults.object(forKey: $1) { $0[$1] = v } }
        defer { for key in keys { if let v = saved[key] { defaults.set(v, forKey: key) } else { defaults.removeObject(forKey: key) } } }
        for key in keys { defaults.removeObject(forKey: key) }

        let settings = AppSettings.shared
        report(settings.notchSurface == .solid && settings.notchCorner == 1 && settings.notchTimerStyle == .presets,
               "the defaults are the notch of always: solid, round as before, four buttons")
        settings.notchGlass = 5
        settings.notchCorner = 0
        report(settings.notchGlass == 0.95 && settings.notchCorner == 0.7, "transparency and corners are kept in range")

        NotchLook.island.apply(to: settings)
        report(settings.notchSurface == .tinted && settings.notchAccent == .amber && settings.notchTimerStyle == .ruler,
               "«Isla» is tinted glass in amber with the ruler")
        NotchLook.glass.apply(to: settings)
        report(settings.notchSurface == .glass && settings.notchTimerStyle == .presets, "«Cristal» leaves nothing of the island behind")
        NotchLook.sober.apply(to: settings)
        report(settings.notchSurface == .solid && settings.notchCorner == 1, "going back to a solid look clears the glass")

        let tinted = AppSettings.NotchAccent.allCases.filter { [.amber, .sky, .rose].contains($0) }
        report(tinted.count == 3, "the new accents exist")
        report(Set(StyleDomain.notch.keys).isSuperset(of: [SettingKey.notchSurface, SettingKey.notchGlass, SettingKey.notchCorner, SettingKey.notchTimerStyle]),
               "a custom style saves the surface too")

        report(TimerRuler.minutes(from: 25, translation: -90) == 35, "dragging the ruler left raises the time")
        report(TimerRuler.minutes(from: 25, translation: 90) == 15, "and right lowers it")
        report(TimerRuler.minutes(from: 2, translation: 900) == 1 && TimerRuler.minutes(from: 170, translation: -900) == 180,
               "the ruler stops at 1 and 180 minutes")
    }

    @MainActor
    private static func testTimerLayout() {
        print("\n-- Timer under the notch --")
        let geometry = NotchGeometry(notch: CGSize(width: 190, height: 32))
        let notch = NotchModel()
        let idle = NotchLayout(notch: notch, geometry: geometry, hasTrack: false, timerActive: false)
        let running = NotchLayout(notch: notch, geometry: geometry, hasTrack: false, timerActive: true)
        report(running.kind == .timer && running.body.height > idle.body.height, "a running timer drops a row under the notch")
        report(running.body.width >= geometry.notch.width + 120 * NotchGeometry.closedScale, "and the row is wide enough for the time")
    }

    // MARK: - Spec 013

    @MainActor
    private static func testDragTracker() {
        print("\n-- Dragging files (spec 013) --")
        var count = 10
        var down = false
        var files = true
        let tracker = DragTracker()
        tracker.pasteboardCount = { count }
        tracker.buttonDown = { down }
        tracker.hasFiles = { files }

        // An old drag left files on the pasteboard; a click and hold is not a drag.
        down = true
        tracker.pressed()
        report(!tracker.update(), "a click and hold with old files on the pasteboard is not a drag")
        // The drag writes the pasteboard after the press.
        count += 1
        report(tracker.update(), "files written after the press are a drag")
        down = false
        report(!tracker.update(), "letting go ends it")
        // A press the monitor missed: the first tick notes the pasteboard as old.
        down = true
        report(!tracker.update(), "a missed press still does not take old files for a drag")
        count += 1
        files = false
        report(!tracker.update(), "a drag of something that is not files does not count")
        down = false
        tracker.update()
    }

    // MARK: - Spec 012

    @MainActor
    private static func testNotificationRules() {
        print("\n-- Notification rules (spec 012) --")
        let settings = AppSettings.shared
        let keys = [SettingKey.notchNotificationRules, SettingKey.notchNotificationDefault]
        let stored = keys.map { ($0, UserDefaults.standard.object(forKey: $0)) }
        defer {
            for (key, value) in stored {
                if let value { UserDefaults.standard.set(value, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) }
            }
        }
        UserDefaults.standard.removeObject(forKey: SettingKey.notchNotificationRules)
        settings.notchNotificationDefault = .both
        report(settings.notificationRule(for: "com.test.app") == .both, "an app without a rule follows the default")
        settings.setNotificationRule(.notch, for: "com.test.app")
        report(settings.notificationRule(for: "com.test.app") == .notch, "an app keeps its own rule")
        settings.notchNotificationDefault = .system
        report(settings.notificationRule(for: "com.test.app") == .notch && settings.notificationRule(for: "com.other") == .system,
               "changing the default moves only the apps without a rule")
        settings.setNotificationRule(.system, for: "com.test.app")
        report(settings.notchNotificationRules["com.test.app"] == nil, "a rule equal to the default is not stored")

        let message = NotchNotification(id: 1, bundleID: "net.whatsapp.WhatsApp", title: "Marta", subtitle: "", body: "¿Comemos hoy?", date: Date())
        report(SystemBannerCloser.matches(message, text: "whatsapp marta ¿comemos hoy? now"), "a banner with the notification's text is its banner")
        report(!SystemBannerCloser.matches(message, text: "mail factura adjunto"), "another banner is left alone")
        report(SystemBannerCloser.isClose("Name:Cerrar\nTarget:0x0", description: "")
               && SystemBannerCloser.isClose("AXPress", description: "Close")
               && !SystemBannerCloser.isClose("AXPress", description: "Show Details"),
               "the close action is told apart in Spanish and English")

        // Several in a row from one app are counted.
        let notch = NotchModel()
        notch.showNotification(message, for: 30)
        notch.showNotification(NotchNotification(id: 2, bundleID: message.bundleID, title: "Marta", subtitle: "", body: "¿Sí?", date: Date()), for: 30)
        let counted = notch.notificationCount == 2
        notch.showNotification(NotchNotification(id: 3, bundleID: "com.apple.mail", title: "Factura", subtitle: "", body: "", date: Date()), for: 30)
        report(counted && notch.notificationCount == 2 && notch.notificationsWaiting == 1, "several from one app are counted, another app waits its turn")
        notch.dismissNotification()
        report(notch.notification?.bundleID == "com.apple.mail" && notch.notificationCount == 1, "dismissing brings the next one")
        notch.reset()
    }

    // MARK: - The island's own settings (spec 024)

    private static func testIslandSettings() {
        print("\n-- Island settings --")
        let store = UserDefaults.standard
        let keys = NotchSection.look.keys.flatMap { [$0, NotchSection.islandKey($0)] } + [NotchSection.look.flag]
        let saved = keys.map { ($0, store.object(forKey: $0)) }
        defer {
            for (key, value) in saved {
                if let value { store.set(value, forKey: key) } else { store.removeObject(forKey: key) }
            }
        }
        keys.forEach { store.removeObject(forKey: $0) }

        AppSettings.shared.notchBorder = .thin
        report(AppSettings.island.notchBorder == .thin, "the island follows the notch")
        AppSettings.shared.setIslandOwn(.look, true)
        report(AppSettings.island.notchBorder == .thin, "its own values start as the notch's")
        AppSettings.island.notchBorder = .neon
        report(AppSettings.shared.notchBorder == .thin && AppSettings.island.notchBorder == .neon,
               "and changing them leaves the notch alone")
        AppSettings.shared.setIslandOwn(.look, false)
        report(AppSettings.island.notchBorder == .thin, "turned off, it follows again")
        report(StyleDomain.notch.keys.contains(NotchSection.islandKey(SettingKey.notchBorder))
               && NotchSection.allCases.allSatisfy { $0.keys.allSatisfy(StyleDomain.notch.keys.contains) },
               "a style keeps the layers and the island's copies")
        report(Color(hexString: "FFD43B").hexString == "FFD43B", "a colour survives being written and read")
    }

    // MARK: - The line of notifications (spec 022)

    private static func testNotificationQueue() {
        print("\n-- Notification queue --")
        let start = Date(timeIntervalSince1970: 1_000_000)
        func app(_ id: Int64, _ bundle: String) -> NotchNotification {
            NotchNotification(id: id, bundleID: bundle, title: "t\(id)", subtitle: "", body: "b", date: start)
        }
        /// Everything shown until the line is empty, and when each one came up.
        func drain(_ queue: inout NotificationQueue) -> [(NotificationQueue.Group, TimeInterval)] {
            var seen: [(NotificationQueue.Group, TimeInterval)] = []
            var now = start
            while let group = queue.shown, let deadline = queue.deadline {
                seen.append((group, now.timeIntervalSince(start)))
                now = max(now, deadline)
                queue.advance(now: now)
            }
            return seen
        }

        for burst in [2, 5, 30] {
            var one = NotificationQueue()
            for i in 0..<burst { one.add(app(Int64(i), "a.b"), for: 5, now: start) }
            report(one.shown?.count == burst && one.waiting.isEmpty, "\(burst) from one app are one group of \(burst)")

            var many = NotificationQueue()
            for i in 0..<burst { many.add(app(Int64(i), "app.\(i)"), for: 5, now: start) }
            let seen = drain(&many)
            report(seen.map(\.0.latest.id) == (0..<burst).map(Int64.init), "\(burst) apps are all shown, in order")
            report(seen.count < 2 || abs(seen[1].1 - NotificationQueue.minimum) < 0.01, "with others waiting each stays the minimum")
        }

        var mixed = NotificationQueue()
        mixed.add(app(1, "a"), for: 5, now: start)
        mixed.add(app(2, "b"), for: 5, now: start)
        mixed.add(SystemEvent.network(online: false), for: 5, now: start)
        mixed.add(SystemEvent.network(online: true), for: 5, now: start)
        report(mixed.waiting.first?.latest.title == "Internet recuperado" && mixed.waiting.count == 2,
               "a Mac event jumps the apps and replaces the one of its kind")

        var paused = NotificationQueue()
        paused.add(app(1, "a"), for: 5, now: start)
        paused.add(app(2, "b"), for: 5, now: start)
        paused.pause(true, now: start.addingTimeInterval(1))
        report(paused.deadline == nil && !paused.advance(now: start.addingTimeInterval(60)), "pointing at one stops the line")
        paused.pause(false, now: start.addingTimeInterval(60))
        report(paused.deadline.map { $0 > start.addingTimeInterval(60) } ?? false, "and on leaving it gets its time back")

        report(app(1, "a").headline(count: 4).hasPrefix("4 avisos") && app(1, "a").headline(count: 3) == "t1",
               "from four of one app they are summed up")
        let low = SystemEvent.lowBattery(
            from: PowerState(onAC: false, percent: 21, isCharging: false, isCharged: false, minutesToFull: nil),
            to: PowerState(onAC: false, percent: 20, isCharging: false, isCharged: false, minutesToFull: nil))
        report(low?.accessory == "20 %", "the battery crossing 20 % is told")
        report(SystemEvent.InputDevice.from(page: 1, usage: 2, name: "MX") == .mouse
               && SystemEvent.InputDevice.isExternal(transport: "Bluetooth")
               && !SystemEvent.InputDevice.isExternal(transport: "SPI"), "only external mice and keyboards")
        report(!SystemBannerCloser.matches(app(9, "a"), text: "t9 otra cosa"), "one short fragment is not enough to close a banner")
    }

    // MARK: - The cover of Spotify's DJ

    private static func testStaleCover() async {
        print("\n-- Stale cover URL --")
        let cover = CoverProvider.shared
        await cover.remember(url: "https://i.scdn.co/image/old", for: "song a|singer a|")
        let staleWithoutPrevious = await cover.isStale("https://i.scdn.co/image/old", for: "song b|singer b|", previousURL: nil)
        let ownIsFine = await cover.isStale("https://i.scdn.co/image/old", for: "song a|singer a|", previousURL: nil)
        let newIsFine = await cover.isStale("https://i.scdn.co/image/new", for: "song b|singer b|", previousURL: nil)
        report(staleWithoutPrevious, "a URL seen with another song is stale even when the previous one came from the cache")
        report(!ownIsFine && !newIsFine, "a song's own URL and a new one are used")

        // Spotify's DJ talking: every segment is "Up next" by the DJ, with its own item.
        var dj = NowPlaying(source: .spotify, title: "Up next", artist: "DJ Fabi", album: "DJ")
        dj.spotifyURL = "spotify:media:2hK3et05oRbVrFbgvJlrh2"
        var other = dj
        other.spotifyURL = "spotify:media:7Xyz"
        var song = NowPlaying(source: .spotify, title: "Song", artist: "Singer", album: "Album")
        song.spotifyURL = "spotify:track:abc"
        report(dj.isSpotifyNonSong && !song.isSpotifyNonSong, "a DJ segment is told from a song")
        report(dj.coverKey != other.coverKey && song.coverKey == song.trackKey,
               "each DJ segment has its own cover key, a song keeps its own")
        report(dj.coverFromPlayerOnly && !song.coverFromPlayerOnly, "a DJ segment is never searched in the catalogues")
    }

    // MARK: - Spec 014

    private static func testPlayerOrder() {
        print("\n-- Moving between players (spec 014) --")
        report(PlayerHub.next(after: .spotify, in: [.spotify, .browser]) == .browser, "from Spotify to the browser")
        report(PlayerHub.next(after: .browser, in: [.spotify, .appleMusic, .browser]) == .spotify, "from the browser round to Spotify")
        report(PlayerHub.next(after: .appleMusic, in: [.appleMusic]) == nil, "alone, there is nowhere to go")
        report(PlayerHub.next(after: .none, in: [.appleMusic]) == .appleMusic, "from nothing to the one that plays")
    }

    private static func testBrowserScripts() {
        print("\n-- Browser page scripts (spec 014) --")
        let json = #"{"p":true,"t":42.5,"d":200,"ti":"Song","ar":"Artist","al":"","h":"www.youtube.com","i":"https://x/icon.png","u":"https://www.youtube.com/watch?v=1"}"#
        let parsed = BrowserMedia.parse(json)
        report(parsed?.isPlaying == true && parsed?.position == 42.5 && parsed?.host == "youtube.com", "an answer of the page is read")
        report(BrowserMedia.parse("") == nil && BrowserMedia.parse("{broken") == nil, "an empty or broken answer is nothing")
        report(BrowserMedia.appleScriptLiteral(#"a"b\c"#) == #""a\"b\\c""#, "a script is quoted for AppleScript")

        // The page: one video that plays, an icon, and Media Session.
        let context = JSContext()!
        context.evaluateScript("""
        var video = {paused:false, ended:false, readyState:4, muted:false, volume:1, currentTime:42.5, duration:200,
                     play:function(){this.paused=false;}, pause:function(){this.paused=true;}};
        var icon = {rel:'apple-touch-icon', href:'https://www.youtube.com/icon.png', getAttribute:function(){return '180x180';}};
        var clicked = '';
        var document = {title:'Song - YouTube',
            querySelectorAll:function(s){ return s.indexOf('video')>=0 ? (window.noMedia ? [] : [video]) : [icon]; },
            querySelector:function(s){ return s.indexOf('ytp-next-button')>=0 ? {click:function(){clicked='next';}} : null; }};
        var window = {noMedia:false};
        var navigator = {mediaSession:{metadata:{title:'Song', artist:'Artist', album:''}, playbackState:'playing'}};
        var location = {hostname:'www.youtube.com', origin:'https://www.youtube.com', href:'https://www.youtube.com/watch?v=1'};
        """)
        let answer = context.evaluateScript(BrowserMedia.readScript)?.toString() ?? ""
        let media = BrowserMedia.parse(answer)
        report(context.exception == nil && media?.title == "Song" && media?.artist == "Artist" && media?.isPlaying == true,
               "the read script finds the video and Media Session")
        report(media?.iconURL == "https://www.youtube.com/icon.png", "the read script picks the largest icon")

        _ = context.evaluateScript(BrowserMedia.commandScript(.playPause))
        report(context.evaluateScript("video.paused")?.toBool() == true, "play and pause act on the video")
        _ = context.evaluateScript(BrowserMedia.commandScript(.seek(90)))
        report(context.evaluateScript("video.currentTime")?.toDouble() == 90, "a seek moves the video")
        _ = context.evaluateScript(BrowserMedia.commandScript(.next))
        report(context.evaluateScript("clicked")?.toString() == "next", "next presses the page's own button")

        context.evaluateScript("window.noMedia = true; navigator.mediaSession.playbackState = 'none';")
        let nothing = context.evaluateScript(BrowserMedia.readScript)?.toString() ?? "x"
        report(nothing.isEmpty, "a page with nothing playing answers nothing")

        let cover = BrowserCover.make(icon: nil).flatMap(NSImage.init(data:))
        report((cover?.size.width ?? 0) >= 256, "a tab without an icon still gets a cover")
    }
}

// MARK: - Firefox, Zen and their kin (spec 014)

extension SelfTest {

    private static func check(_ ok: Bool, _ what: String) {
        print(ok ? "  OK: \(what)" : "  !! FAIL: \(what)")
    }

    @MainActor
    static func testFirefoxFamily() {
        print("\n-- Firefox and Zen (spec 014) --")

        // A session file as Firefox writes it, with the format and the tabs of the real one.
        let svg = "data:image/svg+xml;base64," + Data(#"<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32"><circle cx="16" cy="16" r="14" fill="red"/></svg>"#.utf8).base64EncodedString()
        let session: [String: Any] = ["windows": [["tabs": [
            ["index": 1, "entries": [["url": "about:blank", "title": ""]], "image": NSNull(), "lastAccessed": 1],
            ["index": 1, "entries": [["url": "https://chatgpt.com/g/x", "title": "Configurar dominio"]], "image": svg, "lastAccessed": 50],
            ["index": 2, "entries": [["url": "https://old.example/", "title": "Old"],
                                    ["url": "https://www.youtube.com/watch?v=1", "title": "(8606) No Te Ofendas/Ep 159: monetizar - YouTube"]],
             "image": "data:image/png;base64,AAAA", "lastAccessed": 100],
            ["index": 1, "entries": [["url": "https://www.youtube.com/watch?v=2", "title": "(3) No Te Ofendas/Ep 159: monetizar - YouTube"]],
             "image": "data:image/png;base64,BBBB", "lastAccessed": 300],
        ]]]]
        let json = (try? JSONSerialization.data(withJSONObject: session)) ?? Data()
        let file = FirefoxSession.compressForTest(json)
        check(FirefoxSession.decompress(file) == json, "the session file format (mozlz4) is decoded")
        check(FirefoxSession.decompress(Data("garbage garbage".utf8)) == nil, "a file that is not one is refused")
        // A block with a back reference, as real LZ4 makes: "abc", then 4 bytes copied from 3
        // back ("abca"), then the literals "xyz".
        let reference = FirefoxSession.lz4Block([0x30, 0x61, 0x62, 0x63, 0x03, 0x00, 0x30, 0x78, 0x79, 0x7A], size: 10)
        check(reference.map { String(decoding: $0, as: UTF8.self) } == "abcabcaxyz", "a back reference is copied")

        let tabs = FirefoxSession.tabs(from: file) ?? []
        check(tabs.count == 4, "the tabs are listed, each at its current entry")
        let match = FirefoxSession.match(tabs, title: "No Te Ofendas/Ep 159: monetizar", artist: "")
        check(match?.icon == "data:image/png;base64,BBBB", "the tab is found by the title that plays, the latest one on a tie")
        check(FirefoxSession.match(tabs, title: "Configurar dominio")?.url == "https://chatgpt.com/g/x", "an exact title wins")
        check(FirefoxSession.match(tabs, title: "A song that is in no tab") == nil, "no tab, no cover (the app's icon is used)")
        check(FirefoxSession.normalise("(8606) Ñandú - YouTube") == "nandu - youtube", "a counter and accents are ignored")
        check(FirefoxSession.isFirefoxFamily("app.zen-browser.zen") && !FirefoxSession.isFirefoxFamily("com.google.Chrome"),
              "Zen is of the family, Chrome is not")

        // The favicons.
        check(BrowserSource.decodeDataURL("data:text/plain;base64,aGk=") == Data("hi".utf8), "a base64 data URL is decoded")
        check(BrowserSource.decodeDataURL("data:text/plain,hi%20there") == Data("hi there".utf8), "a percent-encoded data URL is decoded")
        let cover = BrowserSource.decodeDataURL(svg).flatMap { BrowserCover.make(icon: $0) }.flatMap(NSImage.init(data:))
        check((cover?.size.width ?? 0) >= 256, "an SVG favicon becomes a cover")

        // What the system's library says.
        let line = #"{"b":"app.zen-browser.zen","p":true,"ti":"Song","ar":"Artist","al":"","t":12.5,"d":200,"r":1,"ts":\#(Date().timeIntervalSince1970 - 2)}"#
        let state = SystemNowPlaying.parse(Data(line.utf8))
        check(state?.bundleID == "app.zen-browser.zen" && state?.isPlaying == true && state?.title == "Song", "a line of the Now Playing library is read")
        check((state?.position ?? 0) > 14 && (state?.position ?? 0) < 15.5, "the position moves on from when it was sampled")
        check(SystemNowPlaying.parse(Data(#"{"error":"unavailable"}"#.utf8)) == nil && SystemNowPlaying.parse(Data("nope".utf8)) == nil,
              "an error or a broken line is nothing")
    }

    /// The real thing, with what is on this Mac: the library inside perl, and the session
    /// file of any Firefox-family browser. Only says what it found; it needs no browser.
    @MainActor
    static func testSystemNowPlayingLive() async {
        print("\n-- System Now Playing (this Mac) --")
        guard SystemNowPlaying.libraryURL() != nil else {
            print("  the adapter library is not here (build it with ./build-app.sh); Firefox and Zen cannot be read")
            return
        }
        SystemNowPlaying.shared.start()
        var state: SystemNowPlaying.State?
        for _ in 0..<30 where state == nil {
            try? await Task.sleep(nanoseconds: 100_000_000)
            state = SystemNowPlaying.shared.latest
        }
        check(state != nil, "the library runs inside perl and answers")
        if let state { print("  (information) now playing: \(state.bundleID) '\(state.title)' playing: \(state.isPlaying)") }
        SystemNowPlaying.shared.stop()
        try? await Task.sleep(nanoseconds: 300_000_000)
        check(!SystemNowPlaying.shared.isRunning, "it stops with the app")
        for (bundle, folder) in FirefoxSession.browsers where NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) != nil {
            let tabs = FirefoxSession.allTabs(bundleID: bundle)
            guard !tabs.isEmpty else { continue }
            // The real session file: every tab with a title finds itself, and its icon.
            let withTitle = tabs.filter { $0.title.count >= 6 && !$0.url.hasPrefix("about:") }
            let found = withTitle.filter { FirefoxSession.match(tabs, title: $0.title) != nil }.count
            let icons = withTitle.filter { !$0.icon.isEmpty }.count
            print("  (information) \(folder): \(tabs.count) tabs read from the real session file, \(found)/\(withTitle.count) found by title, \(icons) with a favicon")
            check(found == withTitle.count, "every tab of the real session file is found by its own title")

            // End to end, if that browser is open: it "plays" a tab that really exists.
            guard NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == bundle }),
                  let tab = withTitle.first(where: { !$0.icon.isEmpty }) else { continue }
            let wasOn = AppSettings.shared.browserMedia
            AppSettings.shared.browserMedia = true
            SystemNowPlaying.shared.injected = SystemNowPlaying.State(
                bundleID: bundle, isPlaying: true, title: tab.title, artist: "Someone", album: "",
                elapsed: 30, duration: 300, rate: 1, timestamp: Date())
            defer {
                SystemNowPlaying.shared.injected = nil
                AppSettings.shared.browserMedia = wasOn
                SystemNowPlaying.shared.stop()
            }
            let source = BrowserSource()
            let snapshot: PlayerSnapshot = await withCheckedContinuation { continuation in source.readPosition { continuation.resume(returning: $0) } }
            check(snapshot.isPlaying && snapshot.title == tab.title && snapshot.positionSec >= 30, "\(folder): the source reads what the system says it plays")
            let metadata: PlayerTrackMetadata = await withCheckedContinuation { continuation in source.readTrack { continuation.resume(returning: $0) } }
            check(metadata.appBundleID == bundle && metadata.durationSec == 300 && !metadata.site.isEmpty, "\(folder): the site and the browser are known (\(metadata.site))")
            let cover = source.artworkData().flatMap(NSImage.init(data:))
            check((cover?.size.width ?? 0) >= 256, "\(folder): the favicon of the tab becomes the cover")
            source.send(.playPause)   // goes nowhere: the library is not running
        }
    }
}
