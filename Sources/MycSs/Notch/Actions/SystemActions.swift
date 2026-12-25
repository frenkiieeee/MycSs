import AppKit
import IOKit.pwr_mgt
import Observation

/// The light and dark look of macOS. The public way is to script System Events, which asks for
/// a permission; this is the call System Settings itself uses.
enum Appearance {
    private typealias GetFunction = @convention(c) () -> Bool
    private typealias SetFunction = @convention(c) (Bool) -> Void

    private static let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)
    private static func symbol(_ name: String) -> UnsafeMutableRawPointer? { handle.flatMap { dlsym($0, name) } }

    static var isAvailable: Bool {
        symbol("SLSGetAppearanceThemeLegacy") != nil && symbol("SLSSetAppearanceThemeLegacy") != nil
    }

    static var isDark: Bool {
        symbol("SLSGetAppearanceThemeLegacy").map { unsafeBitCast($0, to: GetFunction.self)() } ?? false
    }

    static func setDark(_ dark: Bool) {
        symbol("SLSSetAppearanceThemeLegacy").map { unsafeBitCast($0, to: SetFunction.self)(dark) }
    }
}

/// Locks the Mac at once, like ⌃⌘Q. There is no public call for it.
enum ScreenLock {
    private typealias LockFunction = @convention(c) () -> Int32

    private static let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_NOW)
    private static var function: LockFunction? {
        handle.flatMap { dlsym($0, "SACLockScreenImmediate") }.map { unsafeBitCast($0, to: LockFunction.self) }
    }

    static var isAvailable: Bool { function != nil }

    static func lock() { _ = function?() }
}

/// Keeps the Mac and its display awake until it is turned off, or MycSs quits.
@MainActor
@Observable
final class KeepAwake {
    static let shared = KeepAwake()

    private(set) var isOn = false
    @ObservationIgnored private var assertion: IOPMAssertionID = 0

    func toggle() {
        if isOn {
            IOPMAssertionRelease(assertion)
            isOn = false
        } else {
            isOn = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "MycSs keeps the Mac awake" as CFString, &assertion
            ) == kIOReturnSuccess
        }
        Log.line("actions: keep awake \(isOn ? "on" : "off")")
    }
}

/// The user's macOS Shortcuts, through the command line tool that comes with the system.
enum MacShortcuts {
    private static let tool = URL(fileURLWithPath: "/usr/bin/shortcuts")

    /// Their names, in order. It takes a moment the first time.
    static func names() async -> [String] {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process(), pipe = Pipe()
                process.executableURL = tool
                process.arguments = ["list"]
                process.standardOutput = pipe
                process.standardError = FileHandle.nullDevice
                guard (try? process.run()) != nil else { return done.resume(returning: []) }
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                let names = String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
                done.resume(returning: names.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
            }
        }
    }

    static func run(_ name: String) {
        guard !name.isEmpty else { return }
        let process = Process()
        process.executableURL = tool
        // The name goes as one argument, never through a shell.
        process.arguments = ["run", name]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { ended in
            if ended.terminationStatus != 0 { Log.warn("actions: the Shortcut ended with \(ended.terminationStatus)") }
        }
        do { try process.run() } catch { Log.warn("actions: the Shortcut did not start: \(error.localizedDescription)") }
    }
}
