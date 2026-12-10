import Foundation
import XCTest
@testable import ConsigliereCore

/// Lyrics must reproduce fixtures/lyrics.json (written by reference-js/lyrics.test.js) exactly.
final class LyricsTests: XCTestCase {

    private struct ParseCase: Decodable { let name: String; let lrc: String; let lines: [LyricLine] }
    private struct LineAtCase: Decodable { let ms: Int; let index: Int }
    private struct LineAtFixture: Decodable { let lines: [LyricLine]; let cases: [LineAtCase] }
    private struct TitleCase: Decodable { let title: String; let cleaned: String }
    private struct PickCase: Decodable { let name: String; let duration: Int; let records: [LyricsRecord?]; let lyrics: Lyrics }
    private struct FileFixture: Decodable {
        let lengthSlackMs: Int
        let parse: [ParseCase]
        let lineAt: LineAtFixture
        let titles: [TitleCase]
        let pick: [PickCase]
    }

    private func load() throws -> FileFixture { try Fixtures.load(FileFixture.self, "lyrics.json") }

    func testSlackMatches() throws {
        XCTAssertEqual(LyricsLogic.lengthSlackMs, try load().lengthSlackMs)
    }

    func testParse() throws {
        let file = try load()
        XCTAssertGreaterThanOrEqual(file.parse.count, 18)
        for c in file.parse { XCTAssertEqual(LyricsLogic.parse(c.lrc), c.lines, c.name) }
    }

    func testLineAt() throws {
        let file = try load()
        for c in file.lineAt.cases { XCTAssertEqual(LyricsLogic.lineAt(file.lineAt.lines, c.ms), c.index, "at \(c.ms)") }
        XCTAssertEqual(LyricsLogic.lineAt([], 5000), -1)
    }

    func testCleanTitle() throws {
        for c in try load().titles { XCTAssertEqual(LyricsLogic.cleanTitle(c.title), c.cleaned, c.title) }
    }

    func testPick() throws {
        for c in try load().pick { XCTAssertEqual(LyricsLogic.pick(c.records, durationMs: c.duration), c.lyrics, c.name) }
    }

    /// What is saved on disk reads back as the same lyrics.
    func testSavedCopyRoundTrips() throws {
        for lyrics: Lyrics in [.synced([LyricLine(t: 1000, text: "hi")]), .plain(["a", "", "b"]), .instrumental, .none] {
            let data = try JSONEncoder().encode(lyrics)
            XCTAssertEqual(try JSONDecoder().decode(Lyrics.self, from: data), lyrics)
        }
    }

    func testLyricsAreOnByDefaultAndOldConfigsGetThem() throws {
        let old = try JSONDecoder().decode(Config.self, from: Data(#"{"music":{"player":"spotify"}}"#.utf8))
        XCTAssertTrue(old.music.lyrics)
    }
}
