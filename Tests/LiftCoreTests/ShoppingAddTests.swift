import XCTest
import SwiftData
@testable import LiftCore

/// "Add ingredients to the list" and the plan's list must not disagree: both
/// run through one aggregate, and these pin that they do.
final class ShoppingAddTests: XCTestCase {

    private var context: ModelContext!

    override func setUpWithError() throws {
        let container = try ModelContainer(
            for: Recipe.self, RecipeIngredient.self, PlannedMeal.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        context = ModelContext(container)
    }

    override func tearDown() {
        context = nil
    }

    private func recipe(_ name: String, servings: Double, lines: [String]) throws -> Recipe {
        let recipe = Recipe(name: name, servings: servings)
        context.insert(recipe)
        for (order, line) in lines.enumerated() {
            let ingredient = IngredientParser.parse(line, sortOrder: order)
            context.insert(ingredient)
            ingredient.recipe = recipe
        }
        // Not saved: a fetch from the store reads the count sentinel's NUL
        // back as "", which is a store question, not an aggregation one.
        return recipe
    }

    func testAddedRecipeMatchesPlanList() throws {
        let chili = try recipe("Chili", servings: 3, lines: [
            "600 g Chicken thigh",
            "5 eggs",
            "1 tbsp olive oil",
            "2 tbsp olive oil",
            "a handful of parsley",
            "250 ml stock",
        ])
        // An optional ingredient stays off both.
        let optional = IngredientParser.parse("50 g cheese", sortOrder: 9)
        optional.isOptional = true
        context.insert(optional)
        optional.recipe = chili

        let meal = PlannedMeal(recipe: chili, mealType: .dinner, plannedFor: .now, servings: 2)
        let fromPlan = ShoppingList.build(from: [meal], recipes: [chili.id: chili])
        let fromAdd = ShoppingList.build(recipe: chili, servings: 2)
        XCTAssertEqual(fromAdd, fromPlan)
        XCTAssertFalse(fromAdd.contains { $0.key == "cheese" })
        let oil = try XCTUnwrap(fromAdd.first { $0.key == "olive oil" })
        XCTAssertEqual(try XCTUnwrap(oil.amounts["tbsp"]), 2, accuracy: 1e-12)
    }

    func testPlanListIsUnchangedForExistingCallers() throws {
        // Two meals of two recipes sharing an item: summed into one line,
        // sorted by key, first spelling kept, unparsed kept.
        let a = try recipe("A", servings: 2, lines: ["200 g Rice", "salt to taste"])
        let b = try recipe("B", servings: 4, lines: ["400 g rice", "2 eggs"])
        let meals = [
            PlannedMeal(recipe: a, mealType: .lunch, plannedFor: .now, servings: 1),
            PlannedMeal(recipe: b, mealType: .dinner, plannedFor: .now, servings: 2),
        ]
        let lines = ShoppingList.build(from: meals, recipes: [a.id: a, b.id: b])
        // 1.21.0 stamps each line's aisle; keys, names, amounts and unparsed
        // text are what they always were.
        XCTAssertEqual(lines, [
            ShoppingListLine(key: "eggs", displayName: "eggs",
                             amounts: [IngredientParser.countUnit: 1], unparsed: [], aisle: .dairy),
            ShoppingListLine(key: "rice", displayName: "Rice", amounts: ["g": 300], unparsed: [], aisle: .pantry),
            ShoppingListLine(key: "salt to taste", displayName: "salt to taste",
                             amounts: [:], unparsed: ["salt to taste"], aisle: .other),
        ])
        // A meal whose recipe is missing adds nothing.
        let orphan = PlannedMeal(recipe: Recipe(name: "Gone"), mealType: .dinner, plannedFor: .now)
        XCTAssertEqual(ShoppingList.build(from: meals + [orphan], recipes: [a.id: a, b.id: b]), lines)
    }

    func testAddedItemText() throws {
        let r = try recipe("Thighs", servings: 2, lines: [
            "600 g Chicken thigh",
            "a handful of parsley",
            "5 eggs",
            "1 tbsp olive oil",
            "olive oil",
        ])
        let lines = ShoppingList.build(recipe: r, servings: 2)
        let text = Dictionary(uniqueKeysWithValues: lines.map { ($0.key, ShoppingList.addedItemText($0)) })
        XCTAssertEqual(text["chicken thigh"], "Chicken thigh, 600 g")
        XCTAssertEqual(text["a handful of parsley"], "a handful of parsley", "nothing parsed: the raw text, bare")
        XCTAssertEqual(text["eggs"], "eggs, 5", "a count prints bare")
        XCTAssertEqual(text["olive oil"], "olive oil, 1 tbsp",
                       "unparsed text that only repeats the name is left out, as the list leaves it out")
        let basil = ShoppingList.build(recipe: try recipe("Basil", servings: 1, lines: [
            "10 g basil", "basil leaves to finish"]), servings: 1)
        XCTAssertEqual(basil.map(ShoppingList.addedItemText).sorted(),
                       ["basil leaves to finish", "basil, 10 g"],
                       "different unparsed text is a line of its own or follows the amounts, never dropped")

        let third = ShoppingList.build(recipe: try recipe("Eggs", servings: 3, lines: ["5 eggs"]), servings: 1)
        XCTAssertEqual(third.map(ShoppingList.addedItemText), ["eggs, 1.67"])
    }
}

/// `ShoppingList.build(portions:)`: several recipes at chosen servings, one
/// aggregate, what "Add all to the list" adds (spec section 30).
final class ShoppingPortionsTests: XCTestCase {

    private var context: ModelContext!

    override func setUpWithError() throws {
        let container = try ModelContainer(
            for: Recipe.self, RecipeIngredient.self, PlannedMeal.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        context = ModelContext(container)
    }

    override func tearDown() { context = nil }

    private func recipe(_ name: String, servings: Double, lines: [String]) -> Recipe {
        let recipe = Recipe(name: name, servings: servings)
        context.insert(recipe)
        for (order, line) in lines.enumerated() {
            let ingredient = IngredientParser.parse(line, sortOrder: order)
            context.insert(ingredient)
            ingredient.recipe = recipe
        }
        return recipe
    }

    func testBuildPortionsEqualsOneRecipeBuild() {
        let chili = recipe("Chili", servings: 4, lines: ["600 g Chicken thigh", "2 lemons", "Salt to taste"])
        XCTAssertEqual(ShoppingList.build(portions: [(recipe: chili, servings: 6)]),
                       ShoppingList.build(recipe: chili, servings: 6))
    }

    func testPortionsAggregateIntoOneSetOfLines() {
        let turkey = recipe("Roast turkey", servings: 8, lines: ["4000 g turkey", "2 lemons"])
        let sauce = recipe("Cranberry sauce", servings: 4, lines: ["340 g cranberries", "1 lemons"])
        let lines = ShoppingList.build(portions: [(recipe: turkey, servings: 4), (recipe: sauce, servings: 8)])
        XCTAssertEqual(lines.map(\.key), ["cranberries", "lemons", "turkey"])
        XCTAssertEqual(lines.first { $0.key == "turkey" }?.amounts, ["g": 2000])
        XCTAssertEqual(lines.first { $0.key == "cranberries" }?.amounts, ["g": 680])
        XCTAssertEqual(lines.first { $0.key == "lemons" }?.amounts, [IngredientParser.countUnit: 3])
    }

    func testNoPortionsIsNoLines() {
        XCTAssertEqual(ShoppingList.build(portions: []), [])
    }
}
