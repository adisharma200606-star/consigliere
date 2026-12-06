import AppKit
import Combine
import ConsigliereCore
import Foundation

/// What the iPod is showing and what each control does. The view only draws this and reports the wheel,
/// the centre button and the four wheel buttons; the window passes on the keyboard and the trackpad.
///
/// The screens work like a real iPod: a stack. The centre button goes one level deeper (or plays), MENU goes
/// back one level, and MENU on the main menu tucks the iPod away. The music never stops because of the iPod.
@MainActor
final class IPodModel: ObservableObject {

    enum Screen: Hashable {
        case main, recent, playlists, liked, artists, settings, nowPlaying
        /// Inside a playlist, an album or an artist.
        case inside(LibraryItem)
    }

    struct Level: Equatable {
        var screen: Screen
        var selection = 0
        /// The first row in view; the list scrolls only when the highlight would leave the screen.
        var top = 0
    }

    enum Action {
        case open(Screen)
        case play(LibraryItem, list: [LibraryItem], liked: Bool)
        case shuffle([LibraryItem], context: LibraryItem?, liked: Bool)
        case logIn, logOut, refresh, toggleHidden, toggleSkin, toggleClicker, settings
        case nothing
    }

    struct Row: Identifiable {
        let id: Int
        let label: String
        var detail: String? = nil
        var chevron = false
        var image: String? = nil
        let action: Action
    }

    static let visibleRows = 8

    @Published private(set) var stack: [Level] = [Level(screen: .main)]
    @Published var skin: String { didSet { UserDefaults.standard.set(skin, forKey: "consigliere.ipod.skin") } }
    @Published var clicker: Bool { didSet { UserDefaults.standard.set(clicker, forKey: "consigliere.ipod.clicker") } }
    /// On Now Playing: true after the centre button is pressed, when the wheel moves through the song.
    @Published private(set) var scrubbing = false
    @Published private(set) var scrubTo: Double?
    /// The volume bar shows for a moment after the wheel changes it.
    @Published private(set) var volumeShownAt: Date?
    /// A short message on the screen ("logging in…", "Spotify would not play").
    @Published private(set) var message: String?

    let library = SpotifyLibrary.shared
    let local = SpotifyLocal.shared

    /// Set by the window: tuck the iPod away; open Consigliere's settings; is Spotify started hidden; switch that.
    var onHide: () -> Void = {}
    var onSettings: () -> Void = {}
    var startsHidden: () -> Bool = { true }
    var setStartsHidden: (Bool) -> Void = { _ in }

    private var watching: [AnyCancellable] = []
    private var seekTask: Task<Void, Never>?
    private var messageTask: Task<Void, Never>?

