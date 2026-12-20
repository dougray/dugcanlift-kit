import XCTest
@testable import LiftCore

/// The kit's String Catalogs: every English key has a Spanish entry, marked
/// for review, carrying the same placeholders; and the words resolve to Spanish
/// when Spanish is the language read.
///
/// The catalogs are read as source, by `#filePath`, so this checks what is
/// committed rather than what a build compiled. That the catalogs hold every
/// key the code asks for is checked by building with
/// `swift build -Xswiftc -emit-localized-strings` and comparing the keys in
/// the `.stringsdata` files with the catalog's (see `KitLanguage`).
final class LocalizationTests: XCTestCase {

    override func tearDown() {
        KitLanguage.pinned = nil
        super.tearDown()
    }

    // MARK: - The tables

    static let catalogs = ["LiftCore", "LiftMap"]

    static func catalog(_ target: String) throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/\(target)/Localizable.xcstrings")
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
        return try XCTUnwrap(object as? [String: Any])
    }

    /// Format specifiers, positions dropped and sorted, so "%1$@ %2$lld" and
    /// "%lld %@" compare by what they hold; `{n}` is the Dough step's own.
    static func placeholders(_ text: String) -> [String] {
        let pattern = try! NSRegularExpression(pattern: #"%(?:\d+\$)?(lld|@|%)|\{n\}"#)
        let range = NSRange(text.startIndex..., in: text)
        return pattern.matches(in: text, range: range).map { match in
            let whole = (text as NSString).substring(with: match.range)
            if whole == "{n}" { return whole }
            return "%" + (text as NSString).substring(with: match.range(at: 1))
        }.sorted()
    }

    func testEveryEnglishKeyHasASpanishEntryAwaitingReview() throws {
        for target in Self.catalogs {
            let catalog = try Self.catalog(target)
            XCTAssertEqual(catalog["sourceLanguage"] as? String, "en", target)
            let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]], target)
            XCTAssertFalse(strings.isEmpty, target)
            for (key, entry) in strings {
                let localizations = entry["localizations"] as? [String: Any] ?? [:]
                let spanish = try XCTUnwrap(localizations["es"] as? [String: Any], "\(target): no Spanish for \(key)")
                let units = Self.stringUnits(spanish)
                XCTAssertFalse(units.isEmpty, "\(target): an empty Spanish entry for \(key)")
                for unit in units {
                    XCTAssertEqual(unit["state"] as? String, "needs_review",
                                   "\(target): Spanish for \(key) is not marked for review")
                    let value = try XCTUnwrap(unit["value"] as? String)
                    XCTAssertFalse(value.trimmingCharacters(in: .whitespaces).isEmpty, "\(target): \(key)")
                    XCTAssertEqual(Self.placeholders(value), Self.placeholders(key),
                                   "\(target): placeholders differ for \(key): \(value)")
                }
                // English is written out, so each bundle has an en.lproj, and
                // reads exactly as the key the code asks for.
                let english = try XCTUnwrap(localizations["en"] as? [String: Any], "\(target): no English for \(key)")
                if let unit = english["stringUnit"] as? [String: Any] {
                    XCTAssertEqual(unit["value"] as? String, key, "\(target): English differs from its key")
                } else {
                    let other = Self.plural(english)?["other"] as? [String: Any]
                    let unit = other?["stringUnit"] as? [String: Any]
                    XCTAssertEqual(unit?["value"] as? String, key, "\(target): English plural differs from its key")
                }
                if let plural = Self.plural(spanish) {
                    XCTAssertNotNil(plural["one"], "\(target): \(key)")
                    XCTAssertNotNil(plural["other"], "\(target): \(key)")
                    // A plural needs its English singular too, or "1 meals".
                    let english = try XCTUnwrap(localizations["en"] as? [String: Any], "\(target): \(key)")
                    let forms = try XCTUnwrap(Self.plural(english), "\(target): \(key)")
                    XCTAssertNotNil(forms["one"], "\(target): \(key)")
                    XCTAssertNotNil(forms["other"], "\(target): \(key)")
                    for unit in Self.stringUnits(english) {
                        XCTAssertEqual(Self.placeholders(unit["value"] as? String ?? ""), Self.placeholders(key),
                                       "\(target): English placeholders differ for \(key)")
                    }
                }
            }
        }
    }

    static func plural(_ localization: [String: Any]) -> [String: Any]? {
        (localization["variations"] as? [String: Any])?["plural"] as? [String: Any]
    }

    static func stringUnits(_ localization: [String: Any]) -> [[String: Any]] {
        if let unit = localization["stringUnit"] as? [String: Any] { return [unit] }
        return (plural(localization) ?? [:]).values.compactMap {
            ($0 as? [String: Any])?["stringUnit"] as? [String: Any]
        }
    }

    // MARK: - Spanish on screen

    func testADayOfThePlanReadsInSpanish() throws {
        try XCTSkipUnless(KitLanguage.liftCoreHasSpanish, "swift test on this toolchain does not compile String Catalogs")
        KitLanguage.pinned = "es"
        let meal = PlanDayTotals.Figures(calories: 820, proteinG: 60, carbsG: 75, fatG: 27.5)
        let goal = PlanDayTotals.Figures(calories: 1748, proteinG: 160, carbsG: 167, fatG: 49)
        // The glossary's sentences, word for word.
        XCTAssertEqual(PlanDayTotals.lines(meals: [meal, meal, nil], goal: goal), [
            "1640 de 1748 kcal · de 2 de 3 comidas",
            "Proteína 120 de 160 g · Carbohidratos 150 de 167 g · Grasa 55 de 49 g",
        ])
    }

    /// A weekday heads a day card, so it is capitalized like "Hoy" beside it.
    /// Dates only, so no compiled catalog is needed.
    func testAWeekdayHeadingStartsWithACapital() throws {
        let tuesday = try XCTUnwrap(DayKey.date(from: "2001-01-02"))
        KitLanguage.pinned = "es"
        XCTAssertEqual(CookFormat.dayLabel(tuesday), "Martes")
        KitLanguage.pinned = "en"
        XCTAssertEqual(CookFormat.dayLabel(tuesday), "Tuesday")
    }

    func testSpanishPluralsAndPlainWords() throws {
        try XCTSkipUnless(KitLanguage.liftCoreHasSpanish, "swift test on this toolchain does not compile String Catalogs")
        KitLanguage.pinned = "es"
        XCTAssertEqual(CookMode(steps: ["a", "b", "c"], recipeServings: 2).stepLabel, "Paso 1 de 3")
        XCTAssertEqual(MealType.snack.displayName, "Refrigerio")
        XCTAssertEqual(ShoppingAisle.produce.title, "Frutas y verduras")
        XCTAssertEqual(CookFormat.servingsLabel(1), "1 porción")
        XCTAssertEqual(CookFormat.servingsLabel(2.5), "2.5 porciones")
        XCTAssertEqual(DeloadRule.line(weight: 165, from: 185, sets: 1, reps: 8, unit: "lb"),
                       "Semana más ligera: 165 lb, 1 serie de 8. Cerca de un 10% menos que 185 lb.")
        XCTAssertEqual(DeloadRule.line(weight: 165, from: 185, sets: 2, reps: 8, unit: "lb"),
                       "Semana más ligera: 165 lb, 2 series de 8. Cerca de un 10% menos que 185 lb.")
    }

    /// The same calls read English again once English is pinned: nothing is
    /// cached in the language first asked for.
    func testTheLanguageIsReadEachTime() throws {
        try XCTSkipUnless(KitLanguage.liftCoreHasSpanish, "swift test on this toolchain does not compile String Catalogs")
        KitLanguage.pinned = "es"
        XCTAssertEqual(DoughStyles.all[0].name, "Napolitana")
        KitLanguage.pinned = "en"
        XCTAssertEqual(DoughStyles.all[0].name, "Neapolitan")
        XCTAssertEqual(CookFormat.servingsLabel(1), "1 serving")
        XCTAssertEqual(DeloadRule.line(weight: 165, from: 185, sets: 1, reps: 8, unit: "lb"),
                       "Lighter week: 165 lb, 1 set of 8. About 10% under 185 lb.")
    }
}
