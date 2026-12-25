import Foundation

/// A fast reading of a player: where the playhead is, whether it is moving, and
/// the title that identifies the track.
struct PlayerSnapshot {
    var isPlaying: Bool
    var positionSec: TimeInterval
    /// The title of the track, used to detect a change.
    var title: String
    var latency: TimeInterval
    var takenAt: Date
    /// The player's own id of the track, when it gives one.
    var trackID: String = ""
    /// Which player was read (a hub says which of its own).
    var source: NowPlaying.Source = .none
}

/// The metadata that is expensive to read, fetched once per track.
struct PlayerTrackMetadata {
    /// The title, read in the same script as the rest, so the four belong to the
    /// same track even when it changed since the fast reading. Empty when unknown.
    var title: String = ""
    var artist: String
    var album: String
    var durationSec: Double
    /// The player's own URL for the track (`spotify:track:<id>`), when it has one.
    var trackURL: String?
    /// For a browser tab: the site and the browser's bundle identifier.
    var site: String = ""
    var appBundleID: String = ""
}

/// What the player controls can ask a player to do.
enum PlayerCommand: Equatable {
    case playPause
    case next
    /// Goes back to the previous track. The engine turns it into "restart this
    /// one" when the track is already a few seconds in, like every player does.
    case previous
    /// Jumps to a position, in seconds.
    case seek(TimeInterval)
    /// Turns shuffle on or off (Spotify and Music only).
    case toggleShuffle
    /// Goes to the next repeat mode (Spotify: off or all; Music: off, all or one).
    case toggleRepeat
}

/// How a player repeats.
enum RepeatMode: String, Equatable {
    case off, all, one
}

/// Shuffle and repeat, as a player has them.
struct PlayModes: Equatable {
    var shuffle = false
    var repeatMode: RepeatMode = .off

    /// The repeat mode a press goes to. Spotify only knows off and all.
    func nextRepeat(supportsOne: Bool) -> RepeatMode {
        switch repeatMode {
        case .off: return .all
        case .all: return supportsOne ? .one : .off
        case .one: return .off
        }
    }
}

/// Something that can tell MycSs what is playing.
///
/// Every player talks to its app in its own way (today AppleScript), but the
/// rest of the app only needs these four things, so a new player is one new
/// conformance and nothing else changes.
///
/// The reading is split in two on purpose: `readPosition` is cheap and runs
/// several times per second, `readTrack` is expensive and only runs when the
/// title changes. See `SpotifySource` for the measurements behind that.
protocol PlayerSource {

    /// Which player this is, recorded on every `NowPlaying` it produces.
    var id: NowPlaying.Source { get }

    /// Reads position, state and title, off the main thread.
    func readPosition(completion: @escaping (PlayerSnapshot) -> Void)

    /// Reads the rest of the track's metadata, off the main thread.
    func readTrack(completion: @escaping (PlayerTrackMetadata) -> Void)

    /// The artwork URL of the current track, when the player exposes one.
    func artworkURL() -> String?

    /// The artwork itself, for players that hand over the image and not a URL.
    func artworkData() -> Data?

    /// Sends a command to the player, off the main thread.
    func send(_ command: PlayerCommand)

    /// Shuffle and repeat, when the player has them. Blocks for an Apple Event, so not
    /// on the main thread; `nil` when the player does not have them.
    func playModes() -> PlayModes?

    /// The player is not being read any more: let go of what it keeps running.
    func idle()

    /// Whether the player is open. A closed one is not asked anything (spec 027).
    var isAvailable: Bool { get }
}

extension PlayerSource {
    func artworkData() -> Data? { nil }
    func send(_ command: PlayerCommand) {}
    func playModes() -> PlayModes? { nil }
    func idle() {}
    var isAvailable: Bool { true }
    /// The players that had something the last time they were read (only a hub
    /// knows more than one).
    var availableSources: [NowPlaying.Source] { [] }
    /// Moves to the next player that has something; false when there is none.
    func cycleSource() -> Bool { false }
}
