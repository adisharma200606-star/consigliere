import Foundation
import ConsigliereCore

/// Runs one of his script commands, off the main thread, and hands back what it printed.
///
/// No shell is involved: the program is started directly with its words as separate arguments, so nothing he
/// types can be read as shell syntax. It gets at most `ScriptCommand.timeoutMs` to finish, then it is stopped
/// (and killed a second later if it ignores that). Only the first 256 KB it prints are kept.
enum ScriptRunner {
    static func run(_ program: URL, arguments: [String], directory: URL, environment: [String: String]) async -> ScriptCommand.Run {
        let job = ScriptJob(program: program, arguments: arguments, directory: directory, environment: environment)
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: job.run())
            }
        }
    }

    /// The environment a command sees: the app's own, the Homebrew folders added to PATH (an app started from
    /// the Dock gets only /usr/bin:/bin:/usr/sbin:/sbin), and its preferences as CONSIGLIERE_PREF_ variables.
    static func environment(adding preferences: [String: String]) -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        var path = (env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin").split(separator: ":").map(String.init)
        for extra in ["/opt/homebrew/bin", "/usr/local/bin"] where !path.contains(extra) { path.append(extra) }
        env["PATH"] = path.joined(separator: ":")
        env.merge(preferences) { _, new in new }
        return env
    }
}

/// One run. Only ever touched from the background queue it runs on, and the two reader threads it waits for;
/// the lock guards what the readers collect. That is why it is marked `@unchecked Sendable`.
private final class ScriptJob: @unchecked Sendable {
    private static let maxBytes = 256 * 1024

    private let process = Process()
    private let lock = NSLock()
    private var collected: [Int: Data] = [:]

    init(program: URL, arguments: [String], directory: URL, environment: [String: String]) {
        process.executableURL = program
        process.arguments = arguments
        process.currentDirectoryURL = directory
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
    }

    func run() -> ScriptCommand.Run {
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        do {
            try process.run()
        } catch {
            return ScriptCommand.Run(exitCode: 126, stdout: "", stderr: "it could not start: \(error.localizedDescription)", timedOut: false)
        }

        // Both pipes are read at once, so a program that fills one while the other waits never gets stuck.
        let readers = DispatchGroup()
        for (slot, pipe) in [(1, out), (2, err)] {
            readers.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                self.drain(pipe.fileHandleForReading, into: slot)
                readers.leave()
            }
        }

        var timedOut = false
        if finished.wait(timeout: .now() + .milliseconds(ScriptCommand.timeoutMs)) == .timedOut {
            timedOut = true
            process.terminate()
            if finished.wait(timeout: .now() + 1) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
                _ = finished.wait(timeout: .now() + 1)
            }
        }
        // Something it started in the background may still hold the pipes open; do not wait for that.
        _ = readers.wait(timeout: .now() + 1)

        lock.lock()
        let stdout = collected[1] ?? Data()
        let stderr = collected[2] ?? Data()
        lock.unlock()
        return ScriptCommand.Run(exitCode: timedOut ? -1 : process.terminationStatus,
                                 stdout: String(decoding: stdout, as: UTF8.self),
                                 stderr: String(decoding: stderr, as: UTF8.self),
                                 timedOut: timedOut)
    }

    /// Reads until the program closes the pipe. Past the limit the rest is read and thrown away, so the program
    /// never blocks on a full pipe.
    private func drain(_ handle: FileHandle, into slot: Int) {
        var kept = Data()
        while true {
            let chunk = handle.availableData
            if chunk.isEmpty { break }
            if kept.count < ScriptJob.maxBytes { kept.append(chunk.prefix(ScriptJob.maxBytes - kept.count)) }
            lock.lock()
            collected[slot] = kept
            lock.unlock()
        }
    }
}
