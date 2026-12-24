import AppKit

/// The pictures of the things the cover can be (spec 023), drawn once per cover and size
/// and then only turned.
enum CoverArt {

    private static let cache = NSCache<NSString, NSImage>()

    /// - Parameter identity: what tells one cover from another.
    static func image(_ kind: AppSettings.NotchCoverShape, cover: NSImage?, identity: String, size: CGFloat) -> NSImage {
        let key = "\(kind.rawValue)|\(Int(size * 10))|\(identity)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            draw(kind, cover: cover, in: rect)
            return true
        }
        cache.setObject(image, forKey: key)
        return image
    }

    private static func draw(_ kind: AppSettings.NotchCoverShape, cover: NSImage?, in rect: NSRect) {
        let size = rect.width
        let small = size < 40
        switch kind {
        case .rounded, .cassette:
            picture(cover, in: rect)
        case .vinyl:
            clipped(to: circle(rect)) { picture(cover, in: rect) }
            ring(rect.insetBy(dx: 0.5, dy: 0.5), .white.withAlphaComponent(0.12), 1)
            fill(circle(centred(size * 0.16, in: rect)), .black)
            ring(centred(size * 0.16, in: rect), .white.withAlphaComponent(0.15), 1)
        case .record:
            fill(circle(rect), NSColor(white: 0.07, alpha: 1))
            // Grooves: thin rings, every other one a little brighter.
            var diameter = size * 0.95
            var bright = false
            while diameter > size * 0.5 {
                ring(centred(diameter, in: rect), .white.withAlphaComponent(bright ? 0.11 : 0.05), small ? 0.4 : 0.6)
                diameter -= small ? size * 0.14 : size * 0.035
                bright.toggle()
            }
            let label = centred(size * (small ? 0.56 : 0.44), in: rect)
            clipped(to: circle(label)) { picture(cover, in: label) }
            fill(circle(centred(size * 0.06, in: rect)), NSColor(white: 0.85, alpha: 1))
            ring(rect.insetBy(dx: 0.5, dy: 0.5), .white.withAlphaComponent(0.18), 1)
        case .cd:
            clipped(to: circle(rect)) { picture(cover, in: rect) }
            // The clear centre with its silver ring and the hole.
            fill(circle(centred(size * 0.3, in: rect)), NSColor(white: 0.8, alpha: 0.75))
            ring(centred(size * 0.3, in: rect), .white.withAlphaComponent(0.9), small ? 0.5 : 1)
            fill(circle(centred(size * 0.2, in: rect)), NSColor(white: 0.6, alpha: 0.8))
            fill(circle(centred(size * 0.11, in: rect)), .black)
            ring(rect.insetBy(dx: 0.5, dy: 0.5), .white.withAlphaComponent(0.5), small ? 0.6 : 1.2)
        }
    }

    /// The toothed wheel of a cassette's reel.
    static func reel(size: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            fill(circle(rect), NSColor(white: 0.92, alpha: 1))
            fill(circle(centred(size * 0.62, in: rect)), NSColor(white: 0.12, alpha: 1))
            NSColor(white: 0.92, alpha: 1).setStroke()
            for step in 0..<6 {
                let angle = CGFloat(step) / 6 * 2 * .pi
                let path = NSBezierPath()
                path.lineWidth = max(size * 0.1, 0.8)
                path.move(to: NSPoint(x: rect.midX + cos(angle) * size * 0.14, y: rect.midY + sin(angle) * size * 0.14))
                path.line(to: NSPoint(x: rect.midX + cos(angle) * size * 0.34, y: rect.midY + sin(angle) * size * 0.34))
                path.stroke()
            }
            return true
        }
    }

    private static func picture(_ cover: NSImage?, in rect: NSRect) {
        if let cover, cover.size.width > 0, cover.size.height > 0 {
            // Fill, keeping the proportions.
            let side = min(cover.size.width, cover.size.height)
            let from = NSRect(x: (cover.size.width - side) / 2, y: (cover.size.height - side) / 2, width: side, height: side)
            cover.draw(in: rect, from: from, operation: .sourceOver, fraction: 1)
        } else {
            fill(NSBezierPath(rect: rect), NSColor(white: 0.3, alpha: 1))
            let symbol = NSImage(systemSymbolName: "music.note", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: rect.width * 0.4, weight: .semibold)
                    .applying(.init(paletteColors: [.white])))
            if let symbol {
                symbol.draw(in: NSRect(
                    x: rect.midX - symbol.size.width / 2, y: rect.midY - symbol.size.height / 2,
                    width: symbol.size.width, height: symbol.size.height))
            }
        }
    }

    private static func centred(_ diameter: CGFloat, in rect: NSRect) -> NSRect {
        NSRect(x: rect.midX - diameter / 2, y: rect.midY - diameter / 2, width: diameter, height: diameter)
    }

    private static func circle(_ rect: NSRect) -> NSBezierPath { NSBezierPath(ovalIn: rect) }

    private static func fill(_ path: NSBezierPath, _ color: NSColor) {
        color.setFill()
        path.fill()
    }

    private static func ring(_ rect: NSRect, _ color: NSColor, _ width: CGFloat) {
        let path = circle(rect)
        path.lineWidth = width
        color.setStroke()
        path.stroke()
    }

    private static func clipped(to path: NSBezierPath, _ body: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        body()
        NSGraphicsContext.restoreGraphicsState()
    }
}
