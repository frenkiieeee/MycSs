import Foundation

/// Keeps the lyrics in step with the music.
///
/// The position reported by Spotify is only sampled every poll, so between
/// polls it is *interpolated* from a monotonic clock. The highlight therefore
/// moves smoothly at frame rate instead of jumping once per poll.
///
/// **How the delay is kept low**: the fast reading asks for the position, the
/// playing state and the track title, about 25 ms. The title is what says
/// whether the track changed; the expensive metadata (artist, album, length) is
/// only fetched when the title changes, which happens once per song instead of
/// several times per second. An earlier version asked for everything on every
/// poll, which cost 50 ms each time and showed up as a lag in the karaoke.
///
/// **How often it reads** depends on what is on screen (`PollPace`): Spotify and Music
/// say when something changes, and that wakes the loop at once (spec 027).
///
/// The interpolation is anchored to the last observed position and advanced by
/// the elapsed wall time, and re-anchored on every poll. If the polls drift
/// (because the machine was asleep, or the app was busy), the anchor is
/// corrected towards the new observation rather than being trusted blindly, a
/// jump larger than a threshold means the track was seeked.
actor SyncEngine {

    /// The player being read. Spotify today; any `PlayerSource` works.
    private let source: any PlayerSource

    init(source: any PlayerSource) {
        self.source = source
    }

    /// What is on screen, which says how often the player is read.
    private var need = PollPace.Need.lyrics
    private var needSerial = 0
    private let nap = Nap()

    /// - Parameter serial: goes up with every call, so one that arrives late is ignored.
    func setNeed(_ new: PollPace.Need, serial: Int) {
        guard serial > needSerial else { return }
        needSerial = serial
        let more = new > need
        need = new
        // Something that shows the position is coming up: read now, not when it was due.
        if more { nap.wake() }
    }

    /// The player said that something changed (`PlayerEvents`).
    func playerChanged() {
        guard need != .nothing else { return }
        nap.wake()
        // It can say so a moment before it answers with the new song.
        confirmTask?.cancel()
        confirmTask = Task { [nap] in
            try? await Task.sleep(nanoseconds: 700_000_000)
            if !Task.isCancelled { nap.wake() }
        }
    }

    private var confirmTask: Task<Void, Never>?

    /// Called, on any thread, when what a frame shows has changed: the song, its lyrics,
    /// playing or paused, a jump. Between two of these only the clock moves.
    private var onChange: (@Sendable () -> Void)?
    func setOnChange(_ body: @escaping @Sendable () -> Void) { onChange = body }

    private var nowPlaying = NowPlaying() { didSet { if nowPlaying != oldValue { onChange?() } } }
    private var lyrics: Lyrics? { didSet { onChange?() } }

    /// The last reading of the position, moved on by the clock.
    private var anchor = PlaybackAnchor()
    private var isPaused: Bool { anchor.isPaused }

    /// Readings are numbered: one that comes back after a newer one, or after a
    /// command, is thrown away, so it cannot undo what happened meanwhile.
    private var pollSerial = 0
    private var appliedSerial = 0
    private var generation = 0

    /// The title of the track whose metadata is currently loaded.
    private var loadedTitle: String = ""
    /// The player and the player's own id of that track, so two songs with the
    /// same title are told apart.
    private var loadedSource: NowPlaying.Source = .none
    private var loadedID: String = ""
    /// Goes up with every new track.
    private var trackSerial = 0
    /// Whether a metadata read is already in flight.
    private var isLoadingTrack = false
    /// Whether the lyrics of the current track are being fetched.
    private var isLoading = false { didSet { if isLoading != oldValue { onChange?() } } }

    private var pollTask: Task<Void, Never>?

    // MARK: - Public state

    /// The track currently playing.
    var current: NowPlaying { nowPlaying }

    /// True once every source has answered and none had lyrics for the track.
    ///
    /// The overlay uses it to move the cover to the middle of the screen.
    private(set) var lyricsNotFound = false { didSet { if lyricsNotFound != oldValue { onChange?() } } }

    /// The task that fetches the lyrics of the current track.
    private var lyricsTask: Task<Void, Never>?

    /// Whether a track is loaded and the player is moving.
    var isPlaying: Bool { !isPaused && nowPlaying.hasTrack }

    /// The lyrics for the current track, if they have loaded.
    var currentLyrics: Lyrics? { lyrics }

    /// Whether the lyrics are still being fetched.
    ///
    /// The overlay uses this to show the artwork on its own while it waits.
    var isLoadingLyrics: Bool { isLoading }

    /// The interpolated playback position, in seconds.
    var position: TimeInterval { anchor.position() }

    /// Everything a frame of the screen needs, in one hop to the actor.
    var frame: Frame {
        Frame(
            track: nowPlaying, lyrics: lyrics, anchor: anchor,
            isLoadingLyrics: isLoading, lyricsNotFound: lyricsNotFound,
            isPlaying: isPlaying, modes: modes, supportsModes: supportsModes,
            availableSources: source.availableSources
        )
    }

    struct Frame {
        var track: NowPlaying
        var lyrics: Lyrics?
        var anchor: PlaybackAnchor
        var isLoadingLyrics: Bool
        var lyricsNotFound: Bool
        var isPlaying: Bool
        var modes: PlayModes
        var supportsModes: Bool
        var availableSources: [NowPlaying.Source]
    }

    /// The index of the line that is active right now.
    var activeLineIndex: Int? {
        lyrics?.activeLineIndex(at: position)
    }

    /// The line that is active right now.
    var activeLine: LyricLine? {
        guard let lyrics, let index = activeLineIndex, index < lyrics.lines.count else { return nil }
        return lyrics.lines[index]
    }

    // MARK: - Lifecycle

    /// Starts polling Spotify.
    ///
    /// Polling runs the whole time the app is running, locked or not. That is
    /// deliberate: while the Mac is unlocked the app knows which track is
    /// playing, so when the screen is locked the lyrics are already on their way
    /// and appear immediately instead of a second and a half later.
    ///
    /// Nothing is drawn while unlocked, and the app only makes network requests
    /// when the track actually changes.
    func start() {
        guard pollTask == nil else { return }
        Log.line("sync: polling started")
        let nap = nap
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let pause = await self?.turn() else { return }
                // Joined with other work when it is not urgent.
                await nap.rest(pause, tolerance: pause * 0.15)
            }
        }
    }

    /// One turn of the loop: reads, and says how long to wait for the next one.
    private func turn() async -> TimeInterval {
        if need != .nothing { await poll() }
        return PollPace.interval(
            need, source: nowPlaying.source, isPaused: isPaused, hasPlayer: source.isAvailable
        ) ?? 3600
    }

    // MARK: - Commands

    /// Sends a command to the player and updates the picture straight away.
    ///
    /// The player takes a moment to answer, and the poll is five times a second
    /// at best, so waiting for it would make every button feel dead. The
    /// position is moved at once, and the next poll corrects it if the player
    /// disagrees.
    func perform(_ command: PlayerCommand) {
        // A reading already on its way was taken before this command.
        generation += 1
        defer { onChange?() }
        switch command {
        case .playPause:
            anchor.setPaused(!isPaused)
            source.send(.playPause)

        case .next:
            source.send(.next)

        case .previous:
            // Past the first few seconds, "previous" restarts the song.
            if position > 3 {
                perform(.seek(0))
                return
            }
            source.send(.previous)

        case .toggleShuffle:
            // The switch moves at once; the player is asked again to confirm it.
            modes.shuffle.toggle()
            source.send(.toggleShuffle)
            confirmModesSoon()
            return

        case .toggleRepeat:
            modes.repeatMode = modes.nextRepeat(supportsOne: nowPlaying.source == .appleMusic)
            source.send(.toggleRepeat)
            confirmModesSoon()
            return

        case .seek(let seconds):
            let target = nowPlaying.durationSec > 0
                ? min(max(seconds, 0), nowPlaying.durationSec)
                : max(seconds, 0)
            anchor.set(target, at: Date(), paused: isPaused)
            source.send(.seek(target))
        }

        // A reading soon after, so a skipped track or a refused command shows.
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            await self?.poll()
        }
    }

    /// Shuffle and repeat of the player being followed (Spotify and Music).
    private(set) var modes = PlayModes() { didSet { if modes != oldValue { onChange?() } } }

    /// Whether the player followed has the switches at all.
    var supportsModes: Bool { nowPlaying.source == .spotify || nowPlaying.source == .appleMusic }

    /// Asks the player for its shuffle and repeat. Off the actor's thread: it is an Apple Event.
    func refreshModes() async {
        let player = source
        guard supportsModes else { return }
        if let read = await Task.detached(priority: .utility, operation: { player.playModes() }).value, read != modes {
            modes = read
        }
    }

    private func confirmModesSoon() {
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 600_000_000)
            await self?.refreshModes()
        }
    }

    /// The players that had something the last time they were read.
    var availableSources: [NowPlaying.Source] { source.availableSources }

    /// Moves to the next player that has something, and reads it at once.
    @discardableResult
    func cycleSource() async -> Bool {
        let moved = source.cycleSource()
        if moved {
            generation += 1
            await poll()
        }
        return moved
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
        Log.line("sync: polling stopped")
    }

    // MARK: - Polling

    private func poll() async {
        pollSerial += 1
        let serial = pollSerial
        let issued = generation
        let snapshot = await withCheckedContinuation { continuation in
            source.readPosition { continuation.resume(returning: $0) }
        }
        guard issued == generation, serial > appliedSerial else { return }
        appliedSerial = serial
        await apply(snapshot)
    }

    /// Takes one reading of the player.
    func apply(_ snapshot: PlayerSnapshot) async {
        let snapshotSource = snapshot.source == .none ? source.id : snapshot.source

        // A different title, player or id means a different track: fetch the rest
        // of the metadata and the lyrics. This is the reliable signal, and it
        // happens once per song.
        //
        // This check comes first on purpose: it is also what handles the very
        // first reading of a session, where the title is new.
        let differentID = !loadedID.isEmpty && !snapshot.trackID.isEmpty && snapshot.trackID != loadedID
        if !snapshot.title.isEmpty,
           snapshot.title != loadedTitle || snapshotSource != loadedSource || differentID {
            loadedTitle = snapshot.title
            loadedSource = snapshotSource
            loadedID = snapshot.trackID
            // The position belongs to the new track, so the anchor starts again.
            anchor.set(snapshot.positionSec, at: snapshot.takenAt, paused: !snapshot.isPlaying)
            await refreshTrackMetadata()
            return
        }
        if loadedID.isEmpty { loadedID = snapshot.trackID }

        let expected = anchor.position(at: snapshot.takenAt)
        let wasPaused = isPaused
        defer { if isPaused != wasPaused { onChange?() } }
        if anchor.observe(snapshot.positionSec, at: snapshot.takenAt, isPlaying: snapshot.isPlaying) {
            Log.line("sync: seek detected (observed \(snapshot.positionSec), expected \(expected))")
            onChange?()
        }
    }

    // MARK: - Track metadata

    /// Fetches the metadata of the current track.
    ///
    /// This is the expensive read, so it only happens when the track changes.
    private func refreshTrackMetadata() async {
        guard !isLoadingTrack else { return }
        isLoadingTrack = true
        defer { isLoadingTrack = false }

        // The metadata has to be the one of the title being shown. The track can
        // change between the fast reading and this one (Spotify's DJ talks over a
        // quick change of song), and a title with the previous song's artist would
        // fetch the wrong lyrics and the wrong cover.
        var wanted = loadedTitle
        var metadata = await readMetadata()
        for _ in 0..<2 {
            let read = metadata.title.isEmpty ? wanted : metadata.title
            if read == loadedTitle { break }
            if loadedTitle == wanted {
                // Nothing newer came in meanwhile: this reading is the newest.
                Log.line("sync: the track changed while reading it ('\(wanted)' -> '\(read)')")
                loadedTitle = read
                break
            }
            // Another title arrived while reading: read again, for that one.
            wanted = loadedTitle
            metadata = await readMetadata()
        }

        var track = nowPlaying
        track.title = loadedTitle
        track.artist = metadata.artist
        track.album = metadata.album
        track.durationSec = metadata.durationSec
        track.spotifyURL = metadata.trackURL
        track.siteName = metadata.site
        track.appBundleID = metadata.appBundleID
        track.source = source.id
        track.isPlaying = !isPaused
        track.positionSec = position
        nowPlaying = track
        Task { [weak self] in await self?.refreshModes() }

        Log.line("sync: track changed to '\(track.title)' by '\(track.artist)' (\(track.source.rawValue), \(track.spotifyURL ?? "no url"), album '\(track.album)')")
        trackSerial += 1
        lyrics = nil
        lyricsNotFound = false
        isLoading = true

        // A browser tab is only searched for lyrics when the page says who sings
        // (Media Session, as music sites do): the title of any other page is not
        // sent to the lyrics services.
        // Spotify's DJ talking, a podcast or an ad: not a song, no lyrics to look for
        // (a search for "Up next" could bring a song of that name).
        if track.isSpotifyNonSong {
            Log.line("sync: '\(track.title)' is not a song (\(track.spotifyURL ?? "")): no lyrics")
            lyricsTask?.cancel()
            isLoading = false
            lyricsNotFound = true
            return
        }
        if track.source == .browser, track.artist.isEmpty || track.artist == track.siteName {
            lyricsTask?.cancel()
            isLoading = false
            lyricsNotFound = true
            return
        }

        // A tab that plays something else (a tutorial, a trailer) has none either.
        if !track.looksLikeMusic {
            Log.line("sync: the tab does not look like a song: no lyrics")
            lyricsTask?.cancel()
            isLoading = false
            lyricsNotFound = true
            return
        }

        startLyrics(for: track)
    }

    /// Looks for the lyrics of the song again, forgetting what was known of it: the user
    /// says so, also for a tab that did not look like a song.
    func searchLyricsAgain() async {
        let track = nowPlaying
        guard track.hasTrack, !track.isSpotifyNonSong,
              track.source != .browser || !(track.artist.isEmpty || track.artist == track.siteName)
        else { return }
        Log.line("sync: looking for the lyrics of '\(track.title)' again")
        await LyricsProvider.shared.forget(track.trackKey)
        await HTTPCache.shared.forgetAll()
        guard nowPlaying.trackKey == track.trackKey else { return }
        trackSerial += 1
        lyrics = nil
        lyricsNotFound = false
        isLoading = true
        startLyrics(for: track)
    }

    private func startLyrics(for track: NowPlaying) {
        // The lyrics are fetched in a task of their own. Waiting for them here
        // would stop the polling, and with it the position, for as long as the
        // sources take, and a later upgrade (real word timing) would keep it
        // stopped even longer.
        lyricsTask?.cancel()
        let serial = trackSerial
        lyricsTask = Task { [weak self] in await self?.loadLyrics(for: track, serial: serial) }
    }

    private func readMetadata() async -> PlayerTrackMetadata {
        await withCheckedContinuation { continuation in
            source.readTrack { continuation.resume(returning: $0) }
        }
    }

    // MARK: - Lyrics

    /// Fetches the lyrics and keeps listening for a better version.
    ///
    /// The first answer is shown at once. A later one replaces it only when it
    /// has real word timing and the first did not (`LyricsProvider` decides).
    private func loadLyrics(for track: NowPlaying, serial: Int) async {
        if LyricsStore.read(track.trackKey) == .nothing {
            Log.line("sync: '\(track.title)' had no lyrics anywhere a few days ago, not asking again")
            isLoading = false
            lyricsNotFound = true
            return
        }
        var failures = await HTTPCache.shared.failures
        /// Whether every service answered since the last look.
        func everyoneAnswered() async -> Bool {
            let now = await HTTPCache.shared.failures
            defer { failures = now }
            return now == failures
        }

        var found = await receive(from: LyricsProvider.shared.results(for: track), for: track, serial: serial)
        guard !Task.isCancelled, trackSerial == serial else { return }
        isLoading = false
        guard !found else { return }

        // Nothing found. The overlay moves the cover to the middle, and if some
        // source did not answer, one more try is made a little later: they fail in
        // bursts (LRCLIB answers 503 for a minute at a time), and a song that is
        // missing now is often there a few seconds on.
        lyricsNotFound = true
        if await everyoneAnswered() {
            Log.line("sync: nobody has the lyrics of '\(track.title)', remembered for some days")
            LyricsStore.save(.nothing, for: track.trackKey)
            return
        }
        Log.line("sync: no lyrics for '\(track.title)', trying again in 8 s")

        try? await Task.sleep(nanoseconds: 8_000_000_000)
        guard !Task.isCancelled, trackSerial == serial else { return }

        found = await receive(from: LyricsProvider.shared.results(for: track), for: track, serial: serial)
        if found {
            Log.line("sync: the second try found lyrics for '\(track.title)'")
        } else if await everyoneAnswered(), !Task.isCancelled, trackSerial == serial {
            LyricsStore.save(.nothing, for: track.trackKey)
        }
    }

    /// Takes the lyrics from the stream as they arrive. Returns whether any did.
    private func receive(from stream: AsyncStream<Lyrics>, for track: NowPlaying, serial: Int) async -> Bool {
        var found = false
        for await result in stream {
            guard !Task.isCancelled, trackSerial == serial else { return found }
            lyrics = result
            lyricsNotFound = false
            isLoading = false
            found = true
            Log.line("""
            sync: lyrics for '\(track.title)' from \(result.source.rawValue) \
            (\(result.lines.count) lines, word timing \(result.wordTimingQuality.rawValue))
            """)
        }
        return found
    }
}
