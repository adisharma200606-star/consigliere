import AppKit
import Combine
import ConsigliereCore
import Foundation

/// The click-wheel player in the notch (design "E", 9 December 2026): a small white player whose menus work
/// like the classic ones. It is the second look of the same music player as `MusicDeck` ("A"); both use the same
/// library (`SpotifyLibrary`) and play the same way (`SpotifyPlayer`), so only the drawing differs.
///
/// The screens are a stack: the centre button goes one level deeper (or plays), MENU goes back one level, and
/// MENU on the main menu folds the player back into the notch. The music never stops because of the player.
@MainActor
final class WheelMenu: ObservableObject {

    enum Screen: Hashable {
        case main, recent, playlists, liked, artists, nowPlaying
        /// Inside a playlist, an album or an artist.
        case inside(LibraryItem)
    }

    struct Level: Equatable {
        var screen: Screen
        var selection = 0
        /// The first row in view: the list scrolls only when the highlight would leave the screen.
        var top = 0
    }

    struct Item {
        let title: String
        var image: String? = nil
        var chevron = false
        let action: () -> Void
    }

    static let visibleRows = 6

    @Published private(set) var stack: [Level] = [Level(screen: .main)]
    /// On Now Playing: after the centre button, the wheel moves through the song instead of the volume.
    @Published private(set) var scrubbing = false
    @Published private(set) var scrubTo: Double?
    /// The volume bar shows for a moment after the wheel changes it.
    @Published private(set) var volumeShownAt: Date?
    @Published private(set) var message: String?

    let library = SpotifyLibrary.shared
    let local = SpotifyLocal.shared
    /// Set by Brain: fold the player back into the notch.
    var onHide: () -> Void = {}

    private var watching: [Any] = []
    private var seekTask: Task<Void, Never>?
    private var messageTask: Task<Void, Never>?
    /// Wheel movement not yet worth a whole step, so slow turns still add up.
    private var leftover = 0.0

