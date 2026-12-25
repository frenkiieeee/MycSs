import AppKit
import Foundation
import SwiftUI
import Observation

/// Bridges the `SyncEngine` actor to the view layer.
///
/// The engine lives on an actor because it polls the network and Spotify. The
/// view layer needs a plain snapshot it can read on every frame, so this
/// observable object holds the current state and republishes it when it
/// changes.
@MainActor
@Observable
final class LyricsViewModel {

    /// The lyrics for the current track.
    private(set) var lyrics: Lyrics?
    /// The interpolated playback position, in seconds.
    private(set) var position: TimeInterval = 0
    /// The position the lyrics follow: the playback one plus the user's adjustment.
    private(set) var lyricsPosition: TimeInterval = 0
    /// How much of each word of the active line has been sung, from 0 to 1.
    ///
    /// In steps too small to be seen, and published only when one changes: between two
    /// words, or on a held note, the line is not drawn again (spec 027).
    private(set) var wordFills: [Double] = []
    nonisolated private static let fillSteps = 128.0

    private func updateFills() {
        var fills: [Double] = []
        if let index = activeLineIndex, let lines = lyrics?.lines, lines.indices.contains(index) {
            fills = Self.fills(of: lines[index], at: lyricsPosition)
        }
        if fills != wordFills { wordFills = fills }
    }

    nonisolated static func fills(of line: LyricLine, at position: TimeInterval) -> [Double] {
        line.words.map { word in
            let duration = word.duration > 0 ? word.duration : 0.4
            let fraction = min(max((position - word.startTime) / duration, 0), 1)
            return (fraction * fillSteps).rounded() / fillSteps
        }
    }

    /// The column starts moving this much before the line is sung, so the line has
    /// arrived when the voice does.
    private static let scrollLead: TimeInterval = 0.18
    /// The index of the active line.
    private(set) var activeLineIndex: Int?
    /// The track that is playing.
    private(set) var track: NowPlaying = NowPlaying()

    /// The colour theme, derived from the artwork.
    private(set) var theme: Theme = .default
    /// The album artwork, once downloaded.
    private(set) var artwork: NSImage?

    /// The artwork that is being replaced.
    ///
    /// The new cover fades in over the old one, the way the players do it
    /// when the song changes.
    private(set) var previousArtwork: NSImage?

    /// How much of the new artwork is showing, from 0 to 1.
    private(set) var artworkOpacity: Double = 1

    // MARK: - Song change

    /// How much of the lyrics column is showing, from 0 to 1. It goes to 0 when the
    /// song changes and back to 1 when the new lyrics are in.
    private(set) var lyricsReveal: Double = 1
    /// Whether the column is on its way out (it goes up) or on its way in (it comes from below).
    private(set) var lyricsLeaving = false
    /// True while the old lyrics are leaving: the new ones wait for them.
    @ObservationIgnored private var lyricsSwapping = false
    @ObservationIgnored private var swapTask: Task<Void, Never>?

    /// Pictures from the self tests are taken synchronously: nothing waits there.
    private var animatesSongChange: Bool {
        AppSettings.shared.songTransition != .off
            && !SettingsPreviewSnapshot.isRunning && !NotchSnapshot.isActive
    }

    /// How visible the password hint is, from 0 to 1.
    private(set) var hintReveal: Double = 0

    /// Whether the overlay is on screen.
    private(set) var isVisible = false

    /// Whether the password hint can be drawn: only on the lock screen.
    private(set) var showsPasswordHint = true

    /// What the user has written at the lock screen.
    ///
    /// The field of the lock screen belongs to another process and cannot be
    /// read, so the app rebuilds the text from the keys it sees. It is only
    /// used to draw the masked dots of the placeholder.
    private(set) var typedPassword = ""

    /// How many keys the user has pressed.
    ///
    /// The lock screen hides which keys are pressed, but not how many, so on
    /// it the dots are counted instead of being read.
    private(set) var pressedKeys = 0

    /// Whether the app knows the characters that were written.
    ///
    /// It does when the lock screen is not hiding the state of the keyboard.
    private(set) var knowsCharacters = false

    /// Whether the user asked to see what they are writing.
    private(set) var revealsPassword = false

    /// Whether the user is typing.
    ///
    /// The overlay covers the lock screen, so the field they are typing in is
    /// hidden. The hint stays on screen while they type, so that they can see
    /// that their keystrokes are going somewhere.
    private(set) var isTyping = false

    /// Whether the clock has gone: a few seconds after the lyrics appeared, if the
    /// user asked for that. The view takes it off the screen and the rest moves up.
    private(set) var clockHidden = false

