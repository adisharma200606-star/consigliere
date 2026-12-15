import AppKit
import Combine
import ConsigliereCore
import Foundation

/// What the music player in the notch shows and what each click does.
///
/// Two pages, one narrow panel under the notch (Adi, 9 December 2026: "one screen that shows just the current
/// playing, and then a menu wherein I can choose album, artist, etc."): `.now` is the cover, the song and the
/// buttons with a small menu under them; `.browse` is one list from that menu (Recent, Playlists, Liked, Albums,
/// Artists, or a search). It started the same day as design "A", cover on the left and library on the right.
///
/// It replaces the floating iPod of 6 December, which he found too big, hard to close and slow to answer.
/// The view (`MusicScreen`) only draws this; every click comes back here. Nothing here waits for the
/// internet to show something: the library comes from the copy kept on this Mac (`SpotifyLibrary`), and
/// playing goes straight to the Spotify app (`SpotifyPlayer`).
@MainActor
final class MusicDeck: ObservableObject {

    enum Tab: String, CaseIterable {
        case recent = "Recent", playlists = "Playlists", liked = "Liked", albums = "Albums", artists = "Artists", search = "Search"
        var symbol: String {
            switch self {
            case .recent: return "clock"
            case .playlists: return "music.note.list"
            case .liked: return "heart"
            case .albums: return "square.stack"
            case .artists: return "music.mic"
            case .search: return "magnifyingglass"
            }
        }
    }

    enum Page { case now, browse }
    /// Which page shows. Every opening starts on `.now`.
    @Published var page: Page = .now

    struct Row: Identifiable, Equatable {
        enum Shape: Equatable { case square, round, icon(String) }
        let id: String
        let title: String
        var detail: String? = nil
        var image: String? = nil
        var shape: Shape = .square
        /// True for a playlist, album or artist: clicking it goes inside instead of playing.
        var opens = false
        var isPlaying = false
        static func == (a: Row, b: Row) -> Bool {
            a.id == b.id && a.title == b.title && a.isPlaying == b.isPlaying && a.detail == b.detail && a.image == b.image
        }
    }

    @Published var tab: Tab = .recent { didSet { if tab != oldValue { path = []; query = ""; selection = 0 } } }
    /// Where he has gone inside: a playlist, an artist, then one of the artist's albums.
    @Published private(set) var path: [LibraryItem] = []
    @Published var query = "" { didSet { if query != oldValue { searchChanged() } } }
    @Published private(set) var found: [LibraryItem] = []
    @Published private(set) var searching = false
    /// The highlighted row, for the arrow keys and Return.
    @Published var selection = 0
    /// A few words shown for a moment ("Spotify would not play that").
    @Published private(set) var message: String?
    /// Songs he liked or unliked here, before the next library refresh knows.
    @Published private var likedChanges: [String: Bool] = [:]

    let library = SpotifyLibrary.shared
    let local = SpotifyLocal.shared
    let lyrics = LyricsFinder.shared

    /// `music.lyrics` from the config, set by the Brain. Off: no lyrics button, and LRCLIB is never asked.
    @Published var lyricsAllowed = true
    /// The words in place of the cover. Remembered between openings, so once he turns them on they stay on.
    @Published private(set) var lyricsOn = UserDefaults.standard.bool(forKey: "musicLyricsOn") {
        didSet { UserDefaults.standard.set(lyricsOn, forKey: "musicLyricsOn") }
    }
    /// What the player shows in the cover's place: the words, only when allowed, switched on, and a song is playing.
    var showsLyrics: Bool { lyricsAllowed && lyricsOn && !local.now.isEmpty }

    private var watching: [AnyCancellable] = []
    private var searchTask: Task<Void, Never>?
    private var messageTask: Task<Void, Never>?
    /// Playlists, albums and artists Spotify would not open just now (they say so instead of "Loading…").
    private var failed = Set<String>()
    /// The actions behind the rows currently shown, in the same order.
    private var actions: [() -> Void] = []

