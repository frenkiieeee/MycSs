import SwiftUI
import UniformTypeIdentifiers

// MARK: - Style

/// The colours of the notch, from the user's choice.
enum NotchPalette {
    @MainActor
    static func accent(_ model: LyricsViewModel, _ settings: AppSettings) -> Color {
        switch settings.notchAccent {
        case .album: return model.theme.accent.color
        case .yellow: return brandYellow
        case .white: return .white
        case .amber: return Color(red: 1.0, green: 0.70, blue: 0.30)
        case .sky: return Color(red: 0.42, green: 0.74, blue: 1.0)
        case .rose: return Color(red: 1.0, green: 0.50, blue: 0.62)
        case .custom: return Color(hexString: settings.notchAccentColor)
        }
    }
}

// MARK: - The settings of the screen

private struct NotchSettingsKey: EnvironmentKey {
    static let defaultValue = AppSettings.shared
}

extension EnvironmentValues {
    /// The notch's or the island's settings, for the screen being drawn (spec 024).
    var notchSettings: AppSettings {
        get { self[NotchSettingsKey.self] }
        set { self[NotchSettingsKey.self] = newValue }
    }
}

// MARK: - The notch

/// The notch. One black shape whose size is animated with springs; what is inside
/// is laid out at its final size and revealed by the shape, the way the system's
/// own islands grow.
struct NotchView: View {

    @Bindable var notch: NotchModel
    @Bindable var model: LyricsViewModel
    let services: NotchServices
    let geometry: NotchGeometry
    /// The screen this notch is on (0 when there is only one).
    var display: CGDirectDisplayID = 0
    /// Goes up when a setting changes, so a settings preview is drawn again at once.
    var revision = 0
    /// Drawn inside the settings window, where there is nothing of its own to blur.
    var isPreview = false

    /// For the cover and the tab pill, which move between two places.
    @Namespace private var space

