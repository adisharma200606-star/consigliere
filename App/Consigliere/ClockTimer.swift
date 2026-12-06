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
/// docs/GUIDE.md section 7 has the steps to make them.
@MainActor
enum ClockTimer {
    static let startName = "Consigliere Timer"
    static let stopName = "Consigliere Timer Stop"

    /// The names of Adi's shortcuts, read in the background at launch and then every few minutes.
    /// Empty until the first read finishes; then the fallback timer is used, which is fine for a few seconds.
    private static var known: Set<String> = []
    private static var lastRead = Date.distantPast

    static var canStart: Bool { refreshIfStale(); return known.contains(startName) }
    static var canStop: Bool { refreshIfStale(); return known.contains(stopName) }

    /// Starts a Clock timer. `done(true)` when the shortcut ran; `done(false)` means use the fallback.
    static func start(seconds: Int, done: @escaping (Bool) -> Void) {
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

    static func stop(done: @escaping (Bool) -> Void) {
        run(stopName, arguments: [], done: done)
    }

    /// Runs a shortcut off the main thread (it takes about half a second) and reports back on the main thread.
    private static func run(_ name: String, arguments: [String], done: @escaping (Bool) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let (ok, _) = ClockTimer.shortcuts(["run", name] + arguments)
            if !ok { NSLog("Consigliere: the shortcut “\(name)” did not run; using the built-in timer instead") }
            DispatchQueue.main.async { done(ok) }
        }
    }

    /// Reads the list of shortcut names again when it is more than five minutes old, so a shortcut made (or
    /// renamed) while Consigliere is running is noticed without a restart.
    static func refreshIfStale() {
        guard Date().timeIntervalSince(lastRead) > 300 else { return }
        lastRead = Date()
        DispatchQueue.global(qos: .utility).async {
            let (ok, output) = ClockTimer.shortcuts(["list"])
            guard ok else { return }
            let names = Set(output.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) })
            DispatchQueue.main.async { known = names }
        }
    }

    nonisolated private static func shortcuts(_ arguments: [String]) -> (Bool, String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            return (false, "")
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus == 0, String(decoding: data, as: UTF8.self))
    }
}
