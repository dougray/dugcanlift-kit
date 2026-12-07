import Foundation

/// Cook mode's rules: one step a page, the step label, and the Ingredients
/// sheet's scaled lines. A value type with no view in it, so every screen that
/// shows it, in LIFT and Coach, reads one tested rule. The Kotlin kit's
/// `CookMode` and the web's `cook/web/cook-mode.js` hold the same rules under
/// the same names.
///
/// - Blank steps are dropped; Back and Next stop at the ends (no wrap).
/// - Servings step by 1 with a floor of 1, starting at the recipe's own
///   servings; a recipe whose servings is 0, missing, or `Recipe`'s 0.0001
///   stand-in for blank (anything below 0.001) scales as 1.
/// - A parsed line reads its quantity times `servings / recipe servings`, its
///   unit (the count unit dropped) and its item ("1 eggs": the parser's words,
///   scaled, never re-pluralized); an unparsed line is its raw text.
/// - Numbers written inside a step never scale.
public struct CookMode: Equatable, Sendable {

    public static var noSteps: String { kitText("This recipe has no steps yet.") }

    /// A recipe's servings below this is "not set", read as 1. `Recipe.init`
    /// stores a blank or 0 as 0.0001 (so `ShoppingList` never divides by
    /// zero), and that sentinel must not scale a line 10,000 times.
    public static let leastRecipeServings = 0.001

    public let steps: [String]
    /// The recipe's own servings, 1 when it had none.
    public let recipeServings: Double
    public private(set) var index: Int = 0
    /// Never below 1.
    public var servings: Double {
        didSet { if !(servings >= 1) { servings = 1 } }
    }

    public init(steps: [String], recipeServings: Double) {
        self.steps = steps.filter { !IngredientParser.trimmedOfWhitespace($0).isEmpty }
        let own = recipeServings.isFinite && recipeServings >= Self.leastRecipeServings ? recipeServings : 1
        self.recipeServings = own
        self.servings = max(1, own)
    }

    public var hasSteps: Bool { !steps.isEmpty }
    public var canGoBack: Bool { index > 0 }
    public var canGoNext: Bool { index < steps.count - 1 }
    /// The step on screen; nil when the recipe has none.
    public var step: String? { hasSteps ? steps[index] : nil }
    /// "Step 3 of 8"; empty when there are no steps.
    public var stepLabel: String { hasSteps ? kitText("Step \(index + 1) of \(steps.count)") : "" }
    public var factor: Double { servings / recipeServings }

    public mutating func next() { if canGoNext { index += 1 } }
    public mutating func back() { if canGoBack { index -= 1 } }
    /// Moves to a page directly, as a swipe does; clamped to the steps.
    public mutating func go(to page: Int) { index = min(max(0, page), max(0, steps.count - 1)) }
    public mutating func stepServings(by delta: Double) { servings += delta }

    /// The Ingredients sheet's lines, in `sortOrder` order.
    public func ingredientLines(_ ingredients: [RecipeIngredient]) -> [String] {
        ingredients.sorted { $0.sortOrder < $1.sortOrder }.map { ingredient in
            guard let item = ingredient.item, let qty = ingredient.qty, qty.isFinite else {
                return ingredient.rawText
            }
            let unit = ingredient.unit.map { IngredientParser.isCount($0) ? "" : " \($0)" } ?? ""
            return "\(CookFormat.trimmed(qty * factor))\(unit) \(item)"
        }
    }
}
