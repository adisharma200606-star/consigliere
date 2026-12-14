import ConsigliereCore
import Foundation

/// His Spotify library, kept on this Mac so the iPod opens instantly: recently played, playlists, liked songs,
/// artists. Saved in ~/.consigliere/spotify-library.json (names and addresses only, never a token) and refreshed
/// in the background: at launch, when the iPod opens if it is more than two minutes old, and every 15 minutes.
/// What is inside a playlist or album is fetched when it is opened and kept in memory.
@MainActor
final class SpotifyLibrary: ObservableObject {
    static let shared = SpotifyLibrary()

    struct Saved: Codable {
        var name = ""
        /// His Spotify user id (not shown; it names his Liked Songs to the app). Empty in files saved before 9 Dec.
        var userID: String? = nil
        var recent: [LibraryItem] = []
        var playlists: [LibraryItem] = []
        var liked: [LibraryItem] = []
        var artists: [LibraryItem] = []
        var refreshedAt = Date.distantPast
    }

    @Published private(set) var saved = Saved()
    @Published private(set) var refreshing = false
    /// Why the last refresh failed, in a few words for the iPod's screen. Nil when it worked.
    @Published private(set) var problem: String?

    private var inside: [String: [LibraryItem]] = [:]
    private var timer: Timer?

    private static var file: URL { ConsiglierePaths.configDirectory.appendingPathComponent("spotify-library.json") }

    init() {
        if let data = try? Data(contentsOf: SpotifyLibrary.file), let loaded = try? JSONDecoder().decode(Saved.self, from: data) {
            saved = loaded
        }
    }

    func start() {
        prefetchCovers()
        refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 15 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        // A minute either way does not matter here, and letting macOS pick the moment lets it fold this wake-up
        // into one it was doing anyway.
        timer?.tolerance = 60
    }

    func refreshIfStale() {
        if Date().timeIntervalSince(saved.refreshedAt) > 120 { refresh() }
    }

    func refresh() {
        guard SpotifyAuth.shared.isLoggedIn, !refreshing else { return }
        refreshing = true
        Task {
            defer { refreshing = false }
            do {
                // All four at once: the slowest decides how long it takes, not the sum.
                async let me = SpotifyWeb.me()
                async let recent = SpotifyWeb.recentlyPlayed()
                async let playlists = SpotifyWeb.playlists()
                async let liked = SpotifyWeb.likedSongs()
                async let artists = SpotifyWeb.artists()
                var next = Saved()
                let who = try await me
                next.name = who.name
                next.userID = who.id
                next.recent = try await recent
                next.playlists = try await playlists
                next.liked = try await liked
                next.artists = try await artists
                next.refreshedAt = Date()
                saved = next
                problem = nil
                prefetchCovers()
                inside.removeAll()
                if let data = try? JSONEncoder().encode(next) { try? data.write(to: SpotifyLibrary.file, options: .atomic) }
            } catch {
                NSLog("Consigliere: Spotify library refresh failed: \(error)")
                problem = (error as? SpotifyWeb.Problem)?.status == 401 ? "log in again in Settings" : "couldn't reach Spotify"
            }
        }
    }

    /// Fetches the covers at the top of each list in the background, so the player shows them the moment it
    /// opens instead of filling them in one by one. A few dozen small pictures, kept in memory only.
    private func prefetchCovers() {
        let addresses = Set((saved.recent.prefix(30) + saved.playlists.prefix(40) + saved.liked.prefix(30) + saved.artists.prefix(30)).compactMap(\.image))
        Task {
            for address in addresses { _ = await SpotifyLocal.shared.image(for: address) }
        }
    }

    func forget() {
        saved = Saved()
        inside.removeAll()
        try? FileManager.default.removeItem(at: SpotifyLibrary.file)
    }

    // MARK: Inside a playlist, album or artist

    func cached(_ key: String) -> [LibraryItem]? { inside[key] }

