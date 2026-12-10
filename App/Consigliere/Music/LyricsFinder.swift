import ConsigliereCore
import CryptoKit
import Foundation

/// Finds the words of the song Spotify is playing, for the lyrics view in the player (11 December 2026).
///
/// Where they come from: LRCLIB (lrclib.net), a free, open lyrics database. No account and no key, so there is
/// nothing secret in this code and it is safe to publish. What is sent, over HTTPS: the song's title, artist,
/// album and length. Nothing about the person, no Spotify login, no cookies (the connection keeps none).
/// It is only asked while the lyrics view is showing; with `music.lyrics` off it is never asked at all.
///
/// Every answer is kept in ~/.consigliere/lyrics/, one small file per song, so a song is only ever looked up
/// once. "Nothing found" is kept too, but asked again after a week, in case someone has added the words since.
/// The deciding (which answer is really this song, reading the times) is `LyricsLogic` in ConsigliereCore.
@MainActor
final class LyricsFinder: ObservableObject {
    static let shared = LyricsFinder()

    enum State: Equatable {
        case looking
        case found(Lyrics)
        /// The internet or LRCLIB did not answer. Not saved, so the next look tries again.
        case unreachable
    }

    /// What is known for each song (by its Spotify address) this session.
    @Published private(set) var states: [String: State] = [:]

    private var asking = Set<String>()
    private static let retryNothingAfter: TimeInterval = 7 * 24 * 3600

    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral   // no cookies, no cache on disk
        config.timeoutIntervalForRequest = 8
        // LRCLIB asks apps to say who they are. Only the app's name; nothing about the person.
        config.httpAdditionalHeaders = ["User-Agent": "Consigliere (a macOS notch app)"]
        return URLSession(configuration: config)
    }()

    func state(for uri: String) -> State? { states[uri] }

    /// Make sure the words for this song are known or on their way. Cheap to call again and again.
    func find(_ song: SpotifyLocal.NowPlaying, force: Bool = false) {
        let uri = song.uri
        // Adverts have no lyrics, and an empty address is nothing playing.
        guard !uri.isEmpty, !uri.hasPrefix("spotify:ad:"), !song.title.isEmpty else { return }
        if asking.contains(uri) { return }
        if !force, let known = states[uri], known != .unreachable { return }
        if !force, let saved = Self.load(uri) {
            states[uri] = .found(saved)
            return
        }
        asking.insert(uri)
        states[uri] = .looking
        Task {
            let result = await ask(song)
            asking.remove(uri)
            if let lyrics = result {
                states[uri] = .found(lyrics)
                Self.save(lyrics, for: uri)
            } else {
                states[uri] = .unreachable
            }
        }
    }

    // MARK: Asking LRCLIB

    /// First the exact lookup (title, artist, album, length); if that finds nothing usable, a looser search on
    /// the title without "- Remastered" and the like. nil only when LRCLIB could not be reached.
    private func ask(_ song: SpotifyLocal.NowPlaying) async -> Lyrics? {
        let durationMs = song.durationMs
        var reached = false
        if durationMs > 0 {
            let query = [("track_name", song.title), ("artist_name", song.artist), ("album_name", song.album),
                         ("duration", String(Int((Double(durationMs) / 1000).rounded())))]
            switch await get("get", query) {
            case .answer(let data):
                reached = true
                let record = try? JSONDecoder().decode(LyricsRecord.self, from: data)
                let lyrics = LyricsLogic.pick([record], durationMs: durationMs)
                if lyrics != .none { return lyrics }
            case .notFound: reached = true
            case .failed: break
            }
        }
        switch await get("search", [("track_name", LyricsLogic.cleanTitle(song.title)), ("artist_name", song.artist)]) {
        case .answer(let data):
            let records = (try? JSONDecoder().decode([LyricsRecord?].self, from: data)) ?? []
            let lyrics = LyricsLogic.pick(records, durationMs: durationMs)
            SpotifyLog.write("lyrics: \(Self.describe(lyrics))")
            return lyrics
        case .notFound:
            return Lyrics.none
        case .failed:
            SpotifyLog.write("lyrics: LRCLIB could not be reached")
            return reached ? Lyrics.none : nil
        }
    }

    private enum Reply { case answer(Data), notFound, failed }

    private func get(_ endpoint: String, _ query: [(String, String)]) async -> Reply {
        var parts = URLComponents(string: "https://lrclib.net/api/\(endpoint)")!
        parts.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) }
        // URLComponents leaves "+" as it is, and servers read it as a space: "AC+DC" must stay a plus.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = parts.url, let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse else { return .failed }
        if http.statusCode == 404 { return .notFound }
        return http.statusCode == 200 ? .answer(data) : .failed
    }

    private static func describe(_ lyrics: Lyrics) -> String {
        switch lyrics {
        case .synced(let lines): return "found, timed (\(lines.count) lines)"
        case .plain: return "found, not timed"
        case .instrumental: return "instrumental"
        case .none: return "none for this song"
        }
    }

    // MARK: The copy on disk

    private struct Saved: Codable {
        let saved: Date
        let lyrics: Lyrics
    }

    private static var folder: URL { ConsiglierePaths.configDirectory.appendingPathComponent("lyrics", isDirectory: true) }

    /// One file per song. The name is a fingerprint of the Spotify address, so odd characters in local files'
    /// addresses never matter.
    private static func file(for uri: String) -> URL {
        let digest = SHA256.hash(data: Data(uri.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        return folder.appendingPathComponent("\(digest).json")
    }

    private static func load(_ uri: String) -> Lyrics? {
        guard let data = try? Data(contentsOf: file(for: uri)),
              let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return nil }
        if saved.lyrics == .none && Date().timeIntervalSince(saved.saved) > retryNothingAfter { return nil }
        return saved.lyrics
    }

    private static func save(_ lyrics: Lyrics, for uri: String) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(Saved(saved: Date(), lyrics: lyrics)) else { return }
        try? data.write(to: file(for: uri), options: .atomic)
    }
}
