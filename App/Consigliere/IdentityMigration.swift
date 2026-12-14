import Foundation
import Security

/// The name macOS knows the app by.
///
/// Until 14 December 2026 it was "com.adi.brochacho", from when the app was called Brochacho and was only ever
/// going to run on one Mac. That name has someone's first name and an old app name in it, which is wrong for an
/// app other people install, so it became a neutral one. Why this one: a reverse-DNS name should start with a
/// web address the maker really controls, so no other app can ever claim it. The project's GitHub page lives at
/// adisharma200606-star.github.io, which written backwards is "io.github.adisharma200606-star"; the release
/// feed in project.yml already points at that same GitHub account. A shorter "app.consigliere" would look
/// tidier but would claim the consigliere.app web address, which belongs to nobody here.
///
/// The same name is used for the bundle identifier (App/project.yml), the Keychain service the keys are filed
/// under, and (by macOS, automatically) the settings domain behind UserDefaults.standard.
enum AppIdentity {
    static let current = "io.github.adisharma200606-star.consigliere"
    /// The name before. Only IdentityMigration reads it.
    static let old = "com.adi.brochacho"
}

/// Carries everything filed under the old name over to the new one, once, first thing at launch.
///
/// Two things are filed under the app's name and would otherwise look empty to the renamed app:
///   - the Keychain items (the Ollama key, the Spotify keys, the Gnani key, and any other), under the service
///     name. Each one is COPIED to the new service; the old ones are left exactly where they were, so going back
///     to an older build still works and nothing can be lost halfway.
///   - the small settings in UserDefaults (tutorial seen, last timer length, collapsed job folders, where his
///     head sits in the menu bar, and so on). macOS keeps those in a file named after the app, so the old file
///     is read and every key the new one does not have yet is copied. Two keys also change their own names
///     from "brochacho." to "consigliere." on the way.
///
/// What it cannot carry: the permissions (Microphone, Speech Recognition, Accessibility, Automation,
/// Reminders, System Audio Recording) and a Focus filter. macOS ties those to the app's name and signature and
/// lets no app copy them, so they are asked for again once. docs/DECISIONS.md ("The new identity") lists them.
///
/// Reading the old Keychain items may make macOS ask once per item "Consigliere wants to use your confidential
/// information stored in com.adi.brochacho": the items remember which app made them, and to the Mac the
/// renamed app is a different one. "Always Allow" answers it for good. If it is refused, that key is tried
/// again at the next two launches, then left (it can always be pasted again in Settings).
///
/// Key values are never logged: only the account names ("ollama-api-key"), which are not secret.
@MainActor
enum IdentityMigration {
    /// Set in the NEW defaults once everything has been carried over (or given up on).
    private static let doneKey = "consigliere.identityMigration.v1"
    /// How many launches have tried, so a refused Keychain prompt is not asked about forever.
    private static let attemptsKey = "consigliere.identityMigration.attempts"
    private static let maxAttempts = 3

    /// UserDefaults keys that change their name on the way across.
    static let renamedKeys: [String: String] = [
        "brochacho.tutorialSeen.v1": TutorialWindow.seenKey,
        "brochacho.focusQuiet": FocusQuiet.key,
    ]

    /// Call this first thing at launch, before anything reads a key or a setting. Quick when there is nothing
    /// to do: after the first run it is one look at one setting.
    static func runOnce() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: doneKey) else { return }
        // Running as the old name (an old build, or this code under the old bundle identifier): nothing to do.
        guard Bundle.main.bundleIdentifier != AppIdentity.old else { return }
        let attempt = defaults.integer(forKey: attemptsKey) + 1
        defaults.set(attempt, forKey: attemptsKey)

        if attempt == 1 {
            // Only the first time: a setting changed or removed in the new app since then must not be
            // overwritten or brought back by a later attempt.
            let old = defaults.persistentDomain(forName: AppIdentity.old) ?? [:]
            let here = Set(defaults.persistentDomain(forName: Bundle.main.bundleIdentifier ?? AppIdentity.current)?.keys.map { $0 } ?? [])
            let copy = defaultsToCopy(old: old, alreadyHere: here, renames: renamedKeys)
            for (key, value) in copy { defaults.set(value, forKey: key) }
            NSLog("Consigliere: identity: copied \(copy.count) of \(old.count) settings from \(AppIdentity.old)")
        }

        let report = copySecrets(from: AppIdentity.old, to: AppIdentity.current, shelf: KeychainShelf())
        NSLog("Consigliere: identity: keys copied \(report.copied), already there \(report.alreadyThere), not copied \(report.failed)\(report.listed ? "" : " (could not list the old Keychain items)")")

        if (report.failed.isEmpty && report.listed) || attempt >= maxAttempts {
            defaults.set(true, forKey: doneKey)
        }
    }

    // MARK: - The parts that decide, kept free of the real Keychain and defaults so they can be checked alone

    /// Which settings to write into the new domain: every old one, under its new name if it has one, except
    /// those the new domain already has (the new value always wins).
    nonisolated static func defaultsToCopy(old: [String: Any], alreadyHere: Set<String>, renames: [String: String]) -> [String: Any] {
        var result: [String: Any] = [:]
        for (key, value) in old {
            let newKey = renames[key] ?? key
            if alreadyHere.contains(newKey) { continue }
            result[newKey] = value
        }
        return result
    }

    struct SecretCopyReport: Equatable {
        var copied: [String] = []
        var alreadyThere: [String] = []
        var failed: [String] = []
        /// False when the old items could not even be listed (then nothing was tried).
        var listed = true
    }

    /// Copies every secret filed under `old` to `new`, by account name. One already under `new` is left alone:
    /// it is newer than the old one.
    nonisolated static func copySecrets(from old: String, to new: String, shelf: SecretShelf) -> SecretCopyReport {
        var report = SecretCopyReport()
        guard let accounts = shelf.accounts(service: old) else {
            report.listed = false
            return report
        }
        for account in accounts.sorted() {
            if shelf.has(service: new, account: account) {
                report.alreadyThere.append(account)
            } else if let data = shelf.read(service: old, account: account), shelf.add(service: new, account: account, data: data) {
                report.copied.append(account)
            } else {
                report.failed.append(account)
            }
        }
        return report
    }
}

/// The four things the migration needs from a Keychain. The real one is `KeychainShelf`; a check can pass a
/// pretend one that lives in memory, so testing never touches the real Keychain.
protocol SecretShelf {
    /// Every account name under a service. Empty when there are none; nil when the Keychain would not say.
    func accounts(service: String) -> [String]?
    func has(service: String, account: String) -> Bool
    func read(service: String, account: String) -> Data?
    func add(service: String, account: String, data: Data) -> Bool
}

/// The Mac's login Keychain, the same place `AskClient.Keychain` reads and writes.
struct KeychainShelf: SecretShelf {
    func accounts(service: String) -> [String]? {
        // Names only: on the Mac's file-based Keychain, asking for every item's data in one go is refused
        // (errSecParam), so the values are read one by one below. Listing names never shows a prompt.
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        var items: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &items)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess, let list = items as? [[String: Any]] else { return nil }
        return Array(Set(list.compactMap { $0[kSecAttrAccount as String] as? String }))
    }

    func has(service: String, account: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        return SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess
    }

    func read(service: String, account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }

    func add(service: String, account: String, data: Data) -> Bool {
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data
        ]
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }
}
