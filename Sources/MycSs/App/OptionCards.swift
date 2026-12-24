import SwiftUI

// MARK: - The control

/// A row of tiles, one per choice, each drawing what the choice does (spec 019).
///
/// A menu hides its options until it is opened, and its names say little ("Primero a los
/// lados, luego hacia abajo"). Here the options are on screen and each one is a picture of
/// itself, so the choice is made by looking, and the one in use is lit. The page that holds
/// it reads `SettingsRevision`, so the tile that was clicked shows as chosen at once.
struct OptionCards<Value: Hashable>: View {

    let title: String
    @Binding var selection: Value
    let options: [Value]
    let label: (Value) -> String
    let preview: (Value) -> AnyView
    /// Tile width: the pictures are wide, the swatches are not.
    var width: CGFloat = 118

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: width, maximum: width + 40), spacing: 10, alignment: .top)], alignment: .leading, spacing: 12) {
                ForEach(options, id: \.self) { value in
                    card(value)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func card(_ value: Value) -> some View {
        let chosen = value == selection
        return Button {
            selection = value
        } label: {
            VStack(spacing: 6) {
                preview(value)
                    .frame(maxWidth: .infinity)
                    .frame(height: 58)
                    .background(CardBackdrop())
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(chosen ? brandYellow : Color.primary.opacity(0.12), lineWidth: chosen ? 2.2 : 1)
                    )
                    .shadow(color: chosen ? brandYellow.opacity(0.35) : .clear, radius: 6)
                Text(label(value))
                    .font(.caption.weight(chosen ? .semibold : .regular))
                    .foregroundStyle(chosen ? Color.primary : Color.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .accessibilityLabel(label(value))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// The dark tile behind a picture: a little like the wallpaper under the notch.
private struct CardBackdrop: View {
    var body: some View {
        LinearGradient(
            colors: [Color(red: 0.16, green: 0.2, blue: 0.34), Color(red: 0.34, green: 0.2, blue: 0.4)],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
    }
}

// MARK: - The pictures

/// What each setting's choices look like. Drawn with plain shapes, small and still: the live
/// preview above the settings is the one that moves.
enum OptionPreview {

    private static let black = Color.black

    // Surface -----------------------------------------------------------

    static func surface(_ kind: AppSettings.NotchSurface) -> AnyView {
        AnyView(
            ZStack {
                switch kind {
                case .solid:
                    Capsule().fill(black)
                case .glass:
                    Capsule().fill(.white.opacity(0.22))
                        .overlay(Capsule().strokeBorder(.white.opacity(0.55), lineWidth: 1))
                case .tinted:
                    Capsule().fill(Color(red: 1, green: 0.7, blue: 0.3).opacity(0.5))
                        .overlay(Capsule().strokeBorder(Color(red: 1, green: 0.8, blue: 0.5).opacity(0.8), lineWidth: 1))
                }
            }
            .frame(width: 70, height: 26)
            .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
        )
    }

    // Cover -------------------------------------------------------------

    static func cover(_ kind: AppSettings.NotchCoverShape) -> AnyView {
        let art = LinearGradient(colors: [Color(red: 1, green: 0.45, blue: 0.4), Color(red: 0.5, green: 0.25, blue: 0.8)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing)
        return AnyView(
            ZStack {
                switch kind {
                case .rounded:
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(art).frame(width: 36, height: 36)
                case .vinyl:
                    ZStack {
                        Circle().fill(art).frame(width: 38, height: 38)
                        Circle().strokeBorder(.black.opacity(0.25), lineWidth: 1).frame(width: 28, height: 28)
                        Circle().strokeBorder(.black.opacity(0.2), lineWidth: 1).frame(width: 20, height: 20)
                        Circle().fill(.black).frame(width: 7, height: 7)
                    }
                case .record, .cd, .cassette:
                    CoverPreviewArt(kind: kind)
                }
            }
        )
    }

    // Visualiser ----------------------------------------------------------

    static func visualizer(_ kind: AppSettings.NotchVisualizerStyle) -> AnyView {
        let tint = Color(red: 1, green: 0.45, blue: 0.62)
        return AnyView(
            ZStack {
                switch kind {
                case .bars:
                    HStack(spacing: 4) {
                        ForEach([0.45, 0.9, 0.6, 1.0, 0.5], id: \.self) { h in
                            Capsule().fill(tint).frame(width: 4, height: 30 * h)
                        }
                    }
                case .wave:
                    WaveShape().stroke(tint, style: StrokeStyle(lineWidth: 2.4, lineCap: .round)).frame(width: 56, height: 22)
                case .dots:
                    HStack(spacing: 5) {
                        ForEach([6.0, 11.0, 8.0, 13.0, 7.0], id: \.self) { d in
                            Circle().fill(tint).frame(width: d, height: d)
                        }
                    }
                case .mirror:
                    HStack(spacing: 3) {
                        ForEach(Array([0.35, 0.6, 0.85, 1.0, 0.85, 0.6, 0.35].enumerated()), id: \.offset) { _, h in
                            Capsule().fill(tint).frame(width: 3.5, height: 30 * h)
                        }
                    }
                case .filled:
                    ZStack {
                        WaveShape().fill(tint).frame(width: 56, height: 22)
                        WaveShape().fill(tint.opacity(0.5)).frame(width: 56, height: 22).scaleEffect(y: -1)
                    }
                case .beat:
                    ZStack {
                        Circle().strokeBorder(tint.opacity(0.6), lineWidth: 2).frame(width: 30, height: 30)
                        Circle().fill(tint).frame(width: 13, height: 13)
                    }
                case .particles:
                    ZStack {
                        ForEach(0..<8, id: \.self) { i in
                            Circle().fill(tint.opacity(0.4 + Double(i % 3) * 0.3))
                                .frame(width: 3 + CGFloat(i % 3) * 2, height: 3 + CGFloat(i % 3) * 2)
                                .offset(x: CGFloat(i - 4) * 7, y: CGFloat((i * 7) % 5 - 2) * 6)
                        }
                    }
                case .off:
                    Image(systemName: "slash.circle").font(.system(size: 22, weight: .light)).foregroundStyle(.white.opacity(0.5))
                }
            }
        )
    }

    static func entrance(_ kind: AppSettings.NotchMusicEntrance) -> AnyView {
        let symbol: String
        switch kind {
        case .grow: symbol = "arrow.up.left.and.arrow.down.right"
        case .drop: symbol = "arrow.down.circle"
        case .flash: symbol = "sparkles"
        case .wave: symbol = "dot.radiowaves.left.and.right"
        case .none: symbol = "slash.circle"
        }
        return AnyView(Image(systemName: symbol).font(.system(size: 22, weight: .light)).foregroundStyle(.white.opacity(0.85)))
    }

    // Movement ------------------------------------------------------------

    /// The springs of `NotchMotion.open`, as response and damping, drawn as the curve of the
    /// shape's size from closed to open: the rebound is what tells them apart.
    static func motion(_ kind: AppSettings.NotchMotionStyle) -> AnyView {
        let (response, damping): (Double, Double)
        switch kind {
        case .smooth: (response, damping) = (0.40, 0.78)
        case .bouncy: (response, damping) = (0.46, 0.58)
        case .snappy: (response, damping) = (0.26, 0.86)
        case .slow: (response, damping) = (0.72, 0.92)
        }
        return AnyView(
            ZStack {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 30)); path.addLine(to: CGPoint(x: 80, y: 30))
                }
                .stroke(.white.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                SpringCurve(response: response, damping: damping)
                    .stroke(brandYellow, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            }
            .frame(width: 80, height: 40)
        )
    }

    // Opening and new song --------------------------------------------------

    static func peek(_ kind: AppSettings.NotchPeekStyle) -> AnyView {
        AnyView(
            ZStack(alignment: .top) {
                switch kind {
                case .sides:
                    Capsule().fill(black).frame(width: 82, height: 20)
                        .overlay(
                            HStack {
                                RoundedRectangle(cornerRadius: 3).fill(.pink).frame(width: 12, height: 12)
                                Spacer()
                                Capsule().fill(.white.opacity(0.7)).frame(width: 14, height: 3)
                            }.padding(.horizontal, 8)
                        )
                case .drop:
                    VStack(spacing: 0) {
                        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(black).frame(width: 66, height: 38)
                            .overlay(
                                VStack(spacing: 4) {
                                    HStack {
                                        RoundedRectangle(cornerRadius: 3).fill(.pink).frame(width: 10, height: 10)
                                        Spacer()
                                        Capsule().fill(.white.opacity(0.6)).frame(width: 10, height: 3)
                                    }
                                    Capsule().fill(.white.opacity(0.8)).frame(width: 36, height: 3)
                                    Capsule().fill(.white.opacity(0.4)).frame(width: 24, height: 3)
                                }.padding(.horizontal, 9)
                            )
                    }
                }
            }
            .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
        )
    }

    static func openStyle(_ kind: AppSettings.NotchOpenStyle) -> AnyView {
        if kind != .together, kind != .sidesFirst {
            let symbol = kind == .drop ? "drop.fill" : (kind == .unfold ? "arrow.down.to.line" : "plus.magnifyingglass")
            return AnyView(Image(systemName: symbol).font(.system(size: 22, weight: .light)).foregroundStyle(.white.opacity(0.85)))
        }
        return AnyView(
            HStack(spacing: 4) {
                step(width: 14, height: 9)
                Image(systemName: "chevron.right").font(.system(size: 7, weight: .bold)).foregroundStyle(.white.opacity(0.5))
                if kind == .sidesFirst {
                    step(width: 26, height: 9)
                    Image(systemName: "chevron.right").font(.system(size: 7, weight: .bold)).foregroundStyle(.white.opacity(0.5))
                }
                step(width: 26, height: 26)
            }
        )
    }

    private static func step(width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous).fill(black).frame(width: width, height: height)
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(.white.opacity(0.25), lineWidth: 0.8))
    }

    // Screens without a notch -------------------------------------------------

    /// A strip of menu bar with the shape where it sits: that is the whole difference.
    static func plain(_ kind: AppSettings.NotchPlainStyle) -> AnyView {
        AnyView(
            ZStack(alignment: .top) {
                Rectangle().fill(.white.opacity(0.18)).frame(height: 14)
                    .frame(maxHeight: .infinity, alignment: .top)
                switch kind {
                case .pill:
                    Capsule().fill(black).frame(width: 44, height: 10).padding(.top, 2)
                case .attached:
                    UnevenRoundedRectangle(bottomLeadingRadius: 7, bottomTrailingRadius: 7)
                        .fill(black).frame(width: 44, height: 14)
                case .island:
                    Capsule().fill(black).frame(width: 44, height: 16).padding(.top, 20)
                }
            }
            .frame(width: 84, height: 50)
        )
    }

    static func rest(_ kind: AppSettings.NotchPlainRest) -> AnyView {
        AnyView(
            ZStack(alignment: .top) {
                Rectangle().fill(.white.opacity(0.18)).frame(height: 14)
                    .frame(maxHeight: .infinity, alignment: .top)
                switch kind {
                case .visible:
                    Capsule().fill(black).frame(width: 44, height: 10).padding(.top, 2)
                case .hidden:
                    Capsule().strokeBorder(.white.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                        .frame(width: 44, height: 10).padding(.top, 2)
                }
            }
            .frame(width: 84, height: 50)
        )
    }

    // Timer ---------------------------------------------------------------

    static func timer(_ kind: AppSettings.NotchTimerStyle) -> AnyView {
        AnyView(
            ZStack {
                switch kind {
                case .presets:
                    HStack(spacing: 4) {
                        ForEach(["5", "10", "25", "45"], id: \.self) { m in
                            Text(m).font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white).frame(width: 18, height: 18)
                                .background(Circle().fill(.white.opacity(0.2)))
                        }
                    }
                case .ruler:
                    VStack(spacing: 3) {
                        Text("25").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(Color(red: 1, green: 0.72, blue: 0.35))
                        HStack(spacing: 3) {
                            ForEach(0..<15, id: \.self) { i in
                                Capsule().fill(.white.opacity(i == 7 ? 0.95 : 0.4))
                                    .frame(width: 1.5, height: i % 5 == 0 ? 11 : 7)
                            }
                        }
                    }
                }
            }
        )
    }

    // Accent --------------------------------------------------------------

    static func accent(_ kind: AppSettings.NotchAccent) -> AnyView {
        let fill: AnyShapeStyle
        switch kind {
        case .album: fill = AnyShapeStyle(AngularGradient(colors: [.pink, .purple, .blue, .teal, .pink], center: .center))
        case .yellow: fill = AnyShapeStyle(brandYellow)
        case .white: fill = AnyShapeStyle(Color.white)
        case .amber: fill = AnyShapeStyle(Color(red: 1.0, green: 0.70, blue: 0.30))
        case .sky: fill = AnyShapeStyle(Color(red: 0.42, green: 0.74, blue: 1.0))
        case .rose: fill = AnyShapeStyle(Color(red: 1.0, green: 0.50, blue: 0.62))
        case .custom: fill = AnyShapeStyle(AngularGradient(colors: [.red, .yellow, .green, .blue, .red], center: .center))
        }
        return AnyView(Circle().fill(fill).frame(width: 26, height: 26).shadow(color: .black.opacity(0.3), radius: 3, y: 1))
    }

    // Volume and brightness indicator --------------------------------------

    static func hud(_ kind: AppSettings.NotchHUDStyle) -> AnyView {
        AnyView(
            ZStack {
                switch kind {
                case .bar:
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.25)).frame(width: 60, height: 6)
                        Capsule().fill(.white).frame(width: 36, height: 6)
                    }
                case .slider:
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.25)).frame(width: 60, height: 4)
                        Capsule().fill(.white).frame(width: 36, height: 4)
                        Circle().fill(.white).frame(width: 12, height: 12).offset(x: 30)
                    }
                case .ring:
                    ZStack {
                        Circle().stroke(.white.opacity(0.25), lineWidth: 4)
                        Circle().trim(from: 0, to: 0.62).stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                    }.frame(width: 30, height: 30)
                case .segments:
                    HStack(spacing: 2.5) {
                        ForEach(0..<8, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 1.5).fill(.white.opacity(i < 5 ? 1 : 0.25)).frame(width: 5, height: 14)
                        }
                    }
                case .minimal:
                    Text("62").font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(.white)
                }
            }
        )
    }
}

