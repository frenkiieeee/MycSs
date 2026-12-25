import AppKit
import Darwin

/// What the app costs while it does something (spec 027): processor, wake-ups and memory.
///
/// `--energy closed|open|overlay [seconds]` runs the app as it really runs (its timers,
/// its readings of the player) and prints one line. With `--demo` the song is a pretend one
/// and no player is asked, which measures only the drawing.
///
/// The settings can be given for one run, without saving them, the way every Mac app takes
/// them: `-notchEnabled YES -notchHUD NO`.
@MainActor
enum EnergyMeter {

    struct Sample {
        var cpu: Double
        var wakeups: UInt64
        var megabytes: Double
        var date = Date()
    }

    static func sample() -> Sample {
        var info = rusage_info_v4()
        let ok = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0)
            }
        }
        guard ok == 0 else { return Sample(cpu: 0, wakeups: 0, megabytes: 0) }
        // The times come in the units of the processor's clock.
        var base = mach_timebase_info_data_t()
        mach_timebase_info(&base)
        let ticks = Double(info.ri_user_time + info.ri_system_time)
        return Sample(
            cpu: ticks * Double(base.numer) / Double(base.denom) / 1_000_000_000,
            wakeups: info.ri_interrupt_wkups + info.ri_pkg_idle_wkups,
            megabytes: Double(info.ri_phys_footprint) / 1_048_576
        )
    }

    /// Waits for the start to settle, measures, and prints.
    static func run(_ name: String, seconds: Double, detail: @escaping () -> String, completion: @escaping () -> Void) {
        setvbuf(stdout, nil, _IOLBF, 0)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            let before = sample()
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            let after = sample()
            let time = after.date.timeIntervalSince(before.date)
            print(String(
                format: "energy %@: %.2f %% of a core, %.1f wake-ups/s, %.0f MB (%@)",
                name, (after.cpu - before.cpu) / time * 100,
                Double(after.wakeups - before.wakeups) / time, after.megabytes, detail()
            ))
            completion()
        }
    }
}
