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

    /// How often the position is sampled from the player while the lyrics are on screen.
    private let pollInterval: TimeInterval = 0.2

    /// Whether something on screen needs the position several times a second: the lyrics
    /// of the lock screen, the screensaver. Without it (the notch is all that shows) the
    /// player is asked far less, which saves the app's work and the player's: every read
    /// is an Apple Event to Spotify or Music. The position is interpolated between reads
    /// either way, and a seek or a new song is still noticed within a second.
    private var wantsFastPolling = true
    private var lastPoll = Date.distantPast

    func setFastPolling(_ fast: Bool) {
        let wasFast = wantsFastPolling
        wantsFastPolling = fast
        // The lyrics are coming up: read now, not at the next wake-up.
        if fast, !wasFast, pollTask != nil {
            lastPoll = Date()
            Task { await poll() }
        }
    }

    /// The time between two reads right now.
    private var currentPollInterval: TimeInterval {
        if wantsFastPolling { return pollInterval }
        return isPaused ? 1.5 : 0.5
    }

    /// Position differences larger than this are treated as a seek rather than
    /// as normal drift.
    private static let largeJumpThreshold: TimeInterval = 4.0

    private var nowPlaying = NowPlaying()
    private var lyrics: Lyrics?

    /// The position and the moment it was observed. The pair is the anchor the
    /// interpolation works from.
    private var anchorPosition: TimeInterval = 0
    private var anchorDate: Date = Date()
    /// Set when the position is known not to be advancing (the track is paused).
    private var isPaused = false

    /// The title of the track whose metadata is currently loaded.
    private var loadedTitle: String = ""
    /// Whether a metadata read is already in flight.
    private var isLoadingTrack = false
    /// Whether the lyrics of the current track are being fetched.
    private var isLoading = false

    private var pollTask: Task<Void, Never>?

    // MARK: - Public state

    /// The track currently playing.
    var current: NowPlaying { nowPlaying }

    /// True once every source has answered and none had lyrics for the track.
    ///
    /// The overlay uses it to move the cover to the middle of the screen.
    private(set) var lyricsNotFound = false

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
    var position: TimeInterval {
        guard !isPaused else { return anchorPosition }
        return anchorPosition + Date().timeIntervalSince(anchorDate)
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

        // Read the track straight away.
        Task { await poll() }

        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let step = await self?.wakeStep else { return }
                try? await Task.sleep(nanoseconds: UInt64(step * 1_000_000_000))
                // In the slow mode some wake-ups do not read anything.
                guard let self, await self.isDueForPoll() else { continue }
                await self.poll()
            }
        }
    }

    /// How long the loop sleeps between wake-ups: the poll interval itself while the
    /// lyrics are on screen, and half a second otherwise, so the loop is not woken
    /// five times a second to do nothing.
    private var wakeStep: TimeInterval { wantsFastPolling ? pollInterval : 0.5 }

    private func isDueForPoll() -> Bool {
        let now = Date()
        guard now.timeIntervalSince(lastPoll) >= currentPollInterval - 0.05 else { return false }
        lastPoll = now
        return true
    }

    // MARK: - Commands

    /// Sends a command to the player and updates the picture straight away.
    ///
    /// The player takes a moment to answer, and the poll is five times a second
    /// at best, so waiting for it would make every button feel dead. The
    /// position is moved at once, and the next poll corrects it if the player
    /// disagrees.
    func perform(_ command: PlayerCommand) {
        switch command {
        case .playPause:
            if isPaused {
                anchorDate = Date()
            } else {
                anchorPosition = position
            }
            isPaused.toggle()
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
            anchorPosition = target
            anchorDate = Date()
            source.send(.seek(target))
        }

        // A reading soon after, so a skipped track or a refused command shows.
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            await self?.poll()
        }
    }

    /// Shuffle and repeat of the player being followed (Spotify and Music).
    private(set) var modes = PlayModes()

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
        if moved { await poll() }
        return moved
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
        Log.line("sync: polling stopped")
    }

    // MARK: - Polling

    private func poll() async {
        let snapshot = await withCheckedContinuation { continuation in
            source.readPosition { continuation.resume(returning: $0) }
        }
        await apply(snapshot)
    }

    private func apply(_ snapshot: PlayerSnapshot) async {
        let observed = snapshot.positionSec
        let now = snapshot.takenAt

        // The playing state changed.
        if snapshot.isPlaying != !isPaused {
            isPaused = !snapshot.isPlaying
        }

        // A different title means a different track: fetch the rest of the
        // metadata and the lyrics. This is the reliable signal, and it happens
        // once per song.
        //
        // This check comes first on purpose: it is also what handles the very
        // first reading of a session, where the title is new. Returning early
        // there would leave the app without lyrics until the next song.
        if !snapshot.title.isEmpty, snapshot.title != loadedTitle {
            loadedTitle = snapshot.title
            await refreshTrackMetadata()
            // The position belongs to the new track, so the anchor is reset.
            anchorPosition = observed
            anchorDate = now
            return
        }

        // The very first reading has no anchor to compare against: the position
        // is simply taken as it is, without reporting a phantom seek.
        if loadedTitle.isEmpty, nowPlaying.title.isEmpty {
            anchorPosition = observed
            anchorDate = now
            return
        }

        // Check for a seek.
        let predicted = position
        let difference = observed - predicted

        if abs(difference) > Self.largeJumpThreshold {
            // A seek, or the track restarted. Re-anchor without interpolating
            // across the jump.
            Log.line("""
            sync: seek detected (observed \(observed), expected \(predicted))
            """)
            anchorPosition = observed
        } else {
            // Normal drift: move the anchor a little towards the observation.
            // Trusting the observation completely would make the highlight jump
            // backwards on every poll, because the sample is always a little
            // stale. The correction is weighted so a single noisy sample
            // cannot yank the highlight.
            anchorPosition += difference * 0.5
        }
        anchorDate = now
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
        track.positionSec = anchorPosition
        nowPlaying = track
        Task { [weak self] in await self?.refreshModes() }

        Log.line("sync: track changed to '\(track.title)' by '\(track.artist)' (\(track.source.rawValue), \(track.spotifyURL ?? "no url"), album '\(track.album)')")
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

        // The lyrics are fetched in a task of their own. Waiting for them here
        // would stop the polling, and with it the position, for as long as the
        // sources take, and a later upgrade (real word timing) would keep it
        // stopped even longer.
        lyricsTask?.cancel()
        lyricsTask = Task { [weak self] in await self?.loadLyrics(for: track) }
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
    private func loadLyrics(for track: NowPlaying) async {
        var found = await receive(from: LyricsProvider.shared.results(for: track), for: track)
        guard !Task.isCancelled, loadedTitle == track.title else { return }
        isLoading = false
        guard !found else { return }

        // Nothing found. The overlay moves the cover to the middle, and one more
        // try is made a little later: the sources fail in bursts (LRCLIB answers
        // 503 for a minute at a time), and a song that is missing now is often
        // there a few seconds on.
        lyricsNotFound = true
        Log.line("sync: no lyrics for '\(track.title)', trying again in 8 s")

        try? await Task.sleep(nanoseconds: 8_000_000_000)
        guard !Task.isCancelled, loadedTitle == track.title else { return }

        found = await receive(from: LyricsProvider.shared.results(for: track), for: track)
        if found { Log.line("sync: the second try found lyrics for '\(track.title)'") }
    }

    /// Takes the lyrics from the stream as they arrive. Returns whether any did.
    private func receive(from stream: AsyncStream<Lyrics>, for track: NowPlaying) async -> Bool {
        var found = false
        for await result in stream {
            guard !Task.isCancelled, loadedTitle == track.title else { return found }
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
