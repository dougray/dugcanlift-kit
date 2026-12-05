import XCTest
import CryptoKit
@testable import LiftCore

/// `data/fill-week-cases.json` is the case table every build's Fill my week is
/// checked against: this kit, the Android kit, LIFT web and Coach web. Its
/// expectations are written by hand and checked by `cook/web/fill-week.js`
/// through `validate-fill-week-cases.mjs`, never generated from this code.
final class FillWeekTests: XCTestCase {

    /// The kit's words are compared in English, byte for byte as every build's
    /// fixtures hold them, whatever language the Mac running the tests is in.
    override func setUp() {
        super.setUp()
        KitLanguage.pinned = "en"
    }

    struct Fixture: Decodable {
        let cases: [Case]

        struct Case: Decodable {
            let id: String
            let today: String
            let days: [String]
            let slots: [String]
            let goal: Figures?
            let chip: String?
            let recipes: [Recipe]
            let planned: [Planned]
            let expect: Expect
        }

        struct Recipe: Decodable {
            let id, name: String
            let perServing: Figures?
            let tags: [String]
        }

        struct Planned: Decodable {
            let day, slot, recipeId: String
            let figures: Figures?
        }

        struct Pick: Decodable, Equatable {
            let day, slot, recipeId: String
            let servings: Double
        }

        struct Counts: Decodable, Equatable {
            let slotsAsked, leftNoRecipe, leftGoalReached, recipesWithoutMacros, daysSkipped: Int
        }

        struct Expect: Decodable {
            let picks: [Pick]
            let counts: Counts
            let summary: [String]
        }

        /// A figure is a number, or "NaN" / "Infinity" / "-Infinity", which JSON cannot hold.
        struct Figure: Decodable {
            let value: Double
            init(from decoder: Decoder) throws {
                let c = try decoder.singleValueContainer()
                if let d = try? c.decode(Double.self) { value = d; return }
                switch try c.decode(String.self) {
                case "NaN": value = .nan
                case "Infinity": value = .infinity
                case "-Infinity": value = -.infinity
                case let other:
                    throw DecodingError.dataCorruptedError(in: c, debugDescription: "not a figure: \(other)")
                }
            }
        }

        struct Figures: Decodable {
            let calories, proteinG, carbsG, fatG: Figure
            var value: PlanDayTotals.Figures {
                .init(calories: calories.value, proteinG: proteinG.value, carbsG: carbsG.value, fatG: fatG.value)
            }
        }
    }

    private func fixture() throws -> Fixture {
        try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: DoughTests.dataURL("fill-week-cases.json")))
    }

    private func request(_ c: Fixture.Case) -> FillWeek.Request {
        FillWeek.Request(
            today: c.today, days: c.days, slots: c.slots, goal: c.goal?.value, chip: c.chip,
            recipes: c.recipes.map { .init(id: $0.id, name: $0.name, perServing: $0.perServing?.value, tags: $0.tags) },
            planned: c.planned.map { .init(day: $0.day, slot: $0.slot, recipeID: $0.recipeId, figures: $0.figures?.value) })
    }

    func testEveryFixtureCase() throws {
        let cases = try fixture().cases
        XCTAssertEqual(cases.count, 34)
        for c in cases {
            let result = FillWeek.suggest(request(c))
            XCTAssertEqual(result.picks.map { Fixture.Pick(day: $0.day, slot: $0.slot, recipeId: $0.recipeID, servings: $0.servings) },
                           c.expect.picks, c.id)
            XCTAssertEqual(Fixture.Counts(slotsAsked: result.slotsAsked, leftNoRecipe: result.leftNoRecipe,
                                          leftGoalReached: result.leftGoalReached,
                                          recipesWithoutMacros: result.recipesWithoutMacros,
                                          daysSkipped: result.daysSkipped),
                           c.expect.counts, c.id)
            XCTAssertEqual(FillWeek.summary(result), c.expect.summary, c.id)
        }
    }

    func testTheFixtureMatchesItsChecksum() throws {
        let bytes = try Data(contentsOf: DoughTests.dataURL("fill-week-cases.json"))
        let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        let pinned = try String(contentsOf: DoughTests.dataURL("fill-week-cases.sha256"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertEqual(hash, pinned)
    }

    func testTheConstantsAreTheSpecs() {
        XCTAssertEqual(FillWeek.mealWords, ["breakfast", "lunch", "dinner", "snack"])
        XCTAssertEqual(FillWeek.servingSteps, [0.5, 1, 1.5, 2])
        XCTAssertEqual(FillWeek.maxUsesPerWeek, 2)
    }

    func testMealTagsAreTheMealWordsIgnoringCase() {
        XCTAssertEqual(FillWeek.mealTags([" Dinner ", "quick", "SNACK", "dinner", "brunch"]), ["dinner", "snack"])
        XCTAssertEqual(FillWeek.mealTags([]), [])
    }

    func testARecipeWithoutMacrosIsNeverPicked() {
        let some = PlanDayTotals.Figures(calories: 500, proteinG: 30, carbsG: 50, fatG: 20)
        let result = FillWeek.suggest(.init(
            today: "2026-12-07", days: ["2026-12-07", "2026-12-08"], slots: FillWeek.mealWords,
            goal: .init(calories: 2000, proteinG: 150, carbsG: 200, fatG: 60), chip: nil,
            recipes: [.init(id: "none", name: "None", perServing: nil, tags: []),
                      .init(id: "zero", name: "Zero", perServing: .init(calories: 0, proteinG: 0, carbsG: 0, fatG: 0), tags: []),
                      .init(id: "one", name: "One", perServing: some, tags: [])],
            planned: []))
        XCTAssertFalse(result.picks.isEmpty)
        XCTAssertTrue(result.picks.allSatisfy { $0.recipeID == "one" })
        XCTAssertEqual(result.recipesWithoutMacros, 2)
    }

    func testFillWordsNeverGrade() {
        let banned = ["best", "optimal", "perfect", "balanced", "match", "%"]
        let pick = FillWeek.Pick(day: "2026-12-07", slot: "dinner", recipeID: "r", servings: 1)
        for a in 0...2 { for b in 0...2 { for c in 0...2 { for d in 0...2 {
            let result = FillWeek.Result(picks: Array(repeating: pick, count: a), slotsAsked: b, leftNoRecipe: b,
                                         leftGoalReached: c, recipesWithoutMacros: d, daysSkipped: c)
            for line in FillWeek.summary(result) {
                for word in banned { XCTAssertFalse(line.lowercased().contains(word), line) }
            }
        }}}}
    }
}
