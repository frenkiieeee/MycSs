import Foundation

/// Reads the current track and playback position from the Music app.
///
/// It works exactly like `SpotifySource`, and for the same reasons (see there for
/// the measurements): AppleScript instead of MediaRemote (see
/// `docs/decisions/001-applescript-no-mediaremote.md`), a cheap reading several
/// times per second and an expensive one once per track, all of it on a private
/// serial queue.
///
/// Differences from Spotify that matter:
///
/// - Music reports the duration in **seconds**; Spotify reports milliseconds.
/// - Music has no web URL for the artwork. It hands over the image itself, as
///   raw data, so `artworkURL()` is nil and `artworkData()` carries the cover.
/// - There is no `spotify url` equivalent, so `trackURL` is nil.
///
/// The same pitfalls apply as with Spotify: the decimal separator follows the
/// system locale (`157,53`), and the variable that holds the player state must
/// not be called `st`.
struct AppleMusicSource: PlayerSource {

    let id: NowPlaying.Source = .appleMusic

    var isAvailable: Bool { RunningApps.shared.contains("com.apple.Music") }

    /// State and position are asked **apart from the current track**: since macOS 26
    /// `current track` can fail for a streamed song that is not in the library, and
    /// that must not take the rest of the reading with it. The last value is the
    /// error of the track, 0 when it was read.
    private static let positionScript = """
    if application "Music" is running then
        tell application "Music"
            try
                set pState to (player state as text)
            on error number errCode
                return {"unknown", 0, "", "", errCode}
            end try
            set p to 0
            try
                set p to player position
            end try
            set nm to ""
            set pid to ""
            set errCode to 0
            try
                set nm to name of current track
                try
                    set pid to persistent ID of current track
                end try
            on error number trackError
                set errCode to trackError
            end try
            return {pState, p, nm, pid, errCode}
        end tell
    else
        return {"stopped", 0, "", "", 0}
    end if
    """

    private static let trackScript = """
    if application "Music" is running then
        tell application "Music"
            try
                set t to current track
                set ar to artist of t
                set al to album of t
                set dur to duration of t
                return {name of t, ar, al, dur}
            on error
                return {"", "", "", 0}
            end try
        end tell
    else
        return {"", "", "", 0}
    end if
    """

    /// The cover as raw bytes. The image format is whatever Music stores
    /// (JPEG, PNG or TIFF), and `NSImage` reads all of them.
    private static let artworkScript = """
    if application "Music" is running then
        tell application "Music"
            try
                set t to current track
                if (count of artworks of t) > 0 then
                    return {persistent ID of t, data of artwork 1 of t}
                end if
                return ""
            on error
                return ""
            end try
        end tell
    else
        return ""
    end if
    """

    private static let queue = DispatchQueue(label: "com.mycss.music", qos: .userInitiated)

    private static let compiledPositionScript = NSAppleScript(source: positionScript)
    private static let compiledTrackScript = NSAppleScript(source: trackScript)
    private static let compiledArtworkScript = NSAppleScript(source: artworkScript)

    // MARK: - PlayerSource

    func readPosition(completion: @escaping (PlayerSnapshot) -> Void) {
        MusicPlayerInfo.shared.start()
        Self.queue.async {
            let started = Date()
            var reading = Self.runPosition()
            let latency = Date().timeIntervalSince(started)

            // Same correction as Spotify: the sample is taken halfway through
            // the round trip.
            if reading.state == "playing", reading.position > 0, latency > 0, latency < 1 {
                reading.position += latency * 0.5
            }

            // The other sources only matter when Music will not say what plays.
            let needsHelp = reading.title.isEmpty && reading.state != "stopped"
            if needsHelp {
                SystemNowPlaying.shared.start(for: "music")
            } else {
                SystemNowPlaying.shared.stop(for: "music")
            }
            let resolved = Self.resolve(
                reading,
                info: needsHelp ? MusicPlayerInfo.shared.latest : nil,
                system: needsHelp ? SystemNowPlaying.shared.latest : nil
            )
            Self.fallbackTrack = resolved.fallback
            Self.lastTrackID = resolved.trackID
            Self.note(reading, resolved: resolved)

            completion(PlayerSnapshot(
                isPlaying: resolved.isPlaying,
                positionSec: resolved.position,
                title: resolved.title,
                latency: latency,
                takenAt: Date(),
                trackID: resolved.trackID
            ))
        }
    }

