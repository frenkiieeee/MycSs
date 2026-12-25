import AppKit
import QuartzCore
import SwiftUI

/// The visualiser, in the style the user chose. By default it moves on its own while the
/// music plays; with the real-rhythm option on (and the audio tap running) it follows the
/// sound. It only shows on the outside of the closed notch; open, it is not drawn.
struct Visualiser: View {
    let active: Bool
    let tint: Color
    @Environment(\.notchSettings) private var settings

    var body: some View {
        let style = settings.notchVisualizerStyle
        let reactor = AudioReactor.shared
        let real = AppSettings.shared.notchReactive && reactor.isRunning && active
        if style != .off {
            if NotchSnapshot.isActive {
                VisualiserStill(style: style, tint: tint)
            } else {
                VisualiserLayers(style: style, tint: NSColor(tint), active: active, levels: real ? reactor.levels : nil)
            }
        }
    }
}

/// What captures draw, which cannot show a layer.
private struct VisualiserStill: View {
    let style: AppSettings.NotchVisualizerStyle
    let tint: Color

    var body: some View {
        HStack(spacing: 2.2) {
            ForEach(Array([0.45, 0.9, 0.6, 1.0, 0.5].enumerated()), id: \.offset) { _, level in
                Capsule().fill(tint).frame(width: 2, height: 16 * level)
            }
        }
    }
}

/// Every style as layers with repeating animations: the window server moves them, so the
/// notch is not redrawn while the music plays (spec 023).
struct VisualiserLayers: NSViewRepresentable {
    let style: AppSettings.NotchVisualizerStyle
    let tint: NSColor
    let active: Bool
    /// The real levels of the sound, when the user asked for them.
    let levels: [Float]?
    @Bindable private var screens = ScreenActivity.shared

    init(style: AppSettings.NotchVisualizerStyle, tint: NSColor, active: Bool, levels: [Float]?) {
        self.style = style
        self.tint = tint
        self.active = active
        self.levels = levels
    }

    func makeNSView(context: Context) -> VisualiserView { VisualiserView() }

    func updateNSView(_ view: VisualiserView, context: Context) {
        view.savesPower = screens.savesPower
        view.update(style: style, tint: tint, active: active, levels: levels)
    }
}

final class VisualiserView: NSView {

    private var style = AppSettings.NotchVisualizerStyle.off
    private var tint = NSColor.white
    private var active = false
    private var levels: [Float]?
    private var built = CGSize.zero
    private var parts: [CALayer] = []
    var savesPower = false {
        didSet { if savesPower != oldValue { animate() } }
    }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        if bounds.size != built { rebuild() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { animate() }
    }

    func update(style: AppSettings.NotchVisualizerStyle, tint: NSColor, active: Bool, levels: [Float]?) {
        if style != self.style || tint != self.tint {
            self.style = style
            self.tint = tint
            self.active = active
            self.levels = levels
            rebuild()
            return
        }
        let restart = active != self.active || (levels == nil) != (self.levels == nil)
        self.active = active
        self.levels = levels
        if restart { animate() } else if levels != nil { follow() }
    }

