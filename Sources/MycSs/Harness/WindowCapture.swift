import AppKit
import SwiftUI

/// A picture of a window of this app, as the window server composes it.
enum WindowCapture {
    /// The function is looked up at run time: the SDK no longer declares it, but
    /// it is still there, and a window of the app itself needs no permission.
    static func image(of window: NSWindow) -> CGImage? {
        typealias CaptureFunction = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
        let function = unsafeBitCast(symbol, to: CaptureFunction.self)
        // Only this window (1 << 3), ignoring its shadow frame (1 << 0), at full
        // resolution (1 << 3).
        return function(.null, 1 << 3, UInt32(window.windowNumber), (1 << 0) | (1 << 3))?.takeRetainedValue()
    }
}

/// `--settings-pages <prefix>`: every page of the settings in a window as tall as the page, to
/// read its texts in each language (`--lang=en`) and see that none is cut.
@MainActor
enum SettingsPagesSnapshot {
    /// The narrowest the page can be: the window at its minimum, with its sidebar.
    private static let size = NSSize(width: 570, height: 3400)

    static func run(prefix: String, completion: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            for section in SettingsSection.allCases where section != .notch {
                await save(section, as: "\(prefix)-\(section).png")
            }
            // The notch page has a page for each of its parts.
            for tab in NotchSettingsNav.Tab.allCases {
                NotchSettingsNav.shared.tab = tab
                await save(.notch, as: "\(prefix)-notch-\(tab).png")
            }
            completion()
        }
    }

    private static func save(_ section: SettingsSection, as path: String) async {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: SettingsPage(section: section).tint(brandYellow))
        window.setFrame(NSRect(x: 0, y: 200 - size.height, width: size.width, height: size.height), display: true)
        window.orderBack(nil)
        try? await Task.sleep(for: .milliseconds(700))
        // Drawn by the view itself, so it also works with the display off.
        if let view = window.contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            print("settings page: \(path)")
        }
        window.orderOut(nil)
    }
}
