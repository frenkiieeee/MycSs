import Foundation

/// Checks of spec 020 that need no player, permission or network: the position
/// between readings, what is used when Music will not say what plays, and the
/// choice of the lyrics.
extension SelfTest {

    private static func check020(_ ok: Bool, _ what: String) {
        print(ok ? "  OK: \(what)" : "  !! FAIL: \(what)")
    }

    @MainActor
    static func testSync() async {
        testPlaybackAnchor()
        await testTrackIdentity()
        testMusicFallback()
        testLyricsMatch()
    }

    private static func testPlaybackAnchor() {
        print("\n-- The position between readings (spec 020) --")
        // Up to the five seconds of a closed notch (spec 027).
        for interval in [0.2, 0.5, 1.5, 5] {
            var anchor = PlaybackAnchor()
            let start = Date()
            anchor.set(0, at: start, paused: false)
            var worst = 0.0
            var now = 0.0
            for step in 1...600 {
                // Readings that do not come exactly on time, with a little noise.
                now += interval + Double(step % 5) * 0.01
                let noise = Double(step % 7 - 3) * 0.008
                anchor.observe(now + noise, at: start.addingTimeInterval(now), isPlaying: true)
                if step > 20 { worst = max(worst, abs(anchor.position(at: start.addingTimeInterval(now)) - now)) }
            }
            check020(worst < 0.05, "reading every \(interval) s, the position stays within 50 ms (worst \(Int(worst * 1000)) ms)")
        }

        var anchor = PlaybackAnchor()
        let start = Date()
        anchor.set(10, at: start, paused: false)
        check020(anchor.observe(13, at: start.addingTimeInterval(1), isPlaying: true) && anchor.position(at: start.addingTimeInterval(1)) == 13,
                 "a jump of two seconds is taken at once")
        var far = PlaybackAnchor()
        far.set(10, at: start, paused: false)
        far.observe(75, at: start.addingTimeInterval(5), isPlaying: true)
        check020(abs(far.position(at: start.addingTimeInterval(6)) - 76) < 0.001, "and after five seconds without a reading, a jump is put right by the next one")
        anchor.observe(14, at: start.addingTimeInterval(2), isPlaying: false)
        check020(anchor.isPaused && anchor.position(at: start.addingTimeInterval(60)) == 14, "paused, it stays where the player says")
        anchor.observe(14, at: start.addingTimeInterval(60), isPlaying: true)
        check020(abs(anchor.position(at: start.addingTimeInterval(61)) - 15) < 0.001, "and moves on from there when it resumes")
        check020(anchor.observe(0, at: start.addingTimeInterval(61), isPlaying: true), "starting the same song again is a jump")
        anchor.setPaused(true, at: start.addingTimeInterval(63))
        check020(abs(anchor.position(at: start.addingTimeInterval(90)) - 2) < 0.001, "the pause button stops it at once")
    }

    /// A browser page that names nobody, so no lyrics are asked to any service.
    private final class TitledPlayer: PlayerSource {
        var id: NowPlaying.Source { .browser }
        var artist = ""
        func readPosition(completion: @escaping (PlayerSnapshot) -> Void) {}
        func readTrack(completion: @escaping (PlayerTrackMetadata) -> Void) {
            completion(PlayerTrackMetadata(title: "", artist: artist, album: artist.isEmpty ? "" : "B", durationSec: 100, site: artist))
        }
        func artworkURL() -> String? { nil }
    }

    private static func testTrackIdentity() async {
        print("\n-- Songs with the same title --")
        let player = TitledPlayer()
        let engine = SyncEngine(source: player)
        func snapshot(_ id: String) -> PlayerSnapshot {
            PlayerSnapshot(isPlaying: true, positionSec: 1, title: "Intro", latency: 0, takenAt: Date(), trackID: id)
        }
        player.artist = "one.example"
        await engine.apply(snapshot("A1"))
        player.artist = "two.example"
        await engine.apply(snapshot("A1"))
        let same = await engine.current.artist
        await engine.apply(snapshot("B2"))
        let other = await engine.current.artist
        check020(same == "one.example", "the same id and title are the same song")
        check020(other == "two.example", "another id with the same title is another song")
    }

