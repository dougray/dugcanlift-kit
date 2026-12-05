import CryptoKit
import SwiftData
import XCTest
@testable import LiftCore

/// The aisle rule against `data/aisles-cases.json`, the hand-written cases
/// every build runs, and the table against `cook/web/aisles.js`'s.
final class ShoppingAisleTests: XCTestCase {

    /// The kit's words are compared in English, byte for byte as every build's
    /// fixtures hold them, whatever language the Mac running the tests is in.
    override func setUp() {
        super.setUp()
        KitLanguage.pinned = "en"
    }

    private struct Fixture: Decodable {
        let aisles: [String]
        let titles: [String]
        let cannedUnits: [String]
        let cases: [Case]

        struct Case: Decodable {
            let input: String
            let kind: String
            let aisle: String
            let unit: String?
            let reads: Reads?

            struct Reads: Decodable, Equatable {
                let item: String
                let unit: String?
            }
        }
    }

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

    private func fixture() throws -> Fixture {
        try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: DoughTests.dataURL("aisles-cases.json")))
    }

    /// The plan's list for one recipe of these lines, unsaved (see ShoppingAddTests).
    private func lines(_ texts: [String]) -> [ShoppingListLine] {
        let recipe = Recipe(name: "R", servings: 1)
        context.insert(recipe)
        for (order, text) in texts.enumerated() {
            let ingredient = IngredientParser.parse(text, sortOrder: order)
            context.insert(ingredient)
            ingredient.recipe = recipe
        }
        return ShoppingList.build(recipe: recipe, servings: 1)
    }

    func testEveryFixtureCase() throws {
        let cases = try fixture().cases
        XCTAssertGreaterThanOrEqual(cases.count, 160)
        for c in cases {
            switch c.kind {
            case "name", "note":
                XCTAssertEqual(ShoppingAisle.aisle(for: c.input, unit: c.unit).rawValue, c.aisle, c.input)
            case "noItem":
                let built = lines([c.input])
                XCTAssertEqual(built.count, 1, c.input)
                XCTAssertEqual(built.first?.aisle, .other, c.input)
            case "added":
                let read = ShoppingAisle.addedItem(c.input)
                XCTAssertEqual(read.map { Fixture.Case.Reads(item: $0.item, unit: $0.unit) }, c.reads, c.input)
                XCTAssertEqual(ShoppingAisle.aisle(forAddedText: c.input).rawValue, c.aisle, c.input)
            default:
                XCTFail("unknown kind \(c.kind)")
            }
        }
    }

    func testTheFixtureIsTheChecksummedFile() throws {
        let bytes = try Data(contentsOf: DoughTests.dataURL("aisles-cases.json"))
        let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        let pinned = try String(contentsOf: DoughTests.dataURL("aisles-cases.sha256"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertEqual(hash, pinned)
    }

    func testHeadingsInOrder() throws {
        let f = try fixture()
        XCTAssertEqual(ShoppingAisle.allCases.map(\.rawValue), f.aisles)
        XCTAssertEqual(ShoppingAisle.allCases.map(\.title), f.titles)
        XCTAssertEqual(ShoppingAisle.cannedUnits, f.cannedUnits)
        XCTAssertEqual(ShoppingAisle.allCases.map(\.title), [
            "Produce", "Meat & seafood", "Dairy & eggs", "Bakery", "Frozen", "Canned & jarred", "Pantry",
            "Spices", "Drinks", "Other",
        ])
    }

    func testTheTableIsTheWebTable() throws {
        let url = DoughTests.dataURL("../cook/web/aisles.js")
        let source = try String(contentsOf: url, encoding: .utf8)
        let block = try XCTUnwrap(source.components(separatedBy: "// TABLE BEGIN").last?
            .components(separatedBy: "// TABLE END").first)
        let entry = try NSRegularExpression(pattern: #"^\s*'([^']+)': '([a-z]+)',\s*$"#)
        var web: [String: String] = [:]
        for line in block.components(separatedBy: "\n") {
            let range = NSRange(line.startIndex..., in: line)
            guard let m = entry.firstMatch(in: line, range: range),
                  let k = Range(m.range(at: 1), in: line), let v = Range(m.range(at: 2), in: line) else { continue }
            XCTAssertNil(web[String(line[k])], "duplicate \(line[k])")
            web[String(line[k])] = String(line[v])
        }
        XCTAssertGreaterThan(web.count, 400)
        XCTAssertEqual(ShoppingAisle.table.mapValues(\.rawValue), web)
    }

    func testGroupedDropsEmptyAislesAndKeepsOrder() {
        let l = { (key: String, aisle: ShoppingAisle) in
            ShoppingListLine(key: key, displayName: key, amounts: [:], unparsed: [], aisle: aisle)
        }
        let grouped = ShoppingAisle.grouped([l("b milk", .dairy), l("a salt", .spices), l("c eggs", .dairy)])
        XCTAssertEqual(grouped.map(\.aisle), [.dairy, .spices])
        XCTAssertEqual(grouped.map { $0.lines.map(\.key) }, [["b milk", "c eggs"], ["a salt"]])
        XCTAssertTrue(ShoppingAisle.grouped([ShoppingListLine]()).isEmpty)
    }

    func testAnUnparsedLineIsOther() {
        // An ingredient with no parsed item, whatever its raw text mentions.
        let carrots = RecipeIngredient(rawText: "1 cup chopped carrots", sortOrder: 0)
        XCTAssertEqual(ShoppingAisle.aisle(forKey: "1 cup chopped carrots", ingredients: [carrots]), .other)
        let built = lines(["Salt to taste"])
        XCTAssertEqual(built.first?.key, "salt to taste")
        XCTAssertEqual(built.first?.aisle, .other)
    }

    func testAParsedLineCarriesItsAisle() {
        XCTAssertEqual(lines(["2 cups coconut milk"]).first?.aisle, .canned)
        XCTAssertEqual(lines(["400 g chicken thigh"]).first?.aisle, .meat)
    }

    func testACanUnitIsCanned() {
        XCTAssertEqual(lines(["1 can (14 oz) tomatoes"]).first?.aisle, .canned)
        XCTAssertEqual(ShoppingAisle.aisle(for: "tomatoes", unit: "can"), .canned)
        XCTAssertEqual(ShoppingAisle.aisle(for: "tomatoes"), .produce)
        // One can on any ingredient behind a merged line makes the line canned.
        let merged = lines(["2 tomatoes", "1 can tomatoes"])
        XCTAssertEqual(merged.map(\.key), ["tomatoes"])
        XCTAssertEqual(merged.first?.aisle, .canned)
    }

    func testAddedTextIsParsedThenMatched() {
        XCTAssertEqual(ShoppingAisle.addedItem("2 lemons"), .init(item: "lemons", unit: IngredientParser.countUnit))
        XCTAssertEqual(ShoppingAisle.addedItem("Chicken thigh, 600 g"), .init(item: "Chicken thigh", unit: "g"))
        XCTAssertEqual(ShoppingAisle.aisle(forAddedText: "Chicken thigh, 600 g"), .meat)
        XCTAssertNil(ShoppingAisle.addedItem("paper towels"))
        XCTAssertEqual(ShoppingAisle.aisle(forAddedText: "paper towels"), .other)
    }

    /// What Add ingredients writes reads back into the plan line's aisle.
    func testAddedItemTextRoundTripsToTheSameAisle() {
        for line in lines(["600 g chicken thigh", "2 cans black beans", "3 tbsp olive oil", "2 eggs"]) {
            XCTAssertEqual(ShoppingAisle.aisle(forAddedText: ShoppingList.addedItemText(line)), line.aisle,
                           ShoppingList.addedItemText(line))
        }
    }

    func testAddedAndDerivedOfOneNameShareAnAisle() {
        let derived = lines(["600 g chicken thigh"])
        XCTAssertEqual(derived.first?.aisle, .meat)
        XCTAssertEqual(ShoppingAisle.aisle(forAddedText: "Chicken thigh, 600 g"), derived.first?.aisle)
    }

    func testTiesGoToThePhraseThatStartsLatest() {
        XCTAssertEqual(ShoppingAisle.aisle(for: "chicken stock"), .canned)
        XCTAssertEqual(ShoppingAisle.aisle(for: "stock chicken"), .meat)
        XCTAssertEqual(ShoppingAisle.aisle(for: "coconut milk"), .canned)
    }

    func testAStoredCountLineStillHasItsAisle() {
        let ingredient = RecipeIngredient(rawText: "2 eggs", item: "eggs", qty: 2, unit: "", sortOrder: 0)
        XCTAssertEqual(ShoppingAisle.aisle(forKey: "eggs", ingredients: [ingredient]), .dairy)
    }
}
