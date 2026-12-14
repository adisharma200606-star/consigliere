import Foundation
import ConsigliereCore

extension Brain {
    /// Reads config.json at launch and brings it up to date before anything uses it.
    static func loadConfig() -> Config {
        let loaded = ConfigStore.load()
        var config = loaded.config
        if let problem = loaded.problem { NSLog("Consigliere: config problem, using defaults for now: \(problem)") }

        // Bring an existing config up to date with any built-in command added since it was first written
        // (config.json otherwise keeps whatever catalog it had on day one, forever — see CatalogMigration).
        let migrationState = CatalogMigrationStore.load()
        let migrated = CatalogMigration.merge(existing: config.catalog, defaults: DefaultCatalog.entries,
                                              alreadyOffered: Set(migrationState.offered))
        if migrated.catalog != config.catalog || migrated.offered != migrationState.offered.sorted() {
            let before = Set(config.catalog.map(\.name))
            let added = migrated.catalog.map(\.name).filter { !before.contains($0) }
            config.catalog = migrated.catalog
            CatalogMigrationStore.save(CatalogMigrationState(offered: migrated.offered))
            do {
                try ConfigStore.save(config)
                NSLog("Consigliere: added built-in commands to config.json: \(added)")
            } catch {
                NSLog("Consigliere: could not save config.json after adding built-ins: \(error)")
            }
        }

        // One time only: switch "He may fly out of the notch" back off. A version from 24 October 2026 turned it
        // on by default for a few hours, and a config saved then kept it on. Adi never wanted it on: he wants him
        // sitting by the notch when a job is due. After this runs once, the switch is his again.
        let roamResetKey = "consigliere.roamReset.2026-11"
        if !UserDefaults.standard.bool(forKey: roamResetKey) {
            UserDefaults.standard.set(true, forKey: roamResetKey)
            if config.character.roam {
                config.character.roam = false
                try? ConfigStore.save(config)
                NSLog("Consigliere: switched the fly-out setting back off (one time)")
            }
        }
        return config
    }
}
