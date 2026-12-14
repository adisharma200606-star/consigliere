import Foundation
import XCTest
@testable import ConsigliereCore

/// The tool registry and tool calls. Swift only: this is how the app finds the code for a tool, not behaviour
/// the JavaScript reference defines (that stops at the plan, `openTool`).
final class ToolsTests: XCTestCase {

    func testExactNamesAreFound() {
        var registry = ToolRegistry<String>()
        XCTAssertTrue(registry.register("the timer", as: "timer"))
        XCTAssertTrue(registry.register("notes", as: "note"))
        XCTAssertEqual(registry.handler(for: "timer"), "the timer")
        XCTAssertEqual(registry.handler(for: "note"), "notes")
        XCTAssertEqual(registry.names, ["note", "timer"])
    }

    func testUnknownAndDifferentlyCasedNamesAreNotFound() {
        var registry = ToolRegistry<String>()
        registry.register("the timer", as: "timer")
        XCTAssertNil(registry.handler(for: "Timer"))
        XCTAssertNil(registry.handler(for: "timers"))
        XCTAssertNil(registry.handler(for: ""))
    }

    func testTheFirstRegistrationKeepsItsName() {
        var registry = ToolRegistry<String>()
        XCTAssertTrue(registry.register("first", as: "music"))
        XCTAssertFalse(registry.register("second", as: "music"))
        XCTAssertFalse(registry.register("nameless", as: ""))
        XCTAssertEqual(registry.handler(for: "music"), "first")
    }

    func testPrefixesCatchScriptTargets() {
        var registry = ToolRegistry<String>()
        XCTAssertTrue(registry.register("scripts", prefix: "script:"))
        XCTAssertFalse(registry.register("again", prefix: "script:"))
        XCTAssertEqual(registry.handler(for: "script:weather"), "scripts")
        XCTAssertEqual(registry.handler(for: "script:todo/run.sh"), "scripts")
        // The prefix alone names no script.
        XCTAssertNil(registry.handler(for: "script:"))
        XCTAssertNil(registry.handler(for: "scripts"))
    }

    func testExactNamesWinOverPrefixesAndLongerPrefixesWin() {
        var registry = ToolRegistry<String>()
        registry.register("short", prefix: "s")
        registry.register("long", prefix: "script:")
        registry.register("exact", as: "script:special")
        XCTAssertEqual(registry.handler(for: "script:special"), "exact")
        XCTAssertEqual(registry.handler(for: "script:weather"), "long")
        XCTAssertEqual(registry.handler(for: "settings"), "short")
    }

    func testCallsComeOnlyFromToolPlans() {
        let call = ToolCall(.openTool(tool: "timer", argument: "10", entry: "timer"))
        XCTAssertEqual(call, ToolCall(tool: "timer", argument: "10", entry: "timer"))
        XCTAssertNil(ToolCall(.openApp(bundleID: "com.spotify.client", entry: "spotify")))
        XCTAssertNil(ToolCall(.ask(question: "why")))
    }

    func testWordsAreTrimmed() {
        XCTAssertEqual(ToolCall(tool: "note", argument: "  buy strings \n", entry: "note").words, "buy strings")
        XCTAssertTrue(ToolCall(tool: "note", argument: "buy", entry: "note").hasWords)
        XCTAssertFalse(ToolCall(tool: "note", argument: "   ", entry: "note").hasWords)
        XCTAssertFalse(ToolCall(tool: "note", argument: nil, entry: "note").hasWords)
        XCTAssertEqual(ToolCall(tool: "note", argument: nil, entry: "note").words, "")
    }

    /// The plan the box makes for "timer 10" reaches the timer as one call with its words.
    func testTheMatcherAndPlanFeedACall() {
        let catalog = DefaultCatalog.entries
        let decision = Matcher.match("timer 10", catalog: catalog, usage: [:])
        let call = ActionPlan.make(from: decision).flatMap(ToolCall.init)
        XCTAssertEqual(call, ToolCall(tool: "timer", argument: "10", entry: "timer"))
    }
}