    private static func testMusicFallback() {
        print("\n-- When Music will not say what plays --")
        let now = Date()
        let info = MusicPlayerInfo.parse([
            "Player State": "Playing", "Name": "Nueva", "Artist": "Alguien", "Album": "Disco",
            "Total Time": NSNumber(value: 201_000), "PersistentID": NSNumber(value: Int64(-2)),
        ], now: now.addingTimeInterval(-12))
        check020(info?.duration == 201 && info?.persistentID == "FFFFFFFFFFFFFFFE", "the announcement of Music is read")

        let fine = AppleMusicSource.Reading(state: "playing", position: 30, title: "Vieja", trackID: "01", errorCode: 0)
        check020(AppleMusicSource.resolve(fine, info: info, system: nil).title == "Vieja", "with a track, AppleScript wins")

        let broken = AppleMusicSource.Reading(state: "playing", position: 0, title: "", trackID: "", errorCode: -1728)
        let announced = AppleMusicSource.resolve(broken, info: info, system: nil, now: now)
        check020(announced.title == "Nueva" && announced.fallback?.artist == "Alguien" && announced.fallback?.durationSec == 201,
                 "without one, the announcement says the song")
        check020(abs(announced.position - 12) < 0.001, "and, with no position, the time since it was announced")

        let system = SystemNowPlaying.State(
            bundleID: "com.apple.Music", isPlaying: true, title: "Del sistema", artist: "Otra", album: "",
            elapsed: 44, duration: 180, rate: 1, timestamp: Date()
        )
        let read = AppleMusicSource.resolve(broken, info: nil, system: system)
        check020(read.title == "Del sistema" && read.position >= 44, "and else the system's Now Playing")
        var foreign = system
        foreign.bundleID = "com.google.Chrome"
        check020(AppleMusicSource.resolve(broken, info: nil, system: foreign).title.isEmpty, "never what another app plays")
        let stopped = AppleMusicSource.Reading(state: "stopped", position: 0, title: "", trackID: "", errorCode: 0)
        check020(AppleMusicSource.resolve(stopped, info: info, system: system).title.isEmpty, "stopped, there is no song")
    }

    private static func testLyricsMatch() {
        print("\n-- Choosing the lyrics --")
        func playing(_ title: String, _ artist: String, _ seconds: Double, _ source: NowPlaying.Source = .spotify) -> NowPlaying {
            NowPlaying(source: source, title: title, artist: artist, durationSec: seconds)
        }
        func score(_ title: String, _ artist: String, _ seconds: Double?, _ track: NowPlaying) -> Double? {
            LyricsMatch.score(title: title, artists: [artist], duration: seconds, for: track)
        }
        let nasa = playing("LA NASA", "Sech", 200)
        check020((score("LA NASA", "Sech", 201, nasa) ?? 0) >= LyricsMatch.confident, "the right song is confident")
        check020(score("NASA", "Ariana Grande", 200, nasa) == nil, "\"NASA\" of someone else is not \"LA NASA\"")
        check020(score("NASA", "Sech", 190, nasa) == nil, "nor of the same artist with another length")
        check020(score("LA NASA", "Sech", 240, nasa) == nil, "a much longer recording is rejected")
        check020(score("LA NASA", "Banda Tributo", 200, nasa) == nil, "and the same title by someone else")
        check020(score("LA NASA (En Vivo)", "Sech", 200, nasa) == nil, "a live take only fits a live track")
        check020(score("Song - Remastered 2011", "Queen", 355, playing("Song", "Queen", 355)) != nil, "decorations do not count")
        check020(score("Ojitos Lindos", "Bomba Estéreo", 258, playing("Ojitos Lindos", "Bad Bunny, Bomba Estéreo", 258)) != nil,
                 "any of the credited artists will do")
        check020(score("月亮代表我的心", "Teresa Teng", 213, playing("月亮代表我的心", "邓丽君", 213)) != nil,
                 "an artist written in another alphabet, with title and length exact")
        check020(score("Bohemian Rhapsody", "Queen", 355, playing("Queen - Bohemian Rhapsody (Official Video)", "Queen Official", 367, .browser)) != nil,
                 "a video called \"Artist - Song\" finds its song")

        func lyrics(_ score: Double, _ quality: Lyrics.WordTimingQuality) -> Lyrics {
            Lyrics(lines: [], duration: 0, source: .lrclib, wordTimingQuality: quality, matchScore: score)
        }
        check020(LyricsProvider.isBetter(lyrics(8, .interpolated), than: lyrics(5, .interpolated)), "a clearly better fit replaces what is shown")
        check020(!LyricsProvider.isBetter(lyrics(8, .interpolated), than: lyrics(7, .interpolated)), "a slightly better one does not")
        check020(LyricsProvider.isBetter(lyrics(7, .real), than: lyrics(8, .interpolated)), "real word timing wins between similar ones")
        check020(!LyricsProvider.isBetter(lyrics(4, .real), than: lyrics(8, .interpolated)), "not when it fits much worse")
    }
}
