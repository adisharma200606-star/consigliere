import ConsigliereCore
import Foundation
import Security

/// Talks to whoever answers Ask and smart jobs: Ollama's cloud (ollama.com) or Anthropic (api.anthropic.com),
/// with the person's own key (`AskProvider`). One question for Ask, or a few jobs to sort for smart jobs. Both
/// answer the same request, Anthropic's Messages API, so the questions and the replies are written once; only
/// the address, the key and the model differ. Nothing runs on this Mac.
///
/// The keys live in the Mac's Keychain, never in a file. Spending is counted per month against
/// `ask.monthlyBudgetUSD`, using the token counts the API reports with every reply.
enum AskClient {

    enum Problem: Error {
        case noKey(AskProvider)
        case overBudget(spent: Double, budget: Double)
        case declined
        case server(AskProvider, String)
        case network(AskProvider, String)
    }

    /// Whether a key for the chosen provider has been saved.
    static func hasKey(for config: AskConfig) -> Bool {
        return !(Keychain.read(account: config.askProvider.keychainAccount) ?? "").isEmpty
    }

    // MARK: asking

    static func ask(question: String, clip: String?, config: AskConfig) async throws -> Ask.Answer {
        let prompt = Ask.build(question: question, clip: clip)
        let body = try Ask.requestBody(prompt: prompt, model: config.resolvedModel, maxTokens: config.maxTokens, effort: config.effort)
        return Ask.shape(try await send(body, config: config))
    }

    /// Smart jobs: what opens each job and which folder it goes in. Same key, same monthly budget as Ask.
    /// Only the job titles, the names of things to open, and the folder names are sent (see `Smart`).
    static func sortJobs(_ jobs: [Job], catalog: [CatalogEntry], groups: [String], config: AskConfig) async throws -> [Smart.Suggestion] {
        guard !jobs.isEmpty else { return [] }
        let prompt = Smart.prompt(for: jobs, catalog: catalog, groups: groups)
        let body = try Smart.requestBody(prompt: prompt, model: config.resolvedModel, effort: config.effort)
        let text = try await send(body, config: config)
        return Smart.readReply(text, askedIDs: jobs.map { $0.id }, catalog: catalog, groups: groups)
    }

    /// One request: checks the key and the budget first, counts what it cost after, and hands back the text of
    /// the reply (thinking, if any, is skipped: it comes back empty anyway).
    private static func send(_ body: Data, config: AskConfig) async throws -> String {
        let provider = config.askProvider
        guard let key = Keychain.read(account: provider.keychainAccount), !key.isEmpty else { throw Problem.noKey(provider) }
        let spent = Spending.thisMonth()
        if config.isOverBudget(spent: spent) { throw Problem.overBudget(spent: spent, budget: config.monthlyBudgetUSD) }

        guard let url = URL(string: provider.endpoint) else { throw Problem.network(provider, "bad address") }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = provider.timeoutSeconds
        for (name, value) in provider.headers(key: key, model: config.resolvedModel) {
            request.setValue(value, forHTTPHeaderField: name)
        }
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try provider.prepare(body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw Problem.network(provider, error.localizedDescription)
        }

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            let message = (try? JSONDecoder().decode(ErrorReply.self, from: data))?.error.message ?? "HTTP \(status)"
            throw Problem.server(provider, message)
        }

        let reply = try JSONDecoder().decode(Reply.self, from: data)
        // Thinking tokens are counted in output_tokens, so the budget sees them too.
        Spending.add(config.cost(inputTokens: reply.usage.input_tokens, outputTokens: reply.usage.output_tokens))
        // Claude can decline a question (stop_reason "refusal"), with nothing useful in the text.
        if reply.stop_reason == "refusal" { throw Problem.declined }
        return reply.content.compactMap { $0.type == "text" ? $0.text : nil }.joined(separator: "\n")
    }

    /// What to show in the notch when asking did not work.
    static func explain(_ error: Error) -> String {
        guard let problem = error as? Problem else { return "That did not work." }
        switch problem {
        case .noKey(let provider):
            return "I need your \(provider.displayName) API key for that. Type settings, then add it under Ask."
        case .overBudget(let spent, let budget):
            return String(format: "This month's budget is used up ($%.2f of $%.2f). It resets next month, or raise it in Settings.", spent, budget)
        case .declined:
            return "I won't answer that one."
        case .server(let provider, let message):
            return "\(provider.displayName) said no: \(message)"
        case .network(let provider, let message):
            return "I could not reach \(provider.displayName). \(message)"
        }
    }

    private struct Reply: Decodable {
        struct Block: Decodable {
            let type: String
            let text: String?
        }
        struct Usage: Decodable {
            let input_tokens: Int
            let output_tokens: Int
        }
        let content: [Block]
        let usage: Usage
        let stop_reason: String?
    }

    private struct ErrorReply: Decodable {
        struct Detail: Decodable { let message: String }
        let error: Detail
    }

    // MARK: the key

    enum Keychain {
        // The app's own name. Keys saved before 14 December 2026 were filed under the old one ("com.adi.brochacho");
        // IdentityMigration copies them across at the first launch of the renamed app.
        private static let service = AppIdentity.current
        /// The Ollama key. Internal rather than private only because it is a default argument below. The
        /// Anthropic key has its own slot, "anthropic-api-key" (see `AskProvider.keychainAccount`).
        static let askAccount = AskProvider.ollama.keychainAccount

        /// `account` names which secret: the Ollama key by default, the Anthropic key, or the Spotify keys.
        static func read(account: String = askAccount) -> String? {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account,
                kSecReturnData as String: true,
                kSecMatchLimit as String: kSecMatchLimitOne
            ]
            var item: CFTypeRef?
            guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        }

        /// Saves the key, replacing any earlier one. An empty string removes it.
        @discardableResult
        static func write(_ key: String, account: String = askAccount) -> Bool {
            let base: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account
            ]
            SecItemDelete(base as CFDictionary)
            let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return true }
            var add = base
            add[kSecValueData as String] = Data(trimmed.utf8)
            return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
        }
    }

    // MARK: the budget

    enum Spending {
        private struct Ledger: Codable {
            var month: String
            var usd: Double
        }

        private static var file: URL { ConsiglierePaths.configDirectory.appendingPathComponent("ask-spending.json") }

        private static var currentMonth: String {
            let parts = Calendar.current.dateComponents([.year, .month], from: Date())
            return String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
        }

        static func thisMonth() -> Double {
            guard let ledger = try? JSONFile.read(Ledger.self, from: file), ledger.month == currentMonth else { return 0 }
            return ledger.usd
        }

        static func add(_ usd: Double) {
            let ledger = Ledger(month: currentMonth, usd: thisMonth() + usd)
            try? JSONFile.write(ledger, to: file)
        }
    }
}
