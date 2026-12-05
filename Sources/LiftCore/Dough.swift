import Foundation

/// The Dough tool: baker's percentages, the style table, and every string the
/// tool shows or saves.
///
/// Six builds show this calculator (LIFT and Coach on iPhone, Android and the
/// web), and `data/dough-cases.json` pins every number and word they print. The
/// rules are in `data/README.md` "Cook fixtures"; `data/dough-reference.mjs` is
/// the reference this file agrees with, operation for operation, because
/// floating-point arithmetic done in another order is another answer.
///
/// Grams are canonical. Ounces exist only in what is shown and what a person
/// types, converted at that edge, so switching units never relabels a number.

/// How the person reads weights. The raw values, "g" and "oz", are LIFT's
/// `recipeWeightUnit` preference values. Coach stores its preference as
/// `ServingUnit` values ("grams" / "ounces"), so Coach maps between the two
/// rather than reading this from its stored string.
public enum DoughUnit: String, CaseIterable, Sendable {
    case grams = "g"
    case ounces = "oz"
}

/// One row of the style table. Percentages are baker's percentages (flour is
/// 100), and `yeast` is instant dry yeast for a same-day ferment.
public struct DoughStyle: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    /// Pizza styles offer a diameter and a suggested piece weight from it.
    public let isPizza: Bool
    public let hydration: Double
    public let salt: Double
    public let oil: Double
    public let sugar: Double
    public let yeast: Double
    /// nil for a style with no diameter (pan, loaf).
    public let gramsPerSquareInch: Double?
    public let defaultPieces: Int
    public let defaultDiameter: Int?
    /// The diameter suggestion at the default diameter, for a pizza style.
    public let defaultPieceGrams: Double

    public init(id: String, name: String, isPizza: Bool,
                hydration: Double, salt: Double, oil: Double, sugar: Double, yeast: Double,
                gramsPerSquareInch: Double?, defaultPieces: Int, defaultDiameter: Int?,
                defaultPieceGrams: Double) {
        self.id = id
        self.name = name
        self.isPizza = isPizza
        self.hydration = hydration
        self.salt = salt
        self.oil = oil
        self.sugar = sugar
        self.yeast = yeast
        self.gramsPerSquareInch = gramsPerSquareInch
        self.defaultPieces = defaultPieces
        self.defaultDiameter = defaultDiameter
        self.defaultPieceGrams = defaultPieceGrams
    }
}

/// The style table's yeast column is instant dry; the others convert from it.
public enum DoughYeastType: String, CaseIterable, Sendable {
    case instant, activeDry, fresh

    /// The row's name in the table and the text, in the app's language.
    public var name: String {
        switch self {
        case .instant: kitText("Instant dry yeast")
        case .activeDry: kitText("Active dry yeast")
        case .fresh: kitText("Fresh yeast")
        }
    }

    /// The ingredient a saved recipe line names. English in every language:
    /// the line is read back by `IngredientParser`, and its words are what the
    /// aisle table and the food search match.
    public var ingredient: String {
        switch self {
        case .instant: "instant dry yeast"
        case .activeDry: "active dry yeast"
        case .fresh: "fresh yeast"
        }
    }

    /// Multiplies the instant figure.
    public var factor: Double {
        switch self {
        case .instant: 1
        case .activeDry: 1.25
        case .fresh: 3
        }
    }
}

/// A longer, colder ferment needs less yeast, by a fixed multiplier.
public enum DoughFermentation: String, CaseIterable, Sendable {
    case sameDay, overnight, coldMulti

    /// The picker's label.
    public var name: String {
        switch self {
        case .sameDay: kitText("Same day")
        case .overnight: kitText("Overnight")
        case .coldMulti: kitText("Two to three days")
        }
    }

    public var factor: Double {
        switch self {
        case .sameDay: 1
        case .overnight: 0.5
        case .coldMulti: 0.25
        }
    }

    /// The last line of the shared text.
    public var line: String {
        switch self {
        case .sameDay: kitText("Fermentation: same day, about 8 hours")
        case .overnight: kitText("Fermentation: overnight in the fridge, about 24 hours")
        case .coldMulti: kitText("Fermentation: in the fridge for two to three days")
        }
    }

    /// The ferment step of a saved recipe.
    public var step: String {
        switch self {
        case .sameDay: kitText("Cover and leave at room temperature for about 8 hours.")
        case .overnight: kitText("Cover and refrigerate for about 24 hours, then let it come to room temperature.")
        case .coldMulti: kitText("Cover and refrigerate for two to three days, then let it come to room temperature.")
        }
    }
}

