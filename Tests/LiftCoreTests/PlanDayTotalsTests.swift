import XCTest
import CryptoKit
@testable import LiftCore

/// `data/plan-day-totals-cases.json` is the case table every build's
/// PlanDayTotals is checked against: this kit, the Android kit, LIFT web and
/// Coach web. Its expectations are written by hand and checked by
/// `plan-day-totals-reference.mjs`, never generated from this code.
final class PlanDayTotalsTests: XCTestCase {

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
            let meals: [Figures?]
            let goal: Figures?
            let lines: [String]
        }

        struct Figures: Decodable {
            let calories, proteinG, carbsG, fatG: Double

            var value: PlanDayTotals.Figures {
                PlanDayTotals.Figures(calories: calories, proteinG: proteinG, carbsG: carbsG, fatG: fatG)
            }
        }
    }

    private func fixture() throws -> Fixture {
        try JSONDecoder().decode(Fixture.self,
                                 from: Data(contentsOf: DoughTests.dataURL("plan-day-totals-cases.json")))
    }

    func testEveryFixtureCase() throws {
        let cases = try fixture().cases
        XCTAssertEqual(cases.count, 11)
        for c in cases {
            let lines = PlanDayTotals.lines(meals: c.meals.map { $0?.value }, goal: c.goal?.value)
            XCTAssertEqual(lines, c.lines, c.id)
        }
    }

    func testTheFixtureMatchesItsChecksum() throws {
        let bytes = try Data(contentsOf: DoughTests.dataURL("plan-day-totals-cases.json"))
        let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        let pinned = try String(contentsOf: DoughTests.dataURL("plan-day-totals-cases.sha256"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertEqual(hash, pinned)
    }

    // MARK: - Has nutrition

    func testFiberOnlyOrAllZeroIsNotSet() {
        XCTAssertFalse(PlanDayTotals.hasNutrition(nil))
        XCTAssertFalse(PlanDayTotals.hasNutrition(PlanDayTotals.Figures(NutritionFacts.zero)))
        XCTAssertFalse(PlanDayTotals.hasNutrition(PlanDayTotals.Figures(NutritionFacts(fiberG: 6))))
        XCTAssertFalse(PlanDayTotals.hasNutrition(
            PlanDayTotals.Figures(NutritionFacts(fiberG: 6, sugarG: 4, sodiumMg: 300, saturatedFatG: 2))))
        XCTAssertFalse(PlanDayTotals.hasNutrition(
            PlanDayTotals.Figures(calories: .nan, proteinG: 0, carbsG: 0, fatG: 0)))
        XCTAssertTrue(PlanDayTotals.hasNutrition(PlanDayTotals.Figures(calories: 0, proteinG: 0, carbsG: 0, fatG: 3)))
    }

    func testAFiberOnlyMealIsCountedAsMissingNotAsZero() {
        let meals: [PlanDayTotals.Figures?] = [
            PlanDayTotals.Figures(NutritionFacts(calories: 500, proteinG: 30, carbsG: 50, fatG: 20)),
            PlanDayTotals.Figures(NutritionFacts(fiberG: 8)),
        ]
        XCTAssertEqual(PlanDayTotals.lines(meals: meals, goal: nil),
                       ["500 kcal · from 1 of 2 meals", "Protein 30 g · Carbs 50 g · Fat 20 g"])
    }

    // MARK: - Where a meal's figures come from

    func testFiguresScaleARecipesPerServingNutrition() {
        let perServing = NutritionFacts(calories: 410.5, proteinG: 30.25, carbsG: 41, fatG: 12.5, fiberG: 5)
        XCTAssertEqual(PlanDayTotals.Figures(perServing, scale: 1.5),
                       PlanDayTotals.Figures(calories: 615.75, proteinG: 45.375, carbsG: 61.5, fatG: 18.75))
        XCTAssertEqual(PlanDayTotals.Figures(perServing),
                       PlanDayTotals.Figures(calories: 410.5, proteinG: 30.25, carbsG: 41, fatG: 12.5))
    }

    func testAServingsMealFeedsItsScaledNutrition() throws {
        let recipe = Recipe(name: "Chilli", servings: 4,
                            nutritionPerServing: NutritionFacts(calories: 520, proteinG: 38, carbsG: 45, fatG: 18))
        let meal = PlannedMeal(recipe: recipe, mealType: .dinner, plannedFor: .now, servings: 1.5)
        let figures = PlanDayTotals.Figures(try XCTUnwrap(meal.scaledNutrition))
        XCTAssertEqual(figures, PlanDayTotals.Figures(calories: 780, proteinG: 57, carbsG: 67.5, fatG: 27))
        // The same figures as a recipe's per-serving nutrition times servings, Coach's source.
        XCTAssertEqual(figures, PlanDayTotals.Figures(try XCTUnwrap(recipe.nutritionPerServing), scale: 1.5))
        XCTAssertEqual(PlanDayTotals.lines(meals: [figures], goal: nil),
                       ["780 kcal", "Protein 57 g · Carbs 68 g · Fat 27 g"])
    }

    func testAGramsMealFeedsItsScaledNutrition() throws {
        let recipe = Recipe(name: "Lasagne", servings: 4,
                            nutritionPerServing: NutritionFacts(calories: 600, proteinG: 40, carbsG: 50, fatG: 24))
        recipe.totalWeightGrams = 1200
        let meal = PlannedMeal(recipe: recipe, mealType: .dinner, plannedFor: .now, amountGrams: 450)
        let scaled = try XCTUnwrap(meal.scaledNutrition)
        let figures = PlanDayTotals.Figures(scaled)
        XCTAssertEqual(figures, PlanDayTotals.Figures(calories: scaled.calories, proteinG: scaled.proteinG,
                                                      carbsG: scaled.carbsG, fatG: scaled.fatG))
        // 450 g of a 1200 g dish of 2400 kcal.
        XCTAssertEqual(figures.calories, 900, accuracy: 1e-9)
        XCTAssertEqual(figures.proteinG, 60, accuracy: 1e-9)
        XCTAssertEqual(figures.carbsG, 75, accuracy: 1e-9)
        XCTAssertEqual(figures.fatG, 36, accuracy: 1e-9)
        XCTAssertEqual(PlanDayTotals.lines(meals: [figures], goal: nil),
                       ["900 kcal", "Protein 60 g · Carbs 75 g · Fat 36 g"])
    }

    func testAMealWithNoNutritionGivesNoFigures() {
        let recipe = Recipe(name: "Toast", servings: 1)
        let meal = PlannedMeal(recipe: recipe, mealType: .breakfast, plannedFor: .now)
        let figures = meal.scaledNutrition.map { PlanDayTotals.Figures($0) }
        XCTAssertNil(figures)
        XCTAssertEqual(PlanDayTotals.lines(meals: [figures], goal: nil), [])
    }
}