    /// The height the clock takes at the top, gap under it included. When the clock
    /// goes, the cover stays where it was and only the lyrics grow into this space.
    var clockSpace: CGFloat = 0

    /// How visible the signature in the corner is, from 0 to 1. It shows when the
    /// overlay appears and while the user is active, and fades when nothing moves.
    private(set) var watermarkReveal: Double = 0

    /// When the overlay last appeared.
    @ObservationIgnored private var appearedAt = Date()

    /// How long the signature stays after the overlay appears or the last movement.
    private let watermarkHold: TimeInterval = 3.5

    /// When the clock was last shown in full. It starts when the overlay appears.
    @ObservationIgnored private var clockShownAt = Date()

    /// How far the entrance has come, from 0 to 1.
    ///
    /// It is worked out with the clock and not with an animation: an animation
    /// only moves when the screen is being redrawn, and on the lock screen the
    /// redraws are slow, so the fade would stay at the beginning and the
    /// overlay would not be seen at all.
    private(set) var entranceProgress: Double = 0

    /// When the entrance started.
    private var entranceStartedAt: Date?

    /// How long the entrance lasts.
    private let entranceDuration: TimeInterval = 0.32

    /// Whether the lyrics are still being fetched.
    ///
    /// While this is true the artwork sits in the centre of the screen, so the
    /// screen is never empty, and the lyrics slide in over it when they arrive.
    private(set) var isLoadingLyrics = false

    /// Forces the loading state, for checking the loading layout.
    private var forceLoadingState = false

    /// Whether every source answered and none had lyrics for this track.
    private(set) var lyricsNotFound = false

    /// Whether the player is playing right now, for the play/pause icon.
    private(set) var isPlayingNow = false
    /// Shuffle and repeat of the player (Spotify and Music), and whether it has them.
    private(set) var playModes = PlayModes()
    private(set) var supportsPlayModes = false

    private(set) var mode: OverlayMode = .lock
    @ObservationIgnored private var startedAt = Date()
    @ObservationIgnored private let escapeWatcher = EscapeWatcher()

    private let engine: SyncEngine
    private let themeEngine: ThemeEngine
    private let mouseWatcher = MouseWatcher()
    private let keyboardWatcher = KeyboardWatcher()
    private var ticker: Task<Void, Never>?
    private var lastArtworkKey: String = ""
    @ObservationIgnored private var shownSong = ""

    /// When the pointer last moved.
    private var lastMouseMove: Date = .distantPast
    /// When a key was last pressed.
    private var lastKeyPress: Date = .distantPast
    /// How long after a key press the user still counts as typing.
    private let typingWindow: TimeInterval = 1.6
    /// How long the hint stays visible after the last movement.
    private let hintDuration: TimeInterval = 2.5

    /// - Parameter demo: a synthetic song on its own clock instead of the real
    ///   player. The settings previews use it, so they never touch the music.
    init(demo: Bool = DemoFlags.isDemo) {
        isDemo = demo
        supportsPlayModes = demo
        // One hub shared by the engine and the theme, so both follow the same
        // player.
        let hub = PlayerHub()
        engine = SyncEngine(source: hub)
        themeEngine = ThemeEngine(source: hub)
    }

    /// The key of the song the player has now, asked directly: the picture can be
    /// stopped while neither the lyrics nor the notch are on screen.
    func currentTrackKey() async -> String? {
        let track = await engine.current
        return track.hasTrack ? track.trackKey : nil
    }

    /// Looks for the lyrics of the song again (the menu).
    func searchLyricsAgain() {
        guard !isDemo else { return }
        Task { await engine.searchLyricsAgain() }
    }

    /// Whether a player is playing right now, for the idle trigger.
    func isMusicPlaying() async -> Bool {
        await engine.isPlaying
    }

    /// Starts the Spotify polling, for the whole life of the app.
    ///
    /// This is separate from `start()` on purpose: the polling runs even when
    /// the Mac is unlocked, so the lyrics of the current track are already on
    /// their way when the screen is locked.
    func startListening() {
        // The demo timeline does not read from Spotify.
        guard !isDemo else { return }
        updateNeed()
        // Spotify and Music say when something changes, and what the engine learns wakes
        // the picture: neither has to be looked at many times a second (spec 027).
        PlayerEvents.shared.start { [engine] in Task { await engine.playerChanged() } }
        Task { [engine, nap] in
            await engine.setOnChange { nap.wake() }
            await engine.start()
        }
    }