    func readTrack(completion: @escaping (PlayerTrackMetadata) -> Void) {
        Self.queue.async {
            let (title, artist, album, duration) = Self.runTrack()
            if title.isEmpty, let fallback = Self.fallbackTrack {
                completion(fallback)
                return
            }
            completion(PlayerTrackMetadata(
                title: title,
                artist: artist,
                album: album,
                durationSec: duration,
                trackURL: nil
            ))
        }
    }

    func idle() {
        Self.queue.async { SystemNowPlaying.shared.stop(for: "music") }
    }

    // MARK: - When Music will not say

    /// What the position script answered.
    struct Reading: Equatable {
        /// "playing", "paused", "stopped", or "unknown" when not even that could be asked.
        var state: String
        var position: TimeInterval
        var title: String
        var trackID: String
        var errorCode: Int
    }

    struct Resolved {
        var isPlaying: Bool
        var position: TimeInterval
        var title: String
        var trackID: String
        /// The metadata, when it did not come from AppleScript.
        var fallback: PlayerTrackMetadata?
        /// Where the title came from, for the log.
        var origin: String
    }

    /// Completes a reading without a title from what Music announced, and else from
    /// the system's Now Playing.
    static func resolve(
        _ reading: Reading,
        info: MusicPlayerInfo.State?,
        system: SystemNowPlaying.State?,
        now: Date = Date()
    ) -> Resolved {
        var resolved = Resolved(
            isPlaying: reading.state == "playing", position: reading.position,
            title: reading.title, trackID: reading.trackID, fallback: nil, origin: "music"
        )
        guard reading.title.isEmpty, reading.state != "stopped" else { return resolved }

        let announced = info.flatMap { $0.isStopped || $0.title.isEmpty ? nil : $0 }
        let playing = system.flatMap { $0.bundleID == "com.apple.Music" && !$0.title.isEmpty ? $0 : nil }
        if let announced {
            let sameSong = playing?.title == announced.title ? playing : nil
            resolved.title = announced.title
            resolved.trackID = announced.persistentID
            resolved.origin = "announcement"
            resolved.fallback = PlayerTrackMetadata(
                title: announced.title, artist: announced.artist, album: announced.album,
                durationSec: announced.duration > 0 ? announced.duration : sameSong?.duration ?? 0
            )
            if reading.state == "unknown" { resolved.isPlaying = announced.isPlaying }
            if resolved.position <= 0 {
                resolved.position = sameSong?.position
                    ?? (resolved.isPlaying ? max(now.timeIntervalSince(announced.receivedAt), 0) : 0)
            }
        } else if let playing {
            resolved.title = playing.title
            resolved.origin = "now playing"
            resolved.fallback = PlayerTrackMetadata(
                title: playing.title, artist: playing.artist, album: playing.album,
                durationSec: playing.duration
            )
            if reading.state == "unknown" { resolved.isPlaying = playing.isPlaying }
            if resolved.position <= 0 { resolved.position = playing.position }
        }
        return resolved
    }

    // Only touched on `queue`.
    private static var fallbackTrack: PlayerTrackMetadata?
    private static var lastTrackID = ""
    private static var lastNote = ""

    /// Says once per song that Music would not answer, and what was used instead.
    private static func note(_ reading: Reading, resolved: Resolved) {
        guard reading.errorCode != 0 else {
            lastNote = ""
            return
        }
        let text = "music: current track failed (\(reading.errorCode)), "
            + (resolved.title.isEmpty ? "and nothing else knows the song" : "using the \(resolved.origin) for '\(resolved.title)'")
        guard text != lastNote else { return }
        lastNote = text
        Log.warn(text)
    }

