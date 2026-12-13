import Foundation

/// Neutral defaults for strangers, without changing anything for an old config. Ported from
/// `reference-js/config.js`; fixtures/config.json keeps the two in step. See docs/CONFIG_MIGRATION.md.
///
/// The problem: a setting missing from config.json takes its default, and until 14 December 2026 the defaults
/// were Adi's own (his browser, Indian English, his two job folders). Editing a default would quietly change
/// every old config that never wrote that key down.
///
/// The fix: config.json carries `configVersion`. A file with no number (or an older one) was written by an
/// older build. Before it is decoded, every key whose default changed since then is written into it with the
/// OLD default, only where the key is missing, and the number is set to the current version. It works on the
/// raw JSON, not on `Config`, because by the time `Config` is decoded a missing key has already become the new
/// default and there is no way left to tell "missing" from "chosen".
public enum ConfigMigration {

    /// Bump this, and add a step below, whenever a default in `Config` changes.
    public static let currentVersion = 1

    /// What a missing key meant before configVersion existed (version 0). Only keys whose default changed.
    /// The catalog is pinned too, from `DefaultCatalog.version0`.
    public static let version0Defaults: [String: Any] = [
        "browser": Config.searchBrowser,
        "speechLocale": "en-IN",
        "gnani": ["language": "en-IN"],
        "jobs": ["openListAt": "10:00", "groups": ["work", "general"], "smart": true]
    ]

    /// Brings a parsed config.json up to the current version. `raw` nil means there is no file: a brand-new
    /// install, which gets only the version number (every other key takes the new neutral default).
    /// A config already at or past the current version comes back unchanged, so twice is the same as once.
    public static func migrate(_ raw: [String: Any]?, version0Catalog: [Any] = version0CatalogJSON) -> [String: Any] {
        guard let raw = raw else { return ["configVersion": currentVersion] }
        let from = version(of: raw)
        var config = raw
        if from >= currentVersion { return config }

        // Step to version 1 (14 December 2026): neutral defaults.
        if from < 1 {
            pin(&config, version0Defaults)
            if isMissing(config["catalog"]) { config["catalog"] = version0Catalog }
        }
        // The next step goes here: `if from < 2 { ... }`.

        config["configVersion"] = currentVersion
        return config
    }

    /// The version a parsed config says it is. No number, or anything but a whole number of 0 or more: 0.
    public static func version(of raw: [String: Any]) -> Int {
        // JSON true is an NSNumber too; its type code is "c" (a char), never used for a JSON number.
        guard let number = raw["configVersion"] as? NSNumber,
              String(cString: number.objCType) != "c" else { return 0 }
        let value = number.doubleValue
        guard value >= 0, value == value.rounded(), value <= Double(Int.max) else { return 0 }
        return Int(value)
    }

    /// `DefaultCatalog.version0` as plain JSON, the form the migration writes into a config.
    public static var version0CatalogJSON: [Any] {
        guard let data = try? JSONEncoder().encode(DefaultCatalog.version0),
              let array = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return [] }
        return array
    }

    /// Reads config.json's bytes: migrate, then decode. `migrated` says whether anything was pinned, so the
    /// caller knows to write the file back once (after that it is at the current version and stays put).
    public static func decode(_ data: Data) throws -> (config: Config, migrated: Bool) {
        guard let raw = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DecodingError.typeMismatch([String: Any].self, .init(codingPath: [], debugDescription: "config.json is not a JSON object"))
        }
        let migrated = migrate(raw)
        let config = try JSONDecoder().decode(Config.self, from: JSONSerialization.data(withJSONObject: migrated))
        return (config, version(of: raw) < currentVersion)
    }

    /// What an existing install runs on for now when its config.json cannot be read: the old defaults, as
    /// before, not the new neutral ones (a typo must not move his links to another browser).
    public static var fallbackForExistingInstall: Config {
        let data = (try? JSONSerialization.data(withJSONObject: migrate([:]))) ?? Data("{}".utf8)
        return (try? JSONDecoder().decode(Config.self, from: data)) ?? Config()
    }

    // MARK: - Pieces

    static func isMissing(_ value: Any?) -> Bool {
        guard let value = value else { return true }
        return value is NSNull
    }

    /// Writes each default into `target` where the key is missing, going into nested objects. A missing nested
    /// object is created; one that is there but is not an object is left alone (it would not load before either).
    static func pin(_ target: inout [String: Any], _ defaults: [String: Any]) {
        for (key, value) in defaults {
            if let nested = value as? [String: Any] {
                if isMissing(target[key]) { target[key] = [String: Any]() }
                if var child = target[key] as? [String: Any] {
                    pin(&child, nested)
                    target[key] = child
                }
            } else if isMissing(target[key]) {
                target[key] = value
            }
        }
    }
}
