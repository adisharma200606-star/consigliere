import ConsigliereCore

// Tools for the day's jobs and the diary.

/// "jobs read 30 min, duolingo by 10pm", or "jobs" for the checklist.
struct JobsTool: Tool {
    let jobs: JobsFeature
    let name = "jobs"
    func subtitle(searching: Bool) -> String { searching ? "the books" : "today's jobs" }
    func run(_ call: ToolCall) { jobs.command(call.argument) }
}

/// "done read", or "done" for the one job that was started.
struct DoneTool: Tool {
    let jobs: JobsFeature
    let name = "done"
    func subtitle(searching: Bool) -> String { "the books" }
    func run(_ call: ToolCall) { jobs.doneCommand(call.argument) }
}

/// "diary long day, good one", or "diary" to open today's note.
struct DiaryTool: Tool {
    let jobs: JobsFeature
    let name = "diary"
    func subtitle(searching: Bool) -> String { "apple notes" }
    func run(_ call: ToolCall) { jobs.diary(call.argument) }
}

/// "quiet": he stays in the notch until the job day ends.
struct QuietTool: Tool {
    let jobs: JobsFeature
    let name = "quiet"
    func subtitle(searching: Bool) -> String { "until tomorrow" }
    func run(_ call: ToolCall) { jobs.quietForToday() }
}
