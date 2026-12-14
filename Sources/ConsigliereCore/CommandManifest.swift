import Foundation

/// A command that is a folder, ~/.consigliere/commands/<folder>/, holding manifest.json (borrowed from Raycast):
///
///     { "name": "Weather", "aliases": ["w"], "takesWords": true, "mode": "list", "run": "weather.sh",
///       "preferences": [{ "key": "city", "title": "City", "type": "text", "default": "Berlin" }] }
///
/// Port of `parseManifest`, `manifestEntry` and `prefEnv` in `reference-js/scripts.js`. See docs/COMMANDS.md.
public struct CommandManifest: Equatable, Sendable {
    public enum PreferenceType: String, Equatable, Sendable {
        case text, password, checkbox
    }

    /// One setting the command asks for. Its value reaches the program as CONSIGLIERE_PREF_<KEY>.
    public struct Preference: Equatable, Sendable {
        public let key: String
        public let title: String
        public let type: PreferenceType
        /// As text; a checkbox's is "true" or "false".
        public let defaultValue: String
    }

    /// The folder's name inside the commands folder.
    public let folder: String
    /// Lower case, for matching ("weather now").
    public let name: String
    /// As written in the manifest, for showing ("Weather Now").
    public let display: String
    public let aliases: [String]
    public let takesWords: Bool
    public let mode: ScriptCommand.Mode
    /// The program, relative to the command's own folder.
    public let run: String
    public let preferences: [Preference]

    /// A manifest read, or the reason it was refused (in words he can act on).
    public enum Parsed: Equatable, Sendable {
        case ok(CommandManifest)
        case problem(String)
    }

    public static func parse(_ text: String, folder: String) -> Parsed {
        guard let data = try? JSONValue.parse(text) else { return .problem("manifest.json is not valid JSON") }
        guard case .object(let fields) = data else { return .problem("manifest.json must be one object") }
        guard case .string(let rawName)? = fields["name"], !ScriptCommand.trimSpace(rawName).isEmpty else {
            return .problem("\"name\" is missing")
        }
        let display = ScriptCommand.trimSpace(rawName)

        var aliases: [String] = []
        if let value = fields["aliases"] {
            guard case .array(let list) = value else { return .problem("\"aliases\" must be a list of words") }
            var words: [String] = []
            for item in list {
                guard case .string(let word) = item else { return .problem("\"aliases\" must be a list of words") }
                words.append(word)
            }
            aliases = words.map(ScriptCommand.trimSpace).filter { !$0.isEmpty }.map { $0.lowercased() }
        }

        var takesWords = false
        if let value = fields["takesWords"] {
            guard case .bool(let flag) = value else { return .problem("\"takesWords\" must be true or false") }
            takesWords = flag
        }

        var mode = ScriptCommand.Mode.noView
        if let value = fields["mode"] {
            guard case .string(let raw) = value, let known = ScriptCommand.Mode(rawValue: raw) else {
                return .problem("\"mode\" must be \"no-view\" or \"list\"")
            }
            mode = known
        }

        guard case .string(let rawRun)? = fields["run"], !ScriptCommand.trimSpace(rawRun).isEmpty else {
            return .problem("\"run\" is missing")
        }
        let run = ScriptCommand.trimSpace(rawRun)
        if run.hasPrefix("/") || run.hasPrefix("~") || run.split(separator: "/", omittingEmptySubsequences: false).contains("..") {
            return .problem("\"run\" must name a file in the command's own folder")
        }

        var preferences: [Preference] = []
        if let value = fields["preferences"] {
            guard case .array(let list) = value else { return .problem("\"preferences\" must be a list") }
            var seen = Set<String>()
            for (index, item) in list.enumerated() {
                let which = "preference \(index + 1)"
                guard case .object(let p) = item else { return .problem("\(which) must be an object") }
                guard case .string(let key)? = p["key"], isKey(key) else {
                    return .problem("\(which) needs a \"key\" made of letters, digits and _")
                }
                guard seen.insert(key.uppercased()).inserted else { return .problem("two preferences are called \(key)") }
                var type = PreferenceType.text
                if let raw = p["type"] {
                    guard case .string(let name) = raw, let known = PreferenceType(rawValue: name) else {
                        return .problem("\(key): \"type\" must be text, password or checkbox")
                    }
                    type = known
                }
                var title = key
                if case .string(let raw)? = p["title"], !ScriptCommand.trimSpace(raw).isEmpty { title = ScriptCommand.trimSpace(raw) }
                var defaultValue: String
                if type == .checkbox {
                    defaultValue = "false"
                    if let given = p["default"] {
                        guard case .bool(let on) = given else { return .problem("\(key): \"default\" must be true or false") }
                        defaultValue = on ? "true" : "false"
                    }
                } else {
                    defaultValue = ""
                    if let given = p["default"] {
                        guard case .string(let text) = given else { return .problem("\(key): \"default\" must be text") }
                        defaultValue = text
                    }
                }
                preferences.append(Preference(key: key, title: title, type: type, defaultValue: defaultValue))
            }
        }

        return .ok(CommandManifest(folder: folder, name: display.lowercased(), display: display, aliases: aliases,
                                   takesWords: takesWords, mode: mode, run: run, preferences: preferences))
    }

    /// Letters, digits and _, starting with a letter: something that can be part of an environment variable.
    private static func isKey(_ key: String) -> Bool {
        let scalars = Array(key.unicodeScalars)
        guard let first = scalars.first, first.isASCII, first.properties.isAlphabetic else { return false }
        return scalars.allSatisfy { $0.isASCII && ($0.properties.isAlphabetic || ("0"..."9").contains($0) || $0 == "_") }
    }

    /// The catalog entry it becomes: the box matches it like any of his things.
    public var entry: CatalogEntry {
        return .script(name: name, display: display, aliases: aliases, file: folder + "/" + run, takesWords: takesWords)
    }

    /// The environment variables for a run: CONSIGLIERE_PREF_<KEY> for every preference, from `values` (by key,
    /// as text) or else the default. A checkbox is always "true" or "false".
    public func environment(values: [String: String]) -> [String: String] {
        var env: [String: String] = [:]
        for preference in preferences {
            var value = values[preference.key] ?? preference.defaultValue
            if preference.type == .checkbox { value = value == "true" ? "true" : "false" }
            env[ScriptCommand.envPrefix + preference.key.uppercased()] = value
        }
        return env
    }

    /// Where a password-type value is kept in the Keychain (under the app's usual service), so it never
    /// touches a file: "command:<folder>:<key>".
    public static func keychainAccount(folder: String, key: String) -> String {
        return "command:\(folder):\(key)"
    }

    /// One row a settings page can show for a preference: what it is called and what it is set to now.
    public struct Field: Equatable, Sendable {
        public let command: String
        public let folder: String
        public let key: String
        public let title: String
        public let type: PreferenceType
        public let value: String
    }

    /// Every preference with its current value (`values`) or its default, for a settings page.
    public func fields(values: [String: String]) -> [Field] {
        return preferences.map { preference in
            Field(command: display, folder: folder, key: preference.key, title: preference.title,
                  type: preference.type, value: values[preference.key] ?? preference.defaultValue)
        }
    }
}
