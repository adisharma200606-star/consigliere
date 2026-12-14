import Foundation

/// Hands timers to the Mac's own Clock app, through two shortcuts Adi made once in the Shortcuts app.
///
/// Why: Consigliere used to draw its own countdown in a black wing beside the notch, which floated over the
/// menu bar and covered other apps' icons. The Clock app already shows a running timer in the menu bar, with
/// its own pause and cancel, and rings when it ends. Adi chose that on 6 December 2026 (and was happy to lose
/// the spoken line at the end).
///
/// Apple lets the Clock app be driven only through Shortcuts, not directly by other apps, so:
///   "Consigliere Timer"       gets the number of seconds as its input and starts a Clock timer for that long
///   "Consigliere Timer Stop"  cancels the Clock timer
/// They are run with `/usr/bin/shortcuts`, the command-line tool that ships with macOS. When a shortcut is
/// missing or fails, the caller falls back to Consigliere's own timer, so "timer 10" never silently does nothing.
/// Someone who never made them (anyone but Adi, on day one) simply gets Consigliere's own timer.
/// docs/GUIDE.md section 7 has the steps to make them.
@MainActor
enum ClockTimer {
    static let startName = "Consigliere Timer"
    static let stopName = "Consigliere Timer Stop"

    /// The names of the shortcuts on this Mac, read in the background at launch and then every few minutes.
    /// Empty until the first read finishes; then the fallback timer is used, which is fine for a few seconds.
    private static var known: Set<String> = []
    /// When the list was last asked for. Starts in the distant past so the first question reads it.
    private static var lastRead = Date.distantPast
    /// How long a read stays good: five minutes after a read that worked, half a minute after one that did not
    /// (the Shortcuts service can be slow to wake up just after login), so a failure is retried soon.
    private static var freshFor: TimeInterval = 300
    /// True while a read is running, so two quick questions never start two `shortcuts list` at once.
    private static var reading = false

    /// Whether timers can go to the Clock app at all: the start shortcut exists on this Mac. Cached; asking is
    /// instant and never waits for the Shortcuts app. When it is false, use Consigliere's own countdown.
    static var isAvailable: Bool { canStart }

    static var canStart: Bool { refreshIfStale(); return known.contains(startName) }
    static var canStop: Bool { refreshIfStale(); return known.contains(stopName) }

    /// Starts a Clock timer. `done(true)` when the shortcut ran; `done(false)` means use the fallback.
    static func start(seconds: Int, done: @escaping @MainActor @Sendable (Bool) -> Void) {
        // The shortcuts tool takes its input as a file. It holds only a number.
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("consigliere-timer.txt")
        do {
            try String(seconds).write(to: file, atomically: true, encoding: .utf8)
        } catch {
            done(false)
            return
        }
        run(startName, arguments: ["--input-path", file.path], done: done)
    }

    static func stop(done: @escaping @MainActor @Sendable (Bool) -> Void) {
        run(stopName, arguments: [], done: done)
    }

    /// Runs a shortcut off the main thread (it takes about half a second) and reports back on the main thread.
    /// No time limit here: killing a shortcut halfway could leave a Clock timer running AND start the fallback.
    private static func run(_ name: String, arguments: [String], done: @escaping @MainActor @Sendable (Bool) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let (ok, _) = ClockTimer.shortcuts(["run", name] + arguments, timeout: nil)
            if !ok { NSLog("Consigliere: the shortcut “\(name)” did not run; using the built-in timer instead") }
            DispatchQueue.main.async { done(ok) }
        }
    }

    /// Reads the list of shortcut names again when it is stale, so a shortcut made (or renamed, or deleted)
    /// while Consigliere is running is noticed without a restart.
    static func refreshIfStale() {
        guard !reading, Date().timeIntervalSince(lastRead) > freshFor else { return }
        reading = true
        lastRead = Date()
        DispatchQueue.global(qos: .utility).async {
            // Ten seconds is far more than it ever takes (about a fifth of a second); past that the Shortcuts
            // service is stuck, and waiting longer would only hold a thread.
            let (ok, output) = ClockTimer.shortcuts(["list"], timeout: 10)
            let names = ok ? ClockTimer.names(in: output) : nil
            Task { @MainActor in
                reading = false
                if let names = names {
                    known = names
                    freshFor = 300
                } else {
                    // Keep what was known before: one failed read should not switch the timer to the fallback.
                    NSLog("Consigliere: could not list the shortcuts; asking again in half a minute")
                    freshFor = 30
                }
            }
        }
    }

    /// One shortcut name per line. Trimmed on both sides, line breaks included, because a stray "\r" or space
    /// would make "Consigliere Timer" look like a different name.
    nonisolated static func names(in output: String) -> Set<String> {
        return Set(output.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty })
    }

    /// Runs `/usr/bin/shortcuts` and waits for it. Its output goes to a temporary file rather than a pipe: a pipe
    /// holds only 64 KB, and someone with hundreds of shortcuts could fill it, which would freeze the tool
    /// halfway. `timeout` (seconds) stops it if it hangs; nil waits as long as it takes.
    nonisolated private static func shortcuts(_ arguments: [String], timeout: TimeInterval?) -> (Bool, String) {
        let outputFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("consigliere-shortcuts-\(UUID().uuidString).txt")
        guard FileManager.default.createFile(atPath: outputFile.path, contents: nil),
              let output = try? FileHandle(forWritingTo: outputFile) else { return (false, "") }
        defer {
            try? output.close()
            try? FileManager.default.removeItem(at: outputFile)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        do {
            try process.run()
        } catch {
            return (false, "")
        }
        let deadline: DispatchTime = timeout.map { .now() + $0 } ?? .distantFuture
        if finished.wait(timeout: deadline) == .timedOut {
            process.terminate()
            _ = finished.wait(timeout: .now() + 1)
            return (false, "")
        }
        let data = (try? Data(contentsOf: outputFile)) ?? Data()
        return (process.terminationStatus == 0, String(decoding: data, as: UTF8.self))
    }
}
