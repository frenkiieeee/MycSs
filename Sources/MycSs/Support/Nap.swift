import Foundation

/// A pause that can be cut short (spec 027).
///
/// The loops of the app sleep for as long as they can and are woken when something
/// happens, instead of looking many times a second. A `wake()` that comes while the loop
/// is working is not lost: the next pause ends at once.
final class Nap: @unchecked Sendable {

    private let lock = NSLock()
    private var sleeper: Task<Void, Never>?
    private var wasWoken = false

    /// - Parameter tolerance: how late it may end, so the system can join it with other work.
    func rest(_ seconds: TimeInterval, tolerance: TimeInterval) async {
        guard let sleeper = begin(seconds, tolerance: tolerance) else { return }
        await withTaskCancellationHandler {
            await sleeper.value
        } onCancel: {
            sleeper.cancel()
        }
        end()
    }

    func wake() {
        lock.lock(); defer { lock.unlock() }
        wasWoken = true
        sleeper?.cancel()
    }

    private func begin(_ seconds: TimeInterval, tolerance: TimeInterval) -> Task<Void, Never>? {
        lock.lock(); defer { lock.unlock() }
        if wasWoken {
            wasWoken = false
            return nil
        }
        let task = Task { () -> Void in
            try? await Task.sleep(for: .seconds(seconds), tolerance: .seconds(tolerance))
        }
        sleeper = task
        return task
    }

    private func end() {
        lock.lock(); defer { lock.unlock() }
        sleeper = nil
        wasWoken = false
    }
}
