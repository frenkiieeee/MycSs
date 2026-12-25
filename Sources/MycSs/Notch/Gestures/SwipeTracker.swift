import CoreGraphics
import Foundation

/// How far two fingers moved, as seen on the trackpad whatever the scroll direction set in
/// macOS: to the right and up are positive.
struct Fingers {
    var right: CGFloat
    var up: CGFloat
    /// The start of a new gesture.
    var began = false
    var time: TimeInterval
}

/// Turns the travel of two fingers into what they meant (spec 029): one step to a side for
/// each gesture, or a level that follows them up and down. Whichever way they go first is
/// the way of the whole gesture, so changing the volume never skips a song.
struct SwipeTracker {

    enum Move: Equatable {
        case left, right
        /// Points moved up since the last one (down is negative).
        case level(CGFloat)
    }

    /// The travel that tells which way the gesture goes.
    static let decision: CGFloat = 8
    /// The travel to a side that counts as a swipe.
    static let swipe: CGFloat = 44
    /// A wheel has no start or end: after this long without moving, it is another gesture.
    static let pause: TimeInterval = 0.35

    private enum Axis { case sides, upDown }
    private var axis: Axis?
    private var travel = CGSize.zero
    private var hasSwiped = false
    private var last = -TimeInterval.infinity

    mutating func move(_ fingers: Fingers) -> Move? {
        if fingers.began || fingers.time - last > Self.pause { self = SwipeTracker() }
        last = fingers.time
        travel.width += fingers.right
        travel.height += fingers.up

        if axis == nil {
            guard max(abs(travel.width), abs(travel.height)) >= Self.decision else { return nil }
            axis = abs(travel.width) > abs(travel.height) ? .sides : .upDown
        }
        switch axis {
        case .sides:
            guard !hasSwiped, abs(travel.width) >= Self.swipe else { return nil }
            hasSwiped = true
            return travel.width > 0 ? .right : .left
        case .upDown:
            return fingers.up == 0 ? nil : .level(fingers.up)
        case nil:
            return nil
        }
    }
}
