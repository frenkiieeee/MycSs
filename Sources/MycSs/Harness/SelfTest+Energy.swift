import Foundation

/// Checks of spec 027 that need no player, permission or network: how often things run,
/// when the display is let go, what is searched and what is kept.
extension SelfTest {

    private static func check027(_ ok: Bool, _ what: String) {
        print(ok ? "  OK: \(what)" : "  !! FAIL: \(what)")
    }

    @MainActor
    static func testEnergy() async {
        testPace()
        testLockLook()
        testDisplayPolicy()
        testMusicGuess()
        testLyricsStore()
        testFills()
        await testNap()
        await testClosedPlayers()
    }

    private static func testPace() {
        print("\n-- How often things run (spec 027) --")
        func every(_ need: PollPace.Need, _ source: NowPlaying.Source = .spotify, paused: Bool = false, player: Bool = true) -> TimeInterval? {
            PollPace.interval(need, source: source, isPaused: paused, hasPlayer: player)
        }
        check027(every(.nothing) == nil, "with the displays off, no player is asked")
        check027(every(.lyrics) == 0.5 && every(.openNotch) == 1 && every(.closedNotch) == 5,
                 "the more is on screen, the more often it is asked")
        check027(every(.closedNotch, .browser) == 2 && every(.closedNotch, .browser, paused: true) == 5,
                 "a browser says nothing by itself, so it is asked more often while it plays")
        check027(every(.lyrics, player: false) == 30, "with no player open, it only looks for one now and then")

        check027(Beat(.init()) == .calm, "at rest the loop is calm")
        check027(Beat(.init(isLocked: true)) == .fast && Beat(.init(notchNeedsIt: true)) == .fast
                 && Beat(.init(buttonDown: true)) == .fast && Beat(.init(closesOnInput: true)) == .fast,
                 "locked, with the notch in use or a button down, it is fast")
        check027(Beat(.init(isAwake: false, isLocked: true, notchNeedsIt: true)) == .asleep,
                 "and with the displays off nothing makes it fast")
    }

    private static func testLockLook() {
        print("\n-- Looking for the lock screen (spec 027) --")
        var look = LockLook()
        let start = Date()
        /// How many times it looks in these seconds, asked twelve times each by two displays.
        func looks(from: Double, to: Double, _ spaces: Set<UInt64>) -> Int {
            var count = 0
            for step in Int(from * 12.5)..<Int(to * 12.5) {
                for display in 0..<2 where look.isDue(
                    spaces: spaces, now: start.addingTimeInterval(Double(step) * 0.08 + Double(display) * 0.002)
                ) { count += 1 }
            }
            return count
        }
        check027(looks(from: 0, to: 2, [1, 2]) == 25, "after a lock it looks on every turn, once for all the displays")
        _ = looks(from: 2, to: 10.5, [1, 2])
        check027((9...11).contains(looks(from: 10.5, to: 20.5, [1, 2])), "when nothing changes, once a second")
        check027(looks(from: 20.5, to: 22.5, [1, 2, 3]) == 25, "and with a new Space it is back to every turn")
    }

    private static func testDisplayPolicy() {
        print("\n-- Letting the display sleep (spec 027) --")
        func hold(_ mode: AppSettings.DisplayMode, pausedFor: TimeInterval = 0, battery: Bool = false, off: Bool = false) -> DisplayPower.Mode? {
            DisplayPolicy.hold(mode, minutes: 5, pausedFor: pausedFor, onBattery: battery, offOnBattery: off)
        }
        check027(hold(.whilePlaying) == .keepAwake && hold(.whilePlaying, pausedFor: 60) == .keepAwake,
                 "it stays on while music plays, and in a short pause")
        check027(hold(.whilePlaying, pausedFor: 121) == nil, "two minutes after the music stops it is let go")
        check027(hold(.keepAwake, pausedFor: 9999) == .keepAwake && hold(.sleepAfterMinutes) == .sleepAfter(minutes: 5),
                 "the other modes do what they say")
        check027(hold(.keepAwake, battery: true, off: true) == nil && hold(.keepAwake, battery: true) == .keepAwake
                 && hold(.keepAwake, off: true) == .keepAwake, "on battery it is only let go when the user asked for it")
    }

