import Foundation
import XCTest
@testable import ConsigliereCore

/// Script commands must reproduce fixtures/scripts.json (written by reference-js/scripts.test.js) exactly.
final class ScriptsTests: XCTestCase {

    private var fixture: [String: JSONValue] = [:]

    override func setUpWithError() throws {
        let data = try Data(contentsOf: Fixtures.directory.appendingPathComponent("scripts.json"))
        guard case .object(let object) = try JSONDecoder().decode(JSONValue.self, from: data) else {
            return XCTFail("scripts.json is not an object")
        }
        fixture = object
    }

    // MARK: helpers to read the fixture

    private func list(_ key: String) -> [[String: JSONValue]] {
        guard case .array(let items)? = fixture[key] else { return [] }
        return items.compactMap { if case .object(let object) = $0 { return object } else { return nil } }
    }

    private func text(_ value: JSONValue?) -> String? {
        if case .string(let s)? = value { return s }
        return nil
    }

    private func mode(_ value: JSONValue?) -> ScriptCommand.Mode? {
        return text(value).flatMap(ScriptCommand.Mode.init(rawValue:))
    }

    private func json(_ output: ScriptCommand.Output) -> JSONValue {
        switch output {
        case .empty: return .object(["type": .string("empty")])
        case .line(let line): return .object(["type": .string("line"), "text": .string(line)])
        case .error(let why): return .object(["type": .string("error"), "text": .string(why)])
        case .items(let items):
            return .object(["type": .string("items"), "items": .array(items.map {
                .object(["title": .string($0.title), "subtitle": .string($0.subtitle), "arg": .string($0.arg)])
            })])
        }
    }

    private func json(_ plan: ActionPlan?) -> JSONValue {
        guard let plan = plan else { return .null }
        if let call = ToolCall(plan), let run = ScriptCommand.invocation(for: call) {
            return .object(["type": .string("runScript"), "script": .string(run.script),
                            "args": .array(run.arguments.map(JSONValue.string)), "entry": .string(run.entry)])
        }
        switch plan {
        case .openURL(let url, let profile, let entry):
            return .object(["type": .string("openURL"), "url": .string(url), "profile": .string(profile), "entry": .string(entry)])
        case .openApp(let bundleID, let entry):
            return .object(["type": .string("openApp"), "bundleID": .string(bundleID), "entry": .string(entry)])
        case .openPath(let path, let entry):
            return .object(["type": .string("openPath"), "path": .string(path), "entry": .string(entry)])
        case .openTool(let tool, let argument, let entry):
            var object: [String: JSONValue] = ["type": .string("openTool"), "tool": .string(tool), "entry": .string(entry)]
            if let argument = argument { object["argument"] = .string(argument) }
            return .object(object)
        case .ask(let question):
            return .object(["type": .string("ask"), "question": .string(question)])
        }
    }

    // MARK: the tests

    func testLimitsMatchTheReference() {
        guard case .object(let limits)? = fixture["limits"] else { return XCTFail("no limits") }
        XCTAssertEqual(limits["timeoutMs"], .number(Double(ScriptCommand.timeoutMs)))
        XCTAssertEqual(limits["maxOutputChars"], .number(Double(ScriptCommand.maxOutputChars)))
        XCTAssertEqual(limits["maxLineChars"], .number(Double(ScriptCommand.maxLineChars)))
        XCTAssertEqual(limits["maxItems"], .number(Double(ScriptCommand.maxItems)))
        XCTAssertEqual(limits["maxTitleChars"], .number(Double(ScriptCommand.maxTitleChars)))
        XCTAssertEqual(text(fixture["envPrefix"]), ScriptCommand.envPrefix)
    }

    func testTheBoxRunsCommandsWithTheirWords() throws {
        let data = try Data(contentsOf: Fixtures.directory.appendingPathComponent("scripts.json"))
        struct File: Decodable { let catalog: [CatalogEntry] }
        let catalog = try JSONDecoder().decode(File.self, from: data).catalog
        XCTAssertTrue(catalog.contains { $0.isScript })
        let cases = list("plans")
        XCTAssertFalse(cases.isEmpty)
        for item in cases {
            let typed = text(item["typed"]) ?? ""
            let plan = ActionPlan.make(from: Matcher.match(typed, catalog: catalog, usage: [:]))
            XCTAssertEqual(json(plan), item["plan"], typed)
        }
    }

    func testOutputIsReadAsAListALineNothingOrAnError() {
        let cases = list("outputs")
        XCTAssertFalse(cases.isEmpty)
        for item in cases {
            let stdout = text(item["stdout"]) ?? ""
            XCTAssertEqual(json(ScriptCommand.parseOutput(stdout, mode: mode(item["mode"]))), item["result"], String(stdout.prefix(60)))
        }
    }

