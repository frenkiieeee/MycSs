import Foundation

/// How well a song of a lyrics service fits the one that is playing, the same
/// for every service (spec 020).
///
/// Showing the lyrics of another song, or of another recording of it, is worse
/// than showing none, so a candidate is **rejected** (nil) unless its title, its
/// artist and its length fit. Among the ones that fit, the higher score wins.
enum LyricsMatch {

    /// Exact title, the artist, and a length within three seconds: no reason to
    /// wait for a better one.
    static let confident = 7.0

    /// A candidate this far in length is another recording.
    static let maxLengthDifference: TimeInterval = 8
    /// A video has intros and outros of its own, so the page's length says less.
    static let maxLengthDifferenceInBrowser: TimeInterval = 30

    /// Words that mark a different recording of the same title.
    private static let variants = [
        "instrumental", "karaoke", "live", "en vivo", "remix", "acoustic", "acústico",
        "sped up", "slowed", "cover",
    ]

    static func score(
        title: String,
        artists: [String],
        duration: TimeInterval?,
        for playing: NowPlaying
    ) -> Double? {
        var best = score(title: title, artists: artists, duration: duration,
                         wantedTitle: playing.title, wantedArtist: playing.artist, playing: playing)
        // A video is often called "Artist - Song", with the channel as the artist.
        if playing.source == .browser, let dash = playing.title.range(of: " - ") {
            let lead = String(playing.title[..<dash.lowerBound])
            let rest = String(playing.title[dash.upperBound...])
            if let split = score(title: title, artists: artists, duration: duration,
                                 wantedTitle: rest, wantedArtist: "\(lead), \(playing.artist)", playing: playing) {
                best = max(best ?? split, split)
            }
        }
        return best
    }

    private static func score(
        title: String,
        artists: [String],
        duration: TimeInterval?,
        wantedTitle: String,
        wantedArtist: String,
        playing: NowPlaying
    ) -> Double? {
        let want = core(wantedTitle)
        let got = core(title)
        guard !want.isEmpty, !got.isEmpty else { return nil }

        // Another recording: a live take or a remix the playing track does not name.
        let wantVariants = marks(wantedTitle)
        let gotVariants = marks(title)
        guard gotVariants.isSubset(of: wantVariants) else { return nil }

        var difference: TimeInterval?
        if let duration, duration > 0, playing.durationSec > 0 {
            difference = abs(duration - playing.durationSec)
        }
        let limit = playing.source == .browser ? maxLengthDifferenceInBrowser : maxLengthDifference
        if let difference, difference > limit { return nil }

        let artist = artistScore(wantedArtist, artists)

        let titleScore: Double
        if want == got {
            titleScore = 3
        } else {
            let (short, long) = want.count < got.count ? (want, got) : (got, want)
            guard long.contains(short), Double(short.count) >= Double(long.count) * 0.6 else { return nil }
            // "NASA" is inside "LA NASA" and is another song: a title that does not
            // even start the same needs the artist and the length to be exact.
            if !long.hasPrefix(short) {
                guard artist == 2, let difference, difference <= 3 else { return nil }
            }
            titleScore = 1
        }

        let artistPoints: Double
        if let artist {
            artistPoints = artist
        } else if want == got, let difference, difference <= 1.5,
                  isLatin(wantedArtist) != isLatin(artists.joined()) {
            // The same artist written in another alphabet ("邓丽君", "Teresa Teng").
            artistPoints = 0
        } else {
            return nil
        }

        let lengthPoints: Double
        switch difference {
        case .none: lengthPoints = 1.5
        case .some(let value) where value <= 3: lengthPoints = 3
        default: lengthPoints = 1
        }

        let missingVariant = wantVariants.isSubset(of: gotVariants) ? 0.0 : 2.0
        return titleScore + artistPoints + lengthPoints - missingVariant
    }

    /// The title without decorations, ready to compare.
    private static func core(_ title: String) -> String {
        let bare = NetEase.cleanedTitle(title)
            .replacingOccurrences(of: #"[\(\[（【][^\)\]）】]*[\)\]）】]"#, with: "", options: .regularExpression)
        let folded = LRCLib.normalise(bare)
        return folded.isEmpty ? LRCLib.normalise(title) : folded
    }

    private static func marks(_ title: String) -> Set<String> {
        let words = title.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
        let text = " " + words.filter { !$0.isEmpty }.joined(separator: " ") + " "
        return Set(variants.filter { text.contains(" \($0) ") })
    }

    private static func names(_ text: String) -> [String] {
        let separated = text.replacingOccurrences(
            of: #"\s+(feat\.?|ft\.?|with|x|y|con|vs\.?)\s+|[,&;/、]"#,
            with: "\n", options: [.regularExpression, .caseInsensitive]
        )
        return ([text] + separated.components(separatedBy: "\n"))
            .map(LRCLib.normalise)
            .filter { !$0.isEmpty }
    }

    /// 2 for a shared artist, 1 for a partial name, nil for none. An unknown
    /// artist of the playing track matches anything, without points.
    private static func artistScore(_ wanted: String, _ artists: [String]) -> Double? {
        let want = names(wanted)
        guard !want.isEmpty else { return 0 }
        let got = artists.flatMap(names)
        if got.contains(where: want.contains) { return 2 }
        let partial = got.contains { one in
            want.contains { other in
                min(one.count, other.count) >= 4 && (one.contains(other) || other.contains(one))
            }
        }
        return partial ? 1 : nil
    }

    private static func isLatin(_ text: String) -> Bool {
        !text.unicodeScalars.contains { $0.properties.isAlphabetic && $0.value > 0x24F && !(0x1E00...0x1EFF).contains($0.value) }
    }

    /// The best of a list, the closest length between equals.
    static func best<Candidate>(
        _ candidates: [Candidate],
        for playing: NowPlaying,
        describe: (Candidate) -> (title: String, artists: [String], duration: TimeInterval?)
    ) -> (candidate: Candidate, score: Double)? {
        var chosen: (candidate: Candidate, score: Double, difference: TimeInterval)?
        for candidate in candidates {
            let (title, artists, duration) = describe(candidate)
            guard let score = score(title: title, artists: artists, duration: duration, for: playing) else { continue }
            let difference = duration.map { abs($0 - playing.durationSec) } ?? .greatestFiniteMagnitude
            if let current = chosen, (current.score, -current.difference) >= (score, -difference) { continue }
            chosen = (candidate, score, difference)
        }
        return chosen.map { ($0.candidate, $0.score) }
    }
}
