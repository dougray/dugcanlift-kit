import Foundation

/// The plain text a recipe and a shopping list are shared and printed as.
///
/// Six builds share and print these, and `data/recipe-text-cases.json` and
/// `data/shopping-text-cases.json` pin the words; `data/cook-text-reference.mjs`
/// is the reference. Value types with no view in them, so a screen's Share and
/// Print cannot drift apart and a test can read the result.

public enum RecipeText {

    /// Title, servings, then "Ingredients" as the person wrote them, numbered
    /// "Steps", and a per-serving line: each section only when it has
    /// something in it, a blank line between them, and no trailing newline.
    ///
    /// The per-serving line is left out when the macros are nil or the
    /// all-zero "macros not set" shape, never printed as a zero-calorie dish.
    public static func text(title: String, servings: Double, ingredients: [String], steps: [String],
                            perServing: NutritionFacts?) -> String {
        var out = [title, CookFormat.servingsLabel(servings)]
        if !ingredients.isEmpty {
            out += ["", kitText("Ingredients")] + ingredients.map { "- \($0)" }
        }
        if !steps.isEmpty {
            out += ["", kitText("Steps")] + steps.enumerated().map { "\($0.offset + 1). \($0.element)" }
        }
        if let m = perServing, [m.calories, m.proteinG, m.carbsG, m.fatG].contains(where: { $0 != 0 }) {
            func n(_ v: Double) -> String { CookRounding.text(v, places: 0) }
            let calories = n(m.calories), protein = n(m.proteinG), carbs = n(m.carbsG), fat = n(m.fatG)
            out += ["", kitText("Per serving: \(calories) kcal, \(protein) g protein, \(carbs) g carbs, \(fat) g fat")]
        }
        return out.joined(separator: "\n")
    }

    /// A stored recipe: its ingredients in `sortOrder` order, as written
    /// (`rawText`), because the relationship itself has no order.
    public static func text(for recipe: Recipe) -> String {
        let ingredients = (recipe.ingredients ?? [])
            .sorted { $0.sortOrder < $1.sortOrder }
            .map(\.rawText)
        return text(title: recipe.name, servings: recipe.servings, ingredients: ingredients,
                    steps: recipe.steps, perServing: recipe.nutritionPerServing)
    }
}

public enum ShoppingListText {

    /// A line as the list shows it. The aisle is given by the caller, never
    /// worked out here, so the fixture does not depend on an aisle table.
    public struct Line: Equatable, Sendable {
        public var name: String
        public var amounts: [String: Double]
        public var unparsed: [String]
        public var checked: Bool
        public var note: String?

        public init(name: String, amounts: [String: Double], unparsed: [String], checked: Bool,
                    note: String?) {
            self.name = name
            self.amounts = amounts
            self.unparsed = unparsed
            self.checked = checked
            self.note = note
        }
    }

    public struct Section: Equatable, Sendable {
        /// The heading when grouped. nil for an ungrouped list's one section.
        public var aisle: String?
        public var lines: [Line]

        public init(aisle: String?, lines: [Line]) {
            self.aisle = aisle
            self.lines = lines
        }
    }

    /// "Shopping list", then each non-empty section: its aisle heading when
    /// grouped, and per line `[ ]` or `[x]`, the name, `, amounts` (then any
    /// unparsed text not equal to the name, trimmed and in any case, joined
    /// with " + ") when it has any, and a `note:` line
    /// under it. Grouped lines are indented two spaces; ungrouped, none. No
    /// trailing newline.
    ///
    /// A grouped section with a nil aisle prints an empty heading line, as the
    /// reference does; callers always name one ("Other" when nothing matched).
    public static func text(_ sections: [Section], grouped: Bool) -> String {
        var out = [kitText("Shopping list")]
        let indent = grouped ? "  " : ""
        for section in sections where !section.lines.isEmpty {
            if grouped { out.append(section.aisle ?? "") }
            for line in section.lines {
                // Unparsed text that only repeats the line's own name is not
                // printed again: a line that never parsed is named by its raw
                // text, and "salt to taste, salt to taste" says nothing twice.
                let name = folded(line.name)
                let parts = (line.amounts.isEmpty ? [] : [ShoppingAmountFormat.label(line.amounts)])
                    + line.unparsed.filter { folded($0) != name }
                let tail = parts.isEmpty ? "" : ", \(parts.joined(separator: " + "))"
                out.append("\(indent)[\(line.checked ? "x" : " ")] \(line.name)\(tail)")
                if let note = line.note, !note.isEmpty {
                    out.append("\(indent)    " + kitText("note: \(note)"))
                }
            }
        }
        return out.joined(separator: "\n")
    }

    /// The reference's `t.trim().toLowerCase()`. Internal so
    /// `ShoppingList.addedItemText` drops the same repeats the list does.
    static func folded(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