/// The seed table every build uses. Hard-coded here and compared, field by
/// field, with `dough-cases.json` by `DoughTests`, so a value cannot drift
/// from the other five builds without a failing test.
public enum DoughStyles {

    /// Built when read, not stored: a style's name is in the app's language.
    public static var all: [DoughStyle] { [
        DoughStyle(id: "neapolitan", name: kitText("Neapolitan"), isPizza: true,
                   hydration: 62, salt: 2.8, oil: 0, sugar: 0, yeast: 0.3,
                   gramsPerSquareInch: 2.2, defaultPieces: 4, defaultDiameter: 12, defaultPieceGrams: 249),
        DoughStyle(id: "newYork", name: kitText("New York"), isPizza: true,
                   hydration: 62, salt: 2.5, oil: 3, sugar: 2, yeast: 0.5,
                   gramsPerSquareInch: 2.5, defaultPieces: 3, defaultDiameter: 16, defaultPieceGrams: 503),
        DoughStyle(id: "thinCrispy", name: kitText("Thin and crispy"), isPizza: true,
                   hydration: 55, salt: 2, oil: 3, sugar: 1, yeast: 0.6,
                   gramsPerSquareInch: 1.8, defaultPieces: 4, defaultDiameter: 12, defaultPieceGrams: 204),
        DoughStyle(id: "pan", name: kitText("Pan / Sicilian"), isPizza: false,
                   hydration: 72, salt: 2.2, oil: 4, sugar: 0, yeast: 0.7,
                   gramsPerSquareInch: nil, defaultPieces: 1, defaultDiameter: nil, defaultPieceGrams: 900),
        DoughStyle(id: "loaf", name: kitText("Sandwich loaf"), isPizza: false,
                   hydration: 65, salt: 2, oil: 3, sugar: 4, yeast: 1,
                   gramsPerSquareInch: nil, defaultPieces: 1, defaultDiameter: nil, defaultPieceGrams: 900),
    ] }

    /// Pizza diameters offered, in inches.
    public static let diameters: [Int] = [10, 12, 14, 16, 18]

    /// The steps of a saved recipe, in order. `divide` carries `{n}`, the
    /// piece count; `divideOne` replaces it for a single piece.
    public struct StepWords: Equatable, Sendable {
        public let mix: String
        public let knead: String
        public let divide: String
        public let divideOne: String
        public let bake: String
    }

    public static var steps: StepWords {
        StepWords(
            mix: kitText("Mix the flour and water until no dry flour is left, then rest for 20 minutes."),
            knead: kitText("Add the rest of the ingredients and knead until smooth."),
            divide: kitText("Divide into {n} pieces and shape each one."),
            divideOne: kitText("Shape the dough."),
            bake: kitText("Shape and bake."))
    }

    public static func style(id: String) -> DoughStyle? {
        all.first { $0.id == id }
    }

    /// `round(gPerIn² × π × (d/2)²)`, half-up to 1 g. nil for a style with
    /// no grams per square inch (pan, loaf), which has no diameter to offer.
    public static func suggestedPieceGrams(_ style: DoughStyle, diameter: Int) -> Double? {
        guard let density = style.gramsPerSquareInch else { return nil }
        let radius = Double(diameter) / 2
        let grams = density * Double.pi * radius * radius
        return Double(CookRounding.text(grams, places: 0)) ?? grams.rounded()
    }
}

/// The five percentages, with yeast already converted for type and
/// fermentation.
public struct DoughPercents: Equatable, Hashable, Sendable {
    public var hydration: Double
    public var salt: Double
    public var oil: Double
    public var sugar: Double
    public var yeast: Double

    public init(hydration: Double, salt: Double, oil: Double, sugar: Double, yeast: Double) {
        self.hydration = hydration
        self.salt = salt
        self.oil = oil
        self.sugar = sugar
        self.yeast = yeast
    }
}

/// Everything the calculator reads. Grams only.
public struct DoughInput: Equatable, Hashable, Sendable {
    public var style: DoughStyle
    /// 1 to 24 on screen; the screen holds that range.
    public var pieces: Int
    public var pieceGrams: Double
    public var yeastType: DoughYeastType
    public var fermentation: DoughFermentation
    /// Edited percentages, replacing all five; nil uses the style's.
    public var percents: DoughPercents?

    public init(style: DoughStyle, pieces: Int, pieceGrams: Double,
                yeastType: DoughYeastType = .instant, fermentation: DoughFermentation = .sameDay,
                percents: DoughPercents? = nil) {
        self.style = style
        self.pieces = pieces
        self.pieceGrams = pieceGrams
        self.yeastType = yeastType
        self.fermentation = fermentation
        self.percents = percents
    }

