import SwiftUI

/// The animated background behind the lyrics.
///
/// Three modes, matching the reference screenshots:
///
/// - **gradient**: a `MeshGradient` built from the artwork's colours, rotating
///   slowly.
/// - **glow**: a near-black backdrop with soft colour halos that drift behind
///   the lyrics. The halos carry the album's colours, so they are *tinted* by
///   the artwork rather than being plain white.
/// - **dark**: flat black, for maximum legibility.
struct BackgroundView: View {

    enum Mode: String, CaseIterable {
        case gradient
        case glow
        case dark
        case cover

        var title: String {
            switch self {
            case .gradient: return tr("Gradiente del álbum")
            case .glow: return tr("Resplandor de color")
            case .dark: return tr("Negro")
            case .cover: return tr("Portada difuminada")
            }
        }
    }

    var theme: Theme
    var mode: Mode = .gradient
    /// The animation speed multiplier.
    var intensity: Double = 1.0
    /// The cover, for the blurred-cover background.
    var artwork: NSImage?

    /// In a settings preview the background moves at a third of the rate: the
    /// preview is a small picture and the window has other things to draw.
    @Environment(\.isSettingsPreview) private var isPreview
    @Bindable private var screens = ScreenActivity.shared

    /// A few frames a second are enough: these shapes have no edges and take many seconds to
    /// cross the screen. At the rate of a 120 Hz display they cost six times as much, and
    /// look the same (spec 027).
    private var schedule: AnimationTimelineSchedule {
        .animation(minimumInterval: isPreview ? 1.0 / 10.0 : screens.backgroundFrame)
    }

    /// Draws something that has no detail in a quarter of the size and enlarges the picture.
    /// It is all soft shapes, so nothing is lost, and there are sixteen times fewer pixels to
    /// fill on every frame and to keep in memory (spec 027).
    private struct Enlarged<Content: View>: View {
        @ViewBuilder var content: Content

        var body: some View {
            GeometryReader { proxy in
                content
                    .frame(width: proxy.size.width / reduction, height: proxy.size.height / reduction)
                    .drawingGroup()
                    .scaleEffect(reduction, anchor: .topLeading)
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            }
            .clipped()
        }
    }

    private static let reduction: CGFloat = 4

    /// The cover out of focus. A view of its own with nothing but the picture in it, so it is
    /// not made again while it drifts.
    private struct BlurredPicture: View {
        let image: NSImage

        var body: some View {
            Enlarged {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 70 / reduction)
                    .saturation(1.55)
            }
        }
    }

    var body: some View {
        switch mode {
        case .cover:
            if let artwork { blurredCover(artwork) } else { glow }
        case .gradient:
            gradient
        case .glow:
            glow
        case .dark:
            Color.black
        }
    }

    // MARK: - Blurred cover

    /// The cover, very large and out of focus, like Apple Music's background.
    ///
    /// The blur is rasterised once (`BlurredPicture`) and only the finished picture
    /// drifts, so the movement costs a transform and not a new blur on every
    /// frame.
    private func blurredCover(_ image: NSImage) -> some View {
        TimelineView(schedule) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate * max(intensity, 0.05)
            BlurredPicture(image: image)
                .scaleEffect(1.7 + 0.08 * sin(t / 9))
                .rotationEffect(.degrees(6 * sin(t / 23)))
                .offset(x: 40 * sin(t / 13), y: 30 * cos(t / 17))
                .overlay(Color.black.opacity(0.42))
                .clipped()
        }
    }

    // MARK: - Gradient

    private var gradient: some View {
        Enlarged { mesh }
    }

    private var mesh: some View {
        TimelineView(schedule) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            // One full turn every 40 seconds, scaled by the intensity.
            let angle = time * (2 * .pi / 40) * max(intensity, 0.1)
            let offset = sin(angle) * 0.18
            let offset2 = cos(angle * 0.7) * 0.14

            // The points and colours are built separately: writing them inline
            // makes the type checker take too long to resolve the expression.
            let locations: [SIMD2<Float>] = [
                .init(0, 0), .init(0.5 + Float(offset), 0), .init(1, 0),
                .init(0, 0.5 + Float(offset2)), .init(0.5, 0.5), .init(1, 0.5 - Float(offset)),
                .init(0, 1), .init(0.5 - Float(offset2), 1), .init(1, 1),
            ]
            let colours: [Color] = [
                theme.backgroundDeep.color,
                theme.backgroundMid.color,
                theme.backgroundDeep.color,
                theme.backgroundMid.color,
                theme.accent.color.opacity(0.45),
                theme.backgroundDeep.color,
                theme.backgroundDeep.color,
                theme.secondary.color.opacity(0.35),
                theme.backgroundDeep.color,
            ]

            MeshGradient(
                width: 3,
                height: 3,
                locations: .points(locations),
                colors: .colors(colours)
            )
        }
    }

    // MARK: - Glow

    private var glow: some View {
        Enlarged { halos(blur: 60 / Self.reduction) }
    }

    private func halos(blur: CGFloat) -> some View {
        TimelineView(schedule) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate

            ZStack {
                // The base is the album's darkest colour rather than pure
                // black, so the artwork's tint is felt across the whole screen.
                theme.backgroundDeep.color

                // Halos that drift on slow, different paths. They are the album's
                // colours, so this is where the artwork shows through.
                halo(
                    blur: blur,
                    colour: theme.accent.color,
                    radius: 0.62,
                    x: 0.5 + 0.28 * sin(time * 0.11 * max(intensity, 0.1)),
                    y: 0.42 + 0.20 * cos(time * 0.07 * max(intensity, 0.1))
                )
                halo(
                    blur: blur,
                    colour: theme.secondary.color,
                    radius: 0.50,
                    x: 0.62 + 0.22 * cos(time * 0.08 * max(intensity, 0.1)),
                    y: 0.62 + 0.18 * sin(time * 0.05 * max(intensity, 0.1) + 1.2)
                )
                halo(
                    blur: blur,
                    colour: theme.accent.color,
                    radius: 0.38,
                    x: 0.34 + 0.24 * sin(time * 0.13 * max(intensity, 0.1) + 0.7),
                    y: 0.30 + 0.16 * cos(time * 0.10 * max(intensity, 0.1))
                )
                halo(
                    blur: blur,
                    colour: theme.backgroundMid.color,
                    radius: 0.70,
                    x: 0.5,
                    y: 0.5
                )
            }
        }
    }

    /// One soft radial halo.
    ///
    /// The colour is used at full strength in the middle and fades out, so the
    /// album's colour is visible without becoming a hard shape.
    private func halo(
        blur: CGFloat,
        colour: Color,
        radius: Double,
        x: Double,
        y: Double
    ) -> some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height)
            Circle()
                .fill(
                    RadialGradient(
                        colors: [colour.opacity(0.75), colour.opacity(0.0)],
                        center: .center,
                        startRadius: 0,
                        endRadius: size * radius * 0.5
                    )
                )
                .frame(width: size * radius, height: size * radius)
                .position(
                    x: geometry.size.width * x,
                    y: geometry.size.height * y
                )
                // The gradient is soft by itself: in Low Power Mode that is enough.
                .blur(radius: screens.savesPower ? 0 : blur)
                .blendMode(.plusLighter)
        }
    }
}

private struct SettingsPreviewKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Whether the view is drawn inside a settings preview.
    var isSettingsPreview: Bool {
        get { self[SettingsPreviewKey.self] }
        set { self[SettingsPreviewKey.self] = newValue }
    }
}
