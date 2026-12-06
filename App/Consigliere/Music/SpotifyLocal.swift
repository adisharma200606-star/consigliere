import AppKit
import Foundation

/// The Spotify app on this Mac: starting it hidden, the buttons (play, pause, skip, volume, seek), and what is
/// playing right now.
///
/// These go straight to the app with AppleScript, which takes a few milliseconds and needs no internet. The
/// Web API is only used for what the app cannot do by script (playing a whole album, or Liked Songs in order).
///
/// What is playing: Spotify announces every change (a new song, pause, play) to the whole Mac as a
/// "distributed notification", so nothing has to keep asking. Between announcements the time is simply counted
/// on from the last known position.
@MainActor
final class SpotifyLocal: ObservableObject {
    static let shared = SpotifyLocal()
    static let bundleID = "com.spotify.client"

    struct NowPlaying: Equatable {
        var title = ""
        var artist = ""
        var album = ""
        var uri = ""
        var durationMs = 0
        /// Seconds into the song at `at`.
        var position = 0.0
        var at = Date()
        var playing = false
        var artURL: String?
        var volume = 50
        var shuffling = false

        var isEmpty: Bool { title.isEmpty }
        /// Where the song is now, counting on from the last report while it plays.
        func positionNow(_ now: Date = Date()) -> Double {
            let duration = Double(durationMs) / 1000
            let p = playing ? position + now.timeIntervalSince(at) : position
            return duration > 0 ? min(max(0, p), duration) : max(0, p)
        }
    }

    @Published private(set) var now = NowPlaying()
    /// The current cover, downloaded once per song.
    @Published private(set) var art: NSImage?

    private var artCache: [String: NSImage] = [:]
    private var observing = false

