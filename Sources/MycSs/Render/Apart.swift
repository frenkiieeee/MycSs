import SwiftUI

/// Puts a part of the lyrics screen in a view tree of its own (spec 027).
///
/// SwiftUI goes over the whole tree of a window for every frame in which anything in it
/// changes. The background and the words move all the time and the rest (the clock, the
/// cover, the controls, their shadows) almost never does, so together each frame of the
/// one paid for all the others. Apart, a frame of the lyrics only costs the lyrics.
///
/// Only in the real windows: the picture renderer cannot draw a view of AppKit, so the
/// captures and the previews of the settings get the content as it is.
struct Apart<Content: View>: View {

    @Environment(\.drawsApart) private var drawsApart
    @ViewBuilder var content: Content

    var body: some View {
        if drawsApart {
            ApartHost(content: content)
        } else {
            content
        }
    }
}

private struct ApartHost<Content: View>: NSViewRepresentable {
    let content: Content

    func makeNSView(context: Context) -> NSHostingView<Content> {
        let host = NSHostingView(rootView: content)
        // It takes the size it is given, up to the very edge of a screen with a notch.
        host.sizingOptions = []
        host.safeAreaRegions = []
        return host
    }

    func updateNSView(_ host: NSHostingView<Content>, context: Context) {
        host.rootView = content
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSHostingView<Content>, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}

private struct DrawsApartKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Whether the parts of the lyrics screen that move are drawn in a tree of their own.
    var drawsApart: Bool {
        get { self[DrawsApartKey.self] }
        set { self[DrawsApartKey.self] = newValue }
    }
}
