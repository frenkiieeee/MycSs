import SwiftUI

/// The focus on the right of the open notch (spec 030): the ring of the timer, where the cycle
/// is and its three buttons.
struct FocusWidget: View {

    @Bindable var focus: FocusModel
    @Bindable var timer: TimerModel
    @Bindable var revision = SettingsRevision.shared

    var body: some View {
        let _ = revision.value
        HStack(spacing: 12) {
            if let cycle = focus.cycle {
                TimerRing(timer: timer, tint: cycle.phase.isRest ? .green : brandYellow)
                running(cycle)
            } else {
                startButton
                plan
            }
        }
        .padding(.top, 2)
        .animation(NotchMotion.swap, value: focus.cycle)
        .onAppear { focus.refreshDay() }
    }

    private var startButton: some View {
        Button {
            focus.start()
            NotchHaptics.tick()
        } label: {
            ZStack {
                Circle().stroke(.white.opacity(0.16), lineWidth: 5)
                Image(systemName: "play.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(brandYellow)
                    .offset(x: 2)
            }
            .frame(width: 78, height: 78)
        }
        .buttonStyle(NotchPress(scale: 0.93))
        .help(tr("Empezar"))
        .probe("focus.start")
    }

    private var plan: some View {
        let plan = AppSettings.shared.focusPlan
        return VStack(alignment: .leading, spacing: 3) {
            Text(tr("\(plan.work) min de trabajo"))
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.white)
            Text(tr("\(plan.rest) de descanso, \(plan.rounds) rondas"))
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.5))
            doneToday.padding(.top, 5)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }

    private func running(_ cycle: FocusCycle) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            // «Enfoque» is already the title of the widget.
            Text(cycle.phase == .work ? tr("Trabajo") : cycle.phase.title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.white)
            HStack(spacing: 6) {
                Text(tr("Ronda \(cycle.round) de \(cycle.plan.rounds)"))
                if !focus.held.isEmpty {
                    Label("\(focus.held.count)", systemImage: "bell.slash.fill").labelStyle(.titleAndIcon)
                }
            }
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(.white.opacity(0.5))
            HStack(spacing: 6) {
                button(timer.state == .paused ? "play.fill" : "pause.fill", "focus.toggle", tr("Pausar o seguir")) { timer.toggle() }
                button("forward.end.fill", "focus.skip", tr("Pasar al siguiente tramo")) { focus.skip() }
                button("xmark", "focus.stop", tr("Terminar")) { focus.stop() }
            }
            .padding(.top, 5)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }

    private var doneToday: some View {
        HStack(spacing: 4) {
            Text(tr("Hoy: \(focus.today)"))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.7))
                .contentTransition(.numericText())
            ForEach(0..<min(focus.today, 8), id: \.self) { _ in
                Circle().fill(brandYellow).frame(width: 5, height: 5)
            }
        }
    }

    private func button(_ symbol: String, _ id: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            NotchHaptics.tick()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(.white.opacity(0.9))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 36, height: 28)
                .background(Capsule().fill(.white.opacity(0.13)))
        }
        .buttonStyle(NotchPress(scale: 0.9))
        .help(help)
        .probe(id)
    }
}

/// The countdown in a ring that empties.
struct TimerRing: View {
    @Bindable var timer: TimerModel
    var tint: Color = brandYellow

    var body: some View {
        let isDone = timer.state == .finished
        ZStack {
            Circle().stroke(.white.opacity(0.16), lineWidth: 5)
            Circle()
                .trim(from: 0, to: max(1 - timer.progress, 0.001))
                .stroke(isDone ? Color.green : tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.25), value: timer.progress)
            Text(isDone ? tr("¡Listo!") : timer.text)
                .font(.system(size: isDone ? 13 : 15, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .contentTransition(.numericText())
        }
        .frame(width: 78, height: 78)
    }
}
