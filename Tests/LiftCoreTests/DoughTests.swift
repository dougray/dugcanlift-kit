import XCTest
import CryptoKit
@testable import LiftCore

/// `data/dough-cases.json` is the table and the cases every Dough build is
/// checked against: this kit, the Android kit, LIFT web and Coach web. Its
/// expectations are written by hand and checked by `dough-reference.mjs`, never
/// generated from this code.
final class DoughTests: XCTestCase {

    /// The kit's words are compared in English, byte for byte as every build's
    /// fixtures hold them, whatever language the Mac running the tests is in.
    override func setUp() {
        super.setUp()
        KitLanguage.pinned = "en"
    }

    // MARK: - The fixture

    struct Fixture: Decodable {
        let styles: [Style]
        let diameters: [Int]
        let yeastTypes: [YeastType]
        let fermentations: [Fermentation]
        let steps: Steps
        let cases: [Case]

        struct Style: Decodable {
            let id: String
            let name: String
            let pizza: Bool
            let hydration, salt, oil, sugar, yeast: Double
            let gramsPerSquareInch: Double?
            let defaultPieces: Int
            let defaultDiameter: Int?
            let defaultPieceGrams: Double
        }
        struct YeastType: Decodable {
            let id, name, ingredient: String
            let factor: Double
        }
        struct Fermentation: Decodable {
            let id, name, line, step: String
            let factor: Double
        }
        struct Steps: Decodable {
            let mix, knead, divide, divideOne, bake: String
        }
        struct Percents: Decodable {
            let hydration, salt, oil, sugar, yeast: Double
        }
        struct Case: Decodable {
            let id: String
            let style: String
            let pieces: Int
            let pieceGrams: Double
            let unit: String
            let yeastType: String
            let fermentation: String
            let percents: Percents?
            let expect: Expect
        }
        struct Expect: Decodable {
            let totalGrams: Double
            let summary: String
            let rows: [Row]
            let text: String
            let recipe: Recipe
        }
        struct Row: Decodable, Equatable {
            let name, amount, percent: String
        }
        struct Recipe: Decodable {
            let title: String
            let servings: Int
            let totalWeightGrams: Double
            let lines: [String]
            let steps: [String]
        }
    }

