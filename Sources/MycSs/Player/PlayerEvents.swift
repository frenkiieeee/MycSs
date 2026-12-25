import Foundation

/// The players say when they start, stop or change song (spec 027), so they do not have to
/// be asked all the time. Neither needs a permission.
///
/// Neither says when the song is **moved** by hand: the backup reading notices that.
final class PlayerEvents: NSObject, @unchecked Sendable {

    static let shared = PlayerEvents()

    static let spotify = Notification.Name("com.spotify.client.PlaybackStateChanged")
    static let music = Notification.Name("com.apple.Music.playerInfo")

    /// Called on the main thread.
    private var onChange: (() -> Void)?
    private var started = false

    func start(_ onChange: @escaping () -> Void) {
        self.onChange = onChange
        guard !started else { return }
        started = true
        let center = DistributedNotificationCenter.default()
        // Delivered at once: the default waits for the app to be in front, and this one never is.
        for name in [Self.spotify, Self.music] {
            center.addObserver(self, selector: #selector(playerChanged), name: name, object: nil,
                               suspensionBehavior: .deliverImmediately)
        }
        let players = Set(["com.spotify.client", "com.apple.Music"] + BrowserSource.supported.map(\.bundleID))
        RunningApps.shared.onChange { [weak self] bundleID in
            if players.contains(bundleID) { self?.playerChanged() }
        }
    }

    @objc private func playerChanged() { onChange?() }
}
