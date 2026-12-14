import Foundation

/// Script commands: his own small programs in ~/.consigliere/commands, run by name from the box.
/// Port of `reference-js/scripts.js`; fixtures/scripts.json keeps the two in step. See docs/COMMANDS.md.
///
/// How a script command is held in memory: on disk (config.json) it is `"kind": "script"`, with `target` naming
/// the file. In memory it is a `.tool` whose target is "script:" plus that file name (see `CatalogEntry`), so
/// every `switch` over the kinds of entry in the app keeps working, and the tool registry finds the script
/// runner by the "script:" prefix. Saving writes `"kind": "script"` back.
public enum ScriptCommand {
    /// A tool target starting with this is one of his script commands: "script:weather.sh".
    public static let targetPrefix = "script:"
    /// A program that has not finished after this long is stopped.
    public static let timeoutMs = 5000
    /// Only this much of what it prints is read (in characters, counted as Unicode code points).
    public static let maxOutputChars = 20000
    /// His line: the first line it printed, cut to this length.
    public static let maxLineChars = 200
    /// At most this many rows on the chooser.
    public static let maxItems = 20
    /// A row's title and subtitle are cut to this length.
    public static let maxTitleChars = 120
    /// Preferences reach the program as environment variables called this, then the key in capitals.
    public static let envPrefix = "CONSIGLIERE_PREF_"
    static let outside = "only files inside the commands folder may run"

    // MARK: - What to run

    /// What to run: the file (relative to the commands folder) and the words that become its arguments.
    public struct Invocation: Equatable, Sendable {
        public let script: String
        public let arguments: [String]
        public let entry: String
    }

    /// The program and arguments for a call to a script command; nil when the call is for another tool.
    public static func invocation(for call: ToolCall) -> Invocation? {
        guard call.tool.hasPrefix(targetPrefix) else { return nil }
        let script = String(call.tool.dropFirst(targetPrefix.count))
        guard !script.isEmpty else { return nil }
        return Invocation(script: script, arguments: splitWords(call.argument ?? ""), entry: call.entry)
    }

    /// Words split at spaces, tabs and line breaks only, as `core.splitWords` does.
    public static func splitWords(_ text: String) -> [String] {
        return text.unicodeScalars.split(whereSeparator: isSpace).map { String(String.UnicodeScalarView($0)) }
    }

    // MARK: - What it printed

    /// One row of Alfred-style JSON: {"title", "subtitle", "arg"}.
    public struct Item: Equatable, Sendable {
        public let title: String
        public let subtitle: String
        /// What picking the row does: a web address opens, anything else is copied. Defaults to the title.
        public let arg: String

        public init(title: String, subtitle: String, arg: String) {
            self.title = title
            self.subtitle = subtitle
            self.arg = arg
        }
    }

    /// What the program printed, read.
    public enum Output: Equatable, Sendable {
        /// Rows for the chooser.
        case items([Item])
        /// Plain text: its first line is his line.
        case line(String)
        /// Nothing worth showing.
        case empty
        /// It hung, failed, or printed JSON that could not be read. The text says why, in a few words.
        case error(String)
    }

    /// A manifest's mode. A catalog entry has none: it shows a list whenever the output is JSON.
    public enum Mode: String, Equatable, Sendable {
        /// Never a list; what it printed is always read as plain text.
        case noView = "no-view"
        case list
    }

    public static func parseOutput(_ stdout: String, mode: Mode?) -> Output {
        var scalars = Array(stdout.unicodeScalars)
        let cut = scalars.count > maxOutputChars
        if cut { scalars = Array(scalars.prefix(maxOutputChars)) }
        let trimmed = trimSpace(String(String.UnicodeScalarView(scalars)))
        if trimmed.isEmpty { return .empty }
        if mode != .noView && trimmed.unicodeScalars.first == "{" { return parseItems(trimmed, cut: cut) }
        return .line(clip(firstLine(trimmed), maxLineChars))
    }

    private static func parseItems(_ text: String, cut: Bool) -> Output {
        guard let data = try? JSONValue.parse(text) else {
            return .error(cut ? "it printed too much" : "it printed broken JSON")
        }
        guard case .object(let object) = data, case .array(let rows)? = object["items"] else {
            return .error("its JSON has no \"items\" list")
        }
        var items: [Item] = []
        for row in rows {
            if items.count >= maxItems { break }
            guard case .object(let fields) = row, case .string(let rawTitle)? = fields["title"] else { continue }
            let title = trimSpace(rawTitle)
            if title.isEmpty { continue }
            var subtitle = ""
            if case .string(let raw)? = fields["subtitle"] { subtitle = trimSpace(raw) }
            var arg = title
            if case .string(let raw)? = fields["arg"], !trimSpace(raw).isEmpty { arg = trimSpace(raw) }
            items.append(Item(title: clip(title, maxTitleChars), subtitle: clip(subtitle, maxTitleChars), arg: arg))
        }
        return items.isEmpty ? .empty : .items(items)
    }

