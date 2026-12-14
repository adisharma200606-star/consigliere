import Foundation

/// Who answers Ask and smart jobs. Bring your own key: the person pastes their own Ollama or Anthropic key in
/// Settings, it lives in their Keychain, and the requests go straight from their Mac to that company. Nobody
/// in between, nothing hosted by whoever made the app.
///
/// Both speak the same request: Anthropic's Messages API, which Ollama's cloud also answers at `/v1/messages`.
/// So the questions and the replies are written once (`Ask`, `Smart`), and a provider only decides the address,
/// how the key is sent, which model is used when none fits, and a few extras below.
public enum AskProvider: String, CaseIterable, Sendable {
    case ollama
    case anthropic

    public var displayName: String {
        switch self {
        case .ollama: return "Ollama"
        case .anthropic: return "Anthropic"
        }
    }

    public var endpoint: String {
        switch self {
        case .ollama: return "https://ollama.com/v1/messages"
        case .anthropic: return "https://api.anthropic.com/v1/messages"
        }
    }

    /// The Keychain slot the key lives in. "anthropic-api-key" is the slot Claude's key used before Ask moved to
    /// Ollama on 24 November 2026, so a key saved back then is found again.
    public var keychainAccount: String {
        switch self {
        case .ollama: return "ollama-api-key"
        case .anthropic: return "anthropic-api-key"
        }
    }

    /// The model used when the config names none, or names one from the other company.
    public var defaultModel: String {
        switch self {
        case .ollama: return AskConfig.ollamaModel
        case .anthropic: return "claude-opus-5-5"
        }
    }

    /// Whether a model name belongs to this provider. Every Anthropic model is called "claude-…"; Ollama's cloud
    /// has none of those.
    public func owns(model: String) -> Bool {
        let claude = model.lowercased().hasPrefix("claude")
        return self == .anthropic ? claude : !claude
    }

    /// The headers besides content-type. Ollama wants the key as "Bearer" and does not accept Anthropic's
    /// x-api-key header on its own; Anthropic wants x-api-key.
    public func headers(key: String, model: String) -> [String: String] {
        var headers = ["anthropic-version": "2023-06-01"]
        switch self {
        case .ollama:
            headers["authorization"] = "Bearer \(key)"
        case .anthropic:
            headers["x-api-key"] = key
            if Self.takesFallbacks(model) { headers["anthropic-beta"] = Self.fallbackBeta }
        }
        return headers
    }

    /// How long to wait for a reply. Claude's current models always think a little before answering.
    public var timeoutSeconds: Double { self == .anthropic ? 60 : 30 }

    /// Turns the shared request into this provider's. Ollama's is sent as written. For Anthropic:
    /// - the length limit has a floor, because Claude's current models think first and the thinking counts
    ///   against `max_tokens`: with the 1,024 Ask uses, a long think could leave no room for the answer.
    ///   It is only a ceiling; a three-sentence answer still costs a three-sentence answer plus its thinking.
    /// - on the models that take it, `fallbacks: "default"` asks Anthropic to retry on another model if this
    ///   one declines a question, instead of answering nothing.
    public func prepare(_ body: Data) throws -> Data {
        guard self == .anthropic,
              var json = try JSONSerialization.jsonObject(with: body) as? [String: Any] else { return body }
        let asked = json["max_tokens"] as? Int ?? 0
        json["max_tokens"] = max(asked, Self.anthropicTokenFloor)
        if let model = json["model"] as? String, Self.takesFallbacks(model) { json["fallbacks"] = "default" }
        return try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
    }

    public static let anthropicTokenFloor = 16_000
    public static let fallbackBeta = "server-side-fallback-2026-07-01"

    /// The models Anthropic's server-side fallback works on. Sending it to any other model is refused, so it is
    /// only added for these.
    static func takesFallbacks(_ model: String) -> Bool {
        ["claude-fable-5-2", "claude-fable-5-1", "claude-opus-5-5", "claude-opus-5", "claude-sonnet-5-5"].contains(model)
    }

    /// What Anthropic's models cost per million tokens (read, written), in US dollars, as listed in November
    /// 2026. Used only to keep count against the monthly budget when the prices in Settings are left at 0, so
    /// the budget means something without anyone typing prices in. Ollama is paid by the month, so none.
    /// https://www.anthropic.com/pricing has the current ones; typed prices always win over these.
    public static func listPrice(for model: String) -> (input: Double, output: Double)? {
        let prices: [String: (Double, Double)] = [
            "claude-fable-5-2": (8, 40), "claude-fable-5-1": (10, 50), "claude-fable-5": (10, 50),
            "claude-opus-5-5": (4, 20), "claude-opus-5": (5, 25), "claude-opus-4-8": (5, 25),
            "claude-opus-4-7": (5, 25), "claude-opus-4-6": (5, 25),
            "claude-sonnet-5-5": (2, 10), "claude-sonnet-5": (2, 10), "claude-sonnet-4-6": (3, 15),
            "claude-haiku-5-5": (0.10, 0.50), "claude-haiku-4-5": (1, 5)
        ]
        return prices[model].map { (input: $0.0, output: $0.1) }
    }
}
