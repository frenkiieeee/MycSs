import SwiftUI
import UniformTypeIdentifiers

// MARK: - Closed

/// The closed notch: nothing when idle; the cover and the visualiser on its sides
/// while music plays; the title for a moment when the song changes; the volume or
/// the brightness when it changes; a notification when one arrives; the timer
/// while it runs.
struct ClosedNotch: View {

    @Bindable var notch: NotchModel
    @Bindable var model: LyricsViewModel
    let services: NotchServices
    let geometry: NotchGeometry
    let layout: NotchLayout
    let space: Namespace.ID
    var revision = 0

    var body: some View {
        let _ = revision
        let accent = NotchPalette.accent(model, geometry.settings)

        VStack(spacing: 0) {
            HStack(spacing: 0) {
                leading
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, NotchGeometry.sidePadding)
                Color.clear.frame(width: geometry.contentGap)
                trailing(accent: accent)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, NotchGeometry.sidePadding)
            }
            .frame(height: geometry.notch.height)

            // Under the cut-out: the title, in the style that drops down, or a
            // notification's text.
            if layout.kind == .peek, geometry.settings.notchPeekStyle == .drop {
                VStack(spacing: 0) {
                    Text(model.track.title)
                        .font(.system(size: 12.5 * textSize, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 11 * textSize))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                }
                .padding(.horizontal, 18)
                .frame(height: NotchGeometry.peekRow, alignment: .top)
                .transition(.blurReplace.combined(with: .opacity))
            }
            if layout.kind == .timer {
                TimerRow(timer: services.timer, phase: services.focus.cycle?.phase)
                    .frame(height: NotchGeometry.timerRow, alignment: .top)
                    .transition(.blurReplace.combined(with: .opacity))
            }
            if layout.kind == .notification, let notification = notch.notification {
                VStack(spacing: 1) {
                    Text(notification.headline(count: notch.notificationCount))
                        .font(.system(size: 12.5 * textSize, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(notification.shownDetail)
                        .font(.system(size: 11 * textSize))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                }
                .padding(.horizontal, 18)
                .frame(height: NotchGeometry.notificationRow, alignment: .top)
                // The next in line comes in as a new thing, not as a change of text.
                .id(notification.bundleID + (notification.kind ?? ""))
                .transition(.blurReplace.combined(with: .opacity))
            }
        }
    }

    /// The artist, or, just after changing player, the player now followed.
    private var subtitle: String {
        if let from = notch.switchedFrom, from != model.track.source, model.track.source != .none {
            return PlayerSwitch.name(of: model.track)
        }
        return model.track.artist
    }

    private var textSize: CGFloat { CGFloat(geometry.settings.notchTextSize) }

    /// What the user put on a side of the closed notch (spec 024).
    @ViewBuilder
    private func side(_ content: AppSettings.NotchSideContent, accent: Color) -> some View {
        switch content {
        case .cover:
            cover
        case .visualizer:
            Visualiser(active: model.isPlayingNow, tint: accent)
                .frame(width: 20 * NotchGeometry.closedText, height: 16 * NotchGeometry.closedText)
                .transition(.blurReplace)
        case .title:
            MarqueeText(
                text: model.track.title, size: 11 * NotchGeometry.closedText * textSize,
                width: max(24, NotchGeometry.wing - NotchGeometry.sidePadding))
                .transition(.blurReplace)
        case .remaining, .clock, .battery:
            SideValue(kind: content, model: model, size: 11.5 * NotchGeometry.closedText * textSize)
                .transition(.blurReplace)
        case .nothing:
            EmptyView()
        }
    }

    // MARK: Left side

    @ViewBuilder
    private var leading: some View {
        switch layout.kind {
        case .hud:
            if let hud = notch.hud {
                HUDIcon(hud: hud, shown: notch.hudShown, size: 15 * NotchGeometry.closedText)
                    .transition(AppSettings.shared.notchHUDEntrance.transition)
            }
        case .notification:
            if let notification = notch.notification {
                NotificationIcon(notification: notification, size: 24 * NotchGeometry.closedText)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
            }
        case .peek where geometry.settings.notchPeekStyle == .sides:
            // The title beside the cut-out.
            let boost = geometry.peekBoost
            HStack(spacing: 8) {
                cover(boost: boost)
                MarqueeText(text: model.track.title, size: 12.5 * NotchGeometry.closedText * boost * textSize, width: max(30, geometry.peekSide + NotchGeometry.wing - (30 * boost + 30) * NotchGeometry.closedText))
            }
            .transition(.blurReplace)
        case .wings, .peek:
            side(geometry.settings.notchLeadingContent, accent: NotchPalette.accent(model, geometry.settings))
        case .timer:
            // The time is in the row below; the sides keep the music.
            if notch.isListening, model.track.hasTrack, AppSettings.shared.notchWings { cover }
        default:
            EmptyView()
        }
    }

    private var cover: some View { cover(boost: 1) }

    private func cover(boost: CGFloat) -> some View {
        CoverThumb(model: model, size: min(22 * NotchGeometry.closedText * boost, max(18, geometry.notch.height - 8)), radius: 6 * NotchGeometry.closedText * boost)
            .matchedGeometryEffect(id: "cover", in: space)
            .scaleEffect(model.isPlayingNow ? 1 : 0.86)
            .animation(.spring(response: 0.4, dampingFraction: 0.7), value: model.isPlayingNow)
            .rotation3DEffect(.degrees(notch.coverTurns * 360), axis: (x: 0, y: 1, z: 0))
            .playerSwitch(notch: notch, model: model, id: "closedCoverSwitch")
            .onHover { inside in
                notch.overSwitch(inside && PlayerSwitch.isPossible(model))
            }
            .overlay(alignment: .bottom) { PlayerDots(model: model, size: 2.5).offset(y: 4) }
            .modifier(MusicEntrance(kind: geometry.settings.notchMusicEntrance, progress: notch.musicEntrance,
                                    tint: NotchPalette.accent(model, geometry.settings)))
            .transition(.scale(scale: 0.4).combined(with: .opacity))
    }