    /// How a run went, as the app saw it.
    public struct Run: Equatable, Sendable {
        public let exitCode: Int32
        public let stdout: String
        public let stderr: String
        public let timedOut: Bool

        public init(exitCode: Int32, stdout: String, stderr: String, timedOut: Bool) {
            self.exitCode = exitCode
            self.stdout = stdout
            self.stderr = stderr
            self.timedOut = timedOut
        }
    }

    /// A program that hung or failed gives an error with the first line of what it complained about.
    public static func outcome(_ run: Run, mode: Mode?) -> Output {
        if run.timedOut { return .error("it took longer than \(timeoutMs / 1000) seconds") }
        if run.exitCode != 0 {
            var why = firstLine(run.stderr)
            if why.isEmpty { why = firstLine(run.stdout) }
            return .error(why.isEmpty ? "it stopped with code \(run.exitCode)" : clip(why, maxLineChars))
        }
        return parseOutput(run.stdout, mode: mode)
    }

    /// The line shown when a command did not work: "Weather: it took longer than 5 seconds".
    public static func failureLine(name: String, text: String) -> String {
        return "\(name): \(text)"
    }

    /// What picking a row does.
    public enum Choice: Equatable, Sendable {
        case openURL(String)
        case copy(String)
    }

    public static func choose(_ item: Item) -> Choice {
        let lower = item.arg.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") { return .openURL(item.arg) }
        return .copy(item.arg)
    }

    // MARK: - The one safety check

    public enum PathCheck: Equatable, Sendable {
        /// Inside the commands folder: the real path, every symbolic link resolved.
        case allowed(String)
        case refused(String)
    }

    /// Is the file really inside the commands folder? `realpath` resolves every symbolic link and "..", or
    /// returns nil when nothing is there (`systemRealpath` in the app; a table in the tests).
    public static func checkPath(folder: String, target: String, realpath: (String) -> String?) -> PathCheck {
        let name = trimSpace(target)
        if name.isEmpty { return .refused("no file named") }
        if name.hasPrefix("/") || name.hasPrefix("~") || name.unicodeScalars.contains("\u{0}") { return .refused(outside) }
        let base = trimTrailingSlashes(folder)
        guard let top = realpath(base) else { return .refused("there is no commands folder") }
        guard let real = realpath(base + "/" + name) else { return .refused("no file called \(name) in the commands folder") }
        guard real.hasPrefix(trimTrailingSlashes(top) + "/") else { return .refused(outside) }
        return .allowed(real)
    }

    /// The system's realpath(3): the real location of a file, or nil when there is none.
    public static func systemRealpath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    // MARK: - Text helpers (spaces, tabs and line breaks only, like the JavaScript)

    static func isSpace(_ scalar: Unicode.Scalar) -> Bool {
        return scalar == " " || scalar == "\t" || scalar == "\r" || scalar == "\n"
    }

    static func trimSpace(_ text: String) -> String {
        let scalars = text.unicodeScalars
        guard let start = scalars.firstIndex(where: { !isSpace($0) }),
              let end = scalars.lastIndex(where: { !isSpace($0) }) else { return "" }
        return String(scalars[start...end])
    }

    /// Cut to `max` code points, the last one an ellipsis.
    static func clip(_ text: String, _ max: Int) -> String {
        let scalars = Array(text.unicodeScalars)
        guard scalars.count > max else { return text }
        return String(String.UnicodeScalarView(scalars.prefix(max - 1))) + "…"
    }

    /// The first line that is not blank, trimmed; "" when there is none.
    static func firstLine(_ text: String) -> String {
        for line in text.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = trimSpace(String(String.UnicodeScalarView(line)))
            if !trimmed.isEmpty { return trimmed }
        }
        return ""
    }

    private static func trimTrailingSlashes(_ path: String) -> String {
        var path = path
        while path.hasSuffix("/") { path.removeLast() }
        return path
    }
}

extension CatalogEntry {
    /// A script command: one of his own programs in ~/.consigliere/commands. `file` is relative to that folder.
    public static func script(name: String, display: String? = nil, aliases: [String] = [], file: String,
                              takesWords: Bool = false) -> CatalogEntry {
        return CatalogEntry(name: name, display: display, aliases: aliases, kind: .tool,
                            target: ScriptCommand.targetPrefix + file, takesWords: takesWords)
    }

    /// True for his own script commands (kept in memory as tools; see `ScriptCommand`).
    public var isScript: Bool {
        return kind == .tool && target.hasPrefix(ScriptCommand.targetPrefix)
    }

    /// The file a script command runs, relative to the commands folder; nil for anything else.
    public var scriptFile: String? {
        return isScript ? String(target.dropFirst(ScriptCommand.targetPrefix.count)) : nil
    }
}

/// Any JSON value, read strictly (true is never a number), so a manifest or a program's output is checked
/// the way JavaScript's JSON.parse sees it.
enum JSONValue: Equatable, Decodable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    static func parse(_ text: String) throws -> JSONValue {
        return try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
    }
}
