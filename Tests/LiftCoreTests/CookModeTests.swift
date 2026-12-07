import SwiftData
import XCTest
@testable import LiftCore

/// Cook mode's rules. The same names are in the Kotlin kit's CookModeTest and
/// the web's cook-mode.test.mjs.
final class CookModeTests: XCTestCase {

    /// The kit's words are compared in English, byte for byte as every build's
    /// fixtures hold them, whatever language the Mac running the tests is in.
    override func setUp() {
        super.setUp()
        KitLanguage.pinned = "en"
    }

    func testStepLabel() {
        var mode = CookMode(steps: ["Boil", "Drain", "Serve"], recipeServings: 4)
        XCTAssertEqual(mode.stepLabel, "Step 1 of 3")
        mode.next()
        XCTAssertEqual(mode.stepLabel, "Step 2 of 3")
        XCTAssertEqual(mode.step, "Drain")
    }

    func testNextStopsAtTheLastStep() {
        var mode = CookMode(steps: ["a", "b"], recipeServings: 1)
        XCTAssertFalse(mode.canGoBack)
        mode.next()
        XCTAssertFalse(mode.canGoNext)
        mode.next()
        XCTAssertEqual(mode.index, 1)
        mode.back()
        mode.back()
        XCTAssertEqual(mode.index, 0)
        mode.go(to: 9)
        XCTAssertEqual(mode.index, 1)
    }

    func testBlankStepsAreDropped() {
        let mode = CookMode(steps: ["", "  \n", "Mix", "\u{00A0}"], recipeServings: 2)
        XCTAssertEqual(mode.steps, ["Mix"])
        XCTAssertEqual(mode.stepLabel, "Step 1 of 1")
    }

    func testNoSteps() {
        let mode = CookMode(steps: [], recipeServings: 2)
        XCTAssertFalse(mode.hasSteps)
        XCTAssertNil(mode.step)
        XCTAssertEqual(CookMode.noSteps, "This recipe has no steps yet.")
    }

    func testZeroServingsRecipeScalesAsOne() {
        for own in [0, -2, .nan, .infinity, 0.0001, 0.0009] as [Double] {
            var mode = CookMode(steps: ["a"], recipeServings: own)
            XCTAssertEqual(mode.servings, 1)
            XCTAssertEqual(mode.factor, 1)
            mode.stepServings(by: 1)
            XCTAssertEqual(mode.ingredientLines([IngredientParser.parse("2 cups rice", sortOrder: 0)]),
                           ["4 cups rice"])
        }
    }

    /// Recipe.init stores a blank or 0 as 0.0001; Cook mode must read that as 1,
    /// never scale by 10,000 ("40000 cups rice").
    func testABlankServingsRecipeScalesAsOne() throws {
        let container = try ModelContainer(for: Recipe.self, RecipeIngredient.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        let recipe = Recipe(name: "Rice", servings: 0)
        context.insert(recipe)
        let rice = IngredientParser.parse("2 cups rice", sortOrder: 0)
        context.insert(rice)
        rice.recipe = recipe
        var mode = CookMode(steps: recipe.steps, recipeServings: recipe.servings)
        XCTAssertEqual(mode.recipeServings, 1)
        mode.stepServings(by: 1)
        XCTAssertEqual(mode.servings, 2)
        XCTAssertEqual(mode.ingredientLines(recipe.ingredients ?? []), ["4 cups rice"])
        XCTAssertEqual(CookMode(steps: [], recipeServings: 0.5).recipeServings, 0.5)
    }

    func testServingsStepByOneWithAFloorOfOne() {
        var mode = CookMode(steps: ["a"], recipeServings: 2)
        XCTAssertEqual(mode.servings, 2)
        mode.stepServings(by: -1)
        mode.stepServings(by: -1)
        mode.stepServings(by: -1)
        XCTAssertEqual(mode.servings, 1)
        mode.stepServings(by: 1)
        XCTAssertEqual(mode.servings, 2)
    }

    func testScaledLines() {
        var mode = CookMode(steps: ["a"], recipeServings: 4)
        mode.stepServings(by: -1)
        mode.stepServings(by: -1)
        let lines = ["4 cups rice", "2 eggs", "Salt to taste", "1 cup oats"].enumerated()
            .map { IngredientParser.parse($0.element, sortOrder: $0.offset) }
        XCTAssertEqual(mode.ingredientLines(lines), ["2 cups rice", "1 eggs", "Salt to taste", "0.5 cup oats"])
        // Order is sortOrder, not the order handed in.
        XCTAssertEqual(mode.ingredientLines(lines.reversed()).first, "2 cups rice")
        // A stored count reads back as "" and still prints bare.
        let stored = RecipeIngredient(rawText: "2 lemons", item: "lemons", qty: 2, unit: "", sortOrder: 0)
        XCTAssertEqual(mode.ingredientLines([stored]), ["1 lemons"])

        var third = CookMode(steps: ["a"], recipeServings: 3)
        third.stepServings(by: -2)
        XCTAssertEqual(third.ingredientLines([IngredientParser.parse("1 cup rice", sortOrder: 0)]),
                       ["0.333333 cup rice"])
    }

    func testStepTextNeverScales() {
        var mode = CookMode(steps: ["Add 2 cups rice and 400 g chicken"], recipeServings: 2)
        mode.stepServings(by: 2)
        XCTAssertEqual(mode.step, "Add 2 cups rice and 400 g chicken")
    }
}