    init() {
        skin = UserDefaults.standard.string(forKey: "consigliere.ipod.skin") ?? "black"
        clicker = UserDefaults.standard.object(forKey: "consigliere.ipod.clicker") as? Bool ?? true
        // Redraw whenever the library or the song changes.
        watching = [library.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() },
                    local.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }]
    }

    var current: Level { stack[stack.count - 1] }

    // MARK: What each screen shows

    func title(_ screen: Screen) -> String {
        switch screen {
        case .main: return "iPod"
        case .recent: return "Recently Played"
        case .playlists: return "Playlists"
        case .liked: return "Liked Songs"
        case .artists: return "Artists"
        case .settings: return "Settings"
        case .nowPlaying: return "Now Playing"
        case .inside(let entry): return entry.item.name
        }
    }

    func rows(_ screen: Screen) -> [Row] {
        var rows: [Row] = []
        func add(_ label: String, detail: String? = nil, chevron: Bool = false, image: String? = nil, _ action: Action) {
            rows.append(Row(id: rows.count, label: label, detail: detail, chevron: chevron, image: image, action: action))
        }
        let saved = library.saved
        let loggedIn = SpotifyAuth.shared.isLoggedIn

        switch screen {
        case .main:
            if !loggedIn { add("Log in to Spotify", .logIn) }
            if !local.now.isEmpty { add("Now Playing", chevron: true, .open(.nowPlaying)) }
            if loggedIn {
                add("Recently Played", chevron: true, .open(.recent))
                add("Playlists", chevron: true, .open(.playlists))
                add("Liked Songs", chevron: true, .open(.liked))
                add("Artists", chevron: true, .open(.artists))
                add("Shuffle Liked Songs", .shuffle(saved.liked, context: nil, liked: true))
            }
            add("Settings", chevron: true, .open(.settings))

        case .recent:
            for song in saved.recent { add(song.item.name, detail: song.detail, image: song.image, .play(song, list: saved.recent, liked: false)) }

        case .playlists:
            for list in saved.playlists { add(list.item.name, chevron: true, image: list.image, .open(.inside(list))) }

        case .liked:
            if !saved.liked.isEmpty { add("Shuffle", .shuffle(saved.liked, context: nil, liked: true)) }
            for song in saved.liked { add(song.item.name, detail: song.detail, image: song.image, .play(song, list: saved.liked, liked: true)) }

        case .artists:
            for artist in saved.artists { add(artist.item.name, chevron: true, image: artist.image, .open(.inside(artist))) }

        case .inside(let entry):
            guard let contents = library.cached(entry.item.uri) else {
                add("Loading…", .nothing)
                break
            }
            if entry.item.kind == .artist {
                add("Play \(entry.item.name)", image: entry.image, .play(entry, list: [], liked: false))
                for album in contents { add(album.item.name, chevron: true, image: album.image, .open(.inside(album))) }
            } else {
                if !contents.isEmpty { add("Shuffle", image: entry.image, .shuffle(contents, context: entry, liked: false)) }
                for song in contents { add(song.item.name, detail: song.detail, image: song.image ?? entry.image, .play(song, list: contents, liked: false)) }
                if contents.isEmpty { add("Nothing Spotify lets apps read here", .nothing) }
            }

        case .settings:
            if loggedIn {
                add("Spotify", detail: saved.name.isEmpty ? "connected" : saved.name, .nothing)
                add("Refresh library", detail: library.refreshing ? "working…" : nil, .refresh)
                add("Log out", .logOut)
            } else {
                add("Log in to Spotify", .logIn)
            }
            add("Start Spotify hidden", detail: startsHidden() ? "On" : "Off", .toggleHidden)
            add("Body", detail: skin == "white" ? "White" : "Black", .toggleSkin)
            add("Clicker", detail: clicker ? "On" : "Off", .toggleClicker)
            add("Consigliere settings", chevron: true, .settings)

        case .nowPlaying:
            break
        }
        if rows.isEmpty && screen != .nowPlaying {
            add(library.refreshing ? "Loading…" : (library.problem.map { "Spotify: \($0)" } ?? "Nothing here yet"), .nothing)
        }
        return rows
    }

    var rows: [Row] { rows(current.screen) }

    // MARK: The wheel and the buttons

    /// One click of the wheel (or arrow key, or trackpad notch). Positive is clockwise, down the list.
    func turn(_ steps: Int) {
        guard steps != 0 else { return }
        if current.screen == .nowPlaying {
            if scrubbing {
                let duration = Double(local.now.durationMs) / 1000
                let from = scrubTo ?? local.now.positionNow()
                scrubTo = max(0, min(max(0, duration - 1), from + Double(steps) * 3))
                // Seek once the wheel rests for a moment, not on every click.
                seekTask?.cancel()
                seekTask = Task {
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    guard !Task.isCancelled, let to = scrubTo else { return }
                    local.seek(to: to)
                    scrubTo = nil
                }
            } else {
                local.setVolume(local.now.volume + steps * 3)
                volumeShownAt = Date()
            }
            click()
            return
        }
        let count = rows.count
        var level = current
        let next = max(0, min(count - 1, level.selection + steps))
        guard next != level.selection else { return }
        level.selection = next
        if next < level.top { level.top = next }
        if next >= level.top + IPodModel.visibleRows { level.top = next - IPodModel.visibleRows + 1 }
        stack[stack.count - 1] = level
        click()
    }

    func centre() {
        if current.screen == .nowPlaying {
            scrubbing.toggle()
            scrubTo = nil
            return
        }
        let list = rows
        guard list.indices.contains(current.selection) else { return }
        perform(list[current.selection].action)
    }

    func menu() {
        if stack.count > 1 {
            stack.removeLast()
            scrubbing = false
        } else {
            onHide()
        }
    }

    func playPause() { local.playPause() }
    func next() { local.next() }
    func previous() { local.previous() }

    /// Back to the main menu, for when the iPod is opened again.
    func reset() {
        stack = [Level(screen: .main)]
        scrubbing = false
        library.refreshIfStale()
        local.refresh()
    }

    // MARK: Doing things

    private func open(_ screen: Screen) {
        stack.append(Level(screen: screen))
        if case .inside(let entry) = screen, library.cached(entry.item.uri) == nil {
            Task {
                _ = await library.contents(of: entry)
                objectWillChange.send()
            }
        }
    }

    private func perform(_ action: Action) {
        switch action {
        case .open(let screen):
            open(screen)
        case .play(let entry, let list, let liked):
            open(.nowPlaying)
            Task {
                if !(await SpotifyPlayer.play(entry, from: list, likedSongs: liked)) { say("Spotify would not play that") }
            }
        case .shuffle(let list, let context, let liked):
            open(.nowPlaying)
            Task {
                if !(await SpotifyPlayer.shuffle(list, context: context, likedSongs: liked)) { say("Spotify would not play that") }
            }
        case .logIn:
            say("Finish logging in in your browser", for: 20)
            SpotifyAuth.shared.logIn { [weak self] problem in
                guard let self = self else { return }
                if let problem = problem {
                    self.say(problem, for: 6)
                } else {
                    self.say("Connected to Spotify")
                    self.library.refresh()
                }
            }
        case .logOut:
            SpotifyAuth.shared.logOut()
            library.forget()
            stack = [Level(screen: .main)]
        case .refresh:
            library.refresh()
        case .toggleHidden:
            setStartsHidden(!startsHidden())
            objectWillChange.send()
        case .toggleSkin:
            skin = skin == "white" ? "black" : "white"
        case .toggleClicker:
            clicker.toggle()
        case .settings:
            onSettings()
        case .nothing:
            break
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

    // MARK: The click

    private func click() {
        guard clicker else { return }
        IPodModel.clickSound?.stop()
        IPodModel.clickSound?.play()
    }

    /// The iPod's tick: six milliseconds of a fading square wave, made once in memory as a tiny WAV file, so no
    /// sound file has to ship with the app.
    private static let clickSound: NSSound? = {
        let rate = 44_100, count = rate * 6 / 1000
        var samples = [Int16]()
        for i in 0..<count {
            let fade = 1 - Double(i) / Double(count)
            let square: Double = (i / 12) % 2 == 0 ? 1 : -1
            samples.append(Int16(square * fade * 9_000))
        }
        var data = Data()
        func put<T>(_ value: T) { withUnsafeBytes(of: value) { data.append(contentsOf: $0) } }
        let bytes = samples.count * 2
        data.append(contentsOf: Array("RIFF".utf8)); put(UInt32(36 + bytes).littleEndian)
        data.append(contentsOf: Array("WAVEfmt ".utf8)); put(UInt32(16).littleEndian); put(UInt16(1).littleEndian); put(UInt16(1).littleEndian)
        put(UInt32(rate).littleEndian); put(UInt32(rate * 2).littleEndian); put(UInt16(2).littleEndian); put(UInt16(16).littleEndian)
        data.append(contentsOf: Array("data".utf8)); put(UInt32(bytes).littleEndian)
        for s in samples { put(s.littleEndian) }
        let sound = NSSound(data: data)
        sound?.volume = 0.35
        return sound
    }()
}
