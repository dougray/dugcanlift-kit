import Foundation

/// A planned day's calories, protein, carbs and fat, the two lines Cook → Plan
/// shows under each day's heading, measured against a goal when there is one.
///
/// Checked against `data/plan-day-totals-cases.json`, the same hand-written
/// cases the Android kit, LIFT web and Coach web are checked against, through
/// `data/plan-day-totals-reference.mjs`. Spec: LIFT superproject
/// `docs/superpowers/specs/2026-11-30-plan-day-totals-design.md`.
///
/// It takes plain values rather than `PlannedMeal`, so LIFT (a meal's own
/// scaled snapshot) and Coach (the recipe's current figures times servings)
/// both call it with the figures that meal is logged or sent with.
public enum PlanDayTotals {

    /// One meal's figures, already scaled by its servings or grams, or a goal.
    public struct Figures: Equatable, Sendable {
        public var calories: Double
        public var proteinG: Double
        public var carbsG: Double
        public var fatG: Double

        public init(calories: Double, proteinG: Double, carbsG: Double, fatG: Double) {
            self.calories = calories
            self.proteinG = proteinG
            self.carbsG = carbsG
            self.fatG = fatG
        }
    }

    /// Present, and not the all-zero "macros not set" shape. Fiber does not
    /// count, and a non-finite figure reads as zero.
    public static func hasNutrition(_ f: Figures?) -> Bool {
        guard let f else { return false }
        return [f.calories, f.proteinG, f.carbsG, f.fatG].contains { finite($0) != 0 }
    }

    /// Zero or two lines: nothing when no meal of the day has nutrition,
    /// otherwise
    ///
    ///     1640 of 1748 kcal · from 3 of 4 meals
    ///     Protein 120 of 160 g · Carbs 150 of 167 g · Fat 55 of 49 g
    ///
    /// A meal without nutrition is never counted as zero: it is left out of
    /// the sums and the first line says how many meals the totals cover. A
    /// missing goal, or one whose calories are not above 0, is no goal, and
    /// the lines read totals only. Sums are unrounded; each number is rounded
    /// once, last, half away from zero on its shortest decimal string, with no
    /// digit grouping.
    public static func lines(meals: [Figures?], goal: Figures?) -> [String] {
        let covered = meals.compactMap { $0 }.filter { hasNutrition($0) }
        guard !covered.isEmpty else { return [] }
        let sum = Figures(
            calories: covered.reduce(0) { $0 + finite($1.calories) },
            proteinG: covered.reduce(0) { $0 + finite($1.proteinG) },
            carbsG: covered.reduce(0) { $0 + finite($1.carbsG) },
            fatG: covered.reduce(0) { $0 + finite($1.fatG) }
        )
        let usableGoal = goal.flatMap { finite($0.calories) > 0 ? $0 : nil }

        func of(_ figure: KeyPath<Figures, Double>, _ unit: String) -> String {
            let total = round(sum[keyPath: figure])
            guard let usableGoal else { return "\(total)\(unit)" }
            return kitText("\(total) of \(round(usableGoal[keyPath: figure]))") + unit
        }

        var first = of(\.calories, " kcal")
        if covered.count < meals.count {
            first += " · " + kitText("from \(covered.count) of \(meals.count) meals")
        }
        let protein = of(\.proteinG, " g"), carbs = of(\.carbsG, " g"), fat = of(\.fatG, " g")
        return [first, kitText("Protein \(protein) · Carbs \(carbs) · Fat \(fat)")]
    }

    private static func finite(_ v: Double) -> Double { v.isFinite ? v : 0 }

    private static func round(_ v: Double) -> String { CookRounding.text(finite(v), places: 0) }
}

extension PlanDayTotals.Figures {
    /// A meal's figures from its nutrition times a factor: a recipe's
    /// per-serving figures times the meal's servings, or 1 for nutrition that
    /// is already scaled (`PlannedMeal.scaledNutrition`). Fiber and the
    /// tracked-only nutrients are not part of a day's totals.
    public init(_ n: NutritionFacts, scale: Double = 1) {
        self.init(calories: n.calories * scale, proteinG: n.proteinG * scale,
                  carbsG: n.carbsG * scale, fatG: n.fatG * scale)
    }
}