    /// Tells the engine what is on screen, which is how often it has to read the player.
    private func updateNeed() {
        guard !isDemo else { return }
        needSerial += 1
        let need: PollPace.Need = !isAwake ? .nothing : isVisible ? .lyrics : notchExpanded ? .openNotch : .closedNotch
        Task { [engine, needSerial] in await engine.setNeed(need, serial: needSerial) }
    }
    @ObservationIgnored private var needSerial = 0

    /// Whether some display is on. With all of them off the visual clock stops, the player
    /// is not read and the mouse and the keyboard are not watched.
    @ObservationIgnored private var isAwake = true

    func setAwake(_ awake: Bool) {
        guard awake != isAwake else { return }
        isAwake = awake
        updateNeed()
        if awake {
            if overlayRunning { startWatchers() }
            if overlayRunning || notchActive { ensureTicker() }
        } else {
            stopTicker()
            stopWatchers()
        }
    }

    /// Another song, or the music started or stopped: the notch has something to do.
    @ObservationIgnored var onPlaybackChange: (() -> Void)?

    /// Starts the visual clock and the artwork refresh.
    ///
    /// The Spotify polling runs separately and for as long as the app is
    /// running, so the lyrics of the current track are already on their way
    /// when the screen is locked.
    ///
    /// - Parameter watchInput: whether the mouse and the keyboard are watched.
    ///   That is only for the lock screen, where the password hint needs it.
    ///   The screensaver never looks at the keyboard.
    func start(mode: OverlayMode = .lock) {
        guard !overlayRunning else { return }
        overlayRunning = true
        self.mode = mode
        showsPasswordHint = mode != .presentation
        startedAt = Date()

        // `--snapshot-loading` simulates the state where the lyrics have not
        // arrived yet, so the loading layout can be checked.
        if DemoFlags.loading {
            forceLoadingState = true
        }

        // The overlay never gets the clicks itself on the lock screen (it is
        // click-through, so that the password field can be used), so every click
        // is noticed here and checked against the regions the views report.
        mouseWatcher.onClick = { [weak self] point in
            self?.handleClick(point)
        }
        // The hint fades in when the pointer moves and fades back out after a
        // moment of stillness.
        mouseWatcher.onMove = { [weak self] _ in
            self?.lastMouseMove = Date()
        }

        switch mode {
        case .lock, .preview:
            // The keyboard is watched for the password hint: only the keys that
            // are pressed are read, never anything else.
            keyboardWatcher.onKey = { [weak self] in
                self?.lastKeyPress = Date()
            }
            keyboardWatcher.onText = { [weak self] text in
                self?.typedPassword = text
            }
            keyboardWatcher.onEscape = { [weak self] in
                self?.requestDismiss()
            }

        case .presentation:
            // The screensaver has no password to type, so it only listens for
            // Escape and never reads any other key.
            escapeWatcher.onEscape = { [weak self] in
                self?.requestDismiss()
            }
        }

        startWatchers()
        ensureTicker()
    }

    private func startWatchers() {
        guard isAwake, !isSettingsPreview else { return }
        mouseWatcher.start()
        if mode == .presentation { escapeWatcher.start() } else { keyboardWatcher.start() }
    }

    private func stopWatchers() {
        mouseWatcher.stop()
        keyboardWatcher.stop()
        escapeWatcher.stop()
    }

    // MARK: - Settings preview

    /// Whether this model only feeds a preview in the settings window: the demo
    /// song loops, nothing is watched and no password hint is drawn.
    @ObservationIgnored private(set) var isSettingsPreview = false

    /// Whether the preview plays the clock going away and coming back.
    @ObservationIgnored var previewClockCycle = false

    /// The preview can pretend the song has no lyrics, or that it is paused.
    var previewWithoutLyrics = false
    var previewPaused = false

    /// Starts the model as a live preview inside the settings window.
    func startPreview() {
        guard !overlayRunning else { return }
        isSettingsPreview = true
        overlayRunning = true
        mode = .preview
        showsPasswordHint = false
        setVisible(true)
        ensureTicker()
    }

    /// Stops the preview, so a closed settings page costs nothing.
    func stopPreview() {
        guard isSettingsPreview else { return }
        isSettingsPreview = false
        overlayRunning = false
        setVisible(false)
        if !notchActive { stopTicker() }
    }

    /// Plays the entrance again, to judge the animation that is chosen.
    func replayEntrance() {
        guard isVisible else { return }
        entranceStartedAt = Date()
        entranceProgress = 0
        clockShownAt = Date()
    }

    /// Whether the overlay (lock screen or screensaver) is using the model.
    @ObservationIgnored private var overlayRunning = false

