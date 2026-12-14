import Foundation

/// One use of a built-in tool: which tool, the words typed with it, and the catalog entry it came from.
/// "timer 10" arrives as tool "timer", argument "10", entry "timer".
public struct ToolCall: Equatable, Sendable {
    /// The catalog entry's target: "timer", "note", "playpause", or "script:weather" for a script command.
    public let tool: String
    /// The words typed with the name, exactly as the matcher handed them over; nil when there were none.
    public let argument: String?
    /// The catalog entry's name, for counting use and for picking a line about it.
    public let entry: String

    public init(tool: String, argument: String?, entry: String) {
        self.tool = tool
        self.argument = argument
        self.entry = entry
    }

    /// The tool in a plan. Nil when the plan opens a site, an app or a folder, or asks a question.
    public init?(_ plan: ActionPlan) {
        guard case .openTool(let tool, let argument, let entry) = plan else { return nil }
        self.init(tool: tool, argument: argument, entry: entry)
    }

    /// The words, without spaces around them; "" when there are none.
    public var words: String {
        return (argument ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// True when something was typed with the name: "timer 10", not just "timer".
    public var hasWords: Bool {
        return !words.isEmpty
    }
}

/// Finds the tool for a catalog entry's target, so adding a tool means registering it, not editing a `switch`.
///
/// Generic over what a tool is, so the looking-up can be tested here without the app. In the app the
/// handlers are `any Tool` (App/Consigliere/Tools/Tool.swift).
public struct ToolRegistry<Handler> {
    private var named: [String: Handler] = [:]
    /// Tools that answer to every target starting with a prefix, longest prefix first.
    private var prefixed: [(prefix: String, handler: Handler)] = []

    public init() {}

    /// Registers a tool under one exact target name. Names are matched exactly, as they are written in the
    /// catalog ("timer", never "Timer"). Returns false, and keeps the first one, when the name is taken or empty.
    @discardableResult
    public mutating func register(_ handler: Handler, as name: String) -> Bool {
        guard !name.isEmpty, named[name] == nil else { return false }
        named[name] = handler
        return true
    }

    /// Registers a tool for every target that starts with `prefix` ("script:" catches "script:weather").
    /// Returns false, and keeps the first one, when the prefix is taken or empty.
    @discardableResult
    public mutating func register(_ handler: Handler, prefix: String) -> Bool {
        guard !prefix.isEmpty, !prefixed.contains(where: { $0.prefix == prefix }) else { return false }
        prefixed.append((prefix, handler))
        prefixed.sort { $0.prefix.count > $1.prefix.count }
        return true
    }

    /// The tool for a target: an exact name first, then the longest prefix that fits. Nil when nothing fits.
    public func handler(for target: String) -> Handler? {
        if let exact = named[target] { return exact }
        return prefixed.first { target.hasPrefix($0.prefix) && target.count > $0.prefix.count }?.handler
    }

    /// Every exact name registered, sorted.
    public var names: [String] {
        return named.keys.sorted()
    }
}
