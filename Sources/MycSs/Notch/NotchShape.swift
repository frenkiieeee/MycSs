import SwiftUI
import UniformTypeIdentifiers

// MARK: - Shape

/// The shape of the notch: flat at the top, rounded at the bottom, and with the
/// top corners curving **outwards** into the menu bar, the way the hardware
/// notch itself blends into it.
///
/// The body is `topRadius` narrower on each side than the rectangle it is drawn
/// in; those margins are the curved corners.
struct NotchShape: Shape {

    var topRadius: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set {
            topRadius = newValue.first
            bottomRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let t = max(topRadius, 0)
        let b = min(max(bottomRadius, 0), max(rect.height - t, 0))
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + t, y: rect.minY + t),
            control: CGPoint(x: rect.minX + t, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.minX + t, y: rect.maxY - b))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + t + b, y: rect.maxY),
            control: CGPoint(x: rect.minX + t, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - t - b, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - t, y: rect.maxY - b),
            control: CGPoint(x: rect.maxX - t, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - t, y: rect.minY + t))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.maxX - t, y: rect.minY)
        )
        path.closeSubpath()
        return path
    }
}

/// The outline of an island: round on every side. It is its own shape, and not an
/// `AnyShape` of a `RoundedRectangle`, so SwiftUI animates its radius with the same
/// spring as the size. The radius is held at half the shortest side, so growing from the
/// capsule to a full island rounds the corners as the height comes, with no jump.
struct IslandShape: Shape {

    var radius: CGFloat

    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let r = min(max(radius, 0), min(rect.width, rect.height) / 2)
        return RoundedRectangle(cornerRadius: r, style: .continuous).path(in: rect)
    }
}