/// The drawing of an object, still, for its card.
private struct CoverPreviewArt: View {
    let kind: AppSettings.NotchCoverShape

    var body: some View {
        if kind == .cassette {
            RoundedRectangle(cornerRadius: 4).fill(Color(white: 0.17))
                .frame(width: 46, height: 31)
                .overlay(
                    VStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 2).fill(.pink).frame(width: 38, height: 10)
                        HStack(spacing: 10) {
                            Image(nsImage: CoverArt.reel(size: 9))
                            Image(nsImage: CoverArt.reel(size: 9))
                        }
                    })
        } else {
            Image(nsImage: CoverArt.image(kind, cover: Self.art, identity: "preview", size: 40))
        }
    }

    private static let art: NSImage = NSImage(size: NSSize(width: 40, height: 40), flipped: false) { rect in
        NSGradient(colors: [NSColor(red: 1, green: 0.45, blue: 0.4, alpha: 1), NSColor(red: 0.5, green: 0.25, blue: 0.8, alpha: 1)])?
            .draw(in: rect, angle: -45)
        return true
    }
}

/// A sine wave, for the wave visualiser.
private struct WaveShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let steps = 40
        for i in 0...steps {
            let x = rect.minX + rect.width * CGFloat(i) / CGFloat(steps)
            let y = rect.midY + sin(CGFloat(i) / CGFloat(steps) * .pi * 4) * rect.height * 0.38
            if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        return path
    }
}