    private static func testMusicGuess() {
        print("\n-- Which videos are songs (spec 027) --")
        func isSong(_ title: String, _ artist: String, _ seconds: Double, _ page: String = "https://www.youtube.com/watch?v=x") -> Bool {
            MusicGuess.looksLikeMusic(title: title, artist: artist, album: "", duration: seconds, pageURL: page)
        }
        let songs: [(String, String, Double)] = [
            ("Bad Bunny - Tití Me Preguntó (Video Oficial)", "Bad Bunny", 245),
            ("Queen \u{2013} Bohemian Rhapsody (Official Video Remastered)", "Queen Official", 367),
            ("Blinding Lights", "The Weeknd - Topic", 200),
            ("Ojitos Lindos", "Bad Bunny", 258),
            ("Shape of You", "EdSheeranVEVO", 263),
            ("La canción (letra)", "Letras y más", 242),
        ]
        for (title, artist, seconds) in songs { check027(isSong(title, artist, seconds), "\"\(title)\" is a song") }
        let others: [(String, String, Double)] = [
            ("Cómo instalar Homebrew en tu Mac, tutorial completo", "Canal de Mac", 420),
            ("SwiftUI layout explained in 10 minutes", "A developer", 610),
            ("Podcast 45: hablamos de todo un poco", "Dos amigos", 5400),
            ("Mira esto", "Alguien", 24),
            ("The whole story of the building nobody wanted to finish", "History channel", 700),
        ]
        for (title, artist, seconds) in others { check027(!isSong(title, artist, seconds), "\"\(title)\" is not") }
        check027(isSong("Tutorial", "Alguien", 200, "https://music.youtube.com/watch?v=x"), "YouTube Music only plays songs")
        check027(!isSong("Tutorial", "Alguien", 200, "https://notmusic.youtube.com.example/watch"), "a site that only looks like it does not count")

        var tab = NowPlaying(source: .browser, title: "Cómo hacer pan casero", artist: "Cocina", album: "Google Chrome", durationSec: 600)
        tab.spotifyURL = "https://www.youtube.com/watch?v=x"
        check027(!tab.looksLikeMusic, "the browser's name is not an album")
        check027(NowPlaying(source: .spotify, title: "Tutorial", artist: "Alguien", durationSec: 30).looksLikeMusic,
                 "what a music player plays is always a song")
    }

    private static func testLyricsStore() {
        print("\n-- Lyrics kept between launches (spec 027) --")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("mycss-lyrics-\(UUID().uuidString)")
        LyricsStore.overrideDirectory = folder
        defer {
            LyricsStore.overrideDirectory = nil
            try? FileManager.default.removeItem(at: folder)
        }
        let line = LyricLine(startTime: 1, endTime: 3, text: "una línea", words: [LyricWord(text: "una ", startTime: 1, duration: 0.5)])
        func lyrics(_ quality: Lyrics.WordTimingQuality) -> LyricsStore.Entry {
            .lyrics(Lyrics(lines: [line], duration: 200, source: .netease, wordTimingQuality: quality, matchScore: 7))
        }
        let now = Date()
        func later(_ days: Double) -> Date { now.addingTimeInterval(days * LyricsStore.day) }

        check027(LyricsStore.read("a|b|c") == nil, "nothing is kept of a song never seen")
        LyricsStore.save(lyrics(.real), for: "a|b|c", now: now)
        check027(LyricsStore.read("a|b|c", now: later(59)) == lyrics(.real), "the lyrics come back as they were")
        check027(LyricsStore.read("a|b|c", now: later(61)) == nil, "and expire")
        LyricsStore.save(lyrics(.interpolated), for: "d|e|f", now: now)
        check027(LyricsStore.read("d|e|f", now: later(13)) != nil && LyricsStore.read("d|e|f", now: later(15)) == nil,
                 "those with guessed timing expire sooner")
        LyricsStore.save(.nothing, for: "g|h|i", now: now)
        check027(LyricsStore.read("g|h|i", now: later(6)) == .nothing && LyricsStore.read("g|h|i", now: later(8)) == nil,
                 "a song without lyrics is remembered for a week")
        LyricsStore.forget("a|b|c")
        check027(LyricsStore.read("a|b|c", now: now) == nil, "a song can be forgotten")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        check027(names.count == 2 && names.allSatisfy { $0.count == 69 }, "the files do not say which songs they are")
    }

