import Foundation

/// Whether what a browser tab plays looks like a song (spec 027).
///
/// YouTube names the channel as the artist of every video, so a tutorial used to be searched
/// as if it were a song: its title went to three services, twice, for nothing. This is a
/// guess made of the site, the length and the words of the title, and it leans towards «yes»
/// for anything with the shape of a song. The menu can force a search when it is wrong.
enum MusicGuess {

    /// Sites that only play music.
    private static let musicHosts = [
        "music.youtube.com", "open.spotify.com", "soundcloud.com", "music.apple.com", "deezer.com",
        "tidal.com", "bandcamp.com", "music.amazon", "qobuz.com", "audiomack.com", "music.163.com",
        "y.qq.com", "last.fm", "genius.com", "pandora.com",
    ]

    /// What only the video of a song says.
    private static let songMarks = [
        "official video", "official music video", "official audio", "official lyric", "lyric video",
        "lyrics", "video oficial", "videoclip", "audio oficial", "con letra", "letra)", "letra]",
        "visualizer", "visualiser", "karaoke", "remix", "(live", "[live", "en vivo", "acoustic",
        "acustico", "cover)", "(cover", "feat.", "(feat", " ft.", "(ft", "prod.", "(prod", "remaster",
        "m/v", "[mv]", "(mv)", "bootleg", "mashup", "unplugged", "sped up", "slowed",
    ]

    /// What the title of a song seldom says.
    private static let otherMarks = [
        "tutorial", "how to ", "como hacer", "como instalar", "como crear", "review", "resena",
        "gameplay", "walkthrough", "podcast", "episodio", "episode", "capitulo", "temporada", "trailer",
        "unboxing", "noticias", "news", "vlog", "curso", "leccion", "lecture", "explained", "explicado",
        "explicacion", "reaccion", "reaction", "entrevista", "interview", "documental", "documentary",
        "resumen", "highlights", "directo", "livestream", "webinar", "keynote", "receta", "recipe",
        "top 10", "top 5", "tips", "consejos", "guia ", "debate", "opinion", "analisis", "comparativa",
        " vs ", "speedrun", "asmr", "audiolibro", "audiobook", "in 10 minutes", "for beginners",
    ]

    static func looksLikeMusic(
        title: String, artist: String, album: String, duration: TimeInterval, pageURL: String
    ) -> Bool {
        let host = URL(string: pageURL)?.host?.lowercased() ?? ""
        if musicHosts.contains(where: { host == $0 || host.hasSuffix("." + $0) || ($0.hasSuffix("amazon") && host.hasPrefix($0)) }) {
            return true
        }
        // Only music sites give an album.
        if !album.isEmpty { return true }

        let title = plain(title), artist = plain(artist)
        // The channels of the record companies: "ArtistVEVO", "Artist - Topic".
        if artist.hasSuffix("vevo") || artist.hasSuffix("- topic") { return true }
        // A whole concert or an hour of music has no lyrics to follow.
        if duration > 900 { return false }
        if songMarks.contains(where: title.contains) { return true }
        if otherMarks.contains(where: title.contains) { return false }
        // A short, or a live broadcast with no length.
        if duration < 60 { return false }
        // "Artist - Song", as most uploads are titled.
        if title.contains(" - ") { return true }
        // A song on its artist's own channel: a short title and the length of a song.
        return duration <= 480 && title.split(separator: " ").count <= 7
    }

    /// In lower case and without accents, with one kind of dash.
    private static func plain(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US"))
        return folded.lowercased()
            .replacingOccurrences(of: "\u{2013}", with: "-")
            .replacingOccurrences(of: "\u{2014}", with: "-")
    }
}

extension NowPlaying {
    /// Whether it is worth asking for its lyrics. The players only play songs; a tab, anything.
    var looksLikeMusic: Bool {
        guard source == .browser else { return true }
        // `BrowserSource` writes the browser's name where the page gives no album.
        let browsers = BrowserSource.supported.map { $0.name.replacingOccurrences(of: " Browser", with: "") }
        return MusicGuess.looksLikeMusic(
            title: title, artist: artist, album: browsers.contains(album) ? "" : album,
            duration: durationSec, pageURL: spotifyURL ?? ""
        )
    }
}
