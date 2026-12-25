import Foundation

/// A cache of HTTP responses with retries, used by the lyric providers. It lasts while the
/// app runs; what is kept between launches is the lyrics themselves (`LyricsStore`).
///
/// **Why the retries matter**: LRCLIB, the main lyric source, fails with
/// `503 ServerOverloaded` very often, measured on this machine, four of five
/// back-to-back requests failed while one succeeded. It is a transient
/// condition, not a missing lyric, so the request has to be tried again.
///
/// The retries are spaced out so the service gets a chance to recover, and the
/// backoff grows so a genuinely missing lyric is not hammered.
actor HTTPCache {

    static let shared = HTTPCache()

    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 40
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        // **No cookies, on purpose.** NetEase sets a cookie (`NMTID`) on its first
        // answer, and once a request carries it, the search returns unrelated
        // songs (a Chinese ballad for "Shape of You"). Without the cookie every
        // search is answered correctly. Measured against the live service: with
        // cookies only the first lookup of a session matched, so the per-word
        // timing almost never arrived. None of the lyric sources needs a session.
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpCookieStorage = nil
        return URLSession(configuration: configuration)
    }()

    private var memoryCache: [String: Data] = [:]

    /// How many times a request is tried before giving up.
    private let maxAttempts = 5

    /// Returns the body for `url`, fetching it if needed.
    ///
    /// - Parameter url: the request URL, which is also the cache key.
    /// - Returns: the response body, or `nil` when every attempt failed.
    func data(for url: URL, headers: [String: String] = [:]) async -> Data? {
        if let cached = memoryCache[url.absoluteString] {
            return cached
        }

        guard let body = await fetch(url: url, headers: headers) else { return nil }
        memoryCache[url.absoluteString] = body
        return body
    }

    /// How many requests got no real answer: no connection, a service that is overloaded or
    /// that refuses to answer. Only when none did does «not found» mean that it is not there.
    private(set) var failures = 0

    /// The answer was not one (an error of the service with a good status): it is not kept.
    func reject(_ url: URL) {
        memoryCache[url.absoluteString] = nil
        failures += 1
    }

    /// Asks everything again, when the user wants another search.
    func forgetAll() { memoryCache.removeAll() }

    /// Performs the request, retrying transient failures with a backoff.
    private func fetch(url: URL, headers: [String: String]) async -> Data? {
        for attempt in 1...maxAttempts {
            do {
                var request = URLRequest(url: url)
                for (name, value) in headers {
                    request.setValue(value, forHTTPHeaderField: name)
                }
                if request.value(forHTTPHeaderField: "User-Agent") == nil {
                    request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
                }

                let (data, response) = try await session.data(for: request)

                if let http = response as? HTTPURLResponse {
                    switch http.statusCode {
                    case 200...299:
                        return data
                    case 404:
                        // Not found is a real answer, not a failure.
                        Log.line("http: 404 for \(url.lastPathComponent)")
                        return nil
                    case 429, 500...599:
                        // The service is overloaded or rate-limiting. This is
                        // the common case for LRCLIB, and it is worth waiting.
                        Log.line("http: \(http.statusCode), attempt \(attempt)/\(maxAttempts)")
                    default:
                        Log.warn("http: unexpected \(http.statusCode) for \(url.absoluteString)")
                        failures += 1
                        return nil
                    }
                } else {
                    return data
                }
            } catch {
                Log.line("http: request failed (\(error.localizedDescription)), attempt \(attempt)/\(maxAttempts)")
            }

            // Backoff: 0.3s, 0.6s, 1.2s, 2.4s.
            let delay = UInt64(0.3 * pow(2, Double(attempt - 1)) * 1_000_000_000)
            try? await Task.sleep(nanoseconds: delay)
        }

        Log.warn("http: giving up on \(url.absoluteString)")
        failures += 1
        return nil
    }

    private static let userAgent = "MycSs/0.1 (macOS lock screen lyrics)"
}
