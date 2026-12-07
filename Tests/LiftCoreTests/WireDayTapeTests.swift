import XCTest
@testable import LiftCore

/// SHARE-FORMAT's `tm` on a day: wire code to inches. A malformed `tm` drops
/// only itself; an unknown code or a value that is not a finite number above 0
/// drops only that entry.
final class WireDayTapeTests: XCTestCase {

    private func day(_ json: String) throws -> WireDay {
        try JSONDecoder().decode(WireDay.self, from: Data(json.utf8))
    }

    func testRoundTrip() throws {
        let original = WireDay(k: 3, n: nil, fo: nil, bw: 180, st: nil, w: nil, ft: nil, f: nil,
                               tm: ["wa": 32.5, "la": 14.75, "ra": 15])
        let back = try JSONDecoder().decode(WireDay.self, from: JSONEncoder().encode(original))
        XCTAssertEqual(back.tm, ["wa": 32.5, "la": 14.75, "ra": 15])
        XCTAssertEqual(back.bw, 180)
    }

    func testATapeOnlyDayIsADay() throws {
        let d = try day(#"{"k":0,"tm":{"wa":32.5}}"#)
        XCTAssertEqual(d.tm, ["wa": 32.5])
        XCTAssertNil(d.w)
    }

    func testAMalformedTapeKeepsTheDay() throws {
        for json in [#"{"k":1,"bw":180,"tm":[1,2]}"#, #"{"k":1,"bw":180,"tm":"wa"}"#, #"{"k":1,"bw":180,"tm":null}"#] {
            let d = try day(json)
            XCTAssertNil(d.tm, json)
            XCTAssertEqual(d.bw, 180, json)
        }
    }

    func testBadEntriesAreDroppedAndTheRestKept() throws {
        let d = try day(#"{"k":1,"tm":{"wa":32.5,"zz":10,"la":0,"ra":-3,"hi":"40","ch":true,"n":15.25}}"#)
        XCTAssertEqual(d.tm, ["wa": 32.5, "n": 15.25])
    }

    func testNothingLeftIsNoTape() throws {
        XCTAssertNil(try day(#"{"k":1,"tm":{"zz":10}}"#).tm)
        XCTAssertNil(try day(#"{"k":1,"tm":{}}"#).tm)
    }

    func testNoTapeWritesNoKey() throws {
        let d = WireDay(k: 1, n: nil, fo: nil, bw: 180, st: nil, w: nil, ft: nil, f: nil)
        let text = String(decoding: try JSONEncoder().encode(d), as: UTF8.self)
        XCTAssertFalse(text.contains("tm"))
    }
}
