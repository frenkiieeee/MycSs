import AppKit
import SwiftUI

/// Moving between players by pressing the cover (spec 021).
@MainActor
enum PlayerSwitch {

    /// More than one player has something.
    static func isPossible(_ model: LyricsViewModel) -> Bool {
        model.availableSources.contains { $0 != model.track.source }
    }

    static func perform(notch: NotchModel, model: LyricsViewModel) {
        guard isPossible(model) else { return }
        NotchHaptics.tick()
        notch.switchedPlayer(from: model.track.source)
        model.cycleSource()
    }

    static func name(of track: NowPlaying) -> String {
        switch track.source {
        case .spotify: return "Spotify"
        case .appleMusic: return "Apple Music"
        case .browser: return track.siteName.isEmpty ? tr("Navegador") : track.siteName
        case .none: return ""
        }
    }

    static func icon(of track: NowPlaying) -> NSImage? {
        let bundle: String
        switch track.source {
        case .spotify: bundle = "com.spotify.client"
        case .appleMusic: bundle = "com.apple.Music"
        case .browser: bundle = track.appBundleID
        case .none: return nil
        }
        guard !bundle.isEmpty,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }
}

extension View {
    /// Makes the whole cover the button that changes player, only while there is another
    /// one. It is an overlay, so the cover underneath keeps its identity (it moves
    /// between the closed and the open notch).
    @MainActor
    func playerSwitch(notch: NotchModel, model: LyricsViewModel, id: String) -> some View {
        overlay {
            if PlayerSwitch.isPossible(model) {
                Button {
                    PlayerSwitch.perform(notch: notch, model: model)
                } label: {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(tr("Pasar al siguiente reproductor"))
                .probe(id)
            }
        }
    }
}

/// One dot for each player that has something, lit for the one being followed.
struct PlayerDots: View {

    @Bindable var model: LyricsViewModel
    var size: CGFloat = 5

    var body: some View {
        if PlayerSwitch.isPossible(model) {
            HStack(spacing: size * 0.8) {
                ForEach(model.availableSources, id: \.self) { source in
                    Circle()
                        .fill(.white.opacity(source == model.track.source ? 0.95 : 0.35))
                        .frame(width: size, height: size)
                }
            }
            .allowsHitTesting(false)
            .animation(NotchMotion.swap, value: model.track.source)
        }
    }
}

/// The name of the player just moved to, over the open cover, for a moment.
struct PlayerName: View {

    @Bindable var notch: NotchModel
    @Bindable var model: LyricsViewModel

    var body: some View {
        let from = notch.switchedFrom
        let shown = from != nil && from != model.track.source && model.track.source != .none
        // Always there and only faded in and out: an overlay whose content arrived later
        // was not drawn.
        HStack(spacing: 5) {
            if let icon = PlayerSwitch.icon(of: model.track) {
                Image(nsImage: icon).resizable().frame(width: 14, height: 14)
            }
            Text(PlayerSwitch.name(of: model.track))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .frame(height: 22)
        .background(Capsule().fill(.black.opacity(0.72)))
        .frame(width: 108)
        .opacity(shown ? 1 : 0)
        .animation(NotchMotion.swap, value: shown)
        .allowsHitTesting(false)
    }
}