    /// The songs of a playlist or album, or the albums of an artist.
    func contents(of entry: LibraryItem) async -> [LibraryItem] {
        let key = entry.item.uri
        if let known = inside[key] { return known }
        do {
            let list: [LibraryItem]
            switch entry.item.kind {
            case .playlist: list = try await SpotifyWeb.tracks(ofPlaylist: key)
            case .album: list = try await SpotifyWeb.tracks(ofAlbum: entry)
            case .artist: list = try await SpotifyWeb.albums(ofArtist: key)
            case .track: list = []
            }
            inside[key] = list
            return list
        } catch {
            SpotifyLog.write("could not read inside \(entry.item.kind) \"\(entry.item.name)\": \(error)")
            // Not remembered, so opening it again tries again.
            return []
        }
    }

    // MARK: For "play …" in the box

    /// Everything his own library knows by name, for `MusicQuery.pickFromLibrary`.
    var everything: [LibraryItem] {
        var albums: [String: LibraryItem] = [:]
        for song in saved.liked + saved.recent {
            if let uri = song.context, uri.contains(":album:"), let name = song.album {
                albums[uri] = LibraryItem(item: MusicItem(name: name, kind: .album, uri: uri, artist: song.detail), detail: song.detail,
                                          image: song.image, context: uri)
            }
        }
        return saved.playlists + saved.artists + Array(albums.values) + saved.liked + saved.recent
    }
}

/// The one place that decides *how* to play something, so the notch player and "play …" in the box behave the same.
///
/// Everything goes straight to the Spotify app first: a song inside its playlist, album or Liked Songs, or a
/// whole playlist, album or artist. Measured on Adi's Mac on 9 December 2026, each took about 0.3 seconds and
/// needed no internet. The Web API (Premium) is only the fallback, for when the app refuses.
@MainActor
enum SpotifyPlayer {

    /// His Liked Songs as the app names them, once his user id is known (after the first library refresh).
    static var likedContext: String? {
        SpotifyLibrary.shared.saved.userID.map { "spotify:user:\($0):collection" }
    }

    /// `list` is the list the song was chosen from, used for Liked Songs. False when nothing would play.
    @discardableResult
    static func play(_ entry: LibraryItem, from list: [LibraryItem] = [], likedSongs: Bool = false) async -> Bool {
        let started = Date()
        let local = SpotifyLocal.shared
        guard await local.ensureRunning() else {
            SpotifyLog.write("play \(entry.item.name): Spotify would not start")
            return false
        }
        defer { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { local.refresh() } }
        let ok = await attempt(entry, from: list, likedSongs: likedSongs)
        SpotifyLog.write("play \(entry.item.kind) \"\(entry.item.name)\": \(ok ? "playing" : "failed") in \(String(format: "%.2f", Date().timeIntervalSince(started))) s")
        return ok
    }

    private static func attempt(_ entry: LibraryItem, from list: [LibraryItem], likedSongs: Bool) async -> Bool {
        let local = SpotifyLocal.shared
        if entry.item.kind == .track {
            if likedSongs {
                if let liked = likedContext, await local.play(track: entry.item.uri, in: liked) { return true }
                if let index = list.firstIndex(of: entry),
                   (try? await SpotifyWeb.play(uris: list.map(\.item.uri), index: index)) != nil { return true }
                return await local.play(track: entry.item.uri, in: nil)
            }
            if await local.play(track: entry.item.uri, in: entry.context) { return true }
            if (try? await SpotifyWeb.play(context: entry.context, startAt: entry.item.uri)) != nil { return true }
            return (try? await SpotifyWeb.play(uris: [entry.item.uri])) != nil
        }
        // A whole playlist, album or artist: the app plays it from the top when given its address.
        if await local.play(track: entry.item.uri, in: nil) { return true }
        return (try? await SpotifyWeb.play(context: entry.item.uri)) != nil
    }

    /// A whole list, shuffled: shuffle on, then play from a random song.
    static func shuffle(_ list: [LibraryItem], context: LibraryItem?, likedSongs: Bool = false) async -> Bool {
        guard let pick = list.filter({ $0.item.kind == .track }).randomElement() else { return false }
        let local = SpotifyLocal.shared
        guard await local.ensureRunning() else { return false }
        if !local.now.shuffling { local.toggleShuffle() }
        var song = pick
        if let context = context { song.context = context.item.uri }
        return await play(song, from: list, likedSongs: likedSongs)
    }
}
