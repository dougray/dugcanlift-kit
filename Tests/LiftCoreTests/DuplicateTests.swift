import XCTest
import SwiftData
@testable import LiftCore

/// Duplicate a recipe or a routine (spec section 31): a new record with new ids
/// for it and every row under it, `createdAt` now, the copy name, and every
/// other stored field copied. The property lists below are checked against the
/// models' own schema, so a property added later cannot be silently dropped.
final class DuplicateTests: XCTestCase {

    private var context: ModelContext!

    override func setUpWithError() throws {
        let container = try ModelContainer(
            for: Recipe.self, RecipeIngredient.self, PlannedMeal.self, Routine.self,
            RoutineExercise.self, RoutinePrescribedSet.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        context = ModelContext(container)
    }

    override func tearDown() { context = nil }

    private func names(_ type: any PersistentModel.Type) -> Set<String> {
        Set(Schema([type]).entitiesByName["\(type)"]?.properties.map(\.name) ?? [])
    }

    // MARK: - Recipe

    /// Every stored property of `Recipe` is in exactly one of these lists.
    private let recipeCopied: Set<String> = [
        "sourceURL", "sourceAuthor", "servings", "prepMinutes", "cookMinutes", "steps",
        "nutritionPerServing", "nutritionIsEstimated", "totalWeightGrams", "sourceTranscript",
    ]
    private let recipeIdentity: Set<String> = ["id", "name", "createdAt"]
    private let recipeRows: Set<String> = ["ingredients"]

    private let ingredientCopied: Set<String> = [
        "rawText", "item", "qty", "unit", "grams", "foodRefID", "isOptional", "note", "sortOrder",
    ]
    private let ingredientIdentity: Set<String> = ["id", "recipe"]

    func testEveryStoredPropertyIsNamed() {
        XCTAssertEqual(names(Recipe.self), recipeCopied.union(recipeIdentity).union(recipeRows))
        XCTAssertEqual(names(RecipeIngredient.self), ingredientCopied.union(ingredientIdentity))
        XCTAssertEqual(names(Routine.self), routineCopied.union(routineIdentity).union(["exercises"]))
        XCTAssertEqual(names(RoutineExercise.self), exerciseCopied.union(["id", "routine", "prescribedSets"]))
        XCTAssertEqual(names(RoutinePrescribedSet.self), setCopied.union(["id", "exercise"]))
    }

    private func fullRecipe() -> Recipe {
        let recipe = Recipe(
            name: "Turkey chili", servings: 4, steps: ["Brown the turkey.", "Simmer."],
            sourceURL: URL(string: "https://example.com/chili"), sourceAuthor: "A. Cook",
            nutritionPerServing: NutritionFacts(calories: 520, proteinG: 41, carbsG: 38, fatG: 18, fiberG: 9,
                                                sugarG: 6, sodiumMg: 840, saturatedFatG: 5),
            nutritionIsEstimated: true, sourceTranscript: "brown the turkey...",
            createdAt: Date(timeIntervalSince1970: 1_700_000_000))
        recipe.prepMinutes = 15
        recipe.cookMinutes = 45
        recipe.totalWeightGrams = 1800
        context.insert(recipe)
        let lines: [RecipeIngredient] = [
            RecipeIngredient(rawText: "500 g ground turkey", item: "ground turkey", qty: 500, unit: "g", grams: 500,
                             foodRefID: "usda:123", note: "lean", sortOrder: 0),
            RecipeIngredient(rawText: "1 can beans", item: "beans", qty: 1, unit: "can", isOptional: true, sortOrder: 1),
            RecipeIngredient(rawText: "Salt to taste", sortOrder: 2),
        ]
        for line in lines {
            context.insert(line)
            line.recipe = recipe
        }
        return recipe
    }

    private func assertSameRecipeFields(_ a: Recipe, _ b: Recipe, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.sourceURL, b.sourceURL, file: file, line: line)
        XCTAssertEqual(a.sourceAuthor, b.sourceAuthor, file: file, line: line)
        XCTAssertEqual(a.servings, b.servings, file: file, line: line)
        XCTAssertEqual(a.prepMinutes, b.prepMinutes, file: file, line: line)
        XCTAssertEqual(a.cookMinutes, b.cookMinutes, file: file, line: line)
        XCTAssertEqual(a.steps, b.steps, file: file, line: line)
        XCTAssertEqual(a.nutritionPerServing, b.nutritionPerServing, file: file, line: line)
        XCTAssertEqual(a.nutritionIsEstimated, b.nutritionIsEstimated, file: file, line: line)
        XCTAssertEqual(a.totalWeightGrams, b.totalWeightGrams, file: file, line: line)
        XCTAssertEqual(a.sourceTranscript, b.sourceTranscript, file: file, line: line)
    }

