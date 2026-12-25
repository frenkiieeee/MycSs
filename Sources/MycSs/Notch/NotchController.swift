import AppKit
import SwiftUI

/// Puts the notch on screen and feeds it: the song, the volume and brightness,
/// and the pointer.
///
/// The notch itself handles its hover and its clicks (they are real SwiftUI
/// events; see `NotchPanel`). This object only watches from outside: it shows the
/// title when the song changes, shows the volume when it changes, opens the shelf
/// when files are dragged to the notch, and closes the notch if the pointer is
/// gone and the hover never said so.
///
/// It is off until the user turns it on in the settings, and it hides itself
/// whenever the lock screen or the full screen lyrics are showing.
@MainActor
final class NotchController {

    // Internal, not private: the harness (Harness/NotchController+SelfTest.swift) drives them.
    let model: LyricsViewModel
    let notch = NotchModel()
    let services = NotchServices()
    var agenda: AgendaModel { services.agenda }
    var shelf: ShelfModel { services.shelf }
    private let volumeWatcher = VolumeWatcher()

    var panel: NotchPanel?
    /// The notch on the other screens, when the user wants it there too.
    private struct ExtraNotch {
        let id: CGDirectDisplayID
        let panel: NotchPanel
        let screenFrame: CGRect
        let geometry: NotchGeometry
    }
    private var extras: [ExtraNotch] = []
    var geometry = NotchGeometry(notch: CGSize(width: 185, height: 32))
    private var screenFrame: CGRect = .zero
    private var displayID: CGDirectDisplayID = CGMainDisplayID()
    /// The display of the first notch, for the harness.
    var mainDisplay: CGDirectDisplayID { displayID }

    /// The song the notch last saw, to notice when it changes.
    private var lastTrackKey = ""
    /// Whether the notch was open on the last tick, to notice when it changes.
    private var wasOpen = false
    /// Since when the pointer is away from the open notch, or on the closed one.
    private var awaySince: Date?
    private var insideSince: Date?
    /// Since when files have been held over the closed notch.
    private var dragSince: Date?
    /// Tells a real drag of files from an old one (spec 013).
    let dragTracker = DragTracker()
    /// When the keys were last tried to be taken, to not insist every tick.
    private var lastTapAttempt = Date.distantPast
    /// Since when nothing has been playing.
    private var pausedSince: Date?
    /// Whether the window is in its own Space. If it is not (the private call
    /// failed), the notch still works, but it moves with the desktops.
    private(set) var isPinned = false
    /// The self test drives the notch itself; the pointer must not interfere.
    var isSelfTesting = false
    /// The energy measurement keeps the notch open with the pointer elsewhere.
    var holdOpen = false

    /// Something happened that the app's loop has to see now (spec 027).
    var onNeedsBeat: (() -> Void)?

    /// Whether the loop has to run fast: the notch is open, or the pointer is on it.
    var needsFastBeat: Bool {
        panel != nil && (notch.isOpen || insideSince != nil || dragSince != nil || dragTracker.isDragging)
    }

    /// Whether a press of the mouse can end up as files on the shelf.
    var watchesDrags: Bool { panel != nil && AppSettings.shared.notchDragOpen }

    init(model: LyricsViewModel) {
        self.model = model
        notch.onOpenChange = { [weak self] in
            guard let self else { return }
            if self.panel != nil { self.syncOpenState() }
            self.onNeedsBeat?()
        }
        dragTracker.onPress = { [weak self] in
            if self?.watchesDrags == true { self?.onNeedsBeat?() }
        }
    }

    /// When the things that hang from a setting are looked at again. Once a second at most,
    /// or at once when a setting changes.
    private var nextUpkeep = Date.distantPast
    func settingsChanged() {
        nextUpkeep = .distantPast
        presenceIsStale = true
    }

