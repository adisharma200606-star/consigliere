import Foundation
import XCTest
@testable import ConsigliereCore

/// The config migration must reproduce fixtures/config.json exactly, and an old config.json must load to
/// exactly what it did before the defaults became neutral.
final class ConfigMigrationTests: XCTestCase {

    private func fixture() throws -> [String: Any] {
        let data = try Data(contentsOf: Fixtures.directory.appendingPathComponent("config.json"))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func entries(_ json: Any?) throws -> [CatalogEntry] {
        let data = try JSONSerialization.data(withJSONObject: try XCTUnwrap(json))
        return try JSONDecoder().decode([CatalogEntry].self, from: data)
    }

    private func write(_ json: String) throws -> URL {
        let url = try temporaryDirectory().appendingPathComponent("config.json")
        try Data(json.utf8).write(to: url)
        return url
    }

    func testEveryGoldenCase() throws {
        let file = try fixture()
        XCTAssertEqual(file["currentVersion"] as? Int, ConfigMigration.currentVersion)
        let version0Catalog = try XCTUnwrap(file["version0Catalog"] as? [Any])
        let cases = try XCTUnwrap(file["cases"] as? [[String: Any]])
        XCTAssertGreaterThanOrEqual(cases.count, 10)
        for (index, c) in cases.enumerated() {
            let input = c["input"] as? [String: Any]   // NSNull (no file) becomes nil
            let output = ConfigMigration.migrate(input, version0Catalog: version0Catalog)
            XCTAssertEqual(output as NSDictionary, try XCTUnwrap(c["output"] as? NSDictionary), "case \(index)")
            // Twice is the same as once.
            XCTAssertEqual(ConfigMigration.migrate(output, version0Catalog: version0Catalog) as NSDictionary,
                           output as NSDictionary, "case \(index), migrated again")
        }
    }

    func testDefaultsAgreeWithTheReference() throws {
        let file = try fixture()
        XCTAssertEqual(ConfigMigration.version0Defaults as NSDictionary, try XCTUnwrap(file["version0Defaults"] as? NSDictionary))

        let neutral = try XCTUnwrap(file["neutralDefaults"] as? [String: Any])
        let fresh = Config()
        XCTAssertEqual(fresh.configVersion, ConfigMigration.currentVersion)
        XCTAssertEqual(fresh.browser, neutral["browser"] as? String)
        XCTAssertEqual(fresh.speechLocale, neutral["speechLocale"] as? String)
        XCTAssertEqual(fresh.gnani.language, (neutral["gnani"] as? [String: Any])?["language"] as? String)
        let jobs = try XCTUnwrap(neutral["jobs"] as? [String: Any])
        XCTAssertEqual(fresh.jobs.openListAt, jobs["openListAt"] as? String)
        XCTAssertEqual(fresh.jobs.groups, jobs["groups"] as? [String])
        XCTAssertEqual(fresh.jobs.smart, jobs["smart"] as? Bool)

        XCTAssertEqual(DefaultCatalog.entries, try entries(file["catalog"]), "run scripts/gen_default_catalog.py")
        XCTAssertEqual(DefaultCatalog.version0, try entries(file["version0Catalog"]), "run scripts/gen_default_catalog.py")
        XCTAssertEqual(try entries(ConfigMigration.version0CatalogJSON), DefaultCatalog.version0, "pinned entries decode back unchanged")
    }

    func testAnOldConfigLoadsExactlyAsBeforeAndIsWrittenBackOnce() throws {
        let url = try write(#"{ "speak": false, "jobs": { "bedtime": "23:00" } }"#)
        let config = ConfigStore.load(from: url).config
        XCTAssertEqual(config.browser, Config.searchBrowser)
        XCTAssertEqual(config.speechLocale, "en-IN")
        XCTAssertEqual(config.gnani, GnaniConfig(language: "en-IN"))
        XCTAssertEqual(config.jobs, JobsConfig(bedtime: "23:00", openListAt: "10:00", groups: ["work", "general"], smart: true))
        XCTAssertEqual(config.catalog, DefaultCatalog.version0)
        XCTAssertFalse(config.speak, "his own value stays")
        XCTAssertEqual(config.configVersion, ConfigMigration.currentVersion)

        let written = try Data(contentsOf: url)
        let raw = try XCTUnwrap(JSONSerialization.jsonObject(with: written) as? [String: Any])
        XCTAssertEqual(raw["configVersion"] as? Int, ConfigMigration.currentVersion, "pinned once, on disk")
        XCTAssertEqual(ConfigStore.load(from: url).config, config, "and it loads the same next time")
        XCTAssertEqual(try Data(contentsOf: url), written, "without being written again")
    }

    func testAnOldConfigThatChoseEverythingKeepsItsChoices() throws {
        let url = try write(#"""
        { "browser": "com.brave.Browser", "speechLocale": "en-GB", "gnani": { "language": "hi-IN,en-IN" },
          "jobs": { "openListAt": "", "groups": [], "smart": false },
          "catalog": [ { "name": "reddit", "kind": "site", "target": "https://www.reddit.com" } ] }
        """#)
        let config = ConfigStore.load(from: url).config
        XCTAssertTrue(config.usesBrave)
        XCTAssertEqual(config.speechLocale, "en-GB")
        XCTAssertEqual(config.gnani.language, "hi-IN,en-IN")
        XCTAssertEqual(config.jobs.openListAt, "")
        XCTAssertEqual(config.jobs.groups, [])
        XCTAssertFalse(config.jobs.smart)
        XCTAssertEqual(config.catalog.map { $0.name }, ["reddit"])
    }

    func testANewInstallGetsTheNeutralDefaults() throws {
        let url = try temporaryDirectory().appendingPathComponent("config.json")
        let config = ConfigStore.load(from: url).config
        XCTAssertEqual(config, Config())
        XCTAssertTrue(config.usesDefaultBrowser)
        XCTAssertEqual(config.speechLocale, "")
        XCTAssertEqual(config.jobs.groups, [])
        XCTAssertFalse(config.jobs.smart)
        XCTAssertFalse(config.catalog.contains { $0.name == "steam" })
        XCTAssertEqual(ConfigStore.load(from: url).config, config, "and it reads back the same")
    }

    func testACurrentConfigIsNotPinnedOrRewritten() throws {
        let url = try write(#"{ "configVersion": 1 }"#)
        let before = try Data(contentsOf: url)
        let config = ConfigStore.load(from: url).config
        XCTAssertEqual(config, Config(), "its missing keys mean the new defaults")
        XCTAssertEqual(try Data(contentsOf: url), before)
    }

    func testVersionNumbers() {
        XCTAssertEqual(ConfigMigration.version(of: [:]), 0)
        XCTAssertEqual(ConfigMigration.version(of: ["configVersion": 1]), 1)
        XCTAssertEqual(ConfigMigration.version(of: ["configVersion": "1"]), 0)
        XCTAssertEqual(ConfigMigration.version(of: ["configVersion": true]), 0, "a JSON true is not a version")
        XCTAssertEqual(ConfigMigration.version(of: ["configVersion": 1.5]), 0)
        XCTAssertEqual(ConfigMigration.version(of: ["configVersion": -2]), 0)
        XCTAssertEqual(ConfigMigration.version(of: ["configVersion": NSNull()]), 0)
    }

    func testSpeechLocaleFallsBackToTheMacs() {
        XCTAssertEqual(Config().resolvedSpeechLocale(systemLocale: "en_GB"), "en-GB")
        XCTAssertEqual(Config().resolvedSpeechLocale(systemLocale: "de_DE@rg=chzzzz"), "de-DE")
        XCTAssertEqual(Config().resolvedSpeechLocale(systemLocale: ""), "en-US")
        XCTAssertEqual(Config(speechLocale: "en-IN").resolvedSpeechLocale(systemLocale: "en_US"), "en-IN")
    }
}
