import ConsigliereCore

/// Something built into Consigliere that a catalog entry of kind "tool" names: "timer", "note", "pet".
///
/// To add a tool:
///   1. write a small struct that conforms to `Tool` (in this folder, next to its relatives);
///   2. add one line for it in `Toolbox.registry` below;
///   3. add its catalog entry to defaults/catalog.json (and run scripts/gen_default_catalog.py).
/// The Brain never needs to change: it looks the tool up by the entry's target and calls `run`.
@MainActor
protocol Tool {
    /// The catalog target it answers to: "timer".
    var name: String { get }
    /// The small grey text on the right of its row in the box: where it will "open".
    /// `searching` is true when words follow its name ("note buy strings").
    func subtitle(searching: Bool) -> String
    /// Do it. Rule 1: the action first; the line, the sound and the voice after.
    func run(_ call: ToolCall)
}

extension ToolRegistry where Handler == any Tool {
    /// Registers a tool under its own name.
    @MainActor
    mutating func register(_ tool: any Tool) {
        let name = tool.name
        if !register(tool, as: name) { assertionFailure("two tools are called \(name)") }
    }
}

/// Every built-in tool, in one list.
@MainActor
enum Toolbox {
    static func registry(timer: TimerFeature, capture: CaptureFeature, jobs: JobsFeature, music: MusicFeature,
                         character: CharacterFeature, scripts: ScriptTool,
                         stage: Stage, showTutorial: @escaping () -> Void, showSettings: @escaping () -> Void) -> ToolRegistry<any Tool> {
        var tools = ToolRegistry<any Tool>()
        tools.register(TimerTool(timer: timer))
        tools.register(NoteTool(capture: capture))
        tools.register(ReminderTool(capture: capture))
        tools.register(PullTool(capture: capture))
        for angle in [180, 90, 270] { tools.register(FlipTool(stage: stage, angle: angle)) }
        tools.register(WindowTool(name: "help", where: "the guide", stage: stage, show: showTutorial))
        tools.register(WindowTool(name: "settings", where: "settings", stage: stage, show: showSettings))
        tools.register(JobsTool(jobs: jobs))
        tools.register(DoneTool(jobs: jobs))
        tools.register(DiaryTool(jobs: jobs))
        tools.register(QuietTool(jobs: jobs))
        tools.register(MusicTool(music: music))
        tools.register(IpodTool(music: music))
        for control in MusicControlTool.names { tools.register(MusicControlTool(name: control, music: music)) }
        tools.register(PetTool(character: character))
        tools.register(HomeTool(character: character))
        // His own commands in ~/.consigliere/commands: every "script:..." target (docs/COMMANDS.md).
        tools.register(scripts, prefix: ScriptCommand.targetPrefix)
        return tools

    }
}