    /// What each display lets the notch do (spec 029), and whether it has to be looked at again:
    /// after another app or desktop comes to the front, or a setting changes.
    private var presence: [CGDirectDisplayID: NotchPresence] = [:]
    private var presenceIsStale = true
    private let front = FrontWatcher()
    /// What the self test says instead of the real desktop.
    var pretendFullScreen: Set<CGDirectDisplayID> = [] { didSet { presenceIsStale = true } }
    /// No display has a notch now: what it would have shown is left to macOS.
    private(set) var isAway = false

    /// The overlay only gets the indicator while the screen is locked.
    private func setOverlayHUD(_ on: Bool) {
        let wanted: NotchModel? = on ? notch : nil
        if model.hudSource !== wanted { model.hudSource = wanted }
    }

    /// Whether only the volume and brightness indicator is running (screen locked): the
    /// notch is hidden, the overlay draws the indicator.
    private var hudOnly = false

    // MARK: - Lifecycle

    /// Called by the app's loop (`Beat`): twice a second at rest, a dozen times when the
    /// notch is open, and at once when something happens.
    func update(locked: Bool, overlayVisible: Bool) {
        let wanted = (AppSettings.shared.notchEnabled || isSelfTesting) && !locked && !overlayVisible

        if wanted {
            setOverlayHUD(false)
            if panel == nil { enable() }
            syncOpenState()
            if !isSelfTesting { updateListening() }
            if Date() >= nextUpkeep {
                nextUpkeep = Date().addingTimeInterval(1)
                if !isSelfTesting { updateServices() }
                if !isSelfTesting { syncExtraNotches() }
                updateKeys()
            }
            if presenceIsStale { updatePresence() }
            services.clipboard.checkIfDue()
            updatePeek()
            updateAudio()
            if !isSelfTesting { reconcilePointer() }
        } else {
            // Locked: the notch goes, but the volume and brightness indicator stays, drawn by
            // the overlay. Over the desktop (the lyrics as a screensaver) it does not.
            let keepHUD = AppSettings.shared.notchEnabled && AppSettings.shared.notchHUD
                && AppSettings.shared.lockHUD && locked && !isSelfTesting
                // The overlay draws it: without the overlay (turned off, or closed with
                // Escape) the keys go back to the system, which has its own.
                && overlayVisible
            if panel != nil {
                Log.line("notch: hiding (locked: \(locked), overlay: \(overlayVisible), enabled: \(AppSettings.shared.notchEnabled))")
                disable(keepHUD: keepHUD)
            }
            setOverlayHUD(keepHUD)
            if keepHUD {
                runHUDOnly()
            } else if hudOnly {
                stopHUDOnly()
            }
        }
    }

    /// Keeps the volume watcher and the media keys going while the notch is hidden.
    private func runHUDOnly() {
        if !hudOnly {
            hudOnly = true
            Log.line("hud: showing the indicator on the lock screen and the lyrics")
        }
        wireHUD()
        volumeWatcher.start()
        updateKeys()
    }

    private func stopHUDOnly() {
        hudOnly = false
        volumeWatcher.stop()
        MediaKeyTap.shared.uninstall()
        notch.reset()
    }

    /// Connects the volume watcher and the media keys to the indicator.
    private func wireHUD() {
        volumeWatcher.onChange = { [weak self] hud in
            // **Only when the keys are taken.** Without the Accessibility
            // permission the system draws its own indicator, and drawing ours too
            // would show the volume twice. When the keys are taken, this still
            // catches the changes that do not come from the keys (the Control
            // Centre slider, the headphones), which have no system indicator.
            guard AppSettings.shared.notchHUD, MediaKeyTap.shared.isInstalled else { return }
            self?.notch.showHUD(hud)
        }
        MediaKeyTap.shared.brightnessDisplay = displayID
        MediaKeyTap.shared.isActive = { [weak self] in self?.panel != nil || self?.hudOnly == true }
        MediaKeyTap.shared.onChange = { [weak self] hud in
            self?.notch.showHUD(hud)
        }
    }