    /// The notch's model, which holds the volume and brightness indicator. It is set
    /// **only while the screen is locked**: the notch is hidden then and the overlay
    /// draws the indicator instead. Unlocked it is nil, so the overlay never draws it.
    /// (It is observable on purpose: the view has to notice when it is set.)
    var hudSource: NotchModel?

    /// Whether the notch is using the model.
    @ObservationIgnored private(set) var notchActive = false
    /// Whether the notch is open, which asks for a faster refresh.
    @ObservationIgnored var notchExpanded = false {
        // Opened, the switches are read: they may have been changed in the player itself.
        didSet {
            guard notchExpanded != oldValue else { return }
            updateNeed()
            nap.wake()
            if notchExpanded, !isDemo { Task { await engine.refreshModes() } }
        }
    }

    /// Turns the notch's use of the model on or off. The visual clock keeps
    /// running while either of them needs it.
    func setNotchActive(_ active: Bool) {
        notchActive = active
        if active {
            ensureTicker()
        } else if !overlayRunning {
            stopTicker()
        }
    }

    /// Wakes the visual clock when something changed before its next turn.
    @ObservationIgnored private let nap = Nap()

    /// The visual clock. It only runs fast when what is on screen moves with it: the words
    /// of the lyrics. The notch shows a bar and two times, and closed not even that, so it
    /// is woken by what the player says and otherwise looks once a second (spec 027).
    private func ensureTicker() {
        guard ticker == nil, isAwake else { return }
        let nap = nap
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                guard let pause = await self?.turn() else { return }
                if pause < 0.05 {
                    try? await Task.sleep(nanoseconds: UInt64(pause * 1_000_000_000))
                } else {
                    await nap.rest(pause, tolerance: pause * 0.15)
                }
            }
        }
    }

    private func stopTicker() {
        ticker?.cancel()
        ticker = nil
    }

    /// One frame, and how long to wait for the next one.
    private func turn() async -> TimeInterval {
        // The settings window is closed, covered or on another desktop: nobody sees the preview.
        if isSettingsPreview, !SettingsPreviewSnapshot.isTesting, !SettingsWindowController.shared.isOnScreen {
            return 0.5
        }
        await refresh()
        return frameInterval
    }

    private var frameInterval: TimeInterval {
        // A preview is a small picture: twenty-five frames are plenty.
        if isSettingsPreview { return 0.04 }
        if isVisible {
            // Paused, with nothing coming or going, no frame differs from the last one.
            let still = !isPlayingNow && entranceStartedAt == nil && !themeEngine.isTransitioning
                && (hintReveal == 0 || hintReveal == 1) && (watermarkReveal == 0 || watermarkReveal == 1)
            if still { return 0.1 }
            return ScreenActivity.shared.savesPower ? 1.0 / 30.0 : 1.0 / 60.0
        }
        if themeEngine.isTransitioning { return 1.0 / 15.0 }
        if notchExpanded { return isPlayingNow ? 0.1 : 0.5 }
        return 1
    }

    /// Shows a position. The bar and the times move less than a point in a tenth of a
    /// second, so they are not drawn again for less; the words follow every frame.
    private func show(position new: TimeInterval, lyrics newLyrics: TimeInterval) {
        if abs(new - position) >= 0.1 || new < position { position = new }
        if newLyrics != lyricsPosition { lyricsPosition = newLyrics }
    }

    /// Stops the visual clock. The Spotify polling keeps running so that the
    /// lyrics are ready the moment the screen is locked again.
    func stop() {
        overlayRunning = false
        // The notch may still need the clock.
        if !notchActive { stopTicker() }
        stopWatchers()
        // The regions of the overlay go; the notch's stay.
        regions = regions.filter { $0.key.hasPrefix("notch.") }
    }

    // MARK: - Clicks and leaving

    /// How the overlay is being used.
    enum OverlayMode {
        /// On the lock screen: click-through, with the password hint.
        case lock
        /// Over the desktop, as a screensaver: no password hint.
        case presentation
        /// The development preview.
        case preview
    }

    /// Asked to close the overlay: Escape, or a click outside the lyrics. The
    /// overlay controller decides what closing means in the current mode.
    @ObservationIgnored var onDismissRequest: (() -> Void)?

    /// How long after showing the overlay a click or Escape is ignored, so the
    /// gesture that opened it does not close it again.
    private let dismissGrace: TimeInterval = 0.8

    /// Where each clickable thing is, in screen coordinates (bottom left origin,
    /// the same as the pointer). The key is `"<id>#<display>"`.
    @ObservationIgnored private var regions: [String: CGRect] = [:]

    /// Reports where something is on screen.
    ///
    /// - Parameter frame: the frame in the coordinates of the overlay's window
    ///   (SwiftUI's `.global`, origin at the top left).
    func setRegion(_ id: String, display: CGDirectDisplayID, frame: CGRect) {
        let screen = NSScreen.screens.first { $0.displayID == display } ?? NSScreen.main
        guard let screen else { return }
        // From the window's coordinates (top left) to the screen's (bottom left).
        regions["\(id)#\(display)"] = CGRect(
            x: screen.frame.minX + frame.minX,
            y: screen.frame.maxY - frame.maxY,
            width: frame.width,
            height: frame.height
        )
    }

    private func region(_ id: String, containing point: CGPoint) -> CGRect? {
        for (key, rect) in regions where key.hasPrefix(id + "#") && rect.contains(point) {
            return rect
        }
        return nil
    }

    private func handleClick(_ point: CGPoint) {
        guard Date().timeIntervalSince(startedAt) > dismissGrace else { return }

        // The eye of the password hint, only while the hint is on screen.
        if hintReveal > 0.3, region("eye", containing: point) != nil {
            revealsPassword.toggle()
            return
        }

        // The player controls, most specific first.
        if showsControls {
            if region("previous", containing: point) != nil { press("previous", .previous); return }
            if region("playPause", containing: point) != nil { press("playPause", .playPause); return }
            if region("next", containing: point) != nil { press("next", .next); return }
            if let bar = region("seek", containing: point), bar.width > 0, track.durationSec > 0 {
                let fraction = min(max((point.x - bar.minX) / bar.width, 0), 1)
                perform(.seek(fraction * track.durationSec))
                return
            }
        }

        // On the lyrics or on the cover: nothing to do.
        if region("cover", containing: point) != nil || region("lyrics", containing: point) != nil {
            return
        }

        // Anywhere else closes the overlay.
        requestDismiss()
    }

    private func requestDismiss() {
        guard AppSettings.shared.dismissOnEscapeOrClick else { return }
        guard Date().timeIntervalSince(startedAt) > dismissGrace else { return }
        onDismissRequest?()
    }

    // MARK: - Player controls

    /// Whether the controls are on screen, so their regions count as clickable.
    private var showsControls: Bool {
        AppSettings.shared.showPlayerControls && track.hasTrack
    }

    /// The control that was just pressed, for a moment, to draw it pressed.
    private(set) var pressedControl: String?

    /// How many times each control has been pressed; the icons animate on it.
    private(set) var pressCount = 0

    /// The last command a control sent, for the self test.
    @ObservationIgnored private(set) var lastCommand: PlayerCommand?

    func perform(_ command: PlayerCommand) {
        lastCommand = command
        // The demo never touches the real player: it would pause what the user
        // is listening to. It only changes its own picture.
        if isDemo {
            Log.line("demo: command \(command)")
            if command == .playPause { demoPaused.toggle() }
            if command == .toggleShuffle { playModes.shuffle.toggle() }
            if command == .toggleRepeat { playModes.repeatMode = playModes.nextRepeat(supportsOne: true) }
            nap.wake()
            return
        }
        Task { await engine.perform(command) }
    }

    /// The players that have something now; with more than one, the badge on the
    /// cover moves between them.
    private(set) var availableSources: [NowPlaying.Source] = []

    /// Moves to the next player that has something (spec 014).
    func cycleSource() {
        if isDemo {
            Log.line("demo: next player")
            // With pretend players (the notch self test) it moves between them.
            if let next = PlayerHub.next(after: track.source, in: demoSources) {
                availableSources = demoSources
                track.source = next
            }
            return
        }
        Task { await engine.cycleSource() }
    }

    /// Pretend players for the demo, so changing between them can be tried (the harness
    /// sets them; empty otherwise).
    @ObservationIgnored var demoSources: [NowPlaying.Source] = [] {
        didSet {
            guard isDemo else { return }
            availableSources = demoSources
            track.source = demoSources.first ?? .none
        }
    }

    /// Whether the demo timeline was paused with the play button.
    @ObservationIgnored private var demoPaused = DemoFlags.paused

    private func press(_ id: String, _ command: PlayerCommand) {
        pressedControl = id
        pressCount += 1
        perform(command)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 180_000_000)
            if pressedControl == id { pressedControl = nil }
        }
    }

    /// Sets whether the overlay is on screen. It drives the entrance animation.
    func setVisible(_ visible: Bool) {
        guard isVisible != visible else { return }
        isVisible = visible
        // The player is read often only while the lyrics are on screen.
        updateNeed()
        nap.wake()
        appearedAt = Date()
        clockShownAt = Date()
        if clockHidden { clockHidden = false }
        if visible {
            entranceStartedAt = Date()
            entranceProgress = 0
        } else {
            entranceStartedAt = nil
            entranceProgress = 0
        }
        // The lock screen is gone: whatever was written belongs to it.
        if !visible {
            typedPassword = ""
            pressedKeys = 0
            knowsCharacters = false
            revealsPassword = false
            // The hint goes at once, and not faded: the overlay may still be
            // on screen for a moment while the lock screen unlocks.
            hintReveal = 0
        }
    }

    /// Forces the password hint to be fully visible.
    ///
    /// Used by the snapshot tool so the reveal can be checked without moving
    /// the mouse.
    func forceHint() {
        lastMouseMove = Date()
        hintReveal = 1.0
    }

    // MARK: - Demo mode

    /// Whether the app is showing a synthetic timeline instead of Spotify's.
    ///
    /// The demo runs on its own clock, so the movement of the lyrics can be
    /// checked without depending on what is playing or on the network.
    private let isDemo: Bool

    /// When the demo timeline started.
    private var demoAnchor: Date?

    /// The lyrics of the demo timeline.
    private var demoLyrics: Lyrics?

    /// The two songs of the demo, to see the change from one to the other.
    @ObservationIgnored private var demoSongIndex = 0
    /// What the column was last given in the demo: which song, or none.
    @ObservationIgnored private var demoShownKey: String?

    private static func makeDemoLyrics(_ index: Int) -> Lyrics {
        let lines = WordInterpolator.interpolate(LyricsParser.parseLRC(index == 0 ? DemoContent.lrc : DemoContent.lrc2))
        return Lyrics(lines: lines, duration: 34, source: .lrclib, wordTimingQuality: .interpolated)
    }

    private func demoTrack(_ index: Int) -> NowPlaying {
        index == 0
            ? NowPlaying(title: "Demo Song", artist: "MycSs", album: "Demo", durationSec: 34)
            : NowPlaying(title: "Another Song", artist: "Frenkiieeee", album: "Demo 2", durationSec: 34)
    }

    /// Plays the other demo song, to judge the change of song in a preview.
    func previewNextSong() {
        guard isDemo, demoAnchor != nil else { return }
        demoSongIndex = (demoSongIndex + 1) % 2
        demoAnchor = Date()
        demoLyrics = Self.makeDemoLyrics(demoSongIndex)
        let cover = DemoContent.cover(variant: demoSongIndex)
        swapArtwork(to: cover)
        if let derived = ArtworkPalette.theme(from: cover) { theme = derived }
        track = demoTrack(demoSongIndex)
        nap.wake()
        onPlaybackChange?()
    }

    /// Runs the demo timeline: the position advances on its own clock.
    private func refreshDemo() {
        if demoAnchor == nil {
            demoAnchor = Date()
            demoLyrics = Self.makeDemoLyrics(0)
            self.track = demoTrack(0)
        }

        var elapsed = Date().timeIntervalSince(demoAnchor!)
        // A preview has no end: the demo song starts over.
        if isSettingsPreview { elapsed = elapsed.truncatingRemainder(dividingBy: 34) }
        // `--demo-nolyrics` pretends no source had the lyrics, to check how the
        // cover moves to the middle.
        let lyrics = (DemoFlags.noLyrics || previewWithoutLyrics) ? nil : demoLyrics
        let notFound = lyrics == nil
        if lyricsNotFound != notFound { lyricsNotFound = notFound }
        // A cover, so the layout can be judged. `--demo-mascot` uses the mascot;
        // otherwise a coloured square, which looks like an album and gives the
        // theme real colours to work with.
        if artwork == nil {
            let image: NSImage? = DemoFlags.mascot
                ? NSImage(contentsOfFile: "Assets/Mascot/png/mycss-feliz-512.png")
                : DemoContent.cover()
            if let image {
                artwork = image
                if let derived = ArtworkPalette.theme(from: image) { theme = derived }
            }
        }

        // What the column should hold: one of the songs, or nothing. When it is not what
        // it holds, the old one leaves first.
        let wantedKey = lyrics == nil ? "none" : "song\(demoSongIndex)"
        if wantedKey != demoShownKey {
            if self.lyrics != nil, !lyricsSwapping { beginLyricsSwap() }
            if self.lyrics == nil, !lyricsSwapping {
                self.lyrics = lyrics
                demoShownKey = wantedKey
            }
        }
        revealLyricsIfReady()
        show(position: elapsed, lyrics: elapsed)
        if isLoadingLyrics { isLoadingLyrics = false }
        updateEntrance()
        // The demo plays until its play button is pressed (or `--demo-paused`).
        let playing = !demoPaused && !previewPaused
        if isPlayingNow != playing { isPlayingNow = playing }

        let index = lyrics?.activeLineIndex(at: elapsed)
        if self.activeLineIndex != index {
            self.activeLineIndex = index
        }
        updateFills()

        updateHint()
    }

    /// The hint fades in with the movement and back out when it stops.
    private func updateHint() {
        let sinceMove = Date().timeIntervalSince(lastMouseMove)

        // The hint stays while the user types: the field they are typing in is
        // behind the overlay, and that is exactly the moment they need to see
        // it.
        //
        // It only shows while the screen is locked: the overlay is the lock
        // screen, and on the desktop there is no password to type.
        let target = (isVisible && showsPasswordHint && sinceMove < hintDuration) ? 1.0 : 0.0
        // The hint comes in quickly: it is there to show where the password
        // goes, and a slow fade is felt as a delay when the user starts
        // typing.
        let step = target > hintReveal ? 0.28 : 0.16
        if abs(target - hintReveal) > 0.001 {
            hintReveal += (target - hintReveal) * step
        } else if hintReveal != target {
            hintReveal = target
        }
    }

    /// Moves the entrance forward with the clock.
    ///
    /// It has to run in the demo timeline too: it used to be skipped there, the
    /// entrance never left 0, and the whole overlay stayed invisible.
    private func updateEntrance() {
        guard let started = entranceStartedAt else { return }
        let elapsed = Date().timeIntervalSince(started)
        let progress = min(max(elapsed / entranceDuration, 0), 1)
        if abs(progress - entranceProgress) > 0.002 {
            entranceProgress = progress
        }
        if progress >= 1 {
            entranceStartedAt = nil
        }
    }

    /// Decides whether the clock is on screen: it goes after the time the user chose
    /// and, if they want it, comes back for a moment when the mouse moves.
    private func updateClock() {
        let settings = AppSettings.shared
        var hidden = false
        if isVisible, settings.showClock, settings.clockAutoHide {
            let seconds = settings.clockAutoHideSeconds
            let shownFor = Date().timeIntervalSince(clockShownAt)
            if isSettingsPreview {
                // The preview shows the clock coming and going, over and over, but
                // only on the page where that is being set up.
                if previewClockCycle {
                    hidden = shownFor >= seconds
                    if shownFor >= seconds + 2.5 { clockShownAt = Date(); hidden = false }
                }
            } else {
                hidden = shownFor >= seconds
                if hidden, settings.clockRevealOnMove,
                   Date().timeIntervalSince(lastMouseMove) < 1.5 {
                    hidden = false
                }
            }
        }
        if hidden != clockHidden {
            clockHidden = hidden
            if !isSettingsPreview { Log.line("clock: \(hidden ? "hidden" : "shown") after \(Int(Date().timeIntervalSince(clockShownAt))) s") }
        }
    }

    /// Fades the signature in while the user is active and out when they are not.
    private func updateWatermark() {
        let now = Date()
        let active = isVisible && (
            isSettingsPreview
            || now.timeIntervalSince(appearedAt) < watermarkHold
            || now.timeIntervalSince(lastMouseMove) < watermarkHold
            || now.timeIntervalSince(lastKeyPress) < watermarkHold
        )
        let target = active ? 1.0 : 0.0
        guard abs(target - watermarkReveal) > 0.002 else {
            if watermarkReveal != target { watermarkReveal = target }
            return
        }
        // Quickly in, slowly out, so it does not flicker.
        watermarkReveal += (target - watermarkReveal) * (target > watermarkReveal ? 0.2 : 0.06)
    }

    // MARK: - Song change

    /// The lyrics on screen stop belonging to the song: they leave, and the column
    /// waits empty for the new ones.
    private func beginLyricsSwap() {
        swapTask?.cancel()
        let settings = AppSettings.shared
        guard animatesSongChange, lyrics != nil else {
            // Nothing to take away, or no animation: the column is ready for the next ones.
            lyricsSwapping = false
            lyricsLeaving = false
            lyrics = nil
            activeLineIndex = nil
            lyricsReveal = animatesSongChange ? 0 : 1
            return
        }
        let seconds = settings.songTransitionSeconds
        let exit = max(0.12, seconds * 0.45)
        lyricsSwapping = true
        lyricsLeaving = true
        withAnimation(.easeIn(duration: exit)) { lyricsReveal = 0 }
        swapTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(exit * 1_000_000_000))
            guard !Task.isCancelled else { return }
            // Invisible by now: the direction can change without anyone seeing it.
            var plain = Transaction()
            plain.disablesAnimations = true
            withTransaction(plain) {
                lyrics = nil
                activeLineIndex = nil
                lyricsLeaving = false
            }
            lyricsSwapping = false
        }
    }

    /// Brings the column in once there are lyrics to show.
    private func revealLyricsIfReady() {
        guard lyrics != nil, !lyricsSwapping, lyricsReveal < 1 else { return }
        if animatesSongChange {
            withAnimation(.smooth(duration: AppSettings.shared.songTransitionSeconds)) { lyricsReveal = 1 }
        } else {
            lyricsReveal = 1
        }
    }

    /// Replaces the cover with a new one, fading it in over the old one.
    private func swapArtwork(to image: NSImage?) {
        previousArtwork = artwork
        artwork = image
        artworkOpacity = 0
        let seconds = animatesSongChange ? max(0.25, AppSettings.shared.songTransitionSeconds * 0.8) : 0.01
        Task { @MainActor in
            withAnimation(.easeInOut(duration: seconds)) { artworkOpacity = 1 }
        }
    }

    private func refresh() async {
        updateClock()
        updateWatermark()
        if isDemo {
            refreshDemo()
            return
        }

        let frame = await engine.frame
        let track = frame.track
        let lyrics = frame.lyrics
        // Worked out now, at the frame that will be drawn.
        let position = frame.anchor.position()
        let offset = AppSettings.shared.lyricsOffset(for: track.trackKey)
        let activeIndex = lyrics?.activeLineIndex(at: position + offset + Self.scrollLead)
        if frame.availableSources != availableSources { availableSources = frame.availableSources }

        // Only publish when something actually changed, so SwiftUI does not
        // re-render the whole lyric stack on every frame.
        if self.track.trackKey != track.trackKey {
            // Another song: the lyrics of the previous one do not belong to it. They
            // leave on their own (or at once, with the animation off) and the new
            // ones come in when they arrive.
            self.track = track
            beginLyricsSwap()
        } else {
            // The same song, from another player or with its details filled in.
            if self.track != track { self.track = track }
            if !lyricsSwapping,
               self.lyrics?.lines.count != lyrics?.lines.count
                || self.lyrics?.source != lyrics?.source
                || self.lyrics?.wordTimingQuality != lyrics?.wordTimingQuality
                || self.activeLineIndex != activeIndex {
                self.lyrics = lyrics
                self.activeLineIndex = activeIndex
            }
        }
        revealLyricsIfReady()
        show(position: position, lyrics: position + offset)
        updateFills()
        // Only when it changes: the whole screen depends on it, and writing the same value
        // on every frame drew all of it again sixty times a second.
        let loading = forceLoadingState || frame.isLoadingLyrics
        if isLoadingLyrics != loading { isLoadingLyrics = loading }
        let notFound = frame.lyricsNotFound && track.hasTrack
        if self.lyricsNotFound != notFound { self.lyricsNotFound = notFound }
        let changed = isPlayingNow != frame.isPlaying || shownSong != track.trackKey
        shownSong = track.trackKey
        if self.isPlayingNow != frame.isPlaying { self.isPlayingNow = frame.isPlaying }
        if changed { onPlaybackChange?() }
        if self.playModes != frame.modes { self.playModes = frame.modes }
        if self.supportsPlayModes != frame.supportsModes { self.supportsPlayModes = frame.supportsModes }

        updateEntrance()

        // The artwork only has to be fetched once per track.
        if track.hasTrack, track.coverKey != lastArtworkKey {
            lastArtworkKey = track.coverKey
            themeEngine.loadArtwork(for: track)
        }

        // The theme is interpolated over time, so it has to be sampled every
        // frame while a transition is running.
        let current = themeEngine.currentTheme()
        if current != self.theme {
            self.theme = current
        }

        // The artwork is published separately: it arrives independently of the
        // theme, and when the artwork has no usable colour the theme does not
        // change at all (it falls back to the default), so tying the artwork to
        // the theme would leave it unpublished forever.
        if themeEngine.artwork !== self.artwork {
            // The old cover stays underneath while the new one fades in over it.
            previousArtwork = self.artwork
            self.artwork = themeEngine.artwork
            artworkOpacity = 0

            // The fade has to start in the update *after* the one that puts
            // the new cover in place, or there would be nothing to fade from.
            let seconds = animatesSongChange ? max(0.25, AppSettings.shared.songTransitionSeconds * 0.8) : 0.01
            Task { @MainActor in
                withAnimation(.easeInOut(duration: seconds)) {
                    artworkOpacity = 1
                }
            }
        }

        updateHint()
    }
}
