import XCTest
import SwiftData
@testable import LiftCore

/// `data/recipe-text-cases.json` and `data/shopping-text-cases.json`: the
/// Share/Print text every Cook build writes, by hand from the format in the
/// plan and checked by `cook-text-reference.mjs`. Never regenerated from here.
final class CookTextTests: XCTestCase {

    /// The kit's words are compared in English, byte for byte as every build's
    /// fixtures hold them, whatever language the Mac running the tests is in.
    override func setUp() {
        super.setUp()
        KitLanguage.pinned = "en"
    }

    private struct RecipeCases: Decodable {
        let cases: [Case]
        struct Case: Decodable {
            let id: String
            let title: String
            let servings: Double
            let ingredients: [String]
            let steps: [String]
            let perServing: Macros?
            let text: String
        }
        struct Macros: Decodable {
            let calories, proteinG, carbsG, fatG: Double
        }
    }

    private struct ShoppingCases: Decodable {
        let countUnit: String
        let cases: [Case]
        struct Case: Decodable {
            let id: String
            let grouped: Bool
            let sections: [Section]
            let text: String
        }
        struct Section: Decodable {
            let aisle: String?
            let lines: [Line]
        }
        struct Line: Decodable {
            let name: String
            let amounts: [String: Double]
            let unparsed: [String]
            let checked: Bool
            let note: String?
        }
    }

    private func load<T: Decodable>(_ name: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(contentsOf: DoughTests.dataURL(name)))
    }

    func testEveryRecipeTextCase() throws {
        let table: RecipeCases = try load("recipe-text-cases.json")
        XCTAssertFalse(table.cases.isEmpty)
        for c in table.cases {
            let macros = c.perServing.map {
                NutritionFacts(calories: $0.calories, proteinG: $0.proteinG, carbsG: $0.carbsG, fatG: $0.fatG)
            }
            XCTAssertEqual(RecipeText.text(title: c.title, servings: c.servings, ingredients: c.ingredients,
                                           steps: c.steps, perServing: macros),
                           c.text, c.id)
        }
    }

    func testARecipeReadsItsIngredientsInSortOrder() throws {
        let container = try ModelContainer(
            for: Recipe.self, RecipeIngredient.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        let recipe = Recipe(name: "Chicken and rice", servings: 4,
                            steps: ["Cook the rice.", "Serve."],
                            nutritionPerServing: NutritionFacts(calories: 519.6, proteinG: 38.5, carbsG: 44.49, fatG: 18))
        context.insert(recipe)
        // Inserted out of order: the text follows sortOrder, not insertion.
        for (order, line) in [(1, "300 g rice"), (0, "600 g chicken thigh"), (2, "salt to taste")] {
            let ingredient = IngredientParser.parse(line, sortOrder: order)
            context.insert(ingredient)
            ingredient.recipe = recipe
        }

        XCTAssertEqual(RecipeText.text(for: recipe), """
            Chicken and rice
            4 servings

            Ingredients
            - 600 g chicken thigh
            - 300 g rice
            - salt to taste

            Steps
            1. Cook the rice.
            2. Serve.

            Per serving: 520 kcal, 39 g protein, 44 g carbs, 18 g fat
            """)

        // The "macros not set" shape writes no per-serving line.
        recipe.nutritionPerServing = NutritionFacts(calories: 0, proteinG: 0, carbsG: 0, fatG: 0, sodiumMg: 300)
        XCTAssertFalse(RecipeText.text(for: recipe).contains("Per serving"))
        recipe.nutritionPerServing = nil
        XCTAssertFalse(RecipeText.text(for: recipe).contains("Per serving"))
    }

    func testEveryShoppingTextCase() throws {
        let table: ShoppingCases = try load("shopping-text-cases.json")
        XCTAssertEqual(table.countUnit, IngredientParser.countUnit)
        XCTAssertFalse(table.cases.isEmpty)
        for c in table.cases {
            let sections = c.sections.map { section in
                ShoppingListText.Section(aisle: section.aisle, lines: section.lines.map {
                    ShoppingListText.Line(name: $0.name, amounts: $0.amounts, unparsed: $0.unparsed,
                                          checked: $0.checked, note: $0.note)
                })
            }
            XCTAssertEqual(ShoppingListText.text(sections, grouped: c.grouped), c.text, c.id)
        }
    }

    func testShoppingAmountFormatRoundsHalfUpOnTheShortestDecimal() {
        XCTAssertEqual(ShoppingAmountFormat.amount(1.005), "1.01")
        XCTAssertEqual(ShoppingAmountFormat.amount(416.66666666666663), "416.67")
        XCTAssertEqual(ShoppingAmountFormat.amount(3), "3")
        XCTAssertEqual(ShoppingAmountFormat.amount(0.001), "0")
        XCTAssertEqual(ShoppingAmountFormat.label([IngredientParser.countUnit: 2, "g": 400.5]), "2 + 400.5 g")
    }
}
