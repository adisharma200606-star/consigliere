import ConsigliereCore

// Tools that belong to no bigger feature: the timer's name in the box, flipping the screen, and the two windows.

/// "timer", "timer 10", "10 min timer", "timer stop".
struct TimerTool: Tool {
    let timer: TimerFeature
    let name = "timer"
    func subtitle(searching: Bool) -> String { "in the notch" }
    func run(_ call: ToolCall) { timer.command(call.argument, entry: call.entry) }
}

/// "flip" turns the screen upside down, "flip 90" and "flip 270" put it on its side; each again puts it back.
/// (Adi, 15 Dec 2026: back in the defaults for everyone, "it'll be a fun thing, not just 180".)
struct FlipTool: Tool {
    let stage: Stage
    /// How far round: 180 for "flip", 90 or 270 for the sideways ones.
    let angle: Int
    /// The catalog target: "flip", "flip90", "flip270".
    var name: String { angle == 180 ? "flip" : "flip\(angle)" }
    func subtitle(searching: Bool) -> String { "the screen" }

    func run(_ call: ToolCall) {
        stage.close()
        let entry = call.entry
        // Let the notch get out of the way before the whole screen turns. ScreenRotator then checks that
        // the screen really moved, trying other ways of asking if it did not (which can take a couple of
        // seconds with an HDMI screen plugged in), so the line is only said once it has actually turned.
        Task { @MainActor [stage, angle] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            let outcome = await ScreenRotator.toggle(to: angle)
            switch outcome {
            case .rotated:
                stage.speak("open_tool", target: entry)
            case .busy:
                break
            case .failed(let problem):
                stage.refuse(problem, hold: 6)
            }
        }
    }
}

/// "help" and "settings": the notch closes, then a window opens.
struct WindowTool: Tool {
    let name: String
    /// Its grey text in the box.
    let `where`: String
    let stage: Stage
    let show: () -> Void
    func subtitle(searching: Bool) -> String { self.where }

    func run(_ call: ToolCall) {
        stage.close()
        show()
    }
}