    var isRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: SpotifyLocal.bundleID).isEmpty }

    // MARK: Starting it

    /// Opens Spotify without showing it and without taking the keyboard, if it is not already running.
    func startHidden() {
        observe()
        guard !isRunning,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: SpotifyLocal.bundleID) else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.hides = true
        configuration.addsToRecentItems = false
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { app, _ in
            // Spotify sometimes shows its window anyway once it has loaded; hide it again a moment later.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { app?.hide() }
        }
    }

    /// Makes sure Spotify is running before a script talks to it, waiting up to six seconds for it to start.
    /// Talking to an app that is not running makes macOS launch it and wait, which is what used to time out.
    func ensureRunning() async -> Bool {
        if isRunning { return true }
        startHidden()
        for _ in 0..<30 {
            try? await Task.sleep(nanoseconds: 200_000_000)
            if isRunning {
                // Running is not yet ready to take orders; give it a moment more.
                try? await Task.sleep(nanoseconds: 800_000_000)
                return true
            }
        }
        return false
    }

    // MARK: What is playing

    func observe() {
        guard !observing else { return }
        observing = true
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.spotify.client.PlaybackStateChanged"),
                                                            object: nil, queue: .main) { [weak self] note in
            let info = note.userInfo ?? [:]
            Task { @MainActor in self?.heard(info) }
        }
        refresh()
    }

    private func heard(_ info: [AnyHashable: Any]) {
        var next = now
        let state = info["Player State"] as? String ?? ""
        next.playing = state == "Playing"
        if state == "Stopped" { next = NowPlaying(); now = next; art = nil; return }
        next.title = info["Name"] as? String ?? next.title
        next.artist = info["Artist"] as? String ?? next.artist
        next.album = info["Album"] as? String ?? next.album
        let uri = info["Track ID"] as? String ?? next.uri
        let changedSong = uri != now.uri
        next.uri = uri
        next.durationMs = (info["Duration"] as? NSNumber)?.intValue ?? next.durationMs
        next.position = (info["Playback Position"] as? NSNumber)?.doubleValue ?? next.positionNow()
        next.at = Date()
        now = next
        // The announcement carries no picture, volume or shuffle; one quick script fills those in.
        if changedSong || now.artURL == nil { refresh() }
    }

    /// Asks the app for everything at once. Fast (a few milliseconds) when Spotify is running; skipped when not,
    /// so this never starts Spotify by itself.
    func refresh() {
        guard isRunning else { return }
        let script = """
        tell application "Spotify"
            if player state is stopped then return "stopped"
            set t to current track
            set sep to (ASCII character 31)
            return (name of t) & sep & (artist of t) & sep & (album of t) & sep & (id of t) & sep & (duration of t) & sep & (player position as text) & sep & (player state as text) & sep & (artwork url of t) & sep & (sound volume as text) & sep & (shuffling as text)
        end tell
        """
        guard let answer = SpotifyLocal.runForString(script), answer != "stopped" else { return }
        let parts = answer.components(separatedBy: "\u{1F}")
        guard parts.count >= 10 else { return }
        var next = NowPlaying()
        next.title = parts[0]
        next.artist = parts[1]
        next.album = parts[2]
        next.uri = parts[3]
        next.durationMs = Int(parts[4]) ?? 0
        next.position = Double(parts[5].replacingOccurrences(of: ",", with: ".")) ?? 0
        next.at = Date()
        next.playing = parts[6] == "playing"
        next.artURL = parts[7].isEmpty ? nil : parts[7]
        next.volume = Int(parts[8]) ?? now.volume
        next.shuffling = parts[9] == "true"
        now = next
        loadArt(next.artURL)
    }

    private func loadArt(_ address: String?) {
        guard let address = address, let url = URL(string: address) else { art = nil; return }
        if let cached = artCache[address] { art = cached; return }
        Task {
            guard let (data, _) = try? await URLSession.shared.data(from: url), let image = NSImage(data: data) else { return }
            artCache[address] = image
            if now.artURL == address { art = image }
        }
    }

    /// A cover for any address (playlists, albums in the lists), from the same cache.
    func image(for address: String?) async -> NSImage? {
        guard let address = address, let url = URL(string: address) else { return nil }
        if let cached = artCache[address] { return cached }
        guard let (data, _) = try? await URLSession.shared.data(from: url), let image = NSImage(data: data) else { return nil }
        artCache[address] = image
        return image
    }

    // MARK: Buttons

    func playPause() { run("playpause"); bump { $0.position = $0.positionNow(); $0.playing.toggle() } }
    func next() { run("next track") }
    /// Like an iPod: back to the start of the song, or to the one before if it has only just begun.
    func previous() {
        if now.positionNow() > 3 { seek(to: 0) } else { run("previous track") }
    }
    func setVolume(_ level: Int) {
        let v = max(0, min(100, level))
        run("set sound volume to \(v)")
        bump { $0.volume = v }
    }
    func seek(to seconds: Double) {
        run("set player position to \(Int(seconds))")
        bump { $0.position = seconds }
    }
    func toggleShuffle() {
        run("set shuffling to not shuffling")
        bump { $0.shuffling.toggle() }
    }

    /// A song inside the playlist or album it belongs to, straight through the app. False if the app refused.
    func play(track: String, in context: String?) -> Bool {
        var line = "play track \"\(SpotifyLocal.escaped(track))\""
        if let context = context { line += " in context \"\(SpotifyLocal.escaped(context))\"" }
        return run(line)
    }

    /// Shows the change at once instead of waiting for Spotify's announcement, so the iPod feels instant.
    private func bump(_ change: (inout NowPlaying) -> Void) {
        var next = now
        change(&next)
        next.at = Date()
        now = next
    }

    // MARK: AppleScript

    @discardableResult
    private func run(_ line: String) -> Bool {
        guard isRunning else { return false }
        return SpotifyLocal.runForString("tell application \"Spotify\" to \(line)") != nil
    }

    /// Runs a script with a four-second limit, so a busy Spotify can never freeze Consigliere for long.
    static func runForString(_ source: String) -> String? {
        var error: NSDictionary?
        let result = NSAppleScript(source: "with timeout of 4 seconds\n\(source)\nend timeout")?.executeAndReturnError(&error)
        if let error = error {
            NSLog("Consigliere: Spotify script failed: \(error)")
            return nil
        }
        return result?.stringValue ?? ""
    }

    static func escaped(_ text: String) -> String {
        return text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }
}
