import AppKit

/// `--soak [cycles]` (with `--demo`): opens and closes the real notch, changes the song and
/// shows notices again and again, and makes its windows anew every few turns, as waking the
/// Mac does (spec 027). The memory and the number of windows must not grow with the turns.
extension NotchController {

    func soak(cycles: Int, completion: @escaping (Bool) -> Void) {
        setvbuf(stdout, nil, _IOLBF, 0)
        Task { @MainActor in
            func pause(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }

            // The pointer is somewhere else, and it must stay open all the same.
            holdOpen = true
            defer { holdOpen = false }
            await pause(2)
            guard panel != nil else {
                print("  !! FAIL: the notch is not on screen (is it turned off, or the Mac locked?)")
                return completion(false)
            }

            print("== \(cycles) turns: open, song, notice, close ==")
            let start = Date()
            var memory: [Double] = []
            var windows: [Int] = []
            var opened = 0
            for turn in 1...cycles {
                notch.open(tab: turn % 3 == 0 ? .shelf : .home)
                await pause(0.09)
                if notch.isOpen { opened += 1 }
                model.previewNextSong()
                notch.showNotification(NotchNotification(
                    id: Int64(turn), bundleID: "com.apple.MobileSMS", title: "Aviso \(turn)",
                    subtitle: "", body: "Una prueba de resistencia", date: Date()
                ), for: 0.1)
                await pause(0.06)
                notch.close("the soak test")
                await pause(0.09)
                if turn % 10 == 0 { replaceWindows("the soak test") }
                if turn % 5 == 0 {
                    memory.append(EnergyMeter.sample().megabytes)
                    windows.append(NSApp.windows.count)
                }
            }

            // The first turns fill the caches. After them, what counts is the floor: the
            // memory goes up and down with every turn. (Not the memory at rest, which is
            // lower and would hide a small leak.)
            let half = memory.count / 2
            let early = memory[(half / 2)..<max(half, half / 2 + 1)].min() ?? 0
            let late = memory[half...].suffix(max(half / 2, 1)).min() ?? 0
            print("  memory (MB): \(memory.map { String(Int($0.rounded())) }.joined(separator: " "))")
            print("  windows: \(windows.map(String.init).joined(separator: " "))")
            print(String(format: "  %.0f s, floor %.1f MB in the second quarter and %.1f MB at the end", Date().timeIntervalSince(start), early, late))

            var failures = 0
            func check(_ ok: Bool, _ what: String) {
                print(ok ? "  OK: \(what)" : "  !! FAIL: \(what)")
                if !ok { failures += 1 }
            }
            check(opened == cycles, "it opened every time (\(opened) of \(cycles))")
            check(late - early < 6, "the memory does not grow with the turns")
            check((windows.max() ?? 0) - (windows.first ?? 0) <= 2, "nor do the windows")
            // The windows may have just been made: the system takes a moment to draw them.
            let made = Date()
            while panel.map(SkyLight.shared.isOnScreen) != true, Date().timeIntervalSince(made) < 2 { await pause(0.01) }
            check(panel.map(SkyLight.shared.isOnScreen) == true,
                  "and the notch is on screen (\(Int(Date().timeIntervalSince(made) * 1000)) ms after the last turn)")
            print(failures == 0 ? "== all passed ==" : "== \(failures) FAILED ==")
            completion(failures == 0)
        }
    }
}
