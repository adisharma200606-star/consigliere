import ConsigliereCore

// Tools for keeping things: notes, reminders, and getting something back from the stash.

/// "note buy strings", or "note" for the notes made here.
struct NoteTool: Tool {
    let capture: CaptureFeature
    let name = "note"
    func subtitle(searching: Bool) -> String { searching ? "Apple Notes" : "your notes" }
    func run(_ call: ToolCall) { capture.note(call.argument, entry: call.entry) }
}

/// "remind me to call mom tomorrow at 5", or "reminder" for what is coming up.
struct ReminderTool: Tool {
    let capture: CaptureFeature
    let name = "reminder"
    func subtitle(searching: Bool) -> String { searching ? "Apple Reminders" : "coming up" }
    func run(_ call: ToolCall) { capture.reminder(call.argument, entry: call.entry) }
}

/// "bored": one saved thing comes back, like a click on the notch.
struct PullTool: Tool {
    let capture: CaptureFeature
    let name = "pull"
    func subtitle(searching: Bool) -> String { "your stash" }
    func run(_ call: ToolCall) { capture.pull(fromBox: true) }
}
