import Foundation

// Turning what was typed or said after "play" into the right thing to play.
// Port of reference-js/music.js: it must reproduce fixtures/music.json exactly.
//
// Why (6 December 2026): "play slipknot on spotify" searched Spotify for the words "slipknot on spotify",
// found an unrelated artist and played them. So: take the "how" words off, look in his own library first,
// and only play a search result whose name actually matches.

/// One thing that can be played: a playlist, artist, album or song. `artist` is only for songs.
public struct MusicItem: Codable, Equatable, Sendable, Hashable {
    public enum Kind: String, Codable, Sendable {
        case playlist, artist, album, track
    }

    public var name: String
    public var kind: Kind
    public var uri: String
    public var artist: String?

    public init(name: String, kind: Kind, uri: String, artist: String? = nil) {
        self.name = name
        self.kind = kind
        self.uri = uri
        self.artist = artist
    }
}

/// Spotify's search answer, best first in each list.
public struct MusicSearchResults: Codable, Equatable, Sendable {
    public var artists: [MusicItem]
    public var tracks: [MusicItem]
    public var albums: [MusicItem]
    public var playlists: [MusicItem]

    public init(artists: [MusicItem] = [], tracks: [MusicItem] = [], albums: [MusicItem] = [], playlists: [MusicItem] = []) {
        self.artists = artists
        self.tracks = tracks
        self.albums = albums
        self.playlists = playlists
    }

    private enum CodingKeys: String, CodingKey { case artists, tracks, albums, playlists }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        artists = try c.decodeIfPresent([MusicItem].self, forKey: .artists) ?? []
        tracks = try c.decodeIfPresent([MusicItem].self, forKey: .tracks) ?? []
        albums = try c.decodeIfPresent([MusicItem].self, forKey: .albums) ?? []
        playlists = try c.decodeIfPresent([MusicItem].self, forKey: .playlists) ?? []
    }
}

public enum MusicQuery {

    // Said at the end: "on spotify", "in spotify", "from spotify", "spotify", "please".
    private static let trailing = try! NSRegularExpression(
        pattern: "\\s+(?:(?:on|in|from|with|using|through|via)\\s+)?spotify\\s*$|\\s+please\\s*$", options: [.caseInsensitive])
    // Said at the start: "the song", "song", "songs by", "music by", "something by", "some".
    private static let leading = try! NSRegularExpression(
        pattern: "^\\s*(?:the\\s+song|song|the\\s+album|album|the\\s+playlist|playlist|songs?\\s+by|music\\s+by|something\\s+by|anything\\s+by|some)\\s+",
        options: [.caseInsensitive])
    private static let by = try! NSRegularExpression(pattern: "\\s+by\\s+", options: [.caseInsensitive])

    /// What is left once the "how" is taken off. Keeps his own capitals otherwise.
    public static func clean(_ text: String) -> String {
        var q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var before: String
        repeat {
            before = q
            q = replace(trailing, in: q, with: "")
            q = replace(leading, in: q, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        } while q != before
        // "duality by slipknot" searches better as "duality slipknot". Only the first "by", as in the reference.
        if let match = by.firstMatch(in: q, range: NSRange(q.startIndex..., in: q)), let range = Range(match.range, in: q) {
            q.replaceSubrange(range, with: " ")
        }
        return q.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func replace(_ regex: NSRegularExpression, in text: String, with template: String) -> String {
        return regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
    }

    // MARK: - His own library

    /// When names tie, a playlist of his is the likeliest meaning, then an artist, an album, a song.
    private static func rank(_ item: MusicItem) -> Int {
        switch item.kind {
        case .playlist: return 0
        case .artist: return 1
        case .album: return 2
        case .track: return 3
        }
    }

    /// The best match in his library: an exact name first; then, for queries of 4 letters or more, the shortest
    /// name holding every word of the query as whole words.
    public static func pickFromLibrary(_ query: String, _ items: [MusicItem]) -> MusicItem? {
        let want = TextTools.normalize(query)
        guard !want.isEmpty else { return nil }
        let list = items.filter { !$0.name.isEmpty }

        // A stable sort keeps the library's own order among equals, as JavaScript's sort does.
        let exact = list.filter { TextTools.normalize($0.name) == want }
        if !exact.isEmpty {
            return stableSorted(exact) { rank($0) < rank($1) }.first
        }

        guard want.count >= 4 else { return nil }
        let qWords = TextTools.words(query)
        let covering = list.filter { item in
            let have = TextTools.words(item.name)
            return qWords.allSatisfy { have.contains($0) }
        }
        return stableSorted(covering) { a, b in
            let la = TextTools.normalize(a.name).count, lb = TextTools.normalize(b.name).count
            return la != lb ? la < lb : rank(a) < rank(b)
        }.first
    }

    // MARK: - Spotify's search

    /// Too common to count as "sharing a word": "on" must not tie "slipknot on" to "B's On The Table".
    private static let small: Set<String> = ["the", "and", "for", "you", "feat", "with", "from", "this", "that", "live", "remix", "version"]
    private static func isSmall(_ w: String) -> Bool { w.count < 3 || small.contains(w) }

    /// Which search result to play, or nil when none really matches (playing something unrelated is worse).
    public static func pickSearchResult(_ query: String, _ results: MusicSearchResults) -> MusicItem? {
        let want = TextTools.normalize(query)
        let qWords = TextTools.words(query)
        guard !want.isEmpty else { return nil }

        if let artist = results.artists.first(where: { TextTools.normalize($0.name) == want }) { return artist }

        if qWords.count > 1, let both = results.tracks.first(where: { t in
            let have = TextTools.words(t.name + " " + (t.artist ?? ""))
            return qWords.allSatisfy { have.contains($0) }
        }) { return both }

        if let song = results.tracks.first(where: { TextTools.normalize($0.name) == want }) { return song }

        if let named = (results.albums + results.playlists).first(where: { TextTools.normalize($0.name) == want }) { return named }

        if let first = results.tracks.first {
            let have = TextTools.words(first.name + " " + (first.artist ?? ""))
            if qWords.contains(where: { !isSmall($0) && have.contains($0) }) { return first }
        }
        return nil
    }

    private static func stableSorted(_ items: [MusicItem], by less: (MusicItem, MusicItem) -> Bool) -> [MusicItem] {
        return items.enumerated().sorted { a, b in
            if less(a.element, b.element) { return true }
            if less(b.element, a.element) { return false }
            return a.offset < b.offset
        }.map { $0.element }
    }
}
