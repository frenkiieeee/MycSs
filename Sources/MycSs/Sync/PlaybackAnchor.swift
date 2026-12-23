import Foundation

/// Where the playhead is, between two readings of the player.
///
/// The player is only sampled a few times per second, so the position is worked
/// out from the last reading plus the time gone by since. A new reading is
/// compared with what was **predicted for the moment it was taken**, and the
/// anchor moves part of the way towards it: the sample is noisy, and trusting it
/// completely would make the highlight jump.
///
/// The prediction has to include the elapsed time. An earlier version corrected
/// the anchor's position and then moved its date without adding that time, so
/// the lyrics settled twice the reading interval behind the voice (0.4 s with
/// the lyrics on screen, 1 s with only the notch).
struct PlaybackAnchor {

    /// Differences larger than this are a seek (or a restart), not drift.
    static let jumpThreshold: TimeInterval = 1.0
    /// How far towards each new reading the anchor moves.
    static let correction = 0.5

    private var origin: TimeInterval = 0
    private var date = Date()
    private(set) var isPaused = false

    /// The position at a given moment.
    func position(at now: Date = Date()) -> TimeInterval {
        isPaused ? origin : origin + now.timeIntervalSince(date)
    }

    /// Takes a position as it is.
    mutating func set(_ position: TimeInterval, at moment: Date, paused: Bool) {
        origin = position
        date = moment
        isPaused = paused
    }

    /// Takes a reading of the player. Returns whether it was a jump.
    @discardableResult
    mutating func observe(_ observed: TimeInterval, at moment: Date, isPlaying: Bool) -> Bool {
        // Paused or resumed: there is no movement to smooth, the reading is the truth.
        guard isPlaying != isPaused, !isPaused else {
            set(observed, at: moment, paused: !isPlaying)
            return false
        }
        let predicted = position(at: moment)
        let difference = observed - predicted
        guard abs(difference) <= Self.jumpThreshold else {
            set(observed, at: moment, paused: false)
            return true
        }
        set(predicted + difference * Self.correction, at: moment, paused: false)
        return false
    }

    /// Stops or starts the clock where it is, without waiting for the player.
    mutating func setPaused(_ paused: Bool, at moment: Date = Date()) {
        set(position(at: moment), at: moment, paused: paused)
    }
}
