import ConsigliereCore
import Foundation

/// Spotify's Web API, as Adi: his library, search, and "play this on the Mac".
///
/// Only what the iPod needs. Every request carries the access token from `SpotifyAuth`; a 401 (token went stale)
/// gets one fresh token and one retry, a 429 (too many requests) waits as long as Spotify asks, once.
/// The answers are turned into `LibraryItem`s at once, so nothing outside this file knows Spotify's JSON.
@MainActor
enum SpotifyWeb {

    struct Problem: Error, CustomStringConvertible {
        let status: Int
        let body: String
        var description: String { "HTTP \(status): \(body)" }
    }

    // MARK: Requests

    private static func request(_ method: String, _ path: String, query: [String: String] = [:], body: Any? = nil,
                                retried: Bool = false) async throws -> Data {
        guard let token = await SpotifyAuth.shared.token() else { throw Problem(status: 401, body: "not logged in") }
        var parts = URLComponents(string: path.hasPrefix("http") ? path : "https://api.spotify.com/v1" + path)!
        if !query.isEmpty { parts.queryItems = (parts.queryItems ?? []) + query.map { URLQueryItem(name: $0.key, value: $0.value) } }
        var request = URLRequest(url: parts.url!)
        request.httpMethod = method
        request.timeoutInterval = 10
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body = body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let http = response as? HTTPURLResponse
        let status = http?.statusCode ?? 0
        if status == 401 && !retried {
            SpotifyAuth.shared.invalidate()
            return try await self.request(method, path, query: query, body: body, retried: true)
        }
        if status == 429 && !retried {
            let wait = Double(http?.value(forHTTPHeaderField: "Retry-After") ?? "1") ?? 1
            try await Task.sleep(nanoseconds: UInt64(min(wait, 5) * 1_000_000_000))
            return try await self.request(method, path, query: query, body: body, retried: true)
        }
        guard (200..<300).contains(status) else { throw Problem(status: status, body: String(decoding: data.prefix(300), as: UTF8.self)) }
        return data
    }

    private static func get<T: Decodable>(_ type: T.Type, _ path: String, query: [String: String] = [:]) async throws -> T {
        return try JSONDecoder().decode(T.self, from: try await request("GET", path, query: query))
    }

    // MARK: Spotify's shapes (only the fields used)

    private struct Image: Decodable { let url: String; let width: Int? }
    private struct ArtistRef: Decodable { let name: String; let uri: String?; let id: String? }
    private struct Album: Decodable { let id: String?; let name: String; let uri: String; let images: [Image]?; let artists: [ArtistRef]? }
    private struct Track: Decodable {
        let name: String
        let uri: String
        let duration_ms: Int?
        let artists: [ArtistRef]?
        let album: Album?
        let is_local: Bool?
    }
    private struct Artist: Decodable { let id: String; let name: String; let uri: String; let images: [Image]? }
    private struct Owner: Decodable { let display_name: String? }
    private struct Playlist: Decodable { let id: String; let name: String; let uri: String; let images: [Image]?; let owner: Owner? }
    private struct Page<T: Decodable>: Decodable { let items: [T?]; let next: String? }
    private struct Context: Decodable { let type: String?; let uri: String? }
    private struct Played: Decodable { let track: Track?; let context: Context? }
    private struct Saved: Decodable { let track: Track? }
    /// A playlist row. Spotify has been renaming "track" to "item" here, so either is accepted.
    private struct PlaylistRow: Decodable { let track: Track?; let item: Track? }
    private struct Followed: Decodable { let artists: Page<Artist> }
    private struct Me: Decodable { let display_name: String?; let id: String }
    private struct SearchAnswer: Decodable { let artists: Page<Artist>?; let tracks: Page<Track>?; let albums: Page<Album>?; let playlists: Page<Playlist>? }
    private struct Devices: Decodable { struct Device: Decodable { let id: String?; let is_active: Bool; let name: String; let type: String }; let devices: [Device] }

    /// The smallest picture at least 300 pixels wide (sharp on the iPod, quick to load), else the biggest.
    private static func picture(_ images: [Image]?) -> String? {
        let list = (images ?? []).sorted { ($0.width ?? 0) < ($1.width ?? 0) }
        return (list.first { ($0.width ?? 0) >= 300 } ?? list.last)?.url
    }

