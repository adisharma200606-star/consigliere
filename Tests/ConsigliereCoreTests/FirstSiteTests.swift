import Foundation
import XCTest
@testable import ConsigliereCore

/// The first link a new person adds in the setup window. Swift only: it builds an entry from two typed fields.
final class FirstSiteTests: XCTestCase {
    private let existing = [
        CatalogEntry(name: "youtube", display: "YouTube", aliases: ["yt"], kind: .site, target: "https://www.youtube.com"),
    ]

    func testAddressGetsHTTPSAndNameIsTidied() throws {
        let entry = try CatalogEntry.site(named: "  News ", address: "bbc.com/news", existing: existing).get()
        XCTAssertEqual(entry.name, "news")
        XCTAssertEqual(entry.target, "https://bbc.com/news")
        XCTAssertEqual(entry.kind, .site)
    }

    func testAnAddressWithItsSchemeIsKept() throws {
        let entry = try CatalogEntry.site(named: "intranet", address: "http://192.168.1.1", existing: []).get()
        XCTAssertEqual(entry.target, "http://192.168.1.1")
    }

    func testEmptyFieldsAreRefused() {
        XCTAssertEqual(CatalogEntry.site(named: " ", address: "bbc.com", existing: []).failure, .noName)
        XCTAssertEqual(CatalogEntry.site(named: "news", address: "", existing: []).failure, .noAddress)
        XCTAssertEqual(CatalogEntry.site(named: "news", address: "bbc", existing: []).failure, .noAddress)
    }

    func testANameThatAlreadyOpensSomethingIsRefused() {
        XCTAssertEqual(CatalogEntry.site(named: "YT", address: "x.com", existing: existing).failure, .nameTaken("YouTube"))
    }
}

private extension Result {
    var failure: Failure? {
        if case .failure(let problem) = self { return problem }
        return nil
    }
}
