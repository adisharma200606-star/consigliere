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
    nonisolated static let bundleID = "com.spotify.client"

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
            guard let app = app else { return }
            DispatchQueue.main.async { SpotifyLocal.shared.keepHidden(app) }
        }
    }

    /// Spotify shows its window by itself while it loads, sometimes more than once and several seconds in (Adi,
    /// 9 December 2026: "I never want to open it again, I just want it running in the background"). For 20 seconds
    /// after Consigliere starts it, every time it shows up, it is hidden again. After that it is left alone, so
    /// clicking it in the Dock still opens it normally.
    ///
    /// How it notices: macOS announces every change to an app's "hidden", "active" and "finished launching"
    /// state (key-value observing on NSRunningApplication, which Apple documents for exactly these). Until
    /// December 2026 this asked Spotify every quarter second instead, 80 times in those 20 seconds; now it is
    /// told the moment Spotify shows itself, which is also sooner.
    private var hideWatch: [NSKeyValueObservation] = []
    private var hideWatchEnd: Timer?
    private func keepHidden(_ app: NSRunningApplication, seconds: Double = 20) {
        stopHideWatch()
        app.hide()
        let hideAgain: @Sendable (NSRunningApplication) -> Void = { app in
            Task { @MainActor in
                guard !app.isTerminated, !app.isHidden || app.isActive else { return }
                app.hide()
            }
        }
        hideWatch = [
            app.observe(\.isHidden, options: [.new]) { app, _ in hideAgain(app) },
            app.observe(\.isActive, options: [.new]) { app, _ in hideAgain(app) },
            // Asked to hide before it had finished starting, it may not have listened: ask again once it is up.
            app.observe(\.isFinishedLaunching, options: [.new]) { app, _ in hideAgain(app) }
        ]
        hideWatchEnd = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.stopHideWatch() }
        }
    }

    private func stopHideWatch() {
        hideWatch.forEach { $0.invalidate() }
        hideWatch = []
        hideWatchEnd?.invalidate()
        hideWatchEnd = nil
    }

    // MARK: Out of sight, always (Adi, 15 Dec 2026)

    // "spotify should be running on the background and shouldn't ever open unless its really required."
    // Starting it hidden was not enough: Spotify also starts by itself (its own "open at login" setting, or
    // relaunching after it updates itself), and shows its window when a song starts from a script while it
    // is hidden. So, while `music.startSpotifyHidden` is on:
    //   - every time Spotify starts, for whatever reason, it gets the same 20 seconds of being hidden again;
    //   - every time Consigliere plays something while Spotify is hidden, it is kept hidden for 5 seconds;
    //   - but when he asks for Spotify itself ("spotify" in the box), it opens normally and is left alone.
    //     That is the "really required". Clicking its Dock icon works too, once its 20 seconds have passed.
    // A hidden app still has its icon in the Dock: macOS gives no way for one app to take another's icon away.

    private var launchWatch: NSObjectProtocol?
    /// When he last asked to see Spotify. A Spotify that starts or shows itself soon after is meant to be seen.
    private var askedToSeeAt = Date.distantPast
    private var wantsToBeSeen: Bool { Date().timeIntervalSince(askedToSeeAt) < 15 }

    /// Keeps Spotify out of sight from now on, whoever starts it. Called at launch while `startSpotifyHidden` is on.
    func keepOutOfSight() {
        guard launchWatch == nil else { return }
        launchWatch = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
        ) { note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier == SpotifyLocal.bundleID else { return }
            Task { @MainActor in
                let local = SpotifyLocal.shared
                if !local.wantsToBeSeen { local.keepHidden(app) }
            }
        }
    }

    /// He asked for Spotify itself: stop hiding it, and bring it forward if it is already running.
    func show() {
        askedToSeeAt = Date()
        stopHideWatch()
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: SpotifyLocal.bundleID).first {
            app.unhide()
            app.activate()
        }
    }

    /// Before a script that may wake Spotify's window: if it is hidden now (and he has not just asked to see it),
    /// keep it hidden through what follows. A Spotify he has open on screen is left exactly as it is.
    private func stayHiddenThrough(seconds: Double) {
        guard launchWatch != nil, !wantsToBeSeen,
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: SpotifyLocal.bundleID).first,
              app.isHidden, hideWatch.isEmpty else { return }
        keepHidden(app, seconds: seconds)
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

    /// Asks the app for everything at once. A few milliseconds when Spotify is running; skipped when it is not,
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
        Task {
            guard let answer = await SpotifyLocal.script(script), answer != "stopped" else { return }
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

    // Each button changes what the screen shows at once ("bump") and sends the order in the background, so the
    // panel never waits for Spotify. Spotify's own announcement then confirms it a moment later.
    func playPause() { send("playpause"); bump { $0.position = $0.positionNow(); $0.playing.toggle() } }
    func next() { send("next track") }
    /// Back to the start of the song, or to the one before if it has only just begun.
    func previous() {
        if now.positionNow() > 3 { seek(to: 0) } else { send("previous track") }
    }
    func setVolume(_ level: Int) {
        let v = max(0, min(100, level))
        send("set sound volume to \(v)")
        bump { $0.volume = v }
    }
    func seek(to seconds: Double) {
        send("set player position to \(Int(seconds))")
        bump { $0.position = seconds }
    }
    func toggleShuffle() {
        send("set shuffling to not shuffling")
        bump { $0.shuffling.toggle() }
    }

    /// Plays `track` inside `context` (a playlist, album, or his Liked Songs), straight through the app.
    /// `track` may itself be a playlist, album or artist address: the app then plays it from the top.
    /// Measured on Adi's Mac (9 Dec 2026): about 0.3 seconds, with no internet involved. False if it refused.
    func play(track: String, in context: String?) async -> Bool {
        stayHiddenThrough(seconds: 5)
        var line = "play track \"\(SpotifyLocal.escaped(track))\""
        if let context = context { line += " in context \"\(SpotifyLocal.escaped(context))\"" }
        let ok = await run(line)
        if ok { bump { $0.playing = true } }
        return ok
    }

    private func bump(_ change: (inout NowPlaying) -> Void) {
        var next = now
        change(&next)
        next.at = Date()
        now = next
    }

    // MARK: Permission to control Spotify

    /// Why Spotify cannot be controlled right now, in words for the screen. Nil when all is well.
    @Published private(set) var problem: String?

    /// macOS asks "Consigliere wants to control Spotify" the first time. Asked here, at launch, rather than
    /// in the middle of a script: a script waiting on that question used to time out after four seconds, which
    /// is how "play slipknot" once failed with "AppleEvent timed out" (3 Dec 2026).
    func askPermission() {
        Task {
            guard await ensureRunning() else { return }
            let status = await Task.detached { SpotifyLocal.automationStatus(ask: true) }.value
            SpotifyLog.write("permission to control Spotify: \(status == 0 ? "allowed" : "not allowed (\(status))")")
            problem = status == -1743 ? SpotifyLocal.blockedText : nil
        }
    }

    static let blockedText = "Allow Consigliere to control Spotify: System Settings → Privacy & Security → Automation"

    /// 0 = allowed; -1743 = he said no; -1744 = not asked yet; -600 = Spotify not running.
    nonisolated static func automationStatus(ask: Bool) -> OSStatus {
        var target = AEAddressDesc()
        let id = "com.spotify.client"
        let made = id.withCString { AECreateDesc(typeApplicationBundleID, $0, id.utf8.count, &target) }
        guard made == noErr else { return OSStatus(made) }
        defer { AEDisposeDesc(&target) }
        return AEDeterminePermissionToAutomateTarget(&target, typeWildCard, typeWildCard, ask)
    }

    // MARK: AppleScript, off the main thread

    private func send(_ line: String) { Task { await run(line) } }

    @discardableResult
    private func run(_ line: String) async -> Bool {
        guard isRunning else { return false }
        return await SpotifyLocal.script("tell application \"Spotify\" to \(line)") != nil
    }

    /// Every script runs on this one queue, in order, never on the main thread: a slow Spotify can make the
    /// music wait, but never the notch. Four seconds at most each.
    private static let queue = DispatchQueue(label: "consigliere.spotify-scripts", qos: .userInitiated)

    static func script(_ source: String) async -> String? {
        let answer: (String?, Int?) = await withCheckedContinuation { done in
            queue.async {
                var error: NSDictionary?
                let result = NSAppleScript(source: "with timeout of 4 seconds\n\(source)\nend timeout")?.executeAndReturnError(&error)
                if let error = error {
                    NSLog("Consigliere: Spotify script failed: \(error)")
                    done.resume(returning: (nil, error[NSAppleScript.errorNumber] as? Int))
                } else {
                    done.resume(returning: (result?.stringValue ?? "", nil))
                }
            }
        }
        if let code = answer.1 {
            SpotifyLog.write("Spotify script failed (\(code)): \(source.prefix(120))")
            if code == -1743 { SpotifyLocal.shared.problem = blockedText }
        } else if SpotifyLocal.shared.problem != nil {
            SpotifyLocal.shared.problem = nil
        }
        return answer.0
    }

    static func escaped(_ text: String) -> String {
        return text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }
}

/// ~/.consigliere/music.log: one line per thing worth knowing when music misbehaves. Never a token.
enum SpotifyLog {
    static func write(_ text: String) {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".consigliere/music.log")
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(text)\n"
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
    }
}
