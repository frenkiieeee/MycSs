import AppKit
import SwiftUI

/// Catches the scroll of a trackpad (two fingers) over the view it is put on, which SwiftUI
/// cannot do outside a scroll view: only to the sides, or every way as `Fingers`.
///
/// It lets everything else through: clicks and hover go to what is underneath. Only a
/// scroll event is handed to it.
struct ScrollCatcher: NSViewRepresentable {

    /// Set by the self test while it sends a scroll straight to the window, which
    /// the application does not list as its current event.
    nonisolated(unsafe) static var isTesting = false

    /// Whether the event was for this view. The others go to what is behind.
    private let take: (NSEvent) -> Bool

    /// Only to the sides. Called with how much to move, in points, and whether this is the
    /// start of a new gesture.
    init(onScroll: @escaping (CGFloat, Bool) -> Void) {
        take = { event in
            // A mostly vertical scroll is not ours.
            guard abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) else { return false }
            // A wheel (not a trackpad) moves in whole lines: one line, one step.
            let delta = event.hasPreciseScrollingDeltas ? event.scrollingDeltaX : event.scrollingDeltaX * 26
            onScroll(delta, event.phase.contains(.began) || event.phase == .mayBegin)
            return true
        }
    }

    /// Every way, by how the fingers move.
    init(onFingers: @escaping (Fingers) -> Void) {
        take = { event in
            // What is left of a fling after the fingers lift would throw the volume to an end.
            guard event.momentumPhase.isEmpty else { return true }
            let unit: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 16
            // With natural scrolling, the content follows the fingers (and down is positive).
            let natural: CGFloat = event.isDirectionInvertedFromDevice ? 1 : -1
            onFingers(Fingers(
                right: event.scrollingDeltaX * unit * natural,
                up: -event.scrollingDeltaY * unit * natural,
                began: event.phase.contains(.began) || event.phase == .mayBegin,
                time: event.timestamp
            ))
            return true
        }
    }

    func makeNSView(context: Context) -> CatcherView {
        let view = CatcherView()
        view.take = take
        return view
    }

    func updateNSView(_ view: CatcherView, context: Context) {
        view.take = take
    }

    final class CatcherView: NSView {

        var take: ((NSEvent) -> Bool)?

        // Only scroll events find this view; every other event goes through.
        override func hitTest(_ point: NSPoint) -> NSView? {
            (ScrollCatcher.isTesting || NSApp.currentEvent?.type == .scrollWheel) ? super.hitTest(point) : nil
        }

        override func scrollWheel(with event: NSEvent) {
            if take?(event) != true { super.scrollWheel(with: event) }
        }
    }
}
