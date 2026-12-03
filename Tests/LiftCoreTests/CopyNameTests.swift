import XCTest
import CryptoKit
@testable import LiftCore

/// `data/copy-name-cases.json`, written by hand and checked by
/// `cook/web/copy-name.js`, is the table every build's copy name is checked against.
final class CopyNameTests: XCTestCase {

    struct Fixture: Decodable {
        let cases: [Case]
        struct Case: Decodable {
            let id, name: String
            let existing: [String]
            let expect: String
        }
    }

    func testEveryFixtureCase() throws {
        let cases = try JSONDecoder().decode(
            Fixture.self, from: Data(contentsOf: DoughTests.dataURL("copy-name-cases.json"))).cases
        XCTAssertEqual(cases.count, 26)
        for c in cases {
            XCTAssertEqual(CopyName.next(c.name, existing: c.existing), c.expect, c.id)
        }
    }

    func testTheFixtureMatchesItsChecksum() throws {
        let bytes = try Data(contentsOf: DoughTests.dataURL("copy-name-cases.json"))
        let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        let pinned = try String(contentsOf: DoughTests.dataURL("copy-name-cases.sha256"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertEqual(hash, pinned)
    }

    func testALongRunOfCopiesKeepsCounting() {
        let existing = ["Chili", "Chili copy"] + (2...11).map { "Chili copy \($0)" }
        XCTAssertEqual(CopyName.next("Chili copy 11", existing: existing), "Chili copy 12")
    }
}
