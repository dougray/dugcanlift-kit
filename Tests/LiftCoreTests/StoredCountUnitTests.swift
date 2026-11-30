import XCTest
import SwiftData
@testable import LiftCore

/// A counted ingredient that has been through a SwiftData store.
///
/// `IngredientParser.countUnit` contains a NUL, and the store reads it back as
/// "". Both iPhone apps hold their recipes in a store, so every reader of a
/// unit has to take "" as the count (`IngredientParser.isCount`). These save
/// to a real file and read it back through a new container, because an
/// in-memory store and an unsaved context both keep the sentinel intact.
final class StoredCountUnitTests: XCTestCase {

    private var storeURL: URL!

    override func setUpWithError() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("StoredCountUnitTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        storeURL = folder.appendingPathComponent("store.sqlite")
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
    }

    private func container() throws -> ModelContainer {
        try ModelContainer(
            for: Recipe.self, RecipeIngredient.self, PlannedMeal.self,
            configurations: ModelConfiguration(url: storeURL))
    }

    /// Saves "2 lemons" in one container and returns it fetched through a new
    /// one on the same file.
    private func storedLemons() throws -> (Recipe, ModelContext) {
        do {
            let context = ModelContext(try container())
            let recipe = Recipe(name: "Lemon bars", servings: 1)
            context.insert(recipe)
            let ingredient = IngredientParser.parse("2 lemons", sortOrder: 0)
            context.insert(ingredient)
            ingredient.recipe = recipe
            XCTAssertEqual(ingredient.unit, IngredientParser.countUnit)
            try context.save()
        }
        let context = ModelContext(try container())
        let recipes = try context.fetch(FetchDescriptor<Recipe>())
        XCTAssertEqual(recipes.count, 1)
        return (try XCTUnwrap(recipes.first), context)
    }

    func testTheStoreReadsTheCountBackAsEmpty() throws {
        let (recipe, _) = try storedLemons()
        let ingredient = try XCTUnwrap(recipe.ingredients?.first)
        // The platform behaviour this whole fix exists for. If this fails,
        // the store keeps the NUL now and `isCount`'s "" case is history.
        XCTAssertEqual(ingredient.unit, "")
        XCTAssertTrue(IngredientParser.isCount(ingredient.unit))
        XCTAssertEqual(ingredient.qty, 2)
        XCTAssertEqual(ingredient.item, "lemons")
    }

    func testAStoredCountPrintsBare() throws {
        let (recipe, _) = try storedLemons()
        let ingredient = try XCTUnwrap(recipe.ingredients?.first)
        XCTAssertEqual(ingredient.displayText, "2 lemons")
        XCTAssertFalse(ingredient.displayText.contains("  "))

        let line = try XCTUnwrap(ShoppingList.build(recipe: recipe, servings: 1).first)
        XCTAssertEqual(ShoppingAmountFormat.label(line.amounts), "2")
        XCTAssertEqual(CookFormat.amountsLabel(line.amounts), "2")
        XCTAssertEqual(ShoppingList.addedItemText(line), "lemons, 2")
    }

    func testAStoredCountAndAFreshCountAreOneLine() throws {
        let (stored, context) = try storedLemons()
        let fresh = Recipe(name: "Lemonade", servings: 1)
        context.insert(fresh)
        let ingredient = IngredientParser.parse("3 lemons", sortOrder: 0)
        context.insert(ingredient)
        ingredient.recipe = fresh
        XCTAssertEqual(ingredient.unit, IngredientParser.countUnit)

        let meals = [stored, fresh].map {
            PlannedMeal(recipe: $0, mealType: .dinner, plannedFor: .now, servings: 1)
        }
        let lines = ShoppingList.build(from: meals, recipes: [stored.id: stored, fresh.id: fresh])
        XCTAssertEqual(lines.count, 1)
        let line = try XCTUnwrap(lines.first)
        XCTAssertEqual(line.amounts, [IngredientParser.countUnit: 5])
        XCTAssertEqual(ShoppingList.addedItemText(line), "lemons, 5")
    }

    func testIsCount() {
        XCTAssertTrue(IngredientParser.isCount(IngredientParser.countUnit))
        XCTAssertTrue(IngredientParser.isCount(""))
        XCTAssertFalse(IngredientParser.isCount(nil))
        XCTAssertFalse(IngredientParser.isCount("g"))
        XCTAssertFalse(IngredientParser.isCount("count"))
        XCTAssertEqual(ShoppingAmountFormat.label(["": 2, "g": 400]), "2 + 400 g")
        XCTAssertEqual(CookFormat.amountsLabel(["": 2]), "2")
    }
}
