import Foundation

/// What Music announces every time the track or the play state changes
/// (`com.apple.Music.playerInfo`, a distributed notification).
///
/// It is the second way to know what plays: since macOS 26, AppleScript's
/// `current track` can fail for a streamed song that is not in the library, and
/// the announcement still carries its title, artist, album and length. It needs
/// no permission. It only tells what changed **after** MycSs started listening.
final class MusicPlayerInfo: @unchecked Sendable {

    static let shared = MusicPlayerInfo()

    struct State: Equatable {
        var isPlaying: Bool
        var isStopped: Bool
        var title: String
        var artist: String
        var album: String
        var duration: TimeInterval
        /// As AppleScript writes it (16 hex digits), or empty.
        var persistentID: String
        var receivedAt: Date
    }

    private let lock = NSLock()
    private var state: State?
    private var observer: NSObjectProtocol?

    var latest: State? {
        lock.lock(); defer { lock.unlock() }
        return state
    }

    func start() {
        lock.lock(); defer { lock.unlock() }
        guard observer == nil else { return }
        observer = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.Music.playerInfo"), object: nil, queue: .main
        ) { [weak self] note in
            guard let self, let parsed = Self.parse(note.userInfo ?? [:]) else { return }
            self.lock.lock()
            self.state = parsed
            self.lock.unlock()
        }
    }

    static func parse(_ info: [AnyHashable: Any], now: Date = Date()) -> State? {
        guard let player = info["Player State"] as? String else { return nil }
        let id = (info["PersistentID"] as? NSNumber).map {
            String(format: "%016llX", UInt64(bitPattern: $0.int64Value))
        } ?? ""
        return State(
            isPlaying: player == "Playing",
            isStopped: player == "Stopped",
            title: info["Name"] as? String ?? "",
            artist: info["Artist"] as? String ?? "",
            album: info["Album"] as? String ?? "",
            duration: ((info["Total Time"] as? NSNumber)?.doubleValue ?? 0) / 1000,
            persistentID: id,
            receivedAt: now
        )
    }
}