    func testHangsAndFailuresGiveAShortReason() {
        let cases = list("outcomes")
        XCTAssertFalse(cases.isEmpty)
        for item in cases {
            guard case .object(let run)? = item["run"], case .number(let code)? = run["exitCode"],
                  case .bool(let timedOut)? = run["timedOut"] else { return XCTFail("bad outcome case") }
            let result = ScriptCommand.outcome(ScriptCommand.Run(exitCode: Int32(code), stdout: text(run["stdout"]) ?? "",
                                                                 stderr: text(run["stderr"]) ?? "", timedOut: timedOut),
                                               mode: mode(item["mode"]))
            XCTAssertEqual(json(result), item["result"])
        }
        guard case .object(let failure)? = fixture["failure"] else { return XCTFail("no failure case") }
        XCTAssertEqual(ScriptCommand.failureLine(name: text(failure["name"]) ?? "", text: text(failure["text"]) ?? ""),
                       text(failure["line"]))
    }

    func testAPickedRowOpensOrCopies() {
        for item in list("choices") {
            let arg = text(item["arg"]) ?? ""
            let action: JSONValue
            switch ScriptCommand.choose(ScriptCommand.Item(title: "t", subtitle: "", arg: arg)) {
            case .openURL(let url): action = .object(["type": .string("openURL"), "url": .string(url)])
            case .copy(let copied): action = .object(["type": .string("copy"), "text": .string(copied)])
            }
            XCTAssertEqual(action, item["action"], arg)
        }
    }

    func testOnlyFilesInsideTheCommandsFolderRun() {
        guard case .object(let table)? = fixture["realpaths"] else { return XCTFail("no realpaths") }
        let realpath: (String) -> String? = { self.text(table[$0]) }
        let cases = list("paths")
        XCTAssertFalse(cases.isEmpty)
        for item in cases {
            let target = text(item["target"]) ?? ""
            let result: JSONValue
            switch ScriptCommand.checkPath(folder: text(item["folder"]) ?? "", target: target, realpath: realpath) {
            case .allowed(let path): result = .object(["ok": .bool(true), "path": .string(path)])
            case .refused(let problem): result = .object(["ok": .bool(false), "problem": .string(problem)])
            }
            XCTAssertEqual(result, item["result"], target)
        }
    }

