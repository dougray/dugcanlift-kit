import XCTest
@testable import LiftCore

/// Recipe tags' rules. The same names are in the Kotlin kit's RecipeTagsTest
/// and the web's tags.test.mjs.
final class RecipeTagsTests: XCTestCase {

    func testNormalizeDropsBlankAndTrims() {
        XCTAssertEqual(RecipeTags.normalize(["  dinner\n", " ", "Dinner", "meal prep"]), ["dinner", "meal prep"])
        XCTAssertEqual(RecipeTags.normalize(["\u{00A0}quick\u{FEFF}", "\t"]), ["quick"])
    }

    func testNormalizeNeverCuts() {
        let long = String(repeating: "a", count: 60)
        XCTAssertEqual(RecipeTags.normalize([long]), [long])
        XCTAssertEqual(RecipeTags.editorMaxLength, 40)
    }

    func testRestoreUnionsIgnoringCase() {
        XCTAssertEqual(RecipeTags.union(local: ["Dinner"], incoming: ["dinner", "meal prep"]), ["Dinner", "meal prep"])
        XCTAssertEqual(RecipeTags.union(local: [], incoming: ["a"]), ["a"])
        XCTAssertEqual(RecipeTags.union(local: ["a"], incoming: []), ["a"])
    }

    func testLenientDropsNonStrings() throws {
        let json = try JSONSerialization.jsonObject(with: Data(#"["a", 3, null, "b"]"#.utf8))
        XCTAssertEqual(RecipeTags.lenient(json), ["a", "b"])
        XCTAssertEqual(RecipeTags.lenient("a"), [])
        XCTAssertEqual(RecipeTags.lenient(nil), [])
        XCTAssertEqual(RecipeTags.lenient(["0": "a"]), [])
    }

    func testChipsMostUsedFirst() {
        XCTAssertEqual(RecipeTags.chips([["dinner"], ["Dinner", "quick"], ["dinner"]]), ["dinner", "quick"])
    }

    func testChipSpellingTiesByCodePoint() {
        XCTAssertEqual(RecipeTags.chips([["Dinner"], ["dinner"]]), ["Dinner"])
        XCTAssertEqual(RecipeTags.chips([["b"], ["a"], ["B"]]), ["B", "a"])
    }

    func testChipOrderTiesByCodePointNotCodeUnit() {
        XCTAssertEqual(RecipeTags.chips([["\u{1F600}"], ["\u{FF21}"]]), ["\u{FF21}", "\u{1F600}"])
    }

    func testARecipeCountsATagOnce() {
        XCTAssertEqual(RecipeTags.chips([["a", "A"], ["b"], ["b"]]), ["b", "a"])
    }

    func testMatchesIgnoresCaseAndNilIsAll() {
        XCTAssertTrue(RecipeTags.matches(["Dinner"], chip: "dinner"))
        XCTAssertFalse(RecipeTags.matches(["Dinner"], chip: "quick"))
        XCTAssertTrue(RecipeTags.matches([], chip: nil))
    }

    func testAVanishedTagFallsBackToAll() {
        XCTAssertNil(RecipeTags.selection(after: "quick", chips: ["dinner"]))
        XCTAssertEqual(RecipeTags.selection(after: "dinner", chips: ["Dinner", "quick"]), "Dinner")
        XCTAssertNil(RecipeTags.selection(after: nil, chips: ["dinner"]))
    }

    func testSuggestionsSkipTagsAlreadyOnTheRecipe() {
        XCTAssertEqual(RecipeTags.suggestions(typed: "din", existing: ["Dinner"],
                                              chips: ["dinner", "late dinner", "quick"]), ["late dinner"])
        XCTAssertEqual(RecipeTags.suggestions(typed: " ", existing: ["quick"], chips: ["dinner", "quick"]), ["dinner"])
    }
}
