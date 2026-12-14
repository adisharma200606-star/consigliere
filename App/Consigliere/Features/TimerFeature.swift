import AppKit
import ConsigliereCore

/// The one timer: "timer 10", the face where a length is picked, pause, more time, stop.
///
/// Timers go to the Mac's Clock app when its shortcuts exist (see ClockTimer.swift); otherwise, or when the
/// shortcut fails, this counts down itself and shows the small ring beside the notch.
@MainActor
final class TimerFeature {
    private let stage: Stage
    private var model: NotchModel { stage.model }

    private var countdown: CountdownTimer?
    private var ticker: Timer?
    /// The whole length asked for (plus any time added), which the ring is measured against.
    private var totalMs = 0
    /// Time left when the timer was paused; nil while it runs.
    private var pausedLeftMs: Int?
    /// The job the running timer belongs to, so its end can ask "done?".
    private var jobID: String?

    /// A job's timer ran out. Returns true when the jobs took care of it (by asking "done?"); otherwise the
    /// ordinary "time's up" line is said. Set by the Brain.
    var onJobTimeUp: (String) -> Bool = { _ in false }

    private static let clockFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    init(stage: Stage) {
        self.stage = stage
    }

    /// True while Consigliere's own countdown runs (a Clock app timer is invisible to it).
    var isRunning: Bool { countdown != nil }

    /// "timer", "timer 10", "timer 1h30", "timer stop".
    func command(_ argument: String?, entry: String) {
        let words = (argument ?? "").trimmingCharacters(in: .whitespaces)

        if words.isEmpty {
            // Just "timer": the running one if there is one, otherwise the face where a length is picked.
            if countdown != nil { show() } else { showSetup() }
            return
        }
        if CountdownTimer.isStopWord(words) {
            if countdown != nil {
                stop()
            } else if ClockTimer.canStop {
                // The timer is the Clock app's; Consigliere cannot see whether one is running, so it just asks.
                ClockTimer.stop { _ in }
                stage.sounds.play(.close)
                stage.showLine(category: "timer_stopped", target: nil, hold: 1.8)
            } else if ClockTimer.canStart {
                // Timers go to the Clock app, but there is no stop shortcut (the Mac's Shortcuts may have no
                // Cancel Timer action). Say where to stop it rather than wrongly saying none is running.
                stage.showLine(category: "open_tool", target: nil, text: "Stop it from the clock in the menu bar.", hold: 2.4)
            } else {
                stage.showLine(category: "open_tool", target: nil, text: "No timer running.", hold: 2)
            }
            return
        }
        guard let seconds = DurationParser.parse(words) else {
            stage.refuse("I could not read “\(words)” as a time.", hold: 2.6)
            return
        }

        startAny(seconds: seconds)
        stage.showLine(category: "open_tool", target: entry)
    }

    /// The Clock app's timer when its shortcut exists (it shows in the menu bar and rings by itself); otherwise,
    /// or if the shortcut fails, Consigliere's own timer beside the notch. See ClockTimer.swift.
    private func startAny(seconds: Int) {
        guard ClockTimer.canStart else {
            begin(seconds: seconds)
            return
        }
        // One timer at a time: a fallback timer still running gives way to the Clock one.
        cancel()
        ClockTimer.start(seconds: seconds) { [weak self] ok in
            if !ok { self?.begin(seconds: seconds) }
        }
    }

    /// Starts the one timer. `job` is the job it belongs to, if any: its end then asks whether the job is done.
    func begin(seconds: Int, job: String? = nil) {
        cancel()
        countdown = CountdownTimer(seconds: seconds, nowMs: SystemClock.nowMs())
        jobID = job
        totalMs = seconds * 1000
        refresh()
        startTicker()
    }

