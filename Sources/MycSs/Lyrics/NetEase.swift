import Foundation

/// Fetches lyrics from the NetEase Cloud Music public API.
///
/// NetEase is used only as a source of *true per-word timing*: its `yrc` format
/// gives every word its own start and duration, which is what makes the karaoke
/// highlight land exactly on the voice.
///
/// Two caveats, both verified against the live service:
///
/// - **Not every song has a `yrc`.** "Come Back to Earth" has one; "FANTASMA |
///   AVC" only has line-level `lrc`. So this is an improvement, not a
///   guarantee.
/// - **The search can return unrelated songs** when it is queried repeatedly.
///   Every candidate is therefore validated on title *and* duration before use.
///
/// This is an unofficial, undocumented endpoint. It is used as a best-effort
/// fallback: if it is unreachable or returns something odd, the app falls back
/// to LRCLIB's line-level lyrics.
enum NetEase {

    private struct Song: Decodable {
        let id: Int
        let name: String
        let duration: Double
        let artists: [Artist]

        struct Artist: Decodable {
            let name: String
        }
    }

    private struct SearchResponse: Decodable {
        let result: SearchResult?
        /// 200 when it did answer.
        let code: Int?

        struct SearchResult: Decodable {
            /// Not there when nothing was found.
            let songs: [Song]?
        }
    }

    private struct LyricResponse: Decodable {
        let yrc: YrcEntry?
        let lrc: YrcEntry?

        struct YrcEntry: Decodable {
            let lyric: String
        }
    }

    // MARK: - Fetching

    /// Fetches lyrics with per-word timing for the playing track.
    static func fetch(for nowPlaying: NowPlaying) async -> Lyrics? {
        guard let song = await searchSongID(for: nowPlaying) else { return nil }
        var lyrics = await fetchLyrics(songID: song.id, for: nowPlaying)
        lyrics?.matchScore = song.score
        return lyrics
    }

    // MARK: - Search

    private static func searchSongID(for nowPlaying: NowPlaying) async -> (id: Int, score: Double)? {
        let cleanTitle = cleanedTitle(nowPlaying.title)
        let artist = primaryArtist(nowPlaying.artist)

        // Most specific first, then progressively looser. The title decorations
        // that Spotify carries ("(feat. X)", "- Remastered 2011") derail the
        // search, so the title is cleaned before querying.
        let queries = [
            "\(cleanTitle) \(artist)",
            cleanTitle,
            "\(nowPlaying.title) \(nowPlaying.artist)",
        ]

        var best: (id: Int, score: Double)?
        for query in queries {
            guard let url = searchURL(for: query) else { continue }
            guard let data = await HTTPCache.shared.data(for: url, headers: searchHeaders) else {
                Log.line("netease: no data for query '\(query)'")
                continue
            }
            let response: SearchResponse
            do {
                response = try JSONDecoder().decode(SearchResponse.self, from: data)
            } catch {
                Log.line("netease: could not read the answer for '\(query)': \(error)")
                await HTTPCache.shared.reject(url)
                continue
            }
            if let code = response.code, code != 200 {
                // It answers with an error of its own when it is asked too much.
                Log.line("netease: refused to answer (\(code))")
                await HTTPCache.shared.reject(url)
                continue
            }
            guard let songs = response.result?.songs, !songs.isEmpty else {
                Log.line("netease: empty answer for '\(query)'")
                continue
            }

            if let match = pick(songs, for: nowPlaying), match.score > (best?.score ?? -1) {
                Log.line("netease: matched '\(match.candidate.name)' (id \(match.candidate.id)) via '\(query)'")
                best = (match.candidate.id, match.score)
                if match.score >= LyricsMatch.confident { break }
            }
        }
        if let best { return best }

        Log.line("netease: no acceptable match for '\(cleanTitle)'")
        return nil
    }

    private static func searchURL(for query: String) -> URL? {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty,
              let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://music.163.com/api/search/get?type=1&limit=10&offset=0&s=\(encoded)")
        else { return nil }
        return url
    }

    private static var searchHeaders: [String: String] {
        [
            "Referer": "https://music.163.com",
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15",
        ]
    }

    private static func pick(_ songs: [Song], for nowPlaying: NowPlaying) -> (candidate: Song, score: Double)? {
        LyricsMatch.best(songs, for: nowPlaying) {
            ($0.name, $0.artists.map(\.name), $0.duration / 1000)
        }
    }

    // MARK: - Lyrics

    private static func fetchLyrics(songID: Int, for nowPlaying: NowPlaying) async -> Lyrics? {
        guard let url = URL(string: "https://music.163.com/api/song/lyric/v1?id=\(songID)&lv=1&yv=1&tv=1&cp=false")
        else { return nil }

        guard let data = await HTTPCache.shared.data(for: url, headers: searchHeaders),
              let response = try? JSONDecoder().decode(LyricResponse.self, from: data)
        else {
            Log.line("netease: lyric fetch failed")
            return nil
        }

        // Prefer yrc: it is the one with real per-word timing.
        if let yrc = response.yrc?.lyric, !yrc.isEmpty {
            var lines = LyricsParser.parseYRC(yrc)
            lines = LyricsParser.filteringCredits(lines)
            if !lines.isEmpty {
                Log.line("netease: \(lines.count) lines with real word timings")
                return Lyrics(
                    lines: lines,
                    duration: nowPlaying.durationSec,
                    source: .netease,
                    wordTimingQuality: .real
                )
            }
        }

        // Fall back to line-level if there is no yrc for this song.
        if let lrc = response.lrc?.lyric, !lrc.isEmpty {
            var lines = LyricsParser.parseLRC(lrc)
            lines = LyricsParser.filteringCredits(lines)
            if !lines.isEmpty {
                lines = WordInterpolator.interpolate(lines, weighting: AppSettings.shared.wordTiming)
                Log.line("netease: \(lines.count) lines, no yrc, interpolated word timings")
                return Lyrics(
                    lines: lines,
                    duration: nowPlaying.durationSec,
                    source: .netease,
                    wordTimingQuality: .interpolated
                )
            }
        }

        Log.line("netease: nothing usable for song \(songID)")
        return nil
    }

    // MARK: - Title cleaning

    /// Strips the decorations that derail the search.
    static func cleanedTitle(_ raw: String) -> String {
        var title = raw
        let patterns = [
            #"\s*[\(\[][^)\]]*\b(feat\.?|ft\.?|with)\b[^)\]]*[\)\]]"#,
            #"\s+-\s+.*$"#,
        ]
        for pattern in patterns {
            title = title.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
        }
        return title.trimmingCharacters(in: .whitespaces)
    }

    /// The first credited artist only ("A, B & C" becomes "A").
    static func primaryArtist(_ raw: String) -> String {
        let parts = raw.components(separatedBy: CharacterSet(charactersIn: ",&"))
        let first = parts.first ?? raw
        return first.replacingOccurrences(of: #"\b(feat\.?|ft\.?|with)\b.*$"#, with: "",
                                          options: [.regularExpression, .caseInsensitive])
                    .trimmingCharacters(in: .whitespaces)
    }
}