    static func dataURL(_ name: String) -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // LiftCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // the package root
            .appendingPathComponent("data/\(name)")
    }

    private func fixture() throws -> Fixture {
        try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: Self.dataURL("dough-cases.json")))
    }

    private func input(_ c: Fixture.Case) throws -> DoughInput {
        let style = try XCTUnwrap(DoughStyles.style(id: c.style), c.id)
        return DoughInput(
            style: style,
            pieces: c.pieces,
            pieceGrams: c.pieceGrams,
            yeastType: try XCTUnwrap(DoughYeastType(rawValue: c.yeastType), c.id),
            fermentation: try XCTUnwrap(DoughFermentation(rawValue: c.fermentation), c.id),
            percents: c.percents.map {
                DoughPercents(hydration: $0.hydration, salt: $0.salt, oil: $0.oil, sugar: $0.sugar, yeast: $0.yeast)
            })
    }

    // MARK: - Tests

    func testEveryDoughCaseMatchesTheFixture() throws {
        let table = try fixture()
        XCTAssertGreaterThanOrEqual(table.cases.count, 14)
        for c in table.cases {
            let input = try input(c)
            let unit = try XCTUnwrap(DoughUnit(rawValue: c.unit), c.id)
            let rows = DoughFormula.rows(input).map {
                Fixture.Row(name: $0.name,
                            amount: DoughFormula.amountText($0.grams, unit: unit, isYeast: $0.isYeast),
                            percent: DoughFormula.percentText($0.percent, isYeast: $0.isYeast))
            }
            XCTAssertEqual(rows, c.expect.rows, c.id)
            XCTAssertEqual(DoughFormula.summary(input, unit: unit), c.expect.summary, c.id)
            XCTAssertEqual(DoughFormula.text(input, unit: unit), c.expect.text, c.id)
            XCTAssertEqual(DoughFormula.recipeTitle(input, unit: unit), c.expect.recipe.title, c.id)
            XCTAssertEqual(DoughFormula.recipeLines(input), c.expect.recipe.lines, c.id)
            XCTAssertEqual(DoughFormula.steps(input), c.expect.recipe.steps, c.id)
            XCTAssertEqual(input.pieces, c.expect.recipe.servings, c.id)
            XCTAssertEqual(input.totalGrams, c.expect.recipe.totalWeightGrams, accuracy: 1e-9, c.id)
            XCTAssertEqual(Double(CookRounding.text(input.totalGrams, places: 2)), c.expect.totalGrams, c.id)
        }
    }

    func testStylesMatchTheFixtureTable() throws {
        let table = try fixture()
        XCTAssertEqual(DoughStyles.all.map(\.id), table.styles.map(\.id))
        for (style, expected) in zip(DoughStyles.all, table.styles) {
            XCTAssertEqual(style.name, expected.name, expected.id)
            XCTAssertEqual(style.isPizza, expected.pizza, expected.id)
            XCTAssertEqual(style.hydration, expected.hydration, expected.id)
            XCTAssertEqual(style.salt, expected.salt, expected.id)
            XCTAssertEqual(style.oil, expected.oil, expected.id)
            XCTAssertEqual(style.sugar, expected.sugar, expected.id)
            XCTAssertEqual(style.yeast, expected.yeast, expected.id)
            XCTAssertEqual(style.gramsPerSquareInch, expected.gramsPerSquareInch, expected.id)
            XCTAssertEqual(style.defaultPieces, expected.defaultPieces, expected.id)
            XCTAssertEqual(style.defaultDiameter, expected.defaultDiameter, expected.id)
            XCTAssertEqual(style.defaultPieceGrams, expected.defaultPieceGrams, expected.id)
            // The default piece weight is the diameter suggestion at the
            // default diameter, so the two can never disagree.
            if let diameter = style.defaultDiameter {
                XCTAssertEqual(DoughStyles.suggestedPieceGrams(style, diameter: diameter),
                               style.defaultPieceGrams, expected.id)
            } else {
                XCTAssertNil(DoughStyles.suggestedPieceGrams(style, diameter: 12), expected.id)
            }
        }
        XCTAssertEqual(DoughStyles.diameters, table.diameters)

        XCTAssertEqual(DoughYeastType.allCases.map(\.rawValue), table.yeastTypes.map(\.id))
        for (type, expected) in zip(DoughYeastType.allCases, table.yeastTypes) {
            XCTAssertEqual(type.name, expected.name)
            XCTAssertEqual(type.ingredient, expected.ingredient)
            XCTAssertEqual(type.factor, expected.factor)
        }

        XCTAssertEqual(DoughFermentation.allCases.map(\.rawValue), table.fermentations.map(\.id))
        for (ferment, expected) in zip(DoughFermentation.allCases, table.fermentations) {
            XCTAssertEqual(ferment.name, expected.name)
            XCTAssertEqual(ferment.factor, expected.factor)
            XCTAssertEqual(ferment.line, expected.line)
            XCTAssertEqual(ferment.step, expected.step)
        }

        XCTAssertEqual(DoughStyles.steps.mix, table.steps.mix)
        XCTAssertEqual(DoughStyles.steps.knead, table.steps.knead)
        XCTAssertEqual(DoughStyles.steps.divide, table.steps.divide)
        XCTAssertEqual(DoughStyles.steps.divideOne, table.steps.divideOne)
        XCTAssertEqual(DoughStyles.steps.bake, table.steps.bake)
    }

    func testUnitSwitchConvertsThroughGrams() {
        let ounces = DoughFormula.ouncesFromGrams(425)
        XCTAssertEqual(DoughFormula.gramsFromOunces(ounces), 425)
        XCTAssertEqual(DoughFormula.ouncesFromGrams(28.349523125), 1)
        // The same 425 g shown both ways: converted, never relabelled.
        XCTAssertEqual(DoughFormula.amountText(425, unit: .grams, isYeast: false), "425 g")
        XCTAssertEqual(DoughFormula.amountText(425, unit: .ounces, isYeast: false), "14.99 oz")
    }

    func testTotalStaysFixedWhenYeastChanges() throws {
        let style = try XCTUnwrap(DoughStyles.style(id: "neapolitan"))
        var flours: Set<Double> = []
        for type in DoughYeastType.allCases {
            for ferment in DoughFermentation.allCases {
                let input = DoughInput(style: style, pieces: 6, pieceGrams: 425,
                                       yeastType: type, fermentation: ferment)
                let rows = DoughFormula.rows(input)
                XCTAssertEqual(rows.reduce(0) { $0 + $1.grams }, 2550, accuracy: 1e-9)
                XCTAssertEqual(input.totalGrams, 2550)
                XCTAssertEqual(input.effectivePercents.yeast, style.yeast * type.factor * ferment.factor)
                XCTAssertEqual(input.effectivePercents.hydration, style.hydration)
                flours.insert(rows[0].grams)
            }
        }
        // Yeast sits in the divisor, so flour moves with it.
        XCTAssertGreaterThan(flours.count, 1)
    }

    func testSavedLinesRoundTripThroughParser() throws {
        // IngredientParser takes no locale: it reads ASCII digits and "." only,
        // whatever the phone's region, so en_US and de_DE read a saved line
        // the same way by construction. What could still go wrong is the
        // writing side: a grouping comma, or a locale's decimal comma, which
        // the parser refuses rather than misreads. Pin both halves.
        XCTAssertEqual(IngredientParser.parse("4.6 g instant dry yeast", sortOrder: 0).grams, 4.6)
        XCTAssertNil(IngredientParser.parse("4,6 g instant dry yeast", sortOrder: 0).qty,
                     "a de_DE decimal comma is not read, so the lines must never carry one")
        XCTAssertNil(IngredientParser.parse("1,545 g bread flour", sortOrder: 0).qty,
                     "nor a grouping comma")

        let table = try fixture()
        for c in table.cases {
            let input = try input(c)
            let lines = DoughFormula.recipeLines(input)
            let expected = DoughFormula.rows(input).compactMap { row -> Double? in
                let text = CookRounding.text(row.grams, places: row.isYeast ? 1 : 0)
                return text == "0" ? nil : Double(text)
            }
            XCTAssertEqual(lines.count, expected.count, c.id)
            for (line, grams) in zip(lines, expected) {
                XCTAssertFalse(line.contains(","), "\(c.id): \(line)")
                let parsed = IngredientParser.parse(line, sortOrder: 0)
                XCTAssertEqual(parsed.unit, "g", "\(c.id): \(line)")
                XCTAssertEqual(parsed.grams, grams, "\(c.id): \(line)")
            }
        }
    }

    func testBlankPercentReadsAsZero() throws {
        let style = try XCTUnwrap(DoughStyles.style(id: "newYork"))
        // Every field cleared: what a blank reads as.
        let blank = DoughInput(style: style, pieces: 2, pieceGrams: 300,
                               percents: DoughPercents(hydration: 0, salt: 0, oil: 0, sugar: 0, yeast: 0))
        let rows = DoughFormula.rows(blank)
        XCTAssertEqual(rows.map(\.name), ["Flour", "Water", "Salt", "Instant dry yeast"],
                       "oil and sugar at 0 are hidden")
        XCTAssertEqual(rows[0].grams, 600)
        XCTAssertEqual(rows.reduce(0) { $0 + $1.grams }, 600)
        let text = DoughFormula.text(blank, unit: .grams)
        XCTAssertFalse(text.lowercased().contains("nan"), text)
        XCTAssertTrue(text.contains("Water 0 g · 0%"), text)
        XCTAssertTrue(text.contains("Instant dry yeast 0 g · 0%"), text)
        XCTAssertEqual(DoughFormula.recipeLines(blank), ["600 g bread flour"])

        // Junk a field might hand over reads as 0 too, never NaN or negative.
        let junk = DoughInput(style: style, pieces: 2, pieceGrams: 300,
                              percents: DoughPercents(hydration: .nan, salt: -5, oil: .infinity, sugar: 0, yeast: 0))
        XCTAssertEqual(junk.effectivePercents, DoughPercents(hydration: 0, salt: 0, oil: 0, sugar: 0, yeast: 0))
        for row in DoughFormula.rows(junk) {
            XCTAssertTrue(row.grams.isFinite && row.grams >= 0, row.name)
        }
        XCTAssertFalse(DoughFormula.text(junk, unit: .ounces).lowercased().contains("nan"))

        // Hydration edited to 100: flour and water split the dough.
        let wet = DoughInput(style: style, pieces: 1, pieceGrams: 400,
                             percents: DoughPercents(hydration: 100, salt: 0, oil: 0, sugar: 0, yeast: 0))
        XCTAssertEqual(DoughFormula.rows(wet).prefix(2).map(\.grams), [200, 200])
    }

    func testOunceYeastIsNeverShownAsZero() {
        XCTAssertEqual(DoughFormula.amountText(4.6, unit: .ounces, isYeast: true), "0.16 oz")
        XCTAssertEqual(DoughFormula.amountText(0.1, unit: .ounces, isYeast: true), "<0.01 oz")
        XCTAssertEqual(DoughFormula.amountText(0, unit: .ounces, isYeast: true), "0 oz")
    }

    func testDigitsAreGroupedWithACommaInEveryLocale() {
        XCTAssertEqual(DoughFormula.amountText(1234567.4, unit: .grams, isYeast: false), "1,234,567 g")
        XCTAssertEqual(DoughFormula.amountText(2550.64, unit: .grams, isYeast: true), "2,550.6 g")
        XCTAssertEqual(DoughFormula.amountText(999.4, unit: .grams, isYeast: false), "999 g")
        XCTAssertEqual(DoughFormula.amountText(999.5, unit: .grams, isYeast: false), "1,000 g")
    }

    func testFixturesMatchTheirChecksums() throws {
        for name in ["dough-cases", "recipe-text-cases", "shopping-text-cases"] {
            let bytes = try Data(contentsOf: Self.dataURL("\(name).json"))
            let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
            let pinned = try String(contentsOf: Self.dataURL("\(name).sha256"), encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            XCTAssertEqual(hash, pinned, name)
        }
    }
}