    /// A style at its own defaults: what the tool shows when a style is picked.
    public init(style: DoughStyle) {
        self.init(style: style, pieces: style.defaultPieces, pieceGrams: style.defaultPieceGrams)
    }

    /// The percentages the table uses. Yeast is `(style yeast × type factor) ×
    /// fermentation factor`, multiplied in that order (the reference's order).
    /// A value that is not a finite number of zero or more reads as 0, the
    /// same as a cleared field, so no input can put a NaN or a negative weight
    /// on screen.
    public var effectivePercents: DoughPercents {
        let p = percents ?? DoughPercents(
            hydration: style.hydration, salt: style.salt, oil: style.oil, sugar: style.sugar,
            yeast: style.yeast * yeastType.factor * fermentation.factor)
        return DoughPercents(hydration: Self.usable(p.hydration), salt: Self.usable(p.salt),
                             oil: Self.usable(p.oil), sugar: Self.usable(p.sugar), yeast: Self.usable(p.yeast))
    }

    /// `T`, the dough's weight: pieces × piece weight. A recipe saved from the
    /// tool stores this as its `totalWeightGrams`.
    public var totalGrams: Double {
        let total = Double(pieces) * pieceGrams
        return Self.usable(total)
    }

    static func usable(_ value: Double) -> Double {
        value.isFinite && value > 0 ? value : 0
    }
}

/// One table row, unrounded. Rounding happens once, in the text functions.
public struct DoughRow: Equatable, Sendable {
    /// "Flour", "Water", the yeast type's name...
    public let name: String
    /// What a saved recipe line names: "bread flour", "instant dry yeast".
    public let ingredient: String
    public let grams: Double
    public let percent: Double
    /// Yeast is shown a decimal finer than the rest, in grams and percent.
    public let isYeast: Bool

    public init(name: String, ingredient: String, grams: Double, percent: Double, isYeast: Bool) {
        self.name = name
        self.ingredient = ingredient
        self.grams = grams
        self.percent = percent
        self.isYeast = isYeast
    }
}

/// The maths and the words, with no view in it.
public enum DoughFormula {

    public static let gramsPerOunce = 28.349523125

    /// Flour, water, salt, yeast, then olive oil and sugar only above 0.
    /// Flour is `T / (1 + (h + s + o + g + y) / 100)`, so `T` stays fixed
    /// whatever the yeast does; every other row is flour × its percent / 100.
    public static func rows(_ input: DoughInput) -> [DoughRow] {
        let p = input.effectivePercents
        let divisor = 1 + (p.hydration + p.salt + p.oil + p.sugar + p.yeast) / 100
        let flour = input.totalGrams / divisor
        func row(_ name: String, _ ingredient: String, _ percent: Double, isYeast: Bool = false) -> DoughRow {
            DoughRow(name: name, ingredient: ingredient, grams: flour * percent / 100,
                     percent: percent, isYeast: isYeast)
        }
        var out = [
            DoughRow(name: kitText("Flour"), ingredient: "bread flour", grams: flour, percent: 100, isYeast: false),
            row(kitText("Water"), "water", p.hydration),
            row(kitText("Salt"), "salt", p.salt),
            row(input.yeastType.name, input.yeastType.ingredient, p.yeast, isYeast: true),
        ]
        if p.oil > 0 { out.append(row(kitText("Olive oil"), "olive oil", p.oil)) }
        if p.sugar > 0 { out.append(row(kitText("Sugar"), "sugar", p.sugar)) }
        return out
    }

    /// "1,545 g", "4.6 g", "16.49 oz". Grams to 1 g (yeast 0.1 g), ounces to
    /// 0.01 oz, digits grouped with "," in every locale. A non-zero weight
    /// too small to show in ounces is "<0.01 oz", never "0 oz".
    public static func amountText(_ grams: Double, unit: DoughUnit, isYeast: Bool) -> String {
        switch unit {
        case .ounces:
            let text = CookRounding.text(ouncesFromGrams(grams), places: 2)
            if text == "0" && grams > 0 { return "<0.01 oz" }
            return "\(grouped(text)) oz"
        case .grams:
            return "\(grouped(CookRounding.text(grams, places: isYeast ? 1 : 0))) g"
        }
    }

    /// "62%", "2.8%", "0.08%": one decimal, yeast two, trailing zeros dropped.
    public static func percentText(_ percent: Double, isYeast: Bool) -> String {
        "\(CookRounding.text(percent, places: isYeast ? 2 : 1))%"
    }