    private static func item(_ t: Track, context: String? = nil) -> LibraryItem? {
        guard t.is_local != true else { return nil }
        let artist = t.artists?.map(\.name).joined(separator: ", ")
        return LibraryItem(item: MusicItem(name: t.name, kind: .track, uri: t.uri, artist: artist),
                           detail: artist, image: picture(t.album?.images), context: context ?? t.album?.uri,
                           album: t.album?.name, durationMs: t.duration_ms)
    }

    private static func item(_ a: Artist) -> LibraryItem {
        return LibraryItem(item: MusicItem(name: a.name, kind: .artist, uri: a.uri), detail: nil, image: picture(a.images), context: a.uri)
    }

    private static func item(_ p: Playlist) -> LibraryItem {
        return LibraryItem(item: MusicItem(name: p.name, kind: .playlist, uri: p.uri), detail: p.owner?.display_name,
                           image: picture(p.images), context: p.uri)
    }

    private static func item(_ a: Album) -> LibraryItem {
        let artist = a.artists?.map(\.name).joined(separator: ", ")
        return LibraryItem(item: MusicItem(name: a.name, kind: .album, uri: a.uri, artist: artist), detail: artist,
                           image: picture(a.images), context: a.uri)
    }

    private static func id(_ uri: String) -> String { String(uri.split(separator: ":").last ?? "") }

    /// Follows "next" links up to `pages` pages, so a long list arrives whole without asking forever.
    private static func pages<T: Decodable>(_ type: T.Type, _ path: String, query: [String: String], pages: Int) async throws -> [T] {
        var out: [T] = []
        var page: Page<T>
        do {
            page = try await get(Page<T>.self, path, query: query)
        } catch where "\(error)".contains("Invalid limit") && query["limit"] != "10" {
            // Spotify lowered the most an app may ask for at once in 2026 (an artist's albums now stop at 10), and says
            // only "Invalid limit". Ask again in tens, with more pages, rather than failing the whole list.
            var smaller = query
            smaller["limit"] = "10"
            let more = pages * max(1, (Int(query["limit"] ?? "10") ?? 10) / 10)
            return try await self.pages(type, path, query: smaller, pages: more)
        }
        out += page.items.compactMap { $0 }
        var count = 1
        while let next = page.next, count < pages {
            page = try await get(Page<T>.self, next)
            out += page.items.compactMap { $0 }
            count += 1
        }
        return out
    }

    // MARK: His library

    /// His name to show, and his Spotify user id: the id names his Liked Songs to the app
    /// ("spotify:user:<id>:collection"), which is how a liked song plays on into his other likes.
    static func me() async throws -> (name: String, id: String) {
        let me = try await get(Me.self, "/me")
        return (me.display_name ?? me.id, me.id)
    }

    /// The last 50 things played, newest first, each song once. A song keeps the playlist or album it was
    /// played from, so pressing it carries on from there.
    static func recentlyPlayed() async throws -> [LibraryItem] {
        let page = try await get(Page<Played>.self, "/me/player/recently-played", query: ["limit": "50"])
        var seen = Set<String>()
        return page.items.compactMap { played in
            guard let played = played, let track = played.track, seen.insert(track.uri).inserted else { return nil }
            return item(track, context: played.context?.uri)
        }
    }

    static func playlists() async throws -> [LibraryItem] {
        return try await pages(Playlist.self, "/me/playlists", query: ["limit": "50"], pages: 6).map(item)
    }

    static func likedSongs() async throws -> [LibraryItem] {
        return try await pages(Saved.self, "/me/tracks", query: ["limit": "50"], pages: 10).compactMap { $0.track.flatMap { item($0) } }
    }

    /// Artists he follows and the ones he plays most, together, A to Z.
    static func artists() async throws -> [LibraryItem] {
        async let followed = get(Followed.self, "/me/following", query: ["type": "artist", "limit": "50"])
        async let top = get(Page<Artist>.self, "/me/top/artists", query: ["limit": "50", "time_range": "medium_term"])
        var byURI: [String: LibraryItem] = [:]
        for artist in ((try? await followed)?.artists.items ?? []) + ((try? await top)?.items ?? []) {
            if let artist = artist { byURI[artist.uri] = item(artist) }
        }
        return byURI.values.sorted { $0.item.name.localizedCaseInsensitiveCompare($1.item.name) == .orderedAscending }
    }

    // MARK: Inside one thing