    /// The screen with the notch, or the main one.
    private static var wantedScreen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
    }

    /// The displays woke up or changed (spec 027). A window can come back from that on a
    /// display that is gone, in the wrong place or not drawn at all, so it is made again.
    func displaysReturned(_ why: String) {
        guard panel != nil, !isSelfTesting, let screen = Self.wantedScreen else { return }
        let same = screen.displayID == displayID && screen.frame == screenFrame
            && notchGeometry(for: screen) == geometry
            && (presence[displayID] == .hidden || panel.map(SkyLight.shared.isOnScreen) == true)
        // Changes that leave this screen as it was (another one's brightness, the Dock).
        if same, why == "the displays changed" {
            settingsChanged()
            return
        }
        replaceWindows(why)
    }

    /// Everything it shows is drawn again in the new language.
    func languageChanged() {
        guard panel != nil else { return }
        replaceWindows("the language changed")
    }

    /// Makes the windows of the notch again, with everything else as it is.
    func replaceWindows(_ why: String) {
        if notch.isOpen { notch.close(why) }
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        removeExtraNotches()
        presence = [:]
        placePanel()
        settingsChanged()
        onNeedsBeat?()
        Log.line("notch: made again (\(why)) on display \(displayID)")
    }

    /// Makes the window of the notch and puts it on its screen. False without a screen.
    @discardableResult
    private func placePanel() -> Bool {
        guard let screen = Self.wantedScreen, let id = screen.displayID else { return false }
        displayID = id
        screenFrame = screen.frame
        geometry = notchGeometry(for: screen)

        let size = geometry.panelSize
        let frame = NSRect(
            x: screen.frame.midX - size.width / 2,
            y: screen.frame.maxY - size.height,
            width: size.width,
            height: size.height
        )
        let panel = NotchPanel(frame: frame)
        let host = NotchHostingView(rootView: NotchRoot(
            notch: notch, model: model, services: services, geometry: geometry, display: id
        ))
        host.frame = NSRect(origin: .zero, size: size)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        panel.orderFrontRegardless()
        // Its own Space, so it stays put while the desktops slide by.
        isPinned = SkyLight.shared.pinToAllDesktops(panel)
        self.panel = panel
        MediaKeyTap.shared.brightnessDisplay = id
        return true
    }

    func enable() {
        agenda.prepare()
        guard placePanel() else { return }
        settingsChanged()

        // An empty track still has a key ("||"), so it is not used as "none".
        lastTrackKey = model.track.hasTrack ? model.track.trackKey : ""
        model.setNotchActive(true)

        // Notifications of other apps (when the app may read them), and the timer.
        services.notifications.onNotification = { [weak self] notification in
            guard AppSettings.shared.notchNotifications, let self else { return }
            // While the user works it waits for the rest (spec 030).
            if self.services.focus.holds(notification) { return }
            self.notch.showNotification(notification)
        }
        services.notifications.openOwn = { [weak self] in self?.answer($0) ?? false }
        services.focus.onNotice = { [weak self] in self?.notch.showNotification($0, for: 8) }
        // The charger and Bluetooth speakers and headphones (spec 019).
        services.systemEvents.onEvent = { [weak self] event in
            guard self?.isAway != true, self?.services.focus.silences(event) != true else { return }
            self?.notch.showNotification(event, for: 5)
            // macOS says some of these too: close its banner where the user wants only one.
            if event.kind == "audio", AppSettings.shared.notchNotificationDefault.hidesBanner {
                self?.services.notifications.banners.close(matching: event)
            }
        }
        services.timer.onFinish = { [weak self] in
            if self?.services.focus.timerFinished() == true { return }
            self?.notch.showNotification(NotchNotification(
                id: Int64(Date().timeIntervalSince1970),
                bundleID: "com.mycss.lyrics",
                title: tr("Temporizador"),
                subtitle: "",
                body: tr("Se acabó el tiempo"),
                date: Date(),
                symbolName: "timer",
                kind: "timer"
            ), for: 8)
        }
        notch.isPointerInside = { [weak self] in
            guard let self else { return false }
            let openOn = self.notch.openDisplay == 0 ? self.displayID : self.notch.openDisplay
            return self.currentZone(padding: 10, display: openOn).contains(NSEvent.mouseLocation)
        }

        // The volume and the keys.
        hudOnly = false
        wireHUD()
        volumeWatcher.start()
        dragTracker.start()
        front.onChange = { [weak self] in
            self?.presenceIsStale = true
            self?.onNeedsBeat?()
        }
        front.start()
        Log.line("notch: shown on display \(displayID), cut-out \(Int(geometry.notch.width))x\(Int(geometry.notch.height))")
    }

    private func disable(keepHUD: Bool = false) {
        if !keepHUD {
            volumeWatcher.stop()
            MediaKeyTap.shared.uninstall()
        }
        services.notifications.stop()
        services.systemEvents.stop()
        services.clipboard.stop()
        services.mirror.stop()
        dragTracker.stop()
        front.stop()
        presence = [:]
        isAway = false
        services.notifications.isNotchAway = false
        notch.quietDisplays = []
        AudioReactor.shared.stop()
        model.setNotchActive(false)
        model.notchExpanded = false
        notch.reset()
        wasOpen = false
        awaySince = nil
        insideSince = nil
        panel?.orderOut(nil)
        panel = nil
        removeExtraNotches()
        Log.line("notch: hidden")
    }

    // MARK: - Full screen and apps

    /// Takes the notch away from the displays that want none, and leaves it quiet where an
    /// app fills the screen (spec 029).
    func updatePresence() {
        presenceIsStale = false
        let settings = AppSettings.shared
        let full = isSelfTesting ? pretendFullScreen : SkyLight.shared.fullScreenDisplays()
        let inFront = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        let excluded = !isSelfTesting && settings.notchExcludedApps.contains(inFront)

        var now: [CGDirectDisplayID: NotchPresence] = [:]
        for (id, window) in [(displayID, panel)] + extras.map({ ($0.id, $0.panel) }) {
            guard let window else { continue }
            var state = NotchPresence(isFullScreen: full.contains(id), isExcludedAppInFront: excluded, rule: settings.notchFullScreen)
            // Opened from the menu: it stays until it closes.
            if state == .hidden, notch.isOpen, notch.openDisplay == id { state = .shown }
            now[id] = state
            let isOut = presence[id] == .hidden
            if state == .hidden, !isOut {
                window.orderOut(nil)
            } else if state != .hidden, isOut {
                window.orderFrontRegardless()
                _ = SkyLight.shared.pinToAllDesktops(window)
            }
        }
        guard now != presence else { return }
        presence = now
        let quiet = Set(now.filter { $0.value == .quiet }.keys)
        if notch.quietDisplays != quiet { withAnimation(NotchMotion.close) { notch.quietDisplays = quiet } }
        isAway = !now.isEmpty && now.values.allSatisfy { $0 == .hidden }
        services.notifications.isNotchAway = isAway
        if isAway { notch.clearNotifications() }
        // The volume keys go back to macOS while there is nowhere to draw them.
        updateKeys()
        Log.line("notch: \(now.map { "display \($0.key) \($0.value)" }.sorted().joined(separator: ", "))")
    }

    // MARK: - Other screens

    /// A newer version of MycSs (spec 026). Returns whether the notch could show it.
    func announceUpdate(_ release: UpdateChecker.Release) -> Bool {
        guard panel != nil, panel?.isVisible == true else { return false }
        notch.showNotification(NotchNotification(
            id: Int64(Date().timeIntervalSince1970),
            bundleID: "com.mycss.lyrics",
            title: tr("Nueva versión \(release.version)"),
            subtitle: "",
            body: tr("Pulsa para actualizar"),
            date: Date(),
            symbolName: "arrow.down.circle.fill",
            accessory: release.version,
            tint: "green",
            kind: "update"
        ), for: 8)
        return true
    }

    /// A press on something the focus or the timer said: the notch opens where it can be seen.
    private func answer(_ notification: NotchNotification) -> Bool {
        let widget: AppSettings.NotchWidget
        switch notification.kind {
        case "focus": widget = .focus
        case "focusHeld": widget = .notifications
        case "timer": widget = .timer
        default: return false
        }
        if !notch.isOpen {
            if notch.hoverDisplay == 0 { notch.hoverDisplay = displayID }
            notch.open()
        }
        if AppSettings.shared.isNotchWidgetOn(widget) { notch.widget = widget }
        return true
    }

    /// Opens the notch from the menu bar, or closes it (spec 017): the way in when
    /// it rests hidden and there is no cut-out to point at.
    func toggleFromMenu() {
        guard panel != nil else { return }
        if notch.isOpen {
            notch.close("the menu")
        } else {
            notch.hoverDisplay = displayID
            notch.open(tab: .home)
        }
    }

    /// Whether a screen has a physical cut-out.
    static func hasHardwareNotch(_ screen: NSScreen) -> Bool {
        screen.safeAreaInsets.top > 0 && screen.auxiliaryTopLeftArea != nil && screen.auxiliaryTopRightArea != nil
    }

    /// The height of the menu bar of a screen (24 when it is hidden).
    static func menuBarHeight(of screen: NSScreen) -> CGFloat {
        let measured = screen.frame.maxY - screen.visibleFrame.maxY
        return measured >= 18 && measured <= 48 ? measured : 24
    }

    /// The cut-out of a screen, or the shape for one without it (spec 017). The main
    /// screen can be told to act as one without a notch with `--no-notch`.
    private func notchGeometry(for screen: NSScreen) -> NotchGeometry {
        if Self.hasHardwareNotch(screen), !(DemoFlags.noNotch && screen.displayID == (NSScreen.main?.displayID)) {
            // The cut-out is the gap between the two usable areas at the top.
            let left = screen.auxiliaryTopLeftArea ?? .zero, right = screen.auxiliaryTopRightArea ?? .zero
            return NotchGeometry(notch: CGSize(
                width: max(right.minX - left.maxX, 120),
                height: screen.safeAreaInsets.top
            ))
        }
        return .plain(menuBar: Self.menuBarHeight(of: screen))
    }

    /// Keeps one notch on every other screen while the setting asks for it, and
    /// follows screens being plugged in, unplugged or moved.
    private func syncExtraNotches() {
        let wanted: [NSScreen] = AppSettings.shared.notchDisplays == .all
            ? NSScreen.screens.filter { $0.displayID != displayID && $0.displayID != nil }
            : []
        let same = wanted.count == extras.count
            && zip(wanted, extras).allSatisfy { $0.displayID == $1.id && $0.frame == $1.screenFrame }
        guard !same else { return }

        removeExtraNotches()
        for screen in wanted {
            guard let id = screen.displayID else { continue }
            let geometry = notchGeometry(for: screen)
            let size = geometry.panelSize
            let frame = NSRect(
                x: screen.frame.midX - size.width / 2,
                y: screen.frame.maxY - size.height,
                width: size.width, height: size.height
            )
            let panel = NotchPanel(frame: frame)
            let host = NotchHostingView(rootView: NotchRoot(
                notch: notch, model: model, services: services, geometry: geometry, display: id
            ))
            host.frame = NSRect(origin: .zero, size: size)
            host.autoresizingMask = [.width, .height]
            panel.contentView = host
            panel.orderFrontRegardless()
            _ = SkyLight.shared.pinToAllDesktops(panel)
            extras.append(ExtraNotch(id: id, panel: panel, screenFrame: screen.frame, geometry: geometry))
            presence[id] = nil
            presenceIsStale = true
            Log.line("notch: also on display \(id), cut-out \(Int(geometry.notch.width))x\(Int(geometry.notch.height))")
        }
    }

    private func removeExtraNotches() {
        guard !extras.isEmpty else { return }
        for extra in extras { extra.panel.orderOut(nil) }
        extras = []
        Log.line("notch: removed from the other displays")
    }

    /// Things that follow the notch opening or closing.
    private func syncOpenState() {
        guard notch.isOpen != wasOpen else { return }
        wasOpen = notch.isOpen
        // Open, the progress bar is refreshed more often.
        model.notchExpanded = notch.isOpen
        // Opened where it was hidden, or closed there.
        if !presence.isEmpty { updatePresence() }
        if notch.isOpen { agenda.refresh() } else { services.mirror.stop() }
        awaySince = nil
        insideSince = nil
    }

    // MARK: - Volume and brightness keys

    /// Takes the keys when a setting asks for them (the volume and brightness in the
    /// notch, or the keyboard light shortcut) and the permission is there; gives them
    /// back otherwise. Without the permission the volume is still shown in the notch
    /// (by `VolumeWatcher`), next to the system's own indicator.
    private func updateKeys() {
        let tap = MediaKeyTap.shared
        let settings = AppSettings.shared
        guard !isAway || hudOnly, settings.notchHUD || (settings.keyboardLightEnabled && KeyboardBacklight.isAvailable) else {
            if tap.isInstalled { tap.uninstall() }
            return
        }
        guard !tap.isInstalled, Date().timeIntervalSince(lastTapAttempt) > 1 else { return }
        lastTapAttempt = Date()

        if tap.install() { return }

        // Not allowed yet. The system's prompt is shown once for each identity of
        // the app; after that the settings have the buttons.
        let identity = AppIdentity.requirement
        if AppSettings.shared.accessibilityPromptedFor != identity, !isSelfTesting {
            AppSettings.shared.accessibilityPromptedFor = identity
            Log.line("hud: asking for the Accessibility permission (\(identity))")
            AccessibilityStatus.shared.request()
        }
    }

    // MARK: - Optional services

    /// Starts and stops what depends on a setting: the notifications reader and the
    /// clipboard history. Both only run while the notch is on screen.
    private func updateServices() {
        let settings = AppSettings.shared
        services.systemEvents.reload()
        if settings.notchNotifications {
            services.notifications.start()
        } else {
            services.notifications.stop()
        }
        if settings.isNotchWidgetOn(.clipboard) {
            services.clipboard.start()
        } else if !services.clipboard.entries.isEmpty {
            services.clipboard.stop()
            services.clipboard.clear()
        } else {
            services.clipboard.stop()
        }
    }

    // MARK: - Audio

    /// Listens to the sound only while the option is on and music plays.
    private func updateAudio() {
        let reactor = AudioReactor.shared
        let wanted = AppSettings.shared.notchReactive && model.isPlayingNow && ScreenActivity.shared.isAwake && !isAway
        if wanted, !reactor.isRunning, reactor.failure == nil {
            reactor.start()
        } else if !wanted, reactor.isRunning {
            reactor.stop()
        } else if !AppSettings.shared.notchReactive, reactor.failure != nil {
            // Turning the option off clears an old failure, so it can be tried again.
            reactor.stop()
        }
    }

    // MARK: - Listening

    /// Whether the notch has anything to show while closed: music playing, or just
    /// paused. After a pause it waits a few seconds before folding back, so a short
    /// pause does not make it flicker.
    private func updateListening() {
        guard AppSettings.shared.notchHideWhenIdle else {
            notch.isListening = model.track.hasTrack
            pausedSince = nil
            return
        }
        if model.track.hasTrack, model.isPlayingNow {
            pausedSince = nil
            notch.isListening = true
        } else {
            pausedSince = pausedSince ?? Date()
            if Date().timeIntervalSince(pausedSince!) > 6 { notch.isListening = false }
        }
    }

    // MARK: - Peek

    /// Shows the title and the artist for a few seconds when the song changes.
    private func updatePeek() {
        let track = model.track
        guard track.hasTrack else {
            lastTrackKey = ""
            return
        }
        guard track.trackKey != lastTrackKey else { return }
        let first = lastTrackKey.isEmpty
        lastTrackKey = track.trackKey
        // Not for the very first song after the notch turns on.
        if !first, AppSettings.shared.notchPeek, !notch.isOpen, notch.isListening {
            notch.peek()
            Log.line("notch: peek for '\(track.title)'")
        }
    }

    // MARK: - The pointer, from outside

    /// A safety net under the notch's own hover, by the position of the pointer:
    /// it closes an open notch the pointer has left, opens a closed one the
    /// pointer rests on, and opens the shelf when files are dragged to it.
    private func reconcilePointer() {
        let settings = AppSettings.shared
        let dragging = settings.notchDragOpen && dragTracker.update()
        // Open, the notch that matters is the one that is open; closed, the one under the pointer.
        let openOn = notch.openDisplay == 0 ? displayID : notch.openDisplay
        let under = notch.isOpen ? nil : displayUnderPointer(padding: dragging ? settings.notchDragZone.padding : 4)
        let inside = notch.isOpen
            ? currentZone(padding: 12, display: openOn).contains(NSEvent.mouseLocation)
            : under != nil
        if let under { notch.hoverDisplay = under }

        if notch.isOpen {
            insideSince = nil
            dragSince = nil
            if inside {
                awaySince = nil
            } else {
                awaySince = awaySince ?? Date()
                if Date().timeIntervalSince(awaySince!) > settings.notchCloseDelay + 0.35, !holdOpen,
                   !dragTracker.isDragging, !notch.shelfTargeted {
                    notch.close("the pointer is away")
                }
            }
        } else {
            awaySince = nil
            guard inside else {
                insideSince = nil
                dragSince = nil
                return
            }
            if dragging {
                // Files held over the notch for a moment open the shelf.
                insideSince = nil
                dragSince = dragSince ?? Date()
                if Date().timeIntervalSince(dragSince!) >= settings.notchDragDelay {
                    dragSince = nil
                    notch.open(tab: .shelf)
                }
                return
            }
            dragSince = nil
            guard settings.notchOpenTrigger == .hover, NSEvent.pressedMouseButtons & 1 == 0 else {
                insideSince = nil
                return
            }
            insideSince = insideSince ?? Date()
            let wait = notch.holdsOpening ? max(settings.notchOpenDelay, 0.9) : settings.notchOpenDelay
            if Date().timeIntervalSince(insideSince!) > wait + 0.25 {
                notch.open(haptic: true)
            }
        }
    }

    /// The rectangle the notch occupies on a screen right now (0 is the main one).
    private func currentZone(padding: CGFloat, display: CGDirectDisplayID = 0) -> CGRect {
        var frame = screenFrame
        var geo = geometry
        var id = displayID
        if display != 0, display != displayID, let extra = extras.first(where: { $0.id == display }) {
            frame = extra.screenFrame
            geo = extra.geometry
            id = extra.id
        }
        let layout = NotchLayout(
            notch: notch, geometry: geo,
            hasTrack: model.track.hasTrack, timerActive: services.timer.isActive,
            display: id
        )
        let width = layout.body.width + layout.ear * 2
        // A floating island that rests hidden is not under the menu bar: it is
        // reached from the top edge of the screen, in a strip as wide as its zone.
        if layout.kind == .idle, geo.isIsland, layout.body.height == 0 {
            let strip = max(geo.menuBar, 8)
            return CGRect(
                x: frame.midX - geo.notch.width / 2 - padding, y: frame.maxY - strip,
                width: geo.notch.width + padding * 2, height: strip + padding
            )
        }
        return CGRect(
            x: frame.midX - width / 2 - padding,
            y: frame.maxY - geo.topInset - layout.body.height - padding,
            width: width + padding * 2,
            height: layout.body.height + padding
        )
    }

    /// The screen whose notch the pointer is on, if any.
    private func displayUnderPointer(padding: CGFloat) -> CGDirectDisplayID? {
        let point = NSEvent.mouseLocation
        let ids = [displayID] + extras.map(\.id)
        return ids.first { presence[$0] != .hidden && currentZone(padding: padding, display: $0).contains(point) }
    }
}
