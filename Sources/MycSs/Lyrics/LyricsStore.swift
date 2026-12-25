import CryptoKit
import Foundation

/// The lyrics that were found, and the songs that have none, kept between launches (spec 027).
///
/// One small file for each song in the app's cache folder, which the system may empty when it
/// needs the space. The name of a file is a digest and not the song. What is kept expires, so
/// a better version, or lyrics that somebody writes later, are found in time.
///
/// (There was a cache of the services' raw answers here before. Its folder was never made, so
/// it never kept anything and every launch asked for every song again.)
enum LyricsStore {

    enum Entry: Equatable {
        case lyrics(Lyrics)
        /// Every service answered and none had it.
        case nothing
    }

    static let day: TimeInterval = 24 * 3600

    /// How long an entry is good for.
    static func lifetime(of entry: Entry) -> TimeInterval {
        switch entry {
        case .nothing: return 7 * day
        // Real word timing is as good as it gets; the rest may be bettered.
        case .lyrics(let lyrics): return (lyrics.wordTimingQuality == .real ? 60 : 14) * day
        }
    }

    /// Goes up when the way of choosing or reading the lyrics changes: older files are ignored.
    private static let version = 1

    private struct Saved: Codable {
        var version: Int
        var date: Date
        /// `nil` is «nothing».
        var lyrics: Lyrics?
    }

    /// A test can point it somewhere else.
    nonisolated(unsafe) static var overrideDirectory: URL?

    /// The bench measures the services, so it neither reads nor writes what is kept.
    private static let isEnabled = !CommandLine.arguments.contains("--lyrics-bench")

    private static var directory: URL? {
        if let overrideDirectory { return overrideDirectory }
        return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("MycSs/Lyrics", isDirectory: true)
    }

    private static func file(for trackKey: String) -> URL? {
        let digest = SHA256.hash(data: Data(trackKey.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory?.appendingPathComponent(digest + ".json")
    }

    static func read(_ trackKey: String, now: Date = Date()) -> Entry? {
        guard isEnabled, let file = file(for: trackKey), let data = try? Data(contentsOf: file),
              let saved = try? JSONDecoder().decode(Saved.self, from: data), saved.version == version
        else { return nil }
        let entry = saved.lyrics.map(Entry.lyrics) ?? .nothing
        let age = now.timeIntervalSince(saved.date)
        return age >= 0 && age < lifetime(of: entry) ? entry : nil
    }

    static func save(_ entry: Entry, for trackKey: String, now: Date = Date()) {
        guard isEnabled, let file = file(for: trackKey), let directory else { return }
        var lyrics: Lyrics?
        if case .lyrics(let found) = entry { lyrics = found }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try JSONEncoder().encode(Saved(version: version, date: now, lyrics: lyrics))
                .write(to: file, options: .atomic)
        } catch {
            Log.warn("lyrics: could not keep them: \(error.localizedDescription)")
        }
    }

    static func forget(_ trackKey: String) {
        guard let file = file(for: trackKey) else { return }
        try? FileManager.default.removeItem(at: file)
    }

    /// Deletes what is older than anything it would use. Once per launch, off the main thread.
    static func removeOld(now: Date = Date()) {
        guard let directory, let files = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.contentModificationDateKey]
        ) else { return }
        for file in files where file.pathExtension == "json" {
            let date = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if let date, now.timeIntervalSince(date) > 60 * day { try? FileManager.default.removeItem(at: file) }
        }
    }
}
