import SwiftUI
import UniformTypeIdentifiers

// MARK: - Shared pieces

/// The album cover. When there is none (a song without artwork, or one that has
/// not loaded yet) a note on a grey square takes its place. It can be a square
/// with rounded corners, or one of the objects of `CoverObject` that turn.
struct CoverThumb: View {

    @Bindable var model: LyricsViewModel
    let size: CGFloat
    let radius: CGFloat
    @Environment(\.notchSettings) private var settings

    var body: some View {
        let kind = settings.notchCoverShape
        if kind == .rounded {
            picture.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        } else {
            CoverObject(model: model, kind: kind, size: size)
        }
    }

    /// The cover. A new song's cover fades in over the old one, a little bigger and
    /// settling, like the lyrics screen does; it follows the song change setting.
    private var picture: some View {
        let kind = AppSettings.shared.songTransition
        let fade = model.artworkOpacity
        let moves = kind == .glide || kind == .cinematic
        return ZStack {
            if let image = model.artwork {
                // The old cover stays underneath while the new one comes in.
                if fade < 1, let previous = model.previousArtwork {
                    Image(nsImage: previous)
                        .resizable()
                        .aspectRatio(1, contentMode: .fill)
                        .scaleEffect(moves ? 1 - 0.05 * fade : 1)
                        .blur(radius: kind == .cinematic ? 3 * fade : 0)
                }
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(1, contentMode: .fill)
                    .scaleEffect(moves ? 1 + 0.08 * (1 - fade) : 1)
                    .blur(radius: kind == .cinematic ? 4 * (1 - fade) : 0)
                    .opacity(fade)
            } else {
                ZStack {
                    Color.white.opacity(0.14)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
        }
        .frame(width: size, height: size)
        .clipped()
    }
}

/// The press of a control in the notch: it gives a little and comes back.
struct NotchPress: ButtonStyle {
    var scale: CGFloat = 0.84

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.55 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.62), value: configuration.isPressed)
            .contentShape(Rectangle())
    }
}

/// A line of text that scrolls when it does not fit, like a car radio.
struct MarqueeText: View {
    let text: String
    let size: CGFloat
    var weight: Font.Weight = .semibold
    var color: Color = .white
    let width: CGFloat

    private var textWidth: CGFloat {
        let font = NSFont.systemFont(ofSize: size, weight: nsWeight)
        return ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    private var nsWeight: NSFont.Weight {
        switch weight {
        case .bold, .heavy, .black: return .bold
        case .semibold: return .semibold
        case .medium: return .medium
        default: return .regular
        }
    }

    var body: some View {
        let measured = textWidth
        if measured <= width {
            Text(text)
                .font(.system(size: size, weight: weight))
                .foregroundStyle(color)
                .lineLimit(1)
                .frame(width: width, alignment: .leading)
        } else {
            let gap: CGFloat = 28
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                // A pause at the start, then a slow slide.
                let t = timeline.date.timeIntervalSinceReferenceDate
                let cycle = Double(measured + gap) / 28
                let phase = (t.truncatingRemainder(dividingBy: cycle + 1.4)) - 1.4
                let offset = -CGFloat(max(phase, 0)) * 28
                HStack(spacing: gap) {
                    Text(text)
                    Text(text)
                }
                .font(.system(size: size, weight: weight))
                .foregroundStyle(color)
                .lineLimit(1)
                .fixedSize()
                .offset(x: offset)
                .frame(width: width, alignment: .leading)
                .clipped()
            }
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .black, location: 0),
                        .init(color: .black, location: 0.86),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .leading, endPoint: .trailing
                )
            }
        }
    }
}