    init() {
        // Redraw whenever the library or the song changes.
        watching = [library.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() },
                    local.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }]
    }

    var now: SpotifyLocal.NowPlaying { local.now }
    var loggedIn: Bool { SpotifyAuth.shared.isLoggedIn }
    var insideName: String? { query.isEmpty ? path.last?.item.name : nil }
    var problem: String? { local.problem ?? library.problem.map { "Spotify: \($0)" } }

    // MARK: Opening

    /// Called each time the player opens: back to the top, fresh enough data, the keyboard in the search field.
    func opened() {
        page = .now
        path = []
        query = ""
        selection = 0
        library.refreshIfStale()
        local.refresh()
    }

    // MARK: The rows on the right

    var rows: [Row] {
        let built = build()
        actions = built.map(\.1)
        return built.map(\.0)
    }

    private func build() -> [(Row, () -> Void)] {
        let saved = library.saved
        let playingURI = local.now.uri
        func song(_ entry: LibraryItem, in list: [LibraryItem], liked: Bool = false) -> (Row, () -> Void) {
            let row = Row(id: "s" + entry.item.uri + (entry.context ?? ""), title: entry.item.name, detail: entry.detail,
                          image: entry.image, isPlaying: entry.item.uri == playingURI)
            return (row, { [weak self] in self?.play(entry, in: list, liked: liked) })
        }
        func folder(_ entry: LibraryItem, detail: String? = nil) -> (Row, () -> Void) {
            let row = Row(id: "f" + entry.item.uri, title: entry.item.name, detail: detail ?? entry.detail, image: entry.image,
                          shape: entry.item.kind == .artist ? .round : .square, opens: true)
            return (row, { [weak self] in self?.open(entry) })
        }
        func note(_ text: String) -> [(Row, () -> Void)] { [(Row(id: "note", title: text, shape: .icon("music.note")), {})] }

        if !loggedIn { return [(Row(id: "login", title: "Log in to Spotify", detail: "Once; opens your browser", shape: .icon("person.crop.circle")), { [weak self] in self?.logIn() })] }

        if !query.isEmpty {
            let list = found.map { entry -> (Row, () -> Void) in
                entry.item.kind == .track ? song(entry, in: []) : folder(entry, detail: kindName(entry))
            }
            return list.isEmpty ? note(searching ? "Looking…" : "Nothing called that") : list
        }

        if let inside = path.last {
            guard let contents = library.cached(inside.item.uri) else {
                return note(failed.contains(inside.item.uri) ? "Spotify wouldn't open this. Try again in a moment" : "Loading…")
            }
            if inside.item.kind == .artist {
                let playAll: (Row, () -> Void) = (Row(id: "play-artist", title: "Play \(inside.item.name)", shape: .icon("play.fill")), { [weak self] in self?.play(inside, in: [], liked: false) })
                return [playAll] + contents.map { folder($0, detail: "Album") }
            }
            if contents.isEmpty { return note("Spotify doesn't let apps read this one") }
            let shuffle: (Row, () -> Void) = (Row(id: "shuffle", title: "Shuffle", shape: .icon("shuffle")), { [weak self] in self?.shuffle(contents, context: inside, liked: false) })
            return [shuffle] + contents.map { song($0, in: contents) }
        }

        switch tab {
        case .recent:
            return saved.recent.isEmpty ? note(library.refreshing ? "Loading…" : "Nothing played yet") : saved.recent.map { song($0, in: saved.recent) }
        case .playlists:
            return saved.playlists.isEmpty ? note(library.refreshing ? "Loading…" : "No playlists") : saved.playlists.map { folder($0) }
        case .liked:
            guard !saved.liked.isEmpty else { return note(library.refreshing ? "Loading…" : "No liked songs") }
            let shuffle: (Row, () -> Void) = (Row(id: "shuffle", title: "Shuffle Liked Songs", shape: .icon("shuffle")), { [weak self] in self?.shuffle(saved.liked, context: nil, liked: true) })
            return [shuffle] + saved.liked.map { song($0, in: saved.liked, liked: true) }
        case .albums:
            // Albums he has songs from (his liked and recent songs), by name. Spotify's saved-albums list would need
            // another permission at login; these are the ones he actually plays.
            let albums = library.everything.filter { $0.item.kind == .album }.sorted { $0.item.name.lowercased() < $1.item.name.lowercased() }
            return albums.isEmpty ? note(library.refreshing ? "Loading…" : "No albums yet") : albums.map { folder($0) }
        case .artists:
            return saved.artists.isEmpty ? note(library.refreshing ? "Loading…" : "No artists") : saved.artists.map { folder($0, detail: "Artist") }
        case .search:
            return note("Type a song, album, artist or playlist")
        }
    }

    private func kindName(_ entry: LibraryItem) -> String {
        switch entry.item.kind {
        case .artist: return "Artist"
        case .album: return "Album" + (entry.detail.map { " · \($0)" } ?? "")
        case .playlist: return "Playlist" + (entry.detail.map { " · \($0)" } ?? "")
        case .track: return entry.detail ?? ""
        }
    }

    // MARK: Clicks and keys

    func choose(_ index: Int) {
        _ = rows
        guard actions.indices.contains(index) else { return }
        selection = index
        actions[index]()
    }

    func chooseSelected() { choose(selection) }

    func moveSelection(_ by: Int) {
        let count = rows.count
        guard count > 0 else { return }
        selection = max(0, min(count - 1, selection + by))
    }

    /// A tab pressed: its list from the top, even when it was already the tab (a way out of a playlist).
    func show(_ next: Tab) {
        page = .browse
        tab = next
        path = []
        query = ""
        selection = 0
    }

    /// Out of a playlist or artist; from the top of a list, back to what is playing.
    func back() {
        guard !path.isEmpty else { page = .now; query = ""; return }
        path.removeLast()
        selection = 0
    }

    private func open(_ entry: LibraryItem) {
        path.append(entry)
        query = ""
        selection = 0
        failed.remove(entry.item.uri)
        if library.cached(entry.item.uri) == nil {
            Task {
                _ = await library.contents(of: entry)
                if library.cached(entry.item.uri) == nil { failed.insert(entry.item.uri) }
                objectWillChange.send()
            }
        }
    }

    private func play(_ entry: LibraryItem, in list: [LibraryItem], liked: Bool) {
        Task {
            if !(await SpotifyPlayer.play(entry, from: list, likedSongs: liked)) { say(local.problem ?? "Spotify would not play that") }
        }
    }

    private func shuffle(_ list: [LibraryItem], context: LibraryItem?, liked: Bool) {
        Task {
            if !(await SpotifyPlayer.shuffle(list, context: context, likedSongs: liked)) { say("Spotify would not play that") }
        }
    }

    // MARK: The buttons on the left

    func playPause() {
        if local.now.isEmpty, let first = library.saved.recent.first {
            play(first, in: library.saved.recent, liked: false)
        } else {
            Task { if await local.ensureRunning() { local.playPause() } }
        }
    }
    func next() { local.next() }
    func previous() { local.previous() }
    func seek(toFraction fraction: Double) {
        let duration = Double(local.now.durationMs) / 1000
        guard duration > 0 else { return }
        local.seek(to: max(0, min(duration - 1, fraction * duration)))
    }
    /// Clicking a line of the lyrics jumps there.
    func seek(toSeconds seconds: Double) {
        local.seek(to: max(0, seconds))
    }
    /// The lyrics button, or L on the player's first page.
    func toggleLyrics() {
        guard lyricsAllowed else { return }
        lyricsOn.toggle()
    }
    func nudgeVolume(_ by: Int) { local.setVolume(local.now.volume + by) }

    var nowIsLiked: Bool {
        let uri = local.now.uri
        if let changed = likedChanges[uri] { return changed }
        return library.saved.liked.contains { $0.item.uri == uri }
    }

    func toggleLike() {
        let uri = local.now.uri
        guard !uri.isEmpty else { return }
        let on = !nowIsLiked
        likedChanges[uri] = on
        Task {
            do { try await SpotifyWeb.like(uri, on) } catch {
                likedChanges[uri] = !on
                say("Spotify would not change your likes")
            }
        }
    }

    // MARK: Search

    /// Your own library answers at once; Spotify's search fills in underneath a moment later.
    private func searchChanged() {
        selection = 0
        searchTask?.cancel()
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { found = []; searching = false; return }
        let lower = text.lowercased()
        var seen = Set<String>()
        let mine = library.everything.filter { entry in
            guard entry.item.name.lowercased().contains(lower) || (entry.detail?.lowercased().contains(lower) ?? false) else { return false }
            return seen.insert(entry.item.uri).inserted
        }
        // Artists and playlists first: "slipknot" should find the band before one of its songs.
        let order: [MusicItem.Kind: Int] = [.artist: 0, .playlist: 1, .album: 2, .track: 3]
        found = Array(mine.sorted { (order[$0.item.kind] ?? 9) < (order[$1.item.kind] ?? 9) }.prefix(8))
        searching = true
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            let answer = try? await SpotifyWeb.search(text)
            guard !Task.isCancelled, query.trimmingCharacters(in: .whitespaces) == text else { return }
            searching = false
            guard let (results, byURI) = answer else { return }
            let theirs = (results.artists + results.playlists + results.albums + results.tracks).compactMap { byURI[$0.uri] }
            found += theirs.filter { seen.insert($0.item.uri).inserted }
        }
    }

    // MARK: Logging in, messages

    private func logIn() {
        // Not set up yet: Settings explains it step by step, instead of an error in the player.
        if SpotifyAuth.shared.clientID.isEmpty {
            say("Set up Spotify in Settings → Music", for: 6)
            NotificationCenter.default.post(name: SpotifyAuth.openSetup, object: nil)
            return
        }
        say("Finish logging in in your browser", for: 20)
        SpotifyAuth.shared.logIn { [weak self] problem in
            guard let self = self else { return }
            if let problem = problem { self.say(problem, for: 6) } else {
                self.say("Connected to Spotify")
                self.library.refresh()
            }
        }
    }

    private func say(_ text: String, for seconds: Double = 3) {
        message = text
        messageTask?.cancel()
        messageTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            if !Task.isCancelled { message = nil }
        }
    }
}
