import SwiftUI

/// How the cover comes in on the closed notch when the music starts (spec 023). `progress`
/// goes from 0 to 1; every effect is on the small cover, whose size does not change.
struct MusicEntrance: ViewModifier {

    let kind: AppSettings.NotchMusicEntrance
    let progress: Double
    let tint: Color

    func body(content: Content) -> some View {
        let gone = 1 - progress
        content
            .scaleEffect(kind == .grow ? 0.2 + 0.8 * progress : 1)
            .rotationEffect(.degrees(kind == .drop ? -270 * gone : 0))
            .offset(y: kind == .drop ? -26 * gone : 0)
            .overlay {
                if kind == .flash {
                    Circle().fill(.white)
                        .scaleEffect(1 + gone)
                        .opacity(progress < 1 ? gone * 0.9 : 0)
                        .blur(radius: 3)
                        .allowsHitTesting(false)
                }
                if kind == .wave {
                    Circle().strokeBorder(tint, lineWidth: 1.5)
                        .scaleEffect(1 + 2.2 * progress)
                        .opacity(progress < 1 ? gone : 0)
                        .allowsHitTesting(false)
                }
            }
    }
}