    private func startTicker() {
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    // The face where a length is picked, like the Mac's own Clock: no typing "timer 20".

    private func showSetup() {
        stage.cancelAutoClose()
        let last = UserDefaults.standard.integer(forKey: "consigliere.lastTimerSeconds")
        model.timerSetupSeconds = last > 0 ? last : 600
        model.screen = .timer
        // It takes the keyboard so Enter starts it and the arrows change it.
        stage.controller.open(takeKeyboard: true)
    }

    func setSetup(_ seconds: Int) {
        model.timerSetupSeconds = max(60, min(24 * 3600, seconds))
    }

    func startFromSetup() {
        guard countdown == nil, model.screen == .timer else { return }
        let seconds = model.timerSetupSeconds
        UserDefaults.standard.set(seconds, forKey: "consigliere.lastTimerSeconds")
        startAny(seconds: seconds)
        stage.showLine(category: "open_tool", target: "timer")
    }

    /// Pause keeps the time left and stops the clock; resume starts a fresh countdown of exactly that much.
    func pauseOrResume() {
        guard let running = countdown else { return }
        let now = SystemClock.nowMs()
        if let left = pausedLeftMs {
            countdown = CountdownTimer(seconds: (left + 999) / 1000, nowMs: now)
            pausedLeftMs = nil
            model.timerPaused = false
            refresh()
            startTicker()
        } else {
            pausedLeftMs = running.status(nowMs: now).remainingMs
            ticker?.invalidate()
            ticker = nil
            model.timerPaused = true
            model.timerEnds = "paused"
        }
        stage.closeAfter(8)
    }

    private func refresh() {
        guard let countdown = countdown else { return }
        // While paused nothing moves; the screen keeps showing what was left.
        guard pausedLeftMs == nil else { return }
        let status = countdown.status(nowMs: SystemClock.nowMs())
        model.timerText = status.text
        // The ring is measured against the whole length asked for, so pausing or adding time never makes it jump back to full.
        model.timerFraction = totalMs > 0 ? min(1, Double(status.remainingMs) / Double(totalMs)) : status.fraction
        let ends = Date().addingTimeInterval(Double(status.remainingMs) / 1000)
        model.timerEnds = "ends " + TimerFeature.clockFormatter.string(from: ends)
        if status.done {
            let job = jobID
            cancel()
            stage.sounds.play(.timerDone)
            if let id = job, onJobTimeUp(id) { return }
            stage.showLine(category: "timer_done", target: nil, alwaysSpeak: true, hold: 3)
        }
    }

    /// The timer's own screen, with Stop and more time.
    func show() {
        guard countdown != nil else { return }
        stage.cancelAutoClose()
        refresh()
        model.screen = .timer
        stage.controller.open(takeKeyboard: false)
        stage.closeAfter(8)
    }

    func stop() {
        guard countdown != nil else { return }
        cancel()
        stage.sounds.play(.close)
        stage.showLine(category: "timer_stopped", target: nil, hold: 1.8)
    }

    func addTime(_ seconds: Int) {
        guard let timer = countdown else { return }
        totalMs += seconds * 1000
        if let left = pausedLeftMs {
            // Paused: the extra time goes onto what was left, and the clock stays stopped.
            pausedLeftMs = left + seconds * 1000
            model.timerText = CountdownTimer.format(remainingMs: left + seconds * 1000)
            model.timerFraction = min(1, Double(left + seconds * 1000) / Double(max(1, totalMs)))
        } else {
            countdown = timer.adding(seconds: seconds, nowMs: SystemClock.nowMs())
            refresh()
        }
        stage.closeAfter(8)
        stage.speak("timer_extended")
    }

    /// Stops the timer quietly, if it belongs to this job (the job was ticked off, skipped or deleted).
    func cancel(ifJob id: String) {
        if jobID == id { cancel() }
    }

    /// Stops the timer quietly: no sound, no line.
    func cancel() {
        ticker?.invalidate()
        ticker = nil
        countdown = nil
        jobID = nil
        totalMs = 0
        pausedLeftMs = nil
        model.timerPaused = false
        model.timerEnds = ""
        model.timerText = nil
        model.timerFraction = 0
    }
}
