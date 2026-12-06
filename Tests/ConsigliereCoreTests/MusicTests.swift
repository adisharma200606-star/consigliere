import Foundation
import XCTest
@testable import ConsigliereCore

/// The music brain must reproduce fixtures/music.json (written by reference-js/music.test.js) exactly.
final class MusicTests: XCTestCase {

    private struct CleanCase: Decodable { let input: String; let output: String }
    private struct LibraryCase: Decodable { let query: String; let uri: String? }
    private struct SearchCase: Decodable { let query: String; let results: MusicSearchResults; let uri: String? }
    private struct FileFixture: Decodable {
        let clean: [CleanCase]
        let library: [MusicItem]
        let libraryCases: [LibraryCase]
        let searchCases: [SearchCase]
    }

    func testCleaning() throws {
        let file = try Fixtures.load(FileFixture.self, "music.json")
        XCTAssertGreaterThanOrEqual(file.clean.count, 10)
        for c in file.clean {
            XCTAssertEqual(MusicQuery.clean(c.input), c.output, c.input)
        }
    }

    func testLibrary() throws {
        let file = try Fixtures.load(FileFixture.self, "music.json")
        for c in file.libraryCases {
            XCTAssertEqual(MusicQuery.pickFromLibrary(c.query, file.library)?.uri, c.uri, c.query)
        }
    }

    func testSearch() throws {
        let file = try Fixtures.load(FileFixture.self, "music.json")
        for c in file.searchCases {
            XCTAssertEqual(MusicQuery.pickSearchResult(c.query, c.results)?.uri, c.uri, c.query)
        }
    }
}