    static func tracks(ofPlaylist uri: String) async throws -> [LibraryItem] {
        // Spotify renamed this list from /tracks to /items in 2026 and limits the old name for new apps;
        // the new one is asked first, the old one only if it is refused.
        let rows: [PlaylistRow]
        do {
            rows = try await pages(PlaylistRow.self, "/playlists/\(id(uri))/items", query: ["limit": "100"], pages: 5)
        } catch {
            SpotifyLog.write("playlist items refused (\(error)); trying /tracks")
            rows = try await pages(PlaylistRow.self, "/playlists/\(id(uri))/tracks", query: ["limit": "100"], pages: 5)
        }
        return rows.compactMap { row in (row.track ?? row.item).flatMap { item($0, context: uri) } }
    }

    static func tracks(ofAlbum album: LibraryItem) async throws -> [LibraryItem] {
        let list = try await pages(Track.self, "/albums/\(id(album.item.uri))/tracks", query: ["limit": "50"], pages: 2)
        // Songs listed inside an album do not repeat the album, so its cover and name are added here.
        return list.compactMap { t in
            item(t, context: album.item.uri).map { var copy = $0; copy.image = album.image; copy.album = album.item.name; return copy }
        }
    }

    /// An artist's albums and singles, newest first.
    static func albums(ofArtist uri: String) async throws -> [LibraryItem] {
        let list = try await pages(Album.self, "/artists/\(id(uri))/albums", query: ["include_groups": "album,single", "limit": "10"], pages: 5)
        return list.map(item)
    }

    // MARK: Search

    static func search(_ query: String) async throws -> (MusicSearchResults, [String: LibraryItem]) {
        let answer = try await get(SearchAnswer.self, "/search", query: ["q": query, "type": "artist,track,album,playlist", "limit": "5"])
        var all: [String: LibraryItem] = [:]
        let artists = (answer.artists?.items ?? []).compactMap { $0 }.map(item)
        let tracks = (answer.tracks?.items ?? []).compactMap { $0 }.compactMap { item($0) }
        let albums = (answer.albums?.items ?? []).compactMap { $0 }.map(item)
        let playlists = (answer.playlists?.items ?? []).compactMap { $0 }.map(item)
        for entry in artists + tracks + albums + playlists { all[entry.item.uri] = entry }
        let results = MusicSearchResults(artists: artists.map(\.item), tracks: tracks.map(\.item),
                                         albums: albums.map(\.item), playlists: playlists.map(\.item))
        return (results, all)
    }

    // MARK: Playing (Premium)

    private static var deviceID: String?

    /// Spotify's id for the Spotify app on this Mac: the active one if it is a computer, else any computer.
    private static func thisMac(refresh: Bool) async -> String? {
        if let id = deviceID, !refresh { return id }
        guard let list = try? await get(Devices.self, "/me/player/devices").devices else { return nil }
        let computers = list.filter { $0.type.lowercased() == "computer" }
        let host = Host.current().localizedName ?? ""
        deviceID = (computers.first { $0.is_active } ?? computers.first { $0.name == host } ?? computers.first)?.id
        return deviceID
    }

    /// Plays a whole playlist, album or artist (`context`), from `startAt` if given; or a list of songs (`uris`)
    /// from position `index`, which is how Liked Songs play in order. Throws when Spotify will not.
    static func play(context: String? = nil, startAt: String? = nil, uris: [String]? = nil, index: Int = 0) async throws {
        var body: [String: Any] = [:]
        if let context = context {
            body["context_uri"] = context
            if let start = startAt, !context.contains(":artist:") { body["offset"] = ["uri": start] }
        } else if let uris = uris {
            body["uris"] = Array(uris.prefix(500))
            body["offset"] = ["position": index]
        }
        func attempt(_ device: String?) async throws {
            _ = try await request("PUT", "/me/player/play", query: device.map { ["device_id": $0] } ?? [:], body: body)
        }
        do {
            try await attempt(await thisMac(refresh: false))
        } catch let problem as Problem where problem.status == 404 {
            // The saved device went away (Spotify restarted): ask again which one this Mac is.
            try await attempt(await thisMac(refresh: true))
        }
    }

    /// Adds a song to Liked Songs, or takes it out.
    static func like(_ uri: String, _ on: Bool = true) async throws {
        _ = try await request(on ? "PUT" : "DELETE", "/me/tracks", query: ["ids": id(uri)])
    }
}

/// One thing in the iPod: what it is (a playlist, artist, album or song), and what the screens show about it.
struct LibraryItem: Codable, Equatable, Hashable {
    var item: MusicItem
    /// The grey words on the right of a row: the artist of a song, the owner of a playlist.
    var detail: String?
    /// The cover picture's address.
    var image: String?
    /// What a song plays inside, so the music carries on after it: its playlist or album.
    var context: String?
    var album: String?
    var durationMs: Int?
}