    /// "6 pieces · 425 g each · 2,550 g of dough".
    public static func summary(_ input: DoughInput, unit: DoughUnit) -> String {
        let pieces = (input.pieces == 1 ? kitText("\(input.pieces) piece") : kitText("\(input.pieces) pieces"))
        let each = amountText(input.pieceGrams, unit: unit, isYeast: false)
        let total = amountText(input.totalGrams, unit: unit, isYeast: false)
        return kitText("\(pieces) · \(each) each · \(total) of dough")
    }

    /// The Share/Print text: title, summary, a line per row, the fermentation.
    /// No trailing newline.
    public static func text(_ input: DoughInput, unit: DoughUnit) -> String {
        let rowLines = rows(input).map {
            "\($0.name) \(amountText($0.grams, unit: unit, isYeast: $0.isYeast)) · "
                + percentText($0.percent, isYeast: $0.isYeast)
        }
        return ([recipeTitle(input, unit: unit), summary(input, unit: unit)] + rowLines
                + [input.fermentation.line]).joined(separator: "\n")
    }

    /// "Neapolitan dough, 6 × 425 g", in the person's unit.
    public static func recipeTitle(_ input: DoughInput, unit: DoughUnit) -> String {
        let piece = amountText(input.pieceGrams, unit: unit, isYeast: false)
        return kitText("\(input.style.name) dough, \(String(input.pieces)) × \(piece)")
    }

    /// A saved recipe's ingredient lines: grams always, rounded as the table
    /// rounds them, with a `.` decimal and no grouping, because
    /// `IngredientParser` reads them back and refuses a comma in any locale.
    /// A row that rounds to nothing is left out rather than saved as
    /// "0 g water".
    ///
    /// The number is the rounded decimal's own text rather than
    /// `CookFormat.trimmed` of it: the two agree for every weight a dough
    /// has, and `trimmed`'s `%g` would cut a seven-digit weight to six
    /// significant figures.
    public static func recipeLines(_ input: DoughInput) -> [String] {
        rows(input).compactMap { row in
            let number = CookRounding.text(row.grams, places: row.isYeast ? 1 : 0)
            return number == "0" ? nil : "\(number) g \(row.ingredient)"
        }
    }

    /// Mix, knead, divide (or shape one), the fermentation's step, bake.
    public static func steps(_ input: DoughInput) -> [String] {
        let words = DoughStyles.steps
        return [
            words.mix,
            words.knead,
            input.pieces == 1
                ? words.divideOne
                : words.divide.replacingOccurrences(of: "{n}", with: String(input.pieces)),
            input.fermentation.step,
            words.bake,
        ]
    }

    public static func gramsFromOunces(_ ounces: Double) -> Double {
        ounces * gramsPerOunce
    }

    public static func ouncesFromGrams(_ grams: Double) -> Double {
        grams / gramsPerOunce
    }

    /// "1545" -> "1,545"; "2550.6" -> "2,550.6". Our own code rather than a
    /// `NumberFormatter`, so the separator is "," whatever the locale and the
    /// fixture holds one string.
    static func grouped(_ text: String) -> String {
        let parts = text.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        var whole = Substring(parts[0])
        let sign = whole.hasPrefix("-") ? "-" : ""
        if !sign.isEmpty { whole = whole.dropFirst() }
        var digits = Array(whole)
        var index = digits.count - 3
        while index > 0 {
            digits.insert(",", at: index)
            index -= 3
        }
        let fraction = parts.count > 1 ? ".\(parts[1])" : ""
        return sign + String(digits) + fraction
    }
}

/// Half away from zero on the value's shortest decimal string, then trailing
/// zeros dropped: "2.8", "100", "0". The same digits JavaScript's `String(v)`
/// and Kotlin's `BigDecimal.valueOf(v)` start from, so an exact binary tie
/// (1.005) rounds the same in all three languages. Always a `.` decimal.
enum CookRounding {

    static func text(_ value: Double, places: Int) -> String {
        guard value.isFinite else { return String(value) }
        // Decimal's exponent runs out near 1e±128: anything that small rounds
        // to zero at these places, and anything that large has no decimals.
        if value.magnitude < 1e-100 { return "0" }
        var exact = Decimal(string: String(value), locale: Locale(identifier: "en_US_POSIX"))
            ?? Decimal(value)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &exact, places, .plain)
        if rounded.isZero { return "0" }
        return NSDecimalNumber(decimal: rounded).stringValue
    }
}
