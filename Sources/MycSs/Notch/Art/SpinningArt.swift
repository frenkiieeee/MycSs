import AppKit
import QuartzCore
import SwiftUI

/// How fast a record turns, in radians a second (about 7 turns a minute, as before).
private let spinSpeed = 42.0 * Double.pi / 180

/// The angle of the record, shared by the closed and the open notch and kept across a
/// pause, so it never jumps back to the start.
@MainActor
final class SpinClock {
    static let shared = SpinClock()
    private var base = 0.0
    private var since: CFTimeInterval?

    /// Radians, turning clockwise (negative in Core Animation).
    var angle: Double {
        guard let since else { return base }
        return (base - spinSpeed * (CACurrentMediaTime() - since)).truncatingRemainder(dividingBy: 2 * .pi)
    }

    func run(_ running: Bool) {
        if running, since == nil {
            since = CACurrentMediaTime()
        } else if !running, since != nil {
            base = angle
            since = nil
        }
    }
}

/// A picture that turns while the music plays (spec 023).
///
/// The turning is a Core Animation on a layer: the window server draws it at the screen's
/// own rate and SwiftUI is not asked to draw anything again, which is why it is smooth and
/// cheap where a `TimelineView` at 20 frames a second was neither.
struct SpinningArt: NSViewRepresentable {

    let image: NSImage
    /// Changes when the picture is another one.
    let key: String
    let spinning: Bool
    @Bindable private var screens = ScreenActivity.shared

    init(image: NSImage, key: String, spinning: Bool) {
        self.image = image
        self.key = key
        self.spinning = spinning
    }

    func makeNSView(context: Context) -> SpinView { SpinView() }

    func updateNSView(_ view: SpinView, context: Context) {
        view.savesPower = screens.savesPower
        view.show(image, key: key)
        view.spin(spinning && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }
}

final class SpinView: NSView {

    private let disc = CALayer()
    private var key = ""
    private var spinning = false
    var savesPower = false {
        didSet { if savesPower != oldValue, spinning { start() } }
    }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(disc)
        disc.contentsGravity = .resizeAspect
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Never takes a click: what is under it (the cover button) does.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        // Bounds and position, not the frame: the frame of a turned layer means something else.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        disc.bounds = CGRect(origin: .zero, size: bounds.size)
        disc.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
        if !spinning { rest(at: SpinClock.shared.angle) }
    }

    func show(_ image: NSImage, key newKey: String) {
        guard newKey != key else { return }
        if !key.isEmpty {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.45
            disc.add(fade, forKey: "cover")
        }
        key = newKey
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        disc.contentsScale = scale
        disc.contents = image.layerContents(forContentsScale: scale)
    }

    func spin(_ on: Bool) {
        guard on != spinning else { return }
        spinning = on
        if on { start() } else { stop() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // Animations are dropped when a layer leaves the screen.
        if window != nil, spinning { start() }
    }

    private func rest(at angle: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        disc.transform = CATransform3DMakeRotation(angle, 0, 0, 1)
        CATransaction.commit()
    }

    /// Speeds up over half a second, then turns for as long as it is left.
    private func start() {
        SpinClock.shared.run(true)
        let ramp = 0.5
        let from = SpinClock.shared.angle
        let after = from - spinSpeed * ramp / 2
        rest(at: after)

        let up = CABasicAnimation(keyPath: "transform.rotation.z")
        up.fromValue = from
        up.toValue = after
        up.duration = ramp
        up.timingFunction = CAMediaTimingFunction(name: .easeIn)

        let loop = CABasicAnimation(keyPath: "transform.rotation.z")
        loop.fromValue = after
        loop.toValue = after - 2 * .pi
        loop.duration = 2 * .pi / spinSpeed
        loop.repeatCount = .infinity
        loop.beginTime = disc.convertTime(CACurrentMediaTime(), from: nil) + ramp
        loop.isRemovedOnCompletion = false
        // A small cover turns a pixel or two in a thirtieth of a second.
        loop.preferredFrameRateRange = ScreenActivity.shared.frameRate(small: bounds.width < 40)

        disc.removeAllAnimations()
        disc.add(up, forKey: "up")
        disc.add(loop, forKey: "loop")
    }

    /// Coasts to a stop instead of freezing.
    private func stop() {
        SpinClock.shared.run(false)
        let from = (disc.presentation()?.value(forKeyPath: "transform.rotation.z") as? Double) ?? SpinClock.shared.angle
        let coast = from - spinSpeed * 0.3
        disc.removeAllAnimations()
        rest(at: coast)
        let down = CABasicAnimation(keyPath: "transform.rotation.z")
        down.fromValue = from
        down.toValue = coast
        down.duration = 0.6
        down.timingFunction = CAMediaTimingFunction(name: .easeOut)
        disc.add(down, forKey: "down")
    }
}