    private func ingredientFields(_ r: Recipe) -> [String] {
        (r.ingredients ?? []).sorted { $0.sortOrder < $1.sortOrder }.map {
            "\($0.rawText)|\($0.item ?? "-")|\($0.qty.map { "\($0)" } ?? "-")|\($0.unit ?? "-")|"
                + "\($0.grams.map { "\($0)" } ?? "-")|\($0.foodRefID ?? "-")|\($0.isOptional)|\($0.note ?? "-")|\($0.sortOrder)"
        }
    }

    func testDuplicateRecipeCopiesEveryField() throws {
        let original = fullRecipe()
        let before = Date.now
        let copy = original.duplicated(name: "Turkey chili copy")
        XCTAssertEqual(copy.name, "Turkey chili copy")
        XCTAssertNotEqual(copy.id, original.id)
        XCTAssertGreaterThanOrEqual(copy.createdAt, before)
        assertSameRecipeFields(copy, original)
        XCTAssertEqual(ingredientFields(copy), ingredientFields(original))
        XCTAssertEqual(ingredientFields(copy).count, 3)
    }

    func testDuplicateSharesNoIngredientRow() throws {
        let original = fullRecipe()
        let copy = original.duplicated(name: "Turkey chili copy")
        try context.save()
        let originalIDs = Set((original.ingredients ?? []).map(\.id))
        let copyIDs = Set((copy.ingredients ?? []).map(\.id))
        XCTAssertEqual(copyIDs.count, 3)
        XCTAssertTrue(originalIDs.isDisjoint(with: copyIDs))
        XCTAssertTrue((copy.ingredients ?? []).allSatisfy { $0.recipe?.id == copy.id })
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<RecipeIngredient>()), 6)
    }

    func testDeletingEitherLeavesTheOtherWhole() throws {
        let original = fullRecipe()
        let copy = original.duplicated(name: "Turkey chili copy")
        let copyID = copy.id
        try context.save()
        let expected = ingredientFields(original)

        context.delete(original)
        try context.save()
        let left = try XCTUnwrap(try context.fetch(FetchDescriptor<Recipe>()).first)
        XCTAssertEqual(left.id, copyID)
        XCTAssertEqual(ingredientFields(left), expected)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<RecipeIngredient>()), 3)

        let second = left.duplicated(name: "Turkey chili copy 2")
        try context.save()
        context.delete(left)
        try context.save()
        XCTAssertEqual(try context.fetch(FetchDescriptor<Recipe>()).map(\.id), [second.id])
        XCTAssertEqual(ingredientFields(second), expected)
    }

    func testADuplicateOfAnUnsavedRecipeNeedsNoContext() {
        let original = Recipe(name: "Toast", servings: 2)
        let line = RecipeIngredient(rawText: "2 slices bread", item: "bread", qty: 2, unit: "slices")
        original.ingredients = [line]
        let copy = original.duplicated(name: "Toast copy")
        XCTAssertNil(copy.modelContext)
        XCTAssertEqual(copy.ingredients?.map(\.rawText), ["2 slices bread"])
        XCTAssertNotEqual(copy.ingredients?.first?.id, line.id)
    }

    // MARK: - Routine

    private let routineCopied: Set<String> = ["folder"]
    private let routineIdentity: Set<String> = ["id", "name", "createdAt"]
    private let exerciseCopied: Set<String> = ["name", "equipment", "orderIndex", "note"]
    private let setCopied: Set<String> = [
        "orderIndex", "targetWeightKg", "targetReps", "targetRPE", "targetDurationSec", "targetDistanceMeters",
    ]

    private func fullRoutine() -> Routine {
        let routine = Routine(name: "Push A", folder: "Push Pull Legs", createdAt: Date(timeIntervalSince1970: 1_700_000_000))
        context.insert(routine)
        let bench = RoutineExercise(name: "Bench Press", equipment: "barbell", orderIndex: 0, note: "pause the first rep")
        let fly = RoutineExercise(name: "Cable Fly", equipment: "cable", orderIndex: 1)
        for exercise in [bench, fly] {
            context.insert(exercise)
            exercise.routine = routine
        }
        let sets: [(RoutineExercise, RoutinePrescribedSet)] = [
            (bench, RoutinePrescribedSet(orderIndex: 0, targetWeightKg: 80, targetReps: 5, targetRPE: 8)),
            (bench, RoutinePrescribedSet(orderIndex: 1, targetWeightKg: 70, targetReps: 8)),
            (fly, RoutinePrescribedSet(orderIndex: 0, targetReps: 12)),
            (fly, RoutinePrescribedSet(orderIndex: 1, targetDurationSec: 45, targetDistanceMeters: 0)),
        ]
        for (exercise, set) in sets {
            context.insert(set)
            set.exercise = exercise
        }
        return routine
    }

    private func routineFields(_ r: Routine) -> [String] {
        r.orderedExercises.map { e in
            "\(e.name)|\(e.equipment)|\(e.orderIndex)|\(e.note ?? "-")|"
                + e.orderedSets.map { s in
                    [s.targetWeightKg.map { "\($0)" }, s.targetReps.map { "\($0)" }, s.targetRPE.map { "\($0)" },
                     s.targetDurationSec.map { "\($0)" }, s.targetDistanceMeters.map { "\($0)" }]
                        .map { $0 ?? "-" }.joined(separator: ",") + "@\(s.orderIndex)"
                }.joined(separator: ";")
        }
    }

    func testDuplicateRoutineCopiesEveryField() throws {
        let original = fullRoutine()
        let before = Date.now
        let (copy, _, _) = original.duplicated(name: "Push A copy")
        XCTAssertEqual(copy.name, "Push A copy")
        XCTAssertEqual(copy.folder, "Push Pull Legs")
        XCTAssertNotEqual(copy.id, original.id)
        XCTAssertGreaterThanOrEqual(copy.createdAt, before)
        XCTAssertEqual(routineFields(copy), routineFields(original))
        XCTAssertEqual(routineFields(copy).count, 2)
    }

    func testRoutineIDMapsCoverEverySet() throws {
        let original = fullRoutine()
        let (copy, exerciseIDs, setIDs) = original.duplicated(name: "Push A copy")
        try context.save()
        let oldExercises = original.orderedExercises
        let newExercises = copy.orderedExercises
        XCTAssertEqual(Set(exerciseIDs.keys), Set(oldExercises.map(\.id)))
        XCTAssertEqual(Set(exerciseIDs.values), Set(newExercises.map(\.id)))
        for (old, new) in zip(oldExercises, newExercises) {
            XCTAssertEqual(exerciseIDs[old.id], new.id)
            for (oldSet, newSet) in zip(old.orderedSets, new.orderedSets) {
                XCTAssertEqual(setIDs[oldSet.id], newSet.id)
            }
        }
        let oldSets = oldExercises.flatMap(\.orderedSets).map(\.id)
        XCTAssertEqual(Set(setIDs.keys), Set(oldSets))
        XCTAssertEqual(setIDs.count, 4)
        XCTAssertTrue(Set(setIDs.values).isDisjoint(with: Set(oldSets)))
        XCTAssertTrue(Set(exerciseIDs.values).isDisjoint(with: Set(exerciseIDs.keys)))
    }

    func testDeletingTheOriginalRoutineLeavesTheCopyWhole() throws {
        let original = fullRoutine()
        let expected = routineFields(original)
        let (copy, _, _) = original.duplicated(name: "Push A copy")
        let copyID = copy.id
        try context.save()
        context.delete(original)
        try context.save()
        let left = try XCTUnwrap(try context.fetch(FetchDescriptor<Routine>()).first)
        XCTAssertEqual(left.id, copyID)
        XCTAssertEqual(routineFields(left), expected)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<RoutinePrescribedSet>()), 4)
    }
}