    /// The real realpath, on real files: a symbolic link out of the folder is refused, one inside is fine.
    func testTheRealRealpathCatchesALinkOut() throws {
        let root = try temporaryDirectory()
        let folder = root.appendingPathComponent("commands", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let inside = folder.appendingPathComponent("hello.sh")
        try "#!/bin/sh\necho hi\n".write(to: inside, atomically: true, encoding: .utf8)
        let outsideFile = root.appendingPathComponent("secret.sh")
        try "#!/bin/sh\n".write(to: outsideFile, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(at: folder.appendingPathComponent("out"), withDestinationURL: outsideFile)
        try FileManager.default.createSymbolicLink(at: folder.appendingPathComponent("in"), withDestinationURL: inside)

        let check = { ScriptCommand.checkPath(folder: folder.path, target: $0, realpath: ScriptCommand.systemRealpath) }
        guard case .allowed(let path) = check("hello.sh") else { return XCTFail("hello.sh was refused") }
        XCTAssertTrue(path.hasSuffix("/commands/hello.sh"))
        guard case .allowed = check("in") else { return XCTFail("a link inside was refused") }
        XCTAssertEqual(check("out"), .refused(ScriptCommand.outside))
        XCTAssertEqual(check("../secret.sh"), .refused(ScriptCommand.outside))
        XCTAssertEqual(check("nothing.sh"), .refused("no file called nothing.sh in the commands folder"))
    }

    func testManifestsAreReadOrRefused() {
        let cases = list("manifests")
        XCTAssertFalse(cases.isEmpty)
        for item in cases {
            let source = text(item["text"]) ?? ""
            let result: JSONValue
            switch CommandManifest.parse(source, folder: text(item["folder"]) ?? "") {
            case .problem(let problem):
                result = .object(["ok": .bool(false), "problem": .string(problem)])
            case .ok(let m):
                let preferences: [JSONValue] = m.preferences.map {
                    .object(["key": .string($0.key), "title": .string($0.title), "type": .string($0.type.rawValue),
                             "default": .string($0.defaultValue)])
                }
                result = .object(["ok": .bool(true), "command": .object([
                    "folder": .string(m.folder), "name": .string(m.name), "display": .string(m.display),
                    "aliases": .array(m.aliases.map(JSONValue.string)), "takesWords": .bool(m.takesWords),
                    "mode": .string(m.mode.rawValue), "run": .string(m.run), "preferences": .array(preferences)
                ])])
            }
            XCTAssertEqual(result, item["result"], source)
        }
    }

    func testAManifestBecomesAnEntryThatSavesAsAScript() throws {
        guard case .object(let expected)? = fixture["entry"], let first = list("manifests").first,
              case .ok(let manifest) = CommandManifest.parse(text(first["text"]) ?? "", folder: text(first["folder"]) ?? "") else {
            return XCTFail("no manifest entry case")
        }
        let entry = manifest.entry
        XCTAssertTrue(entry.isScript)
        XCTAssertEqual(entry.name, text(expected["name"]))
        XCTAssertEqual(entry.display, text(expected["display"]))
        XCTAssertEqual(entry.scriptFile, text(expected["target"]))
        XCTAssertEqual(.bool(entry.takesWords), expected["takesWords"])
        XCTAssertEqual(.array(entry.aliases.map(JSONValue.string)), expected["aliases"])
        // On disk it is "kind": "script" with the plain file name, exactly as the JavaScript writes it.
        let saved = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(entry))
        guard case .object(let fields) = saved else { return XCTFail("not an object") }
        XCTAssertEqual(fields["kind"], .string("script"))
        XCTAssertEqual(fields["target"], expected["target"])
        XCTAssertEqual(try JSONDecoder().decode(CatalogEntry.self, from: JSONEncoder().encode(entry)), entry)
    }

    func testPreferencesBecomeEnvironmentVariables() {
        let cases = list("env")
        XCTAssertFalse(cases.isEmpty)
        for item in cases {
            guard case .ok(let manifest) = CommandManifest.parse(text(item["manifest"]) ?? "", folder: text(item["folder"]) ?? ""),
                  case .object(let rawValues)? = item["values"] else { return XCTFail("bad env case") }
            var values: [String: String] = [:]
            for (key, value) in rawValues { if let s = text(value) { values[key] = s } }
            let env = manifest.environment(values: values)
            XCTAssertEqual(.object(env.mapValues(JSONValue.string)), item["env"])
        }
    }

    // MARK: Swift-only details

    func testScriptEntriesLoadFromConfigAndKeepOtherKindsAsTheyWere() throws {
        let json = #"[{"name":"weather","kind":"script","target":"weather.sh","takesWords":true},{"name":"timer","kind":"tool","target":"timer"}]"#
        let entries = try JSONDecoder().decode([CatalogEntry].self, from: Data(json.utf8))
        XCTAssertEqual(entries[0].kind, .tool)
        XCTAssertEqual(entries[0].target, "script:weather.sh")
        XCTAssertEqual(entries[0].scriptFile, "weather.sh")
        XCTAssertFalse(entries[1].isScript)
        XCTAssertNil(entries[1].scriptFile)
        XCTAssertThrowsError(try JSONDecoder().decode(CatalogEntry.self, from: Data(#"{"name":"x","kind":"rocket","target":"y"}"#.utf8)))
    }

    func testInvocationsComeOnlyFromScriptTargets() {
        XCTAssertNil(ScriptCommand.invocation(for: ToolCall(tool: "timer", argument: "10", entry: "timer")))
        XCTAssertNil(ScriptCommand.invocation(for: ToolCall(tool: "script:", argument: nil, entry: "x")))
        XCTAssertEqual(ScriptCommand.invocation(for: ToolCall(tool: "script:todo/run.sh", argument: " buy  milk ", entry: "todo")),
                       ScriptCommand.Invocation(script: "todo/run.sh", arguments: ["buy", "milk"], entry: "todo"))
    }

    func testPasswordsHaveTheirOwnKeychainAccountAndFieldsShowCurrentValues() {
        XCTAssertEqual(CommandManifest.keychainAccount(folder: "weather", key: "apiToken"), "command:weather:apiToken")
        guard case .ok(let manifest) = CommandManifest.parse(
            #"{"name":"Weather","run":"w.sh","preferences":[{"key":"city","default":"Berlin"},{"key":"token","type":"password"}]}"#,
            folder: "weather") else { return XCTFail("did not parse") }
        let fields = manifest.fields(values: ["city": "Paris"])
        XCTAssertEqual(fields.map(\.value), ["Paris", ""])
        XCTAssertEqual(fields.map(\.type), [.text, .password])
        XCTAssertEqual(fields.first?.command, "Weather")
    }
}
