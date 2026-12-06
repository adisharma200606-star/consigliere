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
        refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 15 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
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
                async let name = SpotifyWeb.myName()
                async let recent = SpotifyWeb.recentlyPlayed()
                async let playlists = SpotifyWeb.playlists()
                async let liked = SpotifyWeb.likedSongs()
                async let artists = SpotifyWeb.artists()
                var next = Saved()
                next.name = try await name
                next.recent = try await recent
                next.playlists = try await playlists
                next.liked = try await liked
                next.artists = try await artists
                next.refreshedAt = Date()
                saved = next
                problem = nil
                inside.removeAll()
                if let data = try? JSONEncoder().encode(next) { try? data.write(to: SpotifyLibrary.file, options: .atomic) }
            } catch {
                NSLog("Consigliere: Spotify library refresh failed: \(error)")
                problem = (error as? SpotifyWeb.Problem)?.status == 401 ? "log in again in Settings" : "couldn't reach Spotify"
            }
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
        let list: [LibraryItem]
        switch entry.item.kind {
        case .playlist: list = (try? await SpotifyWeb.tracks(ofPlaylist: key)) ?? []
        case .album: list = (try? await SpotifyWeb.tracks(ofAlbum: entry)) ?? []
        case .artist: list = (try? await SpotifyWeb.albums(ofArtist: key)) ?? []
        case .track: list = []
        }
        inside[key] = list
        return list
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

/// The one place that decides *how* to play something, so the iPod and "play …" in the box behave the same.
///
///   a song inside its playlist or album  → straight through the app (instant), the Web API if the app refuses
///   a whole playlist, album or artist    → the Web API (Premium), the app with its first song if that fails
///   a song from Liked Songs              → the Web API with the whole list, so the next songs are his likes too
@MainActor
enum SpotifyPlayer {

    /// `list` is the list the song was chosen from, used for Liked Songs. False when nothing would play.
    @discardableResult
    static func play(_ entry: LibraryItem, from list: [LibraryItem] = [], likedSongs: Bool = false) async -> Bool {
        let local = SpotifyLocal.shared
        guard await local.ensureRunning() else { return false }
        defer { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { local.refresh() } }

        if entry.item.kind == .track {
            if likedSongs, let index = list.firstIndex(of: entry) {
                if (try? await SpotifyWeb.play(uris: list.map(\.item.uri), index: index)) != nil { return true }
                return local.play(track: entry.item.uri, in: nil)
            }
            if local.play(track: entry.item.uri, in: entry.context) { return true }
            if (try? await SpotifyWeb.play(context: entry.context, startAt: entry.item.uri)) != nil { return true }
            return (try? await SpotifyWeb.play(uris: [entry.item.uri])) != nil
        }

        if (try? await SpotifyWeb.play(context: entry.item.uri)) != nil { return true }
        // No Web API (not logged in, or Spotify refused): start the thing's first song inside it.
        if let first = await SpotifyLibrary.shared.contents(of: entry).first(where: { $0.item.kind == .track }) {
            return local.play(track: first.item.uri, in: entry.item.uri)
        }
        return local.play(track: entry.item.uri, in: nil)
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
