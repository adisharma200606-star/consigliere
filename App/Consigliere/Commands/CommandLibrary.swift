import Foundation
import ConsigliereCore

/// His own commands in ~/.consigliere/commands (docs/COMMANDS.md).
///
/// Two kinds live there:
///   - a single program, named by a catalog entry of kind "script" in config.json;
///   - a folder with a manifest.json. These are found here at launch and added to what the box matches.
///
/// Preferences a manifest asks for are kept per command: text and checkboxes in
/// ~/.consigliere/command-preferences.json, passwords in the Keychain (the app's usual service, account
/// "command:<folder>:<key>"), so a password never touches a file.
///
/// For a settings page: `fields` lists every preference with its current value, `set(_:folder:key:)` saves one,
/// `problems` lists manifests that could not be read and why, and `reload()` looks at the folder again.
@MainActor
final class CommandLibrary {
    /// A folder whose manifest could not be read.
    struct Problem: Equatable {
        let folder: String
        let problem: String
    }

    static var folder: URL {
        return ConsiglierePaths.configDirectory.appendingPathComponent("commands", isDirectory: true)
    }

    private static var preferencesFile: URL {
        return ConsiglierePaths.configDirectory.appendingPathComponent("command-preferences.json")
    }

    private(set) var manifests: [CommandManifest] = []
    private(set) var problems: [Problem] = []

    /// What the box matches: one entry per manifest command.
    var entries: [CatalogEntry] { manifests.map(\.entry) }

    /// Looks at the commands folder again. Quick: a few small files, read once at launch.
    func reload() {
        var found: [CommandManifest] = []
        var broken: [Problem] = []
        let folders = (try? FileManager.default.contentsOfDirectory(at: CommandLibrary.folder, includingPropertiesForKeys: [.isDirectoryKey],
                                                                      options: [.skipsHiddenFiles])) ?? []
        for url in folders.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { continue }
            let manifestURL = url.appendingPathComponent("manifest.json")
            guard let text = try? String(contentsOf: manifestURL, encoding: .utf8) else { continue }
            switch CommandManifest.parse(text, folder: url.lastPathComponent) {
            case .ok(let manifest): found.append(manifest)
            case .problem(let problem): broken.append(Problem(folder: url.lastPathComponent, problem: problem))
            }
        }
        manifests = found
        problems = broken
        for problem in broken { NSLog("Consigliere: commands/\(problem.folder)/manifest.json: \(problem.problem)") }
    }

    /// The manifest a script file belongs to ("todo/run.sh" belongs to the folder "todo"); nil for a plain script.
    func manifest(forFile file: String) -> CommandManifest? {
        return manifests.first { $0.folder + "/" + $0.run == file }
    }

    // MARK: - Preferences

    private func storedValues() -> [String: [String: String]] {
        return (try? JSONFile.read([String: [String: String]].self, from: CommandLibrary.preferencesFile)) ?? [:]
    }

    /// The values he set for one command, by key: text and checkboxes from the file, passwords from the Keychain.
    func values(for manifest: CommandManifest) -> [String: String] {
        var values = storedValues()[manifest.folder] ?? [:]
        for preference in manifest.preferences where preference.type == .password {
            values[preference.key] = AskClient.Keychain.read(account: CommandManifest.keychainAccount(folder: manifest.folder, key: preference.key))
        }
        return values
    }

    /// The CONSIGLIERE_PREF_ variables for a run.
    func environment(for manifest: CommandManifest?) -> [String: String] {
        guard let manifest = manifest else { return [:] }
        return manifest.environment(values: values(for: manifest))
    }

    /// Every preference of every command, with what it is set to now, for a settings page.
    var fields: [CommandManifest.Field] {
        return manifests.flatMap { $0.fields(values: values(for: $0)) }
    }

    /// Saves one preference. A checkbox's value is "true" or "false".
    func set(_ value: String, folder: String, key: String) {
        guard let preference = manifests.first(where: { $0.folder == folder })?.preferences.first(where: { $0.key == key }) else { return }
        if preference.type == .password {
            AskClient.Keychain.write(value, account: CommandManifest.keychainAccount(folder: folder, key: key))
            return
        }
        var stored = storedValues()
        stored[folder, default: [:]][key] = value
        do {
            try JSONFile.write(stored, to: CommandLibrary.preferencesFile)
        } catch {
            NSLog("Consigliere: could not save command preferences: \(error)")
        }
    }
}
