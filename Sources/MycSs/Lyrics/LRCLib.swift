import Foundation

/// Fetches lyrics from LRCLIB (https://lrclib.net).
///
/// LRCLIB is a free, open, key-less service. Its coverage is good and its
/// timings are line-level: every line has a start time, but the words inside a
/// line do not. `WordInterpolator` fills those in.
enum LRCLib {

    /// One candidate returned by the service.
    struct Candidate {
        var trackName: String
        var artistName: String
        var albumName: String
        var duration: TimeInterval?
        var syncedLyrics: String?
        var plainLyrics: String?
    }

    /// Fetches the lyrics for a track.
    ///
    /// Several strategies are tried in order, because no single one of them
    /// covers everything:
    ///
    /// 1. An exact lookup with the full metadata (title, artist, album, duration).
    /// 2. The same lookup without the album: Spotify and LRCLIB disagree about
    ///    album names often enough that requiring them loses real matches.
    /// 3. A search by title *and* artist.
    /// 4. A search by title alone, validated against the artist and the duration.
    ///
    /// - Parameter nowPlaying: the track as Spotify reports it.
    /// - Returns: the parsed lyrics, or `nil` when nothing matched.
    static func fetch(for nowPlaying: NowPlaying) async -> Lyrics? {
        // The three lookups are independent, so they are asked at the same
        // time.
        //
        // Waiting for them one after the other added seconds to every song:
        // the two exact lookups have to fail before the search even starts,
        // and LRCLIB is often slow to answer or overloaded (503), so each of
        // those rounds costs more than a second.
        await withTaskGroup(of: Lyrics?.self) { group in
            group.addTask { await fetchExact(for: nowPlaying, includeAlbum: true) }
            group.addTask { await fetchExact(for: nowPlaying, includeAlbum: false) }
            group.addTask { await fetchSearch(for: nowPlaying, includeArtist: true) }

            // Spotify and Music decorate titles ("- Remastered 2011", "(feat. X)")
            // and credit several artists in one string. LRCLIB indexes the plain
            // title and the first artist, so the same two lookups are also made
            // with the decorations removed.
            let plain = plainVersion(of: nowPlaying)
            if plain.title != nowPlaying.title || plain.artist != nowPlaying.artist {
                group.addTask { await fetchExact(for: plain, includeAlbum: false) }
                group.addTask { await fetchSearch(for: plain, includeArtist: true) }
            }

            // A confident answer is used at once; a doubtful one waits for the
            // other lookups, which may have the right recording.
            var best: Lyrics?
            for await result in group {
                guard let result, result.matchScore > (best?.matchScore ?? -1) else { continue }
                best = result
                if result.matchScore >= LyricsMatch.confident {
                    group.cancelAll()
                    return result
                }
            }
            if let best { return best }

            // Nothing found. The search without the artist is the last resort:
            // it returns many songs with the same title, and the validation
            // still asks for the artist.
            return await fetchSearch(for: nowPlaying, includeArtist: false)
        }
    }

    /// The track with the decorations of the title and the extra artists removed.
    private static func plainVersion(of nowPlaying: NowPlaying) -> NowPlaying {
        var plain = nowPlaying
        let title = NetEase.cleanedTitle(nowPlaying.title)
        if !title.isEmpty { plain.title = title }
        let artist = NetEase.primaryArtist(nowPlaying.artist)
        if !artist.isEmpty { plain.artist = artist }
        return plain
    }

    // MARK: - Exact match

    private static func fetchExact(for nowPlaying: NowPlaying, includeAlbum: Bool) async -> Lyrics? {
        var components = URLComponents(string: "https://lrclib.net/api/get")!
        var items = [
            URLQueryItem(name: "artist_name", value: nowPlaying.artist),
            URLQueryItem(name: "track_name", value: nowPlaying.title),
        ]
        if includeAlbum {
            items.append(URLQueryItem(name: "album_name", value: nowPlaying.album))
        }
        if nowPlaying.durationSec > 0 {
            items.append(URLQueryItem(
                name: "duration",
                value: String(Int(nowPlaying.durationSec.rounded()))
            ))
        }
        components.queryItems = items
        guard let url = components.url else { return nil }

        guard let data = await HTTPCache.shared.data(for: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let synced = object["syncedLyrics"] as? String,
              !synced.isEmpty
        else {
            Log.line("lrclib: no exact match (album: \(includeAlbum))")
            return nil
        }

        let candidate = Candidate(
            trackName: object["trackName"] as? String ?? nowPlaying.title,
            artistName: object["artistName"] as? String ?? nowPlaying.artist,
            albumName: object["albumName"] as? String ?? nowPlaying.album,
            duration: object["duration"] as? Double,
            syncedLyrics: synced,
            plainLyrics: object["plainLyrics"] as? String
        )

        guard let score = LyricsMatch.score(
            title: candidate.trackName, artists: [candidate.artistName],
            duration: candidate.duration, for: nowPlaying
        ) else {
            Log.line("lrclib: exact match rejected by validation")
            return nil
        }

        return build(from: candidate, score: score)
    }

    // MARK: - Fuzzy search

    /// Searches for the lyrics.
    ///
    /// - Parameter includeArtist: whether to narrow the search by artist. When
    ///   it is off, the results contain many songs with the same title, so the
    ///   artist and the duration have to be checked more strictly.
    private static func fetchSearch(for nowPlaying: NowPlaying, includeArtist: Bool) async -> Lyrics? {
        var components = URLComponents(string: "https://lrclib.net/api/search")!
        var items = [URLQueryItem(name: "track_name", value: nowPlaying.title)]
        if includeArtist {
            items.append(URLQueryItem(name: "artist_name", value: nowPlaying.artist))
        }
        components.queryItems = items
        guard let url = components.url else { return nil }

        guard let data = await HTTPCache.shared.data(for: url),
              let objects = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        else {
            Log.line("lrclib: search failed (artist: \(includeArtist))")
            return nil
        }

        let candidates = objects.compactMap { object -> Candidate? in
            guard let synced = object["syncedLyrics"] as? String, !synced.isEmpty else { return nil }
            return Candidate(
                trackName: object["trackName"] as? String ?? "",
                artistName: object["artistName"] as? String ?? "",
                albumName: object["albumName"] as? String ?? "",
                duration: object["duration"] as? Double,
                syncedLyrics: synced,
                plainLyrics: object["plainLyrics"] as? String
            )
        }

        guard let best = LyricsMatch.best(candidates, for: nowPlaying, describe: {
            ($0.trackName, [$0.artistName], $0.duration)
        }) else {
            Log.line("lrclib: no acceptable match in search results (artist: \(includeArtist))")
            return nil
        }

        Log.line("lrclib: matched '\(best.candidate.trackName)' by '\(best.candidate.artistName)'")
        return build(from: best.candidate, score: best.score)
    }

    // MARK: - Building

    private static func build(from candidate: Candidate, score: Double) -> Lyrics? {
        guard let synced = candidate.syncedLyrics else { return nil }
        var lines = LyricsParser.parseLRC(synced)
        lines = LyricsParser.filteringCredits(lines)
        guard !lines.isEmpty else { return nil }

        lines = WordInterpolator.interpolate(lines, weighting: AppSettings.shared.wordTiming)

        Log.line("lrclib: \(lines.count) lines, interpolated word timings")
        return Lyrics(
            lines: lines,
            duration: candidate.duration ?? 0,
            source: .lrclib,
            wordTimingQuality: .interpolated,
            matchScore: score
        )
    }

    /// Lower-cased, accent- and punctuation-insensitive form for comparisons.
    static func normalise(_ text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        return String(folded.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
    }
}
