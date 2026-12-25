import AppKit
import Foundation
import Observation

/// Asks GitHub whether there is a newer numbered release: once a day by itself (spec 026,
/// ADR 011, can be turned off) and whenever the user asks. It never downloads or installs
/// by itself, and the request carries nothing about the user or the Mac.
@MainActor
@Observable
final class UpdateChecker {

    struct Release: Equatable {
        /// Without the "v": `0.3.0`.
        let version: String
        /// The release's page, with what is new.
        let page: URL
        /// The disk image, when the release has one.
        let download: URL?
    }

    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(Release)
        case failed(String)
    }

    static let shared = UpdateChecker()
    private(set) var state: State = .idle

    /// A newer version is known (the menu adds its item).
    @ObservationIgnored var onFound: (() -> Void)?
    /// Tells the user in the notch. Returns whether it could be shown; if not, it is tried
    /// again later.
    @ObservationIgnored var announce: ((Release) -> Bool)?
    @ObservationIgnored private var timer: Timer?

    private let endpoint = URL(string: "https://api.github.com/repos/frenkiieeee/MycSs/releases/latest")!
    static let interval: TimeInterval = 24 * 3600

    /// The newer release already known, also from an earlier run.
    var available: Release? {
        if case .available(let release) = state { return release }
        return nil
    }

    // MARK: - By itself

    /// Looks shortly after starting and then every hour whether a day has passed.
    func startAutomatic() {
        // A build without a version has nothing to compare, and the demo touches nothing real.
        guard AppVersion.short != "dev", !DemoFlags.isDemo, timer == nil else { return }
        restore()
        let timer = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.automaticTick() }
        }
        timer.tolerance = 300
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 30_000_000_000)
            self?.automaticTick()
        }
    }

    private func automaticTick() {
        let settings = AppSettings.shared
        guard settings.updateCheckAutomatic else { return }
        if Self.isDue(last: settings.updateLastCheck, now: Date()) {
            check(quietly: true)
        } else {
            tellOnce()
        }
    }

    nonisolated static func isDue(last: Date?, now: Date) -> Bool {
        guard let last else { return true }
        // A date in the future (the clock moved) does not stop the checks.
        return now.timeIntervalSince(last) >= interval || last > now
    }

    /// The notch says it once for each version.
    private func tellOnce() {
        let settings = AppSettings.shared
        guard let release = available, settings.updateToldVersion != release.version,
              announce?(release) == true
        else { return }
        settings.updateToldVersion = release.version
        Log.line("update: told about \(release.version)")
    }

    /// What was found before, unless this version already has it.
    private func restore() {
        guard let release = AppSettings.shared.updateFound, Self.isNewer(release.version, than: AppVersion.short)
        else { return }
        state = .available(release)
        onFound?()
    }

    // MARK: - Asking

    /// `quietly`: the daily check. A failure says nothing and is tried again in an hour.
    func check(quietly: Bool = false) {
        guard state != .checking else { return }
        let before = state
        state = .checking
        var request = URLRequest(url: endpoint, timeoutInterval: 12)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        // A generic client name, nothing else.
        request.setValue("MycSs-update-check", forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral)

        Task {
            let result: State
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
                // 404: there is no numbered release yet.
                if http.statusCode == 404 {
                    result = .upToDate
                } else {
                    guard http.statusCode == 200 else { throw URLError(.badServerResponse) }
                    result = Self.interpret(data)
                }
            } catch {
                result = .failed(tr("No se pudo comprobar: \(error.localizedDescription)"))
            }
            finish(result, before: before, quietly: quietly)
        }
    }

    private func finish(_ result: State, before: State, quietly: Bool) {
        if case .failed(let reason) = result {
            Log.warn("update: \(reason)")
            state = quietly ? before : result
            return
        }
        state = result
        let settings = AppSettings.shared
        settings.updateLastCheck = Date()
        settings.updateFound = available
        Log.line("update: checked, \(available.map { "\($0.version) is available" } ?? "up to date")")
        onFound?()
        // Asked by hand, the user is already reading the answer.
        if quietly { tellOnce() } else if let release = available { settings.updateToldVersion = release.version }
    }

    nonisolated static func isNewer(_ version: String, than current: String) -> Bool {
        guard let latest = AppVersion.Semantic(version) else { return false }
        guard let mine = AppVersion.Semantic(current) else { return true }
        return latest > mine
    }

    /// Reads the release and compares it with the running version.
    nonisolated static func interpret(_ data: Data, current: String = AppVersion.short) -> State {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = object["tag_name"] as? String,
              AppVersion.Semantic(tag) != nil
        else { return .failed(tr("La respuesta de GitHub no se entiende.")) }
        guard isNewer(tag, than: current) else { return .upToDate }
        let page = (object["html_url"] as? String).flatMap(URL.init(string:))
            ?? URL(string: AppVersion.repository + "/releases/latest")!
        let download = (object["assets"] as? [[String: Any]] ?? [])
            .compactMap { $0["browser_download_url"] as? String }
            .first { $0.hasSuffix(".dmg") }
            .flatMap(URL.init(string:))
        let version = String(tag.drop { $0 == "v" || $0 == "V" })
        return .available(Release(version: version, page: page, download: download))
    }
}