    func artworkURL() -> String? { nil }

    func send(_ command: PlayerCommand) {
        AppleScriptValue.run(command, app: "Music", on: Self.queue)
    }

    /// Shuffle, and repeat (off, all or one).
    func playModes() -> PlayModes? {
        Self.queue.sync {
            guard let script = Self.compiledModesScript else { return nil }
            var error: NSDictionary?
            let output = script.executeAndReturnError(&error)
            guard error == nil, output.numberOfItems >= 2 else { return nil }
            return PlayModes(
                shuffle: AppleScriptValue.string(output.atIndex(1)) == "true",
                repeatMode: RepeatMode(rawValue: AppleScriptValue.string(output.atIndex(2))) ?? .off
            )
        }
    }

    private static let modesScript = """
    if application "Music" is running then
        tell application "Music"
            try
                return {shuffle enabled as text, song repeat as text}
            on error
                return {"false", "off"}
            end try
        end tell
    else
        return {"false", "off"}
    end if
    """
    private static let compiledModesScript = NSAppleScript(source: modesScript)

    func artworkData() -> Data? {
        // On the player's own queue, so it never overlaps another Apple Event.
        Self.queue.sync {
            guard let script = Self.compiledArtworkScript else { return nil }
            var error: NSDictionary?
            let output = script.executeAndReturnError(&error)
            guard error == nil, output.numberOfItems >= 2 else { return nil }
            // Music can have moved on since the last reading: that cover is another song's.
            let owner = AppleScriptValue.string(output.atIndex(1))
            guard Self.lastTrackID.isEmpty || owner == Self.lastTrackID,
                  let data = output.atIndex(2)?.data, !data.isEmpty
            else { return nil }
            return data
        }
    }

    // MARK: - Script execution

    private static func runPosition() -> Reading {
        let nothing = Reading(state: "stopped", position: 0, title: "", trackID: "", errorCode: 0)
        guard let script = compiledPositionScript else { return nothing }
        var error: NSDictionary?
        let output = script.executeAndReturnError(&error)

        if let error {
            report(error)
            return nothing
        }
        guard output.numberOfItems >= 5 else { return nothing }

        return Reading(
            state: AppleScriptValue.string(output.atIndex(1)).lowercased(),
            position: AppleScriptValue.number(output.atIndex(2)),
            title: AppleScriptValue.string(output.atIndex(3)),
            trackID: AppleScriptValue.string(output.atIndex(4)),
            errorCode: Int(output.atIndex(5)?.int32Value ?? 0)
        )
    }

    private static func runTrack() -> (String, String, String, Double) {
        guard let script = compiledTrackScript else { return ("", "", "", 0) }
        var error: NSDictionary?
        let output = script.executeAndReturnError(&error)

        if let error {
            report(error)
            return ("", "", "", 0)
        }
        guard output.numberOfItems >= 4 else { return ("", "", "", 0) }

        return (
            AppleScriptValue.string(output.atIndex(1)),
            AppleScriptValue.string(output.atIndex(2)),
            AppleScriptValue.string(output.atIndex(3)),
            AppleScriptValue.number(output.atIndex(4))
        )
    }

    // MARK: - Errors

    private static var didReportPermissionDenied = false

    private static func report(_ error: NSDictionary) {
        let code = (error[NSAppleScript.errorNumber] as? Int) ?? 0
        // -600 = not running (expected), -1743 = Automation permission denied.
        if code == -1743 {
            guard !didReportPermissionDenied else { return }
            didReportPermissionDenied = true
            Log.error("""
            music: Automation permission denied. Enable it in
            System Settings > Privacy & Security > Automation > MycSs > Music
            """)
        } else if code != -600 {
            Log.warn("music: AppleScript error \(code)")
        }
    }
}