    private var moves: Bool { active && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    // MARK: - Building

    private func rebuild() {
        parts.forEach { $0.removeFromSuperlayer() }
        parts = []
        built = bounds.size
        guard bounds.width > 1, let layer else { return }
        let size = bounds.size
        let color = tint.cgColor

        func dot(_ diameter: CGFloat, at point: CGPoint) -> CALayer {
            let part = CALayer()
            part.backgroundColor = color
            part.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
            part.cornerRadius = diameter / 2
            part.position = point
            return part
        }
        func bars(_ count: Int, width: CGFloat) {
            let gap = count > 1 ? (size.width - CGFloat(count) * width) / CGFloat(count - 1) : 0
            for index in 0..<count {
                let bar = CALayer()
                bar.backgroundColor = color
                bar.cornerRadius = width / 2
                bar.bounds = CGRect(x: 0, y: 0, width: width, height: size.height * 0.2)
                bar.position = CGPoint(x: width / 2 + CGFloat(index) * (width + gap), y: size.height / 2)
                parts.append(bar)
            }
        }

        switch style {
        case .off:
            break
        case .bars:
            bars(5, width: max(2, size.width * 0.1))
        case .mirror:
            bars(7, width: max(1.5, size.width * 0.08))
        case .wave, .filled:
            let shape = CAShapeLayer()
            shape.frame = bounds
            if style == .wave {
                shape.strokeColor = color
                shape.fillColor = nil
                shape.lineWidth = 1.8
                shape.lineCap = .round
            } else {
                shape.fillColor = color
            }
            shape.path = wavePath(phase: 0, amplitude: 0.12, filled: style == .filled)
            parts = [shape]
        case .dots:
            let diameter = min(4.5, size.width / 4)
            for index in 0..<3 {
                parts.append(dot(diameter, at: CGPoint(x: size.width * (0.2 + 0.3 * CGFloat(index)), y: size.height * 0.35)))
            }
        case .beat:
            let side = min(size.width, size.height)
            let ring = CALayer()
            ring.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            ring.cornerRadius = side / 2
            ring.borderWidth = 1.2
            ring.borderColor = color
            ring.position = CGPoint(x: size.width / 2, y: size.height / 2)
            ring.opacity = 0
            parts = [ring, dot(side * 0.45, at: ring.position)]
        case .particles:
            for index in 0..<7 {
                let x = size.width * (CGFloat((index * 3) % 7) + 0.5) / 7
                parts.append(dot(2 + CGFloat(index % 3), at: CGPoint(x: x, y: size.height * 0.2)))
            }
        }
        parts.forEach { layer.addSublayer($0) }
        animate()
    }

    private func wavePath(phase: CGFloat, amplitude: CGFloat, filled: Bool) -> CGPath {
        let size = bounds.size
        let path = CGMutablePath()
        let steps = 24
        for step in 0...steps {
            let t = CGFloat(step) / CGFloat(steps)
            let y = size.height / 2 + sin(t * .pi * 3 + phase) * size.height * amplitude * sin(t * .pi)
            if step == 0 { path.move(to: CGPoint(x: 0, y: y)) } else { path.addLine(to: CGPoint(x: size.width * t, y: y)) }
        }
        if filled {
            // The mirror of the line below closes it into a shape.
            for step in stride(from: steps, through: 0, by: -1) {
                let t = CGFloat(step) / CGFloat(steps)
                let y = size.height / 2 - (abs(sin(t * .pi * 3 + phase)) * amplitude + 0.04) * size.height * sin(t * .pi)
                path.addLine(to: CGPoint(x: size.width * t, y: y))
            }
            path.closeSubpath()
        }
        return path
    }

    // MARK: - Moving

    private func keyframes(_ keyPath: String, _ values: [Any], _ duration: CFTimeInterval, delay: CFTimeInterval = 0) -> CAKeyframeAnimation {
        let animation = CAKeyframeAnimation(keyPath: keyPath)
        animation.values = values
        animation.duration = duration
        animation.repeatCount = .infinity
        animation.calculationMode = .cubic
        animation.isRemovedOnCompletion = false
        animation.timeOffset = delay
        animation.preferredFrameRateRange = ScreenActivity.shared.frameRate(small: true)
        return animation
    }

    private func animate() {
        parts.forEach { $0.removeAllAnimations() }
        guard !parts.isEmpty else { return }
        if levels != nil {
            follow()
            return
        }
        let height = bounds.height
        let count = parts.count

        switch style {
        case .off:
            break
        case .bars, .mirror:
            for (index, bar) in parts.enumerated() {
                // Mirrored: the two sides move as one, from the middle out.
                let n = style == .mirror ? abs(index - count / 2) : index
                let level = { (v: CGFloat) in height * (0.2 + 0.8 * v) }
                setHeight(bar, height * (moves ? 0.5 : 0.2))
                guard moves else { continue }
                bar.add(keyframes("bounds.size.height",
                                  [level(0.25), level(1), level(0.45), level(0.8), level(0.25)],
                                  0.75 + Double(n % 3) * 0.23, delay: Double(n) * 0.17), forKey: "move")
            }
        case .wave, .filled:
            guard let shape = parts.first as? CAShapeLayer else { return }
            let filled = style == .filled
            let amplitude: CGFloat = moves ? 0.38 : 0.06
            shape.path = wavePath(phase: 0, amplitude: amplitude, filled: filled)
            guard moves else { return }
            let frames = (0...8).map { wavePath(phase: CGFloat($0) / 8 * 2 * .pi, amplitude: amplitude, filled: filled) }
            shape.add(keyframes("path", frames, 1.0), forKey: "move")
        case .dots:
            guard moves else { return }
            for (index, part) in parts.enumerated() {
                let base = height * 0.35
                part.add(keyframes("position.y", [base, base + 6, base, base], 0.9, delay: Double(index) * 0.22), forKey: "move")
            }
        case .beat:
            guard moves, parts.count == 2 else { return }
            parts[1].add(keyframes("transform.scale", [1, 1.45, 1, 1.25, 1, 1], 1.1), forKey: "move")
            parts[0].add(keyframes("transform.scale", [0.4, 1.15], 1.1), forKey: "move")
            parts[0].add(keyframes("opacity", [0.9, 0], 1.1), forKey: "fade")
        case .particles:
            for (index, part) in parts.enumerated() {
                part.opacity = moves ? 0 : 0.7
                guard moves else { continue }
                let duration = 1.1 + Double(index % 3) * 0.35
                let delay = Double(index) * 0.31
                part.add(keyframes("position.y", [1, height * 0.55, height - 1], duration, delay: delay), forKey: "move")
                part.add(keyframes("opacity", [0, 1, 0], duration, delay: delay), forKey: "fade")
            }
        }
    }

    private func setHeight(_ bar: CALayer, _ height: CGFloat) {
        bar.bounds = CGRect(x: 0, y: 0, width: bar.bounds.width, height: height)
    }

    /// The real sound: the sizes follow the levels, smoothed by a very short animation.
    private func follow() {
        guard let levels, !levels.isEmpty, !parts.isEmpty else { return }
        let height = bounds.height
        let energy = CGFloat(levels.reduce(0, +) / Float(levels.count))
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.06)
        switch style {
        case .off:
            break
        case .bars, .mirror:
            for (index, bar) in parts.enumerated() {
                let band = style == .mirror ? abs(index - parts.count / 2) : index
                setHeight(bar, height * (0.14 + 0.86 * CGFloat(levels[min(band, levels.count - 1)])))
            }
        case .wave, .filled:
            (parts.first as? CAShapeLayer)?.path = wavePath(
                phase: CGFloat(CACurrentMediaTime() * 6), amplitude: 0.1 + 0.34 * energy, filled: style == .filled)
        case .dots:
            for (index, part) in parts.enumerated() {
                part.position.y = height * 0.35 + 6 * CGFloat(levels[min(index, levels.count - 1)])
            }
        case .beat:
            let scale = 0.8 + CGFloat(levels[0])
            parts.last?.transform = CATransform3DMakeScale(scale, scale, 1)
        case .particles:
            for (index, part) in parts.enumerated() {
                part.opacity = 0.8
                part.position.y = 2 + (height - 4) * CGFloat(levels[index % levels.count])
            }
        }
        CATransaction.commit()
    }
}