/// The step response of a spring: from 0 to 1, overshooting more the less damped it is.
private struct SpringCurve: Shape {
    let response: Double
    let damping: Double

    func path(in rect: CGRect) -> Path {
        // SwiftUI's spring: omega = 2 pi / response, damping ratio = damping fraction.
        let omega = 2 * Double.pi / response
        let zeta = min(damping, 0.999)
        let omegaD = omega * (1 - zeta * zeta).squareRoot()
        let duration = 1.0
        var path = Path()
        let steps = 60
        for i in 0...steps {
            let t = duration * Double(i) / Double(steps)
            let value = 1 - exp(-zeta * omega * t) * (cos(omegaD * t) + zeta * omega / omegaD * sin(omegaD * t))
            let x = rect.minX + rect.width * CGFloat(i) / CGFloat(steps)
            // The final value sits at 75 % of the height, so the overshoot has room above.
            let y = rect.maxY - rect.height * 0.75 * CGFloat(value) - rect.height * 0.04
            if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        return path
    }
}

extension OptionCards {

    /// The cards of a setting made of an enum: its cases, its titles and one picture each.
    init(
        _ title: String, selection: Binding<Value>, options: [Value], width: CGFloat = 118,
        label: @escaping (Value) -> String, preview: @escaping (Value) -> AnyView
    ) {
        self.title = title
        self._selection = selection
        self.options = options
        self.label = label
        self.preview = preview
        self.width = width
    }
}
