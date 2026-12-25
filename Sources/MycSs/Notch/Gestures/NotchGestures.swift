import AppKit
import SwiftUI

/// What two fingers do on the music of the open notch, or on the closed one (spec 029).
@MainActor
final class NotchGestures {

    /// The whole range of the volume or the brightness, in points of travel.
    private static let range: CGFloat = 260
    /// The keys move sixteen steps; the trackpad ticks at each one.
    private static let steps: Float = 16

    /// Reads and changes the volume and the brightness of a display. The demo has its own,
    /// so a test never touches the real ones.
    struct Levels {
        var get: (NotchHUD.Kind, CGDirectDisplayID) -> Float?
        var set: (NotchHUD.Kind, Float, CGDirectDisplayID) -> Void

        static let real = Levels(
            get: { kind, display in
                kind == .volume ? SystemAudio.volume() : DisplayBrightness.get(display)
            },
            set: { kind, value, display in
                guard kind == .volume else {
                    DisplayBrightness.set(value, on: display)
                    return
                }
                SystemAudio.setVolume(value)
                if value > 0, SystemAudio.isMuted() { SystemAudio.setMuted(false) }
            }
        )

        static func pretend() -> Levels {
            final class Box { var values: [NotchHUD.Kind: Float] = [.volume: 0.5, .brightness: 0.5] }
            let box = Box()
            return Levels(get: { kind, _ in box.values[kind] }, set: { kind, value, _ in box.values[kind] = value })
        }
    }

    let levels: Levels
    private var swipe = SwipeTracker()
    /// The level the fingers are moving, kept here so that a device that rounds it to its own
    /// steps does not eat the slow movements.
    private var level: Float?

    init(demo: Bool) {
        levels = demo ? .pretend() : .real
    }

    func move(_ fingers: Fingers, notch: NotchModel, model: LyricsViewModel, display: CGDirectDisplayID) {
        if fingers.began { level = nil }
        guard let move = swipe.move(fingers) else { return }
        switch move {
        case .left, .right:
            sideways(toTheLeft: move == .left, notch: notch, model: model)
        case .level(let up):
            change(by: Float(up / Self.range), notch: notch, display: display)
        }
    }

    private func sideways(toTheLeft: Bool, notch: NotchModel, model: LyricsViewModel) {
        switch AppSettings.shared.notchSwipeSides {
        case .song:
            guard model.track.hasTrack else { return }
            // Like turning a page: to the left brings the next one.
            model.perform(toTheLeft ? .next : .previous)
            NotchHaptics.tick()
        case .player:
            PlayerSwitch.perform(notch: notch, model: model)
        case .nothing:
            break
        }
    }

    private func change(by delta: Float, notch: NotchModel, display: CGDirectDisplayID) {
        let kind: NotchHUD.Kind
        switch AppSettings.shared.notchSwipeUpDown {
        case .volume: kind = .volume
        case .brightness: kind = .brightness
        case .nothing: return
        }
        // Between gestures someone else may have changed it.
        guard let before = level ?? levels.get(kind, display) else { return }
        let after = min(max(before + delta, 0), 1)
        level = after
        guard after != before else { return }
        levels.set(kind, after, display)
        notch.showHUD(NotchHUD(kind: kind, value: after))
        if Int(before * Self.steps) != Int(after * Self.steps) {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
    }
}

extension View {
    /// Hears two fingers over this view. (Left out of captures: the renderer draws a warning
    /// square over a view of this kind.)
    @MainActor
    @ViewBuilder
    func swipes(_ services: NotchServices, notch: NotchModel, model: LyricsViewModel, display: CGDirectDisplayID) -> some View {
        overlay {
            if !NotchSnapshot.isActive {
                ScrollCatcher(onFingers: { fingers in
                    services.gestures.move(fingers, notch: notch, model: model, display: display)
                })
            }
        }
    }
}