    private static func testFills() {
        print("\n-- The word being sung --")
        let line = LyricLine(startTime: 10, endTime: 14, text: "uno dos", words: [
            LyricWord(text: "uno ", startTime: 10, duration: 1), LyricWord(text: "dos", startTime: 11, duration: 0),
        ])
        check027(LyricsViewModel.fills(of: line, at: 9) == [0, 0], "before the line nothing is lit")
        check027(LyricsViewModel.fills(of: line, at: 10.5) == [0.5, 0], "a word fills with its own time")
        check027(LyricsViewModel.fills(of: line, at: 11.2) == [1, 0.5], "one without a length takes a moment")
        check027(LyricsViewModel.fills(of: line, at: 20) == [1, 1], "and all of it is lit at the end")
        check027(LyricsViewModel.fills(of: line, at: 10.5) == LyricsViewModel.fills(of: line, at: 10.501),
                 "a change too small to see is no change")
    }

    private static func testNap() async {
        print("\n-- Pauses that can be cut short (spec 027) --")
        func measure(_ body: () async -> Void) async -> TimeInterval {
            let start = Date()
            await body()
            return Date().timeIntervalSince(start)
        }
        let nap = Nap()
        let whole = await measure { await nap.rest(0.15, tolerance: 0) }
        check027(whole >= 0.14, "a pause lasts what it was asked")
        let cut = await measure {
            Task.detached { try? await Task.sleep(nanoseconds: 50_000_000); nap.wake() }
            await nap.rest(5, tolerance: 0)
        }
        check027(cut < 2, "waking it ends it")
        nap.wake()
        let missed = await measure { await nap.rest(5, tolerance: 0) }
        check027(missed < 2, "a call that came while it worked is not lost")
        let after = await measure { await nap.rest(0.15, tolerance: 0) }
        check027(after >= 0.14, "and it counts only once")
    }

    /// A player that is open or closed, and counts how often it is asked.
    private final class CountedPlayer: PlayerSource {
        let id: NowPlaying.Source
        var isAvailable: Bool
        private(set) var readings = 0

        init(_ id: NowPlaying.Source, open: Bool) {
            self.id = id
            isAvailable = open
        }

        func readPosition(completion: @escaping (PlayerSnapshot) -> Void) {
            readings += 1
            completion(PlayerSnapshot(isPlaying: true, positionSec: 1, title: "Song", latency: 0, takenAt: Date()))
        }
        func readTrack(completion: @escaping (PlayerTrackMetadata) -> Void) {}
        func artworkURL() -> String? { nil }
    }

    private static func testClosedPlayers() async {
        print("\n-- Players that are closed (spec 027) --")
        let spotify = CountedPlayer(.spotify, open: false), music = CountedPlayer(.appleMusic, open: true)
        let hub = PlayerHub(sources: [spotify, music], preference: { .automatic })
        func read() async -> PlayerSnapshot {
            await withCheckedContinuation { next in hub.readPosition { next.resume(returning: $0) } }
        }
        let first = await read()
        check027(spotify.readings == 0 && music.readings == 1 && first.source == .appleMusic, "a closed player is not asked")
        music.isAvailable = false
        let none = await read()
        check027(music.readings == 1 && !none.isPlaying && none.title.isEmpty && !hub.isAvailable, "with all closed there is no song")
        spotify.isAvailable = true
        let back = await read()
        check027(back.source == .spotify && back.isPlaying, "one that opens is found")
    }
}