    init() {
        watching = [library.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() },
                    local.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }]
    }

    var current: Level { stack[stack.count - 1] }

    func title(_ screen: Screen) -> String {
        switch screen {
        case .main: return "Music"
        case .recent: return "Recently Played"
        case .playlists: return "Playlists"
        case .liked: return "Liked Songs"
        case .artists: return "Artists"
        case .nowPlaying: return "Now Playing"
        case .inside(let entry): return entry.item.name
        }
    }

    // MARK: What each screen lists

    func items(_ screen: Screen) -> [Item] {
        var items: [Item] = []
        func add(_ title: String, image: String? = nil, chevron: Bool = false, _ action: @escaping () -> Void) {
            items.append(Item(title: title, image: image, chevron: chevron, action: action))
        }
        let saved = library.saved

        switch screen {
        case .main:
            if !SpotifyAuth.shared.isLoggedIn {
                add("Log in to Spotify") { [weak self] in self?.logIn() }
                break
            }
            add("Now Playing", chevron: true) { [weak self] in self?.open(.nowPlaying) }
            add("Recently Played", chevron: true) { [weak self] in self?.open(.recent) }
            add("Playlists", chevron: true) { [weak self] in self?.open(.playlists) }
            add("Liked Songs", chevron: true) { [weak self] in self?.open(.liked) }
            add("Artists", chevron: true) { [weak self] in self?.open(.artists) }
            add("Shuffle Songs") { [weak self] in self?.shuffle(saved.liked, context: nil, liked: true) }
        case .recent:
            for song in saved.recent { add(song.item.name, image: song.image) { [weak self] in self?.play(song, in: saved.recent, liked: false) } }
        case .playlists:
            for list in saved.playlists { add(list.item.name, image: list.image, chevron: true) { [weak self] in self?.open(.inside(list)) } }
        case .liked:
            if !saved.liked.isEmpty { add("Shuffle") { [weak self] in self?.shuffle(saved.liked, context: nil, liked: true) } }
            for song in saved.liked { add(song.item.name, image: song.image) { [weak self] in self?.play(song, in: saved.liked, liked: true) } }
        case .artists:
            for artist in saved.artists { add(artist.item.name, image: artist.image, chevron: true) { [weak self] in self?.open(.inside(artist)) } }
        case .inside(let entry):
            guard let contents = library.cached(entry.item.uri) else {
                add("Loading…") {}
                break
            }
            if entry.item.kind == .artist {
                add("Play \(entry.item.name)") { [weak self] in self?.play(entry, in: [], liked: false) }
                for album in contents { add(album.item.name, image: album.image, chevron: true) { [weak self] in self?.open(.inside(album)) } }
            } else {
                if !contents.isEmpty { add("Shuffle") { [weak self] in self?.shuffle(contents, context: entry, liked: false) } }
                for song in contents { add(song.item.name, image: song.image ?? entry.image) { [weak self] in self?.play(song, in: contents, liked: false) } }
            }
        case .nowPlaying:
            break
        }
        if items.isEmpty && screen != .nowPlaying {
            add(library.refreshing ? "Loading…" : "Nothing here") {}
        }
        return items
    }

    var items: [Item] { items(current.screen) }

    // MARK: The wheel and its buttons

    /// The wheel moved by `degrees` (clockwise positive), or the trackpad by some amount turned into degrees.
    /// Every 18 degrees is one click.
    func rotate(_ degrees: Double) {
        leftover += degrees
        let steps = Int(leftover / 18)
        guard steps != 0 else { return }
        leftover -= Double(steps) * 18
        turn(steps)
    }

    /// One click of the wheel or arrow key. Positive is clockwise: down the list, louder, later in the song.
    func turn(_ steps: Int) {
        guard steps != 0 else { return }
        if current.screen == .nowPlaying {
            if scrubbing {
                let duration = Double(local.now.durationMs) / 1000
                let from = scrubTo ?? local.now.positionNow()
                scrubTo = max(0, min(max(0, duration - 1), from + Double(steps) * 4))
                // Jump once the wheel rests for a moment, not on every click.
                seekTask?.cancel()
                seekTask = Task {
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    guard !Task.isCancelled, let to = scrubTo else { return }
                    local.seek(to: to)
                    scrubTo = nil
                }
            } else {
                local.setVolume(local.now.volume + steps * 4)
                volumeShownAt = Date()
            }
            click()
            return
        }
        let count = items.count
        var level = current
        let next = max(0, min(count - 1, level.selection + steps))
        guard next != level.selection else { return }
        level.selection = next
        if next < level.top { level.top = next }
        if next >= level.top + WheelMenu.visibleRows { level.top = next - WheelMenu.visibleRows + 1 }
        stack[stack.count - 1] = level
        click()
    }

    func centre() {
        if current.screen == .nowPlaying {
            scrubbing.toggle()
            scrubTo = nil
            return
        }
        let list = items
        guard list.indices.contains(current.selection) else { return }
        list[current.selection].action()
    }

    func menu() {
        if stack.count > 1 {
            stack.removeLast()
            scrubbing = false
        } else {
            onHide()
        }
    }

    func playPause() {
        if local.now.isEmpty, let first = library.saved.recent.first {
            play(first, in: library.saved.recent, liked: false)
        } else {
            Task { if await local.ensureRunning() { local.playPause() } }
        }
    }
    func next() { local.next() }
    func previous() { local.previous() }

    /// Back to the main menu, each time the player opens.
    func opened() {
        stack = [Level(screen: .main)]
        scrubbing = false
        leftover = 0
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

    private func play(_ entry: LibraryItem, in list: [LibraryItem], liked: Bool) {
        open(.nowPlaying)
        Task {
            if !(await SpotifyPlayer.play(entry, from: list, likedSongs: liked)) { say(local.problem ?? "Spotify would not play that") }
        }
    }

    private func shuffle(_ list: [LibraryItem], context: LibraryItem?, liked: Bool) {
        open(.nowPlaying)
        Task {
            if !(await SpotifyPlayer.shuffle(list, context: context, likedSongs: liked)) { say("Spotify would not play that") }
        }
    }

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

    // MARK: The click

    private func click() {
        WheelMenu.clickSound?.stop()
        WheelMenu.clickSound?.play()
    }

    /// The wheel's tick: six milliseconds of a fading square wave, made once in memory as a tiny WAV file, so no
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
