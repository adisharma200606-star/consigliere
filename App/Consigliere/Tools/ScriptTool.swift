import AppKit
import ConsigliereCore

/// Runs his own commands from ~/.consigliere/commands (docs/COMMANDS.md). Registered for every target that
/// starts with "script:", rather than under one name.
///
/// What the program prints decides what he shows: a list of rows (Alfred-style JSON) on the chooser, else its
/// first line as his line, else an ordinary line. A program that fails or takes longer than 5 seconds gives a
/// short reason instead. The notch never waits for it: it runs off the main thread.
struct ScriptTool: Tool {
    let stage: Stage
    let commands: CommandLibrary
    /// Not looked up by name (see `Toolbox`); kept because every tool has one.
    let name = "script"

    func subtitle(searching: Bool) -> String { "your command" }

    func run(_ call: ToolCall) {
        let shown = stage.searchable.first { $0.name == call.entry }?.shownName ?? call.entry
        guard let invocation = ScriptCommand.invocation(for: call) else {
            stage.refuse(ScriptCommand.failureLine(name: shown, text: "no file named"), hold: 3)
            return
        }
        let folder = CommandLibrary.folder
        // The one safety check: only files really inside the commands folder run, symbolic links resolved.
        let program: String
        switch ScriptCommand.checkPath(folder: folder.path, target: invocation.script, realpath: ScriptCommand.systemRealpath) {
        case .refused(let problem):
            stage.refuse(ScriptCommand.failureLine(name: shown, text: problem), hold: 3)
            return
        case .allowed(let path):
            program = path
        }
        guard FileManager.default.isExecutableFile(atPath: program) else {
            stage.refuse(ScriptCommand.failureLine(name: shown, text: "it is not executable (chmod +x)"), hold: 3)
            return
        }

        let manifest = commands.manifest(forFile: invocation.script)
        let environment = ScriptRunner.environment(adding: commands.environment(for: manifest))
        // A plain script runs in the commands folder; a manifest command in its own folder, next to its files.
        let directory = manifest == nil ? folder : URL(fileURLWithPath: program).deletingLastPathComponent()
        let mode = manifest?.mode
        Task { @MainActor [stage] in
            let result = await ScriptRunner.run(URL(fileURLWithPath: program), arguments: invocation.arguments,
                                                directory: directory, environment: environment)
            ScriptTool.show(ScriptCommand.outcome(result, mode: mode), name: shown, entry: call.entry, stage: stage)
        }
    }

    private static func show(_ output: ScriptCommand.Output, name: String, entry: String, stage: Stage) {
        switch output {
        case .empty:
            stage.showLine(category: "open_tool", target: entry)
        case .line(let text):
            stage.showLine(category: "open_tool", target: entry, text: text)
        case .error(let problem):
            stage.refuse(ScriptCommand.failureLine(name: name, text: problem), hold: 3)
        case .items(let items):
            stage.cancelAutoClose()
            let rows = items.map { $0.subtitle.isEmpty ? $0.title : "\($0.title)  ·  \($0.subtitle)" }
            stage.choose(title: name, options: rows) { index in
                guard items.indices.contains(index) else { return }
                pick(items[index], stage: stage)
            }
            stage.controller.open(takeKeyboard: false)
            stage.closeAfter(30)
        }
    }

    /// A row was picked: a web address opens (first), anything else is copied.
    private static func pick(_ item: ScriptCommand.Item, stage: Stage) {
        switch ScriptCommand.choose(item) {
        case .openURL(let url):
            _ = Opener.openLink(url, profile: "personal", config: stage.config)

            stage.showLine(category: "open_site", target: nil)
        case .copy(let text):
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            let shown = text.count > 80 ? String(text.prefix(79)) + "…" : text
            stage.showLine(category: "open_tool", target: nil, text: "copied: \(shown)", hold: 2)

        }
    }
}
