import SwiftUI

/// The cover as the object the user chose (spec 023): what turns, and what sits still
/// over it (the arm of a record player, the shine of a CD, the body of a cassette).
struct CoverObject: View {

    @Bindable var model: LyricsViewModel
    let kind: AppSettings.NotchCoverShape
    let size: CGFloat

    private var identity: String {
        model.track.coverKey + "|" + String(model.artwork.map { ObjectIdentifier($0).hashValue } ?? 0)
    }

    var body: some View {
        switch kind {
        case .rounded: EmptyView()
        case .vinyl: turning
        case .record: record
        case .cd: compactDisc
        case .cassette: CassetteObject(model: model, size: size, identity: identity)
        }
    }

    /// The picture of the kind, turning. Captures cannot draw a layer, so there it is still.
    private var turning: some View {
        let image = CoverArt.image(kind, cover: model.artwork, identity: identity, size: size)
        return Group {
            if NotchSnapshot.isActive {
                Image(nsImage: image).resizable()
            } else {
                SpinningArt(image: image, key: "\(kind.rawValue)|\(identity)", spinning: model.isPlayingNow)
            }
        }
        .frame(width: size, height: size)
    }

    private var record: some View {
        turning
            .overlay {
                // Light on the grooves: it stays still while the record turns.
                Circle()
                    .fill(AngularGradient(
                        colors: [.clear, .white.opacity(0.13), .clear, .clear, .white.opacity(0.09), .clear],
                        center: .center))
                    .allowsHitTesting(false)
            }
            .overlay { if size >= 40 { Tonearm(size: size, playing: model.isPlayingNow) } }
    }

    private var compactDisc: some View {
        turning
            .overlay {
                Circle()
                    .strokeBorder(
                        AngularGradient(colors: [.pink, .yellow, .green, .cyan, .blue, .purple, .pink], center: .center),
                        lineWidth: size * 0.3)
                    .opacity(0.22)
                    .allowsHitTesting(false)
            }
    }
}

/// The arm of a record player: it rests beside the record and comes down on it while the
/// music plays.
private struct Tonearm: View {
    let size: CGFloat
    let playing: Bool

    var body: some View {
        let pivot = CGPoint(x: size * 0.92, y: size * 0.08)
        ZStack {
            Path { path in
                path.move(to: pivot)
                path.addLine(to: CGPoint(x: pivot.x, y: size * 0.38))
                path.addLine(to: CGPoint(x: size * 0.82, y: size * 0.58))
            }
            .stroke(Color(white: 0.82), style: StrokeStyle(lineWidth: size * 0.025, lineCap: .round, lineJoin: .round))
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(white: 0.95))
                .frame(width: size * 0.06, height: size * 0.11)
                .rotationEffect(.degrees(45))
                .position(x: size * 0.8, y: size * 0.6)
            Circle()
                .fill(Color(white: 0.7))
                .frame(width: size * 0.11, height: size * 0.11)
                .position(pivot)
        }
        .frame(width: size, height: size)
        // At rest the needle is off the record.
        .rotationEffect(.degrees(playing ? 8 : -20), anchor: UnitPoint(x: 0.92, y: 0.08))
        .animation(.spring(response: 0.7, dampingFraction: 0.75), value: playing)
        .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
        .allowsHitTesting(false)
    }
}

/// A cassette with the cover on its label and two reels: the tape passes from one to the
/// other as the song goes.
private struct CassetteObject: View {

    @Bindable var model: LyricsViewModel
    let size: CGFloat
    let identity: String

    var body: some View {
        let width = size
        let height = size * 0.68
        let small = size < 40
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.08, style: .continuous)
                .fill(Color(white: 0.17))
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.08, style: .continuous)
                        .strokeBorder(.white.opacity(0.2), lineWidth: 1))
            if let image = model.artwork {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: width * 0.86, height: height * (small ? 0.42 : 0.62))
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.04))
                    .offset(y: -height * (small ? 0.22 : 0.1))
                    .allowsHitTesting(false)
            }
            window(width: width, height: height, small: small)
                .offset(y: small ? height * 0.2 : height * 0.02)
            if !small {
                // The bottom edge, where the head reads the tape.
                Path { path in
                    path.move(to: CGPoint(x: width * 0.22, y: height))
                    path.addLine(to: CGPoint(x: width * 0.28, y: height * 0.8))
                    path.addLine(to: CGPoint(x: width * 0.72, y: height * 0.8))
                    path.addLine(to: CGPoint(x: width * 0.78, y: height))
                }
                .stroke(.white.opacity(0.25), lineWidth: 1)
            }
        }
        .frame(width: width, height: height)
        .frame(width: size, height: size)
    }

    private func window(width: CGFloat, height: CGFloat, small: Bool) -> some View {
        let duration = model.track.durationSec
        // In steps, so the tape is only drawn again now and then.
        let progress = duration > 0 ? (min(max(model.position / duration, 0), 1) * 50).rounded() / 50 : 0.5
        let reel = height * (small ? 0.34 : 0.22)
        let spread = width * 0.19
        return ZStack {
            Capsule()
                .fill(.black.opacity(0.78))
                .frame(width: width * 0.66, height: reel * 1.45)
            ForEach(0..<2, id: \.self) { side in
                let wound = side == 0 ? 1 - progress : progress
                Circle()
                    .fill(Color(red: 0.3, green: 0.2, blue: 0.16))
                    .frame(width: reel * (1 + 0.45 * wound), height: reel * (1 + 0.45 * wound))
                    .offset(x: side == 0 ? -spread : spread)
                Group {
                    if NotchSnapshot.isActive {
                        Image(nsImage: CoverArt.reel(size: reel)).resizable()
                    } else {
                        SpinningArt(image: CoverArt.reel(size: reel), key: "reel\(Int(reel))", spinning: model.isPlayingNow)
                    }
                }
                .frame(width: reel, height: reel)
                .offset(x: side == 0 ? -spread : spread)
            }
        }
    }
}
