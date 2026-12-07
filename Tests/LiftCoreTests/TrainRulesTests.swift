import XCTest
import CryptoKit
@testable import LiftCore

/// The Train rules, each checked against its hand-written case table in
/// `data/` (validated there by a JavaScript reference, never generated from
/// this code), and each table against its `.sha256`.
final class TrainRulesTests: XCTestCase {

    /// The kit's words are compared in English, byte for byte as every build's
    /// fixtures hold them, whatever language the Mac running the tests is in.
    override func setUp() {
        super.setUp()
        KitLanguage.pinned = "en"
    }

    private func data(_ name: String) throws -> Data { try Data(contentsOf: DoughTests.dataURL(name)) }

    private func assertChecksum(_ json: String, _ sha: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let hash = SHA256.hash(data: try data(json)).map { String(format: "%02x", $0) }.joined()
        let pinned = try String(contentsOf: DoughTests.dataURL(sha), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertEqual(hash, pinned, json, file: file, line: line)
    }

    func testEveryTableMatchesItsChecksum() throws {
        for name in ["warmup-cases", "deload-cases", "personal-bests-cases", "effort-cases", "splits",
                     "split-picks-cases", "tape-sites"] {
            try assertChecksum("\(name).json", "\(name).sha256")
        }
    }

    // MARK: - Warm-ups

    struct WarmupFixture: Decodable {
        let cases: [Case]
        struct Case: Decodable {
            let id, unit: String
            let working: Double
            let gym: Gym
            let expect: Expect
        }
        struct Gym: Decodable {
            let plates: [Plate]?
            let bar: Double?
            let dumbbells: [Double]?
            let step: Double?
        }
        struct Plate: Decodable { let weight: Double; let pairs: Int }
        struct Expect: Decodable { let steps: [Step]; let line: String? }
        struct Step: Decodable { let weight: Double; let reps: Int }
    }

    /// The fixture's test-only "heaviest load at or under x": exact, in hundredths.
    private func roundDown(_ gym: WarmupFixture.Gym) -> (Double) -> Double {
        if let step = gym.step { return { max(0, ($0 / step).rounded(.down) * step) } }
        if let bells = gym.dumbbells { return { x in bells.filter { $0 <= x }.max() ?? 0 } }
        let plates = gym.plates ?? [], bar = gym.bar ?? 0
        let unit = { (v: Double) in Int((v * 100).rounded()) }
        return { x in
            let room = (unit(x) - unit(bar)) / 2
            guard unit(x) >= unit(bar) else { return 0 }
            var reach: Set<Int> = [0]
            for plate in plates {
                var next = reach
                for s in reach { for n in stride(from: 1, through: plate.pairs, by: 1) {
                    let t = s + n * unit(plate.weight)
                    if t <= room { next.insert(t) }
                }}
                reach = next
            }
            return Double(unit(bar) + 2 * (reach.max() ?? 0)) / 100
        }
    }

    func testWarmupCases() throws {
        let cases = try JSONDecoder().decode(WarmupFixture.self, from: data("warmup-cases.json")).cases
        XCTAssertEqual(cases.count, 14)
        for c in cases {
            let steps = WarmupRamp.sets(working: c.working, barWeight: c.gym.plates == nil ? nil : c.gym.bar,
                                        roundDown: roundDown(c.gym))
            XCTAssertEqual(steps, c.expect.steps.map { WarmupRamp.Step(weight: $0.weight, reps: $0.reps) }, c.id)
            XCTAssertEqual(WarmupRamp.line(steps, working: c.working, unit: c.unit), c.expect.line, c.id)
        }
    }

    // MARK: - Lighter weeks

    struct DeloadFixture: Decodable {
        let suggestion: [SuggestionCase]
        let weight: [WeightCase]
        let sets: [SetsCase]
        let line: [LineCase]
        struct SuggestionCase: Decodable {
            let id, today: String
            let lastDeloadEnd, snoozedUntil: String?
            let lifts: [Lift]
            let expect: Expect?
        }
        struct Lift: Decodable { let name: String; let sessions: [Session] }
        struct Session: Decodable { let dayKey: String; let bestE1RM: Double }
        struct Expect: Decodable { let stalled, lines: [String] }
        struct WeightCase: Decodable { let id: String; let top, step: Double; let expect: Double? }
        struct SetsCase: Decodable { let straight, expect: Int }
        struct LineCase: Decodable {
            let weight, from: Double
            let sets, reps: Int
            let unit, expect: String
        }
    }

    func testDeloadCases() throws {
        let f = try JSONDecoder().decode(DeloadFixture.self, from: data("deload-cases.json"))
        XCTAssertEqual(f.suggestion.count, 17)
        for c in f.suggestion {
            let got = DeloadRule.suggestion(
                lifts: c.lifts.map { .init(name: $0.name, sessions: $0.sessions.map { .init(dayKey: $0.dayKey, bestE1RM: $0.bestE1RM) }) },
                today: c.today, lastDeloadEnd: c.lastDeloadEnd, snoozedUntil: c.snoozedUntil)
            XCTAssertEqual(got, c.expect.map { DeloadRule.Suggestion(stalled: $0.stalled, lines: $0.lines) }, c.id)
        }
        for c in f.weight { XCTAssertEqual(DeloadRule.weight(top: c.top, step: c.step), c.expect, c.id) }
        for c in f.sets { XCTAssertEqual(DeloadRule.sets(c.straight), c.expect) }
        for c in f.line {
            XCTAssertEqual(DeloadRule.line(weight: c.weight, from: c.from, sets: c.sets, reps: c.reps, unit: c.unit), c.expect)
        }
    }

    func testDeloadConstants() {
        XCTAssertEqual([DeloadRule.lengthDays, DeloadRule.snoozeDays, DeloadRule.gapDays, DeloadRule.stallSessions],
                       [7, 14, 28, 3])
    }

    // MARK: - Records

    struct BestsFixture: Decodable {
        let cases: [Case]
        struct Case: Decodable { let id, unit: String; let lifts: [Lift]; let expect: [Result] }
        struct Lift: Decodable { let title: String; let today: [Set]; let earlierDays: [[Set]] }
        struct Set: Decodable { let weight: Double; let reps: Int; let warmup: Bool? }
        struct Result: Decodable { let title: String; let lines: [String] }
    }

    func testPersonalBestsCases() throws {
        let cases = try JSONDecoder().decode(BestsFixture.self, from: data("personal-bests-cases.json")).cases
        XCTAssertEqual(cases.count, 16)
        func sets(_ list: [BestsFixture.Set]) -> [PersonalBests.LoggedSet] {
            list.map { PersonalBests.LoggedSet(weight: $0.weight, reps: $0.reps, isWarmup: $0.warmup ?? false) }
        }
        for c in cases {
            let got = PersonalBests.results(
                c.lifts.map { PersonalBests.Lift(title: $0.title, today: sets($0.today), earlierDays: $0.earlierDays.map(sets)) },
                unit: c.unit)
            XCTAssertEqual(got, c.expect.map { PersonalBests.Result(title: $0.title, lines: $0.lines) }, c.id)
        }
    }

    // MARK: - Effort

    struct EffortFixture: Decodable {
        let labels: [String: String]
        let display: [Display]
        let typed: [Typed]
        struct Display: Decodable { let rpe: Double; let scale, text, inline, labeled: String }
        struct Typed: Decodable { let typed: Double; let scale: String; let expect: Double? }
    }

    func testEffortCases() throws {
        let f = try JSONDecoder().decode(EffortFixture.self, from: data("effort-cases.json"))
        XCTAssertEqual(Effort.label(.rpe), f.labels["rpe"])
        XCTAssertEqual(Effort.label(.rir), f.labels["rir"])
        XCTAssertEqual(f.display.count, 19)
        for c in f.display {
            let scale = try XCTUnwrap(EffortScale(rawValue: c.scale))
            XCTAssertEqual(Effort.text(rpe: c.rpe, scale: scale), c.text, "\(c.rpe) \(c.scale)")
            XCTAssertEqual(Effort.inline(rpe: c.rpe, scale: scale), c.inline, "\(c.rpe) \(c.scale)")
            XCTAssertEqual(Effort.labeled(rpe: c.rpe, scale: scale), c.labeled, "\(c.rpe) \(c.scale)")
        }
        for c in f.typed {
            let scale = try XCTUnwrap(EffortScale(rawValue: c.scale))
            XCTAssertEqual(Effort.rpe(typed: c.typed, scale: scale), c.expect, "\(c.typed) \(c.scale)")
        }
        XCTAssertNil(Effort.rpe(typed: .nan, scale: .rir))
    }

    // MARK: - Splits

    struct PicksFixture: Decodable {
        let cases: [Case]
        struct Case: Decodable { let id: String; let days: Int; let notOwned, expect: [String] }
    }

    func testSplitPickCases() throws {
        let splits = StarterSplitPicker.splits(from: try data("splits.json"))
        XCTAssertEqual(splits.count, 10)
        XCTAssertEqual(splits.first, StarterSplitPicker.Split(folder: "Full Body", days: 2...3, needs: ["barbell", "body only"]))
        let cases = try JSONDecoder().decode(PicksFixture.self, from: data("split-picks-cases.json")).cases
        XCTAssertEqual(cases.count, 26)
        for c in cases {
            XCTAssertEqual(StarterSplitPicker.fitting(splits, days: c.days, notOwned: Set(c.notOwned)).map(\.folder),
                           c.expect, c.id)
        }
    }

    func testUnreadableSplitsAreNone() {
        XCTAssertEqual(StarterSplitPicker.splits(from: Data("not json".utf8)), [])
        XCTAssertEqual(StarterSplitPicker.splits(from: Data(#"{"v":1,"routines":[]}"#.utf8)), [])
    }

    // MARK: - Tape

    struct TapeFixture: Decodable {
        let sites: [Site]
        let conversions: [Conversion]
        struct Site: Decodable { let backup, label, wire: String }
        struct Conversion: Decodable { let centimeters, inches: Double }
    }

    func testTapeSitesAreTheTable() throws {
        let f = try JSONDecoder().decode(TapeFixture.self, from: data("tape-sites.json"))
        XCTAssertEqual(TapeSite.allCases.map(\.rawValue), f.sites.map(\.backup))
        XCTAssertEqual(TapeSite.allCases.map(\.label), f.sites.map(\.label))
        XCTAssertEqual(TapeSite.allCases.map(\.wireCode), f.sites.map(\.wire))
        for c in f.conversions {
            XCTAssertEqual(TapeSite.inches(centimeters: c.centimeters), c.inches, "\(c.centimeters)")
        }
        XCTAssertEqual(TapeSite.centimeters(inches: 25), 63.5, accuracy: 1e-9)
        XCTAssertEqual(TapeSite(wireCode: "wa"), .waist)
        XCTAssertNil(TapeSite(wireCode: "xx"))
    }
}