    // MARK: Right side

    @ViewBuilder
    private func trailing(accent: Color) -> some View {
        switch layout.kind {
        case .hud:
            if let hud = notch.hud {
                HUDValue(hud: hud, shown: notch.hudShown, barWidth: 52 * NotchGeometry.closedText - 8)
                    .transition(AppSettings.shared.notchHUDEntrance.transition)
            }
        case .notification:
            if let notification = notch.notification {
                HStack(spacing: 5) {
                    if let accessory = notification.accessory {
                        // For what the Mac itself says: a battery level, "Conectado".
                        Text(accessory)
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(notification.tintColor)
                            .contentTransition(.numericText())
                            .lineLimit(1)
                            // «Desconectado» is wider than its side of the notch.
                            .minimumScaleFactor(0.75)
                    } else {
                        Text(notification.appName)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.5))
                            .lineLimit(1)
                    }
                    if notch.notificationsWaiting > 0 {
                        Text("+\(notch.notificationsWaiting)")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.7))
                            .lineLimit(1)
                            .fixedSize()
                            .contentTransition(.numericText(value: Double(notch.notificationsWaiting)))
                    }
                    if notch.notificationCount > 1 {
                        // Several in a row from the same app.
                        Text("\(notch.notificationCount)")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.black)
                            .padding(.horizontal, 5)
                            .frame(minWidth: 16, minHeight: 16)
                            .background(Capsule().fill(.white.opacity(0.9)))
                            .contentTransition(.numericText(value: Double(notch.notificationCount)))
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .animation(NotchMotion.swap, value: notch.notificationCount)
                .transition(.blurReplace)
            }
        case .peek where geometry.settings.notchPeekStyle == .sides:
            let boost = geometry.peekBoost
            HStack(spacing: 8) {
                MarqueeText(
                    text: subtitle, size: 11 * boost * textSize, weight: .regular,
                    color: .white.opacity(0.6), width: max(24, geometry.peekSide + NotchGeometry.wing - (26 * boost + 30) * NotchGeometry.closedText)
                )
                Visualiser(active: model.isPlayingNow, tint: accent)
                    .frame(width: 14 * NotchGeometry.closedText * boost, height: 16 * NotchGeometry.closedText * boost)
            }
            .transition(.blurReplace)
        case .wings, .peek:
            side(geometry.settings.notchTrailingContent, accent: accent)
        case .timer:
            if notch.isListening, model.track.hasTrack, AppSettings.shared.notchWings {
                Visualiser(active: model.isPlayingNow, tint: accent)
                    .frame(width: 20 * NotchGeometry.closedText, height: 16 * NotchGeometry.closedText)
                    .transition(.blurReplace)
            }
        default:
            EmptyView()
        }
    }
}

/// The icon of the app a notification came from, or the symbol of what MycSs
/// itself says.
struct NotificationIcon: View {
    let notification: NotchNotification
    let size: CGFloat

    var body: some View {
        if let symbol = notification.symbolName {
            // What MycSs itself says (the timer, the charger, a pair of AirPods): a symbol on
            // a coloured tile that gives a little bounce as it arrives.
            Image(systemName: symbol)
                .font(.system(size: size * 0.6, weight: .semibold))
                .foregroundStyle(.black.opacity(0.85))
                .symbolEffect(.bounce, options: .nonRepeating, value: notification.id)
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).fill(notification.tintColor))
        } else if let icon = notification.icon {
            Image(nsImage: icon)
                .resizable()
                .frame(width: size, height: size)
        } else {
            Image(systemName: "bell.fill")
                .font(.system(size: size * 0.55))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).fill(.white.opacity(0.14)))
        }
    }
}

/// The time left on the timer, in a row under the cut-out (like a notification's
/// text), so it fits however small the notch is drawn.
struct TimerRow: View {
    @Bindable var timer: TimerModel
    /// What the time is for, when it counts a focus (spec 030).
    var phase: FocusCycle.Phase?

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: timer.state == .paused ? "pause.fill" : (phase?.symbol ?? "timer"))
                .font(.system(size: 11 * NotchGeometry.closedText, weight: .semibold))
                .foregroundStyle(phase?.isRest == true ? .green : brandYellow)
            Text(timer.text)
                .font(.system(size: 15 * NotchGeometry.closedText, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(timer.state == .paused ? .white.opacity(0.55) : .white)
                .contentTransition(.numericText())
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.top, 2)
    }
}

/// A short value on a side of the closed notch: the time left of the song, the clock or
/// the battery. A view of its own, so only it is drawn again when the value changes.
private struct SideValue: View {
    let kind: AppSettings.NotchSideContent
    @Bindable var model: LyricsViewModel
    let size: CGFloat

    var body: some View {
        switch kind {
        case .remaining:
            let left = max(Int((model.track.durationSec - model.position).rounded()), 0)
            text(String(format: "-%d:%02d", left / 60, left % 60))
        case .clock:
            TimelineView(.periodic(from: .now, by: 5)) { timeline in
                text(timeline.date.formatted(date: .omitted, time: .shortened))
            }
        default:
            TimelineView(.periodic(from: .now, by: 30)) { _ in
                text(PowerWatcher.read().map { "\($0.percent) %" } ?? "")
            }
        }
    }

    private func text(_ value: String) -> some View {
        Text(value)
            .font(.system(size: size, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(.white.opacity(0.85))
            .lineLimit(1)
            .fixedSize()
    }
}
