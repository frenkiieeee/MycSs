import AppKit
import SwiftUI

/// What the notch is made of (spec 016): plain black, or glass.
///
/// The glass is built in layers, from the bottom: black (so the notch still joins the
/// hardware one), a blur of what is behind the window, a dark veil (lighter the more
/// see-through the user asks for), a diagonal sheen, the accent colour for the tinted
/// kind, and a rim of light that fades towards the top.
///
/// The idle notch is always black: it has to melt into the cut-out of the screen. The
/// glass fades in as soon as the notch grows.
struct NotchSurfaceView: View {

    let surface: AppSettings.NotchSurface
    let strength: Double
    let tint: Color
    let isIdle: Bool
    let shape: AnyShape
    /// False on a screen without a notch that rests hidden: nothing is drawn at rest.
    var drawsBase = true
    /// A settings preview or a picture has no window of its own, so nothing to blur.
    var drawsBlur = true
    let look: NotchLookLayers

    var body: some View {
        ZStack {
            Color.black
                .opacity(drawsBase ? 1 : 0)
                .animation(.smooth(duration: 0.3), value: drawsBase)
            // Everything that is not black waits for the notch to grow: at rest it has to
            // join the cut-out.
            ZStack {
                if surface != .solid { glass }
                look
            }
            .opacity(isIdle ? 0 : 1)
            .animation(.smooth(duration: 0.35), value: isIdle)
        }
        .overlay { NotchBorderLine(style: look.border, color: tint, shape: shape).opacity(isIdle ? 0 : 1) }
    }

    private var glass: some View {
        ZStack {
            if drawsBlur && !NotchSnapshot.isActive {
                BehindWindowBlur()
            }
            // The veil: the more the glass lets through, the lighter it is.
            Color.black.opacity(0.80 - 0.62 * strength)
            // A sheen from the top left, like light on a curved pane.
            LinearGradient(
                colors: [.white.opacity(0.20), .white.opacity(0.03), .clear],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            if surface == .tinted {
                LinearGradient(
                    colors: [tint.opacity(0.42), tint.opacity(0.16)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                .blendMode(.plusLighter)
            }
        }
        .overlay {
            shape
                .stroke(
                    LinearGradient(colors: [.white.opacity(0.0), .white.opacity(0.42)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 1
                )
        }
    }
}

/// The blur of whatever is behind the window. `NSVisualEffectView` does it for real,
/// without any screen recording permission. It stays active even though the notch's
/// window is never the key window.
private struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .vibrantDark)
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// The colour, the gradient and the texture of the notch (spec 024). All of them come in
/// from the top, which stays black against the edge of the screen.
struct NotchLookLayers: View {
    let color: String
    let gradient: AppSettings.NotchGradient
    let second: String
    let texture: AppSettings.NotchTexture
    let border: AppSettings.NotchBorder
    let theme: Theme

    init(settings: AppSettings, theme: Theme) {
        color = settings.notchColor
        gradient = settings.notchGradient
        second = settings.notchGradientColor
        texture = settings.notchTexture
        border = settings.notchBorder
        self.theme = theme
    }

    var body: some View {
        ZStack {
            if color != "000000" {
                LinearGradient(
                    colors: [Color.notchBackground(color).opacity(0), Color.notchBackground(color)],
                    startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.35))
            }
            switch gradient {
            case .none: EmptyView()
            case .album:
                fade([theme.accent.color.opacity(0.5), theme.backgroundMid.color.opacity(0.75)])
            case .duo:
                fade([Color.notchBackground(color == "000000" ? second : color), Color.notchBackground(second)])
            }
            if texture != .none {
                Image(nsImage: NotchTextureImage.tile(texture))
                    .resizable(resizingMode: .tile)
                    .opacity(texture == .grain ? 0.08 : 0.09)
            }
        }
        .allowsHitTesting(false)
    }

    private func fade(_ colors: [Color]) -> some View {
        LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
            .mask(LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.7)))
    }
}

/// The tile of a texture, made once.
private enum NotchTextureImage {
    nonisolated(unsafe) private static var made: [AppSettings.NotchTexture: NSImage] = [:]

    static func tile(_ kind: AppSettings.NotchTexture) -> NSImage {
        if let image = made[kind] { return image }
        let side = 64
        var random = SystemRandomNumberGenerator()
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { _ in
            if kind == .grain {
                for x in 0..<side {
                    for y in 0..<side {
                        NSColor(white: 1, alpha: CGFloat(UInt8.random(in: 0...255, using: &random)) / 255).setFill()
                        NSRect(x: x, y: y, width: 1, height: 1).fill()
                    }
                }
            } else {
                NSColor.white.setFill()
                for y in stride(from: 0, to: side, by: 4) { NSRect(x: 0, y: y, width: side, height: 1).fill() }
            }
            return true
        }
        made[kind] = image
        return image
    }
}

/// The line around the notch. The top is left out: it is the edge of the screen.
private struct NotchBorderLine: View {
    let style: AppSettings.NotchBorder
    let color: Color
    let shape: AnyShape

    var body: some View {
        Group {
            switch style {
            case .none: EmptyView()
            case .thin: shape.stroke(fading(.white.opacity(0.4)), lineWidth: 1)
            case .thick: shape.stroke(fading(color.opacity(0.9)), lineWidth: 3)
            case .neon:
                ZStack {
                    shape.stroke(fading(color), lineWidth: 5).blur(radius: 4)
                    shape.stroke(fading(.white.opacity(0.8)), lineWidth: 1.2)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func fading(_ color: Color) -> LinearGradient {
        LinearGradient(colors: [color.opacity(0), color], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.5))
    }
}

/// A light of the accent colour around the notch while music plays. With the real rhythm
/// on, it follows the sound; only this view is drawn again for it.
struct NotchGlow: View {
    let shape: AnyShape
    let color: Color
    let reactive: Bool

    var body: some View {
        let reactor = AudioReactor.shared
        let energy = reactive && reactor.isRunning
            ? Double(reactor.levels.reduce(0, +) / Float(max(reactor.levels.count, 1))) : 0.55
        shape.fill(Color.black)
            .shadow(color: color.opacity(0.35 + 0.6 * energy), radius: 10 + 16 * energy)
            .animation(.linear(duration: 0.08), value: energy)
            .allowsHitTesting(false)
    }
}