    var body: some View {
        let _ = revision
        let timerActive = services.timer.isActive
        let layout = NotchLayout(
            notch: notch, geometry: geometry, hasTrack: model.track.hasTrack, timerActive: timerActive,
            display: display
        )
        let scale = NotchGeometry.scale
        let settings = geometry.settings
        let _ = (NotchMotion.settings = settings)
        let shape = shapeOf(layout)
        // Only an island that is closed answers the pointer.
        let touchable = geometry.isRound && !layout.isOpen
        // With several screens the hover is one model: only the island the pointer is on answers it.
        let touchedHere = touchable && notch.hoverDisplay == display
        // Under the pointer an island swells a little, and squeezes when pressed. It is the
        // size of the shape that changes: a `scaleEffect` on a view whose size is animating
        // is placed against the final size and made the whole notch slide to the side.
        let touch: CGSize = touchedHere
            ? (notch.isPressed ? CGSize(width: -10, height: -2) : (notch.isHovered ? CGSize(width: 12, height: 3) : .zero))
            : .zero
        let accent = NotchPalette.accent(model, settings)
        let shadow = shadowOpacity(settings.notchShadow, layout)

        // Opening to the sides first: the height waits a moment for the width.
        let growing = layout.isOpen
        // The indicator has its own way of coming in.
        let peeking = layout.kind == .peek || (notch.peekClosing && !growing && layout.kind != .hud)
        // An island coming out for a notification or the timer has more life than the
        // stiff spring the closing uses.
        let lively = geometry.isRound && (layout.kind == .notification || layout.kind == .timer)
        let widthAnimation = growing ? NotchMotion.open
            : (layout.kind == .hud ? NotchMotion.hudIn
               : (peeking ? NotchMotion.peek : (lively ? NotchMotion.islandIn : NotchMotion.close)))
        let grow = growth(growing ? settings.notchOpenStyle : .together, both: widthAnimation)
        let widthGrowth = grow.width
        let heightAnimation = grow.height

        ZStack(alignment: .top) {
            if layout.isOpen {
                OpenNotch(
                    notch: notch, model: model, services: services,
                    geometry: geometry, space: space, revision: revision
                )
                .frame(width: NotchGeometry.baseOpen.width, height: NotchGeometry.baseOpen.height)
                // Designed once, scaled to the size the user chose.
                .scaleEffect(scale, anchor: .top)
                .frame(width: NotchGeometry.openSize.width, height: NotchGeometry.openSize.height, alignment: .top)
                .transition(.blurReplace.combined(with: .opacity))
            } else {
                ClosedNotch(
                    notch: notch, model: model, services: services,
                    geometry: geometry, layout: layout, space: space, revision: revision
                )
                .swipes(services, notch: notch, model: model, display: display)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .transition(.opacity)
            }
        }
        .animation(layout.isOpen ? NotchMotion.open : (peeking ? NotchMotion.peek : NotchMotion.close), value: layout.kind)
        .frame(width: layout.body.width + touch.width, alignment: .top)
        .animation(widthGrowth, value: layout.body.width)
        .frame(height: layout.body.height + touch.height, alignment: .top)
        .animation(heightAnimation, value: layout.body.height)
        .padding(.horizontal, layout.ear)
        .animation(widthAnimation, value: layout.ear)
        .probe("notchBody")
        .background(
            NotchSurfaceView(
                surface: settings.notchSurface, strength: settings.notchGlass,
                tint: accent, isIdle: layout.kind == .idle, shape: shape,
                drawsBase: layout.drawsBase,
                drawsBlur: !isPreview,
                look: NotchLookLayers(settings: settings, theme: model.theme)
            )
        )
        .clipShape(shape)
        .animation(widthAnimation, value: layout.bottomRadius)
        // An island also throws a soft shadow when it is not open. It comes and goes with the
        // size, not all at once.
        // The glow sits behind the shape, outside its clip.
        .background {
            if settings.notchGlow, layout.kind != .idle, model.isPlayingNow {
                NotchGlow(shape: shape, color: accent, reactive: settings.notchReactive)
                    .transition(.opacity)
            }
        }
        .shadow(color: .black.opacity(shadow), radius: settings.notchShadow == .strong ? 22 : 14, y: 6)
        .animation(widthAnimation, value: shadow)
        .contentShape(Rectangle())
        .onHover {
            NotchMotion.settings = geometry.settings
            notch.hover($0, display: display)
        }
        .environment(\.notchSettings, settings)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !notch.isPressed { withAnimation(NotchMotion.islandTouch) { notch.isPressed = true } }
                }
                .onEnded { _ in withAnimation(NotchMotion.islandTouch) { notch.isPressed = false } },
            including: touchable ? .all : .subviews
        )
        .onTapGesture {
            // A notification is answered by opening its app; anything else, by
            // opening the notch.
            if let notification = notch.notification, !layout.isOpen {
                services.notifications.open(notification)
                notch.dismissNotification()
            } else {
                notch.hoverDisplay = display
                notch.open()
            }
        }
        // A floating island hangs under the menu bar (spec 017).
        .padding(.top, geometry.topInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// How the shape grows when it opens: each way only changes its size, in its own
    /// order and with its own rebound.
    private func growth(_ style: AppSettings.NotchOpenStyle, both: Animation) -> (width: Animation, height: Animation) {
        switch style {
        case .together:
            return (both, both)
        case .sidesFirst:
            return (both, NotchMotion.open.delay(NotchMotion.heightDelay))
        case .drop:
            return (.spring(response: 0.42, dampingFraction: 0.7).delay(NotchMotion.heightDelay * 1.6),
                    .spring(response: 0.3, dampingFraction: 0.68))
        case .unfold:
            return (.spring(response: 0.28, dampingFraction: 0.9), .spring(response: 0.6, dampingFraction: 0.6).delay(0.12))
        case .zoom:
            let bounce = Animation.spring(response: 0.44, dampingFraction: 0.54)
            return (bounce, bounce)
        }
    }

    private func shadowOpacity(_ kind: AppSettings.NotchShadow, _ layout: NotchLayout) -> Double {
        switch kind {
        case .auto: return layout.isOpen ? 0.45 : (geometry.isRound && layout.kind != .idle ? 0.35 : 0)
        case .none: return 0
        case .strong: return layout.kind == .idle ? 0 : 0.7
        }
    }

    /// Flat on top with curved ears like a notch, or round on every side for an island.
    private func shapeOf(_ layout: NotchLayout) -> AnyShape {
        geometry.isRound
            ? AnyShape(IslandShape(radius: layout.bottomRadius))
            : AnyShape(NotchShape(topRadius: layout.ear, bottomRadius: layout.bottomRadius))
    }
}

/// The notch as the window shows it: the same view, drawn again whenever a setting
/// changes, so what is chosen in the preferences shows at once and not after a
/// restart.
struct NotchRoot: View {
    @Bindable var notch: NotchModel
    @Bindable var model: LyricsViewModel
    let services: NotchServices
    let geometry: NotchGeometry
    var display: CGDirectDisplayID = 0
    @Bindable var revision = SettingsRevision.shared

    var body: some View {
        NotchView(
            notch: notch, model: model, services: services,
            geometry: geometry, display: display, revision: revision.value
        )
    }
}
