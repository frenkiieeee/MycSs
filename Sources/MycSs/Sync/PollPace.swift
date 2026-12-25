import Foundation

/// How often a player is asked where it is (spec 027).
///
/// Spotify and Music say when something changes (`PlayerEvents`), so the reading is only
/// a backup and can be far apart when nothing on screen shows the position. A browser says
/// nothing, so it is asked more often. The position between readings is worked out by
/// `PlaybackAnchor`.
enum PollPace {

    /// What is on screen.
    enum Need: Int, Comparable {
        /// The displays are off.
        case nothing
        case closedNotch
        case openNotch
        case lyrics

        static func < (a: Need, b: Need) -> Bool { a.rawValue < b.rawValue }
    }

    /// The seconds between two readings, or `nil` to not read at all.
    static func interval(
        _ need: Need, source: NowPlaying.Source, isPaused: Bool, hasPlayer: Bool
    ) -> TimeInterval? {
        if need == .nothing { return nil }
        // No player is open: only to look again at which apps are.
        guard hasPlayer else { return 30 }
        switch need {
        case .nothing: return nil
        case .lyrics: return isPaused ? 1 : 0.5
        case .openNotch: return isPaused ? 2 : 1
        case .closedNotch: return source == .browser && !isPaused ? 2 : 5
        }
    }
}
