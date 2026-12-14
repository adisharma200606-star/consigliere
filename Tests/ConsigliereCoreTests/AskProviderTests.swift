import XCTest
@testable import ConsigliereCore

/// Bring your own key: Ask and smart jobs answered by Ollama or Anthropic. Swift only (a web API, like Gnani):
/// it decides neither what opens nor what is planned.
final class AskProviderTests: XCTestCase {

    private func decode(_ json: String) throws -> AskConfig {
        try JSONDecoder().decode(AskConfig.self, from: Data(json.utf8))
    }

    func testAnOldConfigStillMeansOllama() throws {
        let old = try decode(#"{"model": "gpt-oss:120b", "monthlyBudgetUSD": 5}"#)
        XCTAssertEqual(old.askProvider, .ollama)
        XCTAssertEqual(old.resolvedModel, "gpt-oss:120b")
        XCTAssertEqual(AskConfig().askProvider, .ollama, "new installs start on Ollama, as before")
    }

    func testChoosingAnthropicKeepsAClaudeModel() throws {
        let chosen = try decode(#"{"provider": "anthropic", "model": "claude-sonnet-5-5", "effort": "low"}"#)
        XCTAssertEqual(chosen.askProvider, .anthropic)
        XCTAssertEqual(chosen.model, "claude-sonnet-5-5", "only a config from before 24 November (no provider) moves off Claude")
        XCTAssertEqual(chosen.effort, "low")
        XCTAssertEqual(chosen.resolvedModel, "claude-sonnet-5-5")
    }

    func testAModelFromTheOtherCompanyFallsBackToTheDefault() {
        var config = AskConfig()                     // gemma4:31b
        config.provider = "anthropic"
        XCTAssertEqual(config.resolvedModel, "claude-opus-5-5", "switching provider in Settings just works")
        config.provider = "ollama"
        config.model = "claude-opus-5-5"
        XCTAssertEqual(config.resolvedModel, AskConfig.ollamaModel)
        config.model = "  "
        XCTAssertEqual(config.resolvedModel, AskConfig.ollamaModel)
        config.provider = "someone-new"
        XCTAssertEqual(config.askProvider, .ollama, "an unknown name is read as Ollama, not a crash")
    }

    func testABudgetOfZeroIsNoLimit() {
        var config = AskConfig(monthlyBudgetUSD: 0)
        XCTAssertFalse(config.isOverBudget(spent: 0))
        XCTAssertFalse(config.isOverBudget(spent: 50))
        config.monthlyBudgetUSD = 2
        XCTAssertFalse(config.isOverBudget(spent: 1.99))
        XCTAssertTrue(config.isOverBudget(spent: 2))
    }

    func testAnthropicIsCountedAtItsListPriceUnlessPricesAreTyped() {
        var config = AskConfig(provider: "anthropic", model: "claude-opus-5-5")
        XCTAssertEqual(config.cost(inputTokens: 1_000_000, outputTokens: 1_000_000), 24, accuracy: 1e-9)
        config.model = "claude-haiku-5-5"
        XCTAssertEqual(config.cost(inputTokens: 1_000_000, outputTokens: 0), 0.10, accuracy: 1e-9)
        config.inputUSDPerMillionTokens = 1
        XCTAssertEqual(config.cost(inputTokens: 1_000_000, outputTokens: 1_000_000), 1, accuracy: 1e-9, "typed prices win")
        config.model = "claude-someday-9"
        config.inputUSDPerMillionTokens = 0
        XCTAssertEqual(config.cost(inputTokens: 1_000_000, outputTokens: 1_000_000), 0, "an unknown model is not guessed at")
        XCTAssertEqual(AskConfig().cost(inputTokens: 1_000_000, outputTokens: 1_000_000), 0, "Ollama is paid by the month")
    }

    func testHeadersCarryTheKeyTheWayEachCompanyWantsIt() {
        let ollama = AskProvider.ollama.headers(key: "k", model: "gemma4:31b")
        XCTAssertEqual(ollama["authorization"], "Bearer k")
        XCTAssertNil(ollama["x-api-key"])

        let anthropic = AskProvider.anthropic.headers(key: "k", model: "claude-opus-5-5")
        XCTAssertEqual(anthropic["x-api-key"], "k")
        XCTAssertNil(anthropic["authorization"], "the key is sent once, not twice")
        XCTAssertEqual(anthropic["anthropic-version"], "2023-06-01")
        XCTAssertEqual(anthropic["anthropic-beta"], AskProvider.fallbackBeta)
        XCTAssertNil(AskProvider.anthropic.headers(key: "k", model: "claude-haiku-5-5")["anthropic-beta"])
    }

    func testOllamaRequestsGoOutAsWritten() throws {
        let body = try Ask.requestBody(prompt: Ask.build(question: "what is a closure", clip: nil), model: "gemma4:31b", maxTokens: 1024)
        XCTAssertEqual(try AskProvider.ollama.prepare(body), body)
    }

    func testAnthropicRequestsLeaveRoomForThinkingAndFallBack() throws {
        let prompt = Ask.build(question: "what is a closure", clip: nil)
        let opus = try AskProvider.anthropic.prepare(Ask.requestBody(prompt: prompt, model: "claude-opus-5-5", maxTokens: 1024))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: opus) as? [String: Any])
        XCTAssertEqual(json["max_tokens"] as? Int, AskProvider.anthropicTokenFloor)
        XCTAssertEqual(json["fallbacks"] as? String, "default")
        XCTAssertEqual(json["model"] as? String, "claude-opus-5-5")
        XCTAssertNotNil(json["system"])

        let haiku = try AskProvider.anthropic.prepare(Ask.requestBody(prompt: prompt, model: "claude-haiku-5-5", maxTokens: 40_000))
        let small = try XCTUnwrap(JSONSerialization.jsonObject(with: haiku) as? [String: Any])
        XCTAssertEqual(small["max_tokens"] as? Int, 40_000, "a higher limit someone chose stays")
        XCTAssertNil(small["fallbacks"], "only models that take it get it")
    }

    func testEachProviderHasItsOwnKeySlot() {
        XCTAssertEqual(AskProvider.ollama.keychainAccount, "ollama-api-key")
        XCTAssertEqual(AskProvider.anthropic.keychainAccount, "anthropic-api-key")
        XCTAssertEqual(AskProvider.anthropic.endpoint, "https://api.anthropic.com/v1/messages")
    }
}
