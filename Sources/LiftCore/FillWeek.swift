import Foundation

/// Fill my week: a plain, greedy, one-pass search that picks recipes from the
/// person's own library toward a day's macro goal, and the review's summary
/// lines. Nothing here books anything; the review is the gate.
///
/// Checked against `data/fill-week-cases.json`, the hand-written cases the
/// Android kit, LIFT web and Coach web are checked against, through
/// `cook/web/fill-week.js`. Spec: LIFT superproject
/// `docs/superpowers/specs/2026-12-02-cook-fill-week-drag-collections-duplicate-design.md`,
/// section 19.
///
/// It takes plain values, so LIFT (a meal's own scaled snapshot) and Coach (the
/// recipe's current figures times servings) each pass the figures that day
/// totals already read.
public enum FillWeek {

    public static let mealWords = ["breakfast", "lunch", "dinner", "snack"]
    public static let servingSteps: [Double] = [0.5, 1, 1.5, 2]
    public static let maxUsesPerWeek = 2

    /// A library recipe: per-serving figures, or nil when it has no macros.
    public struct Recipe: Equatable, Sendable {
        public var id: String
        public var name: String
        public var perServing: PlanDayTotals.Figures?
        public var tags: [String]

        public init(id: String, name: String, perServing: PlanDayTotals.Figures?, tags: [String]) {
            self.id = id
            self.name = name
            self.perServing = perServing
            self.tags = tags
        }
    }

    /// A meal already on the plan: its figures already scaled, or nil.
    public struct Planned: Equatable, Sendable {
        public var day: String
        public var slot: String
        public var recipeID: String
        public var figures: PlanDayTotals.Figures?

        public init(day: String, slot: String, recipeID: String, figures: PlanDayTotals.Figures?) {
            self.day = day
            self.slot = slot
            self.recipeID = recipeID
            self.figures = figures
        }
    }

    public struct Request: Equatable, Sendable {
        /// Today's day key; a day before it is skipped.
        public var today: String
        /// The plan's shown days, in order.
        public var days: [String]
        /// The chosen meal words.
        public var slots: [String]
        public var goal: PlanDayTotals.Figures?
        /// The selected tag chip, or nil for All.
        public var chip: String?
        public var recipes: [Recipe]
        public var planned: [Planned]

        public init(today: String, days: [String], slots: [String], goal: PlanDayTotals.Figures?,
                    chip: String?, recipes: [Recipe], planned: [Planned]) {
            self.today = today
            self.days = days
            self.slots = slots
            self.goal = goal
            self.chip = chip
            self.recipes = recipes
            self.planned = planned
        }
    }

    public struct Pick: Equatable, Sendable {
        public var day: String
        public var slot: String
        public var recipeID: String
        public var servings: Double

        public init(day: String, slot: String, recipeID: String, servings: Double) {
            self.day = day
            self.slot = slot
            self.recipeID = recipeID
            self.servings = servings
        }
    }

    public struct Result: Equatable, Sendable {
        /// In day, then slot, order.
        public var picks: [Pick]
        /// Empty chosen slots on days not skipped.
        public var slotsAsked: Int
        public var leftNoRecipe: Int
        public var leftGoalReached: Int
        /// Recipes that pass the chip but have no nutrition.
        public var recipesWithoutMacros: Int
        public var daysSkipped: Int

        public init(picks: [Pick] = [], slotsAsked: Int = 0, leftNoRecipe: Int = 0, leftGoalReached: Int = 0,
                    recipesWithoutMacros: Int = 0, daysSkipped: Int = 0) {
            self.picks = picks
            self.slotsAsked = slotsAsked
            self.leftNoRecipe = leftNoRecipe
            self.leftGoalReached = leftGoalReached
            self.recipesWithoutMacros = recipesWithoutMacros
            self.daysSkipped = daysSkipped
        }
    }

    /// The meal words among a recipe's tags (trimmed, ignoring case), lowercased.
    public static func mealTags(_ tags: [String]) -> Set<String> {
        Set(RecipeTags.normalize(tags).map { $0.lowercased() }.filter { mealWords.contains($0) })
    }

    // swiftlint:disable:next function_body_length cyclomatic_complexity
    public static func suggest(_ request: Request) -> Result {
        var result = Result()
        let goal = request.goal.flatMap { finite($0.calories) > 0 ? $0 : nil }
        let chosen = mealWords.filter { request.slots.contains($0) }
        let days = request.days
        let planned = request.planned.filter { days.contains($0.day) }

        var pool: [Recipe] = []
        for recipe in request.recipes where RecipeTags.matches(recipe.tags, chip: request.chip) {
            if PlanDayTotals.hasNutrition(recipe.perServing) { pool.append(recipe) } else { result.recipesWithoutMacros += 1 }
        }
        let meals = pool.map { mealTags($0.tags) }
        var eligible: [String: [Recipe]] = [:]
        for word in mealWords {
            let tagged = pool.indices.filter { meals[$0].contains(word) }.map { pool[$0] }
            eligible[word] = tagged.isEmpty ? pool.indices.filter { meals[$0].isEmpty }.map { pool[$0] } : tagged
        }

        var uses: [String: Int] = [:]
        for meal in planned { uses[meal.recipeID, default: 0] += 1 }

        for day in days {
            if RecipeTags.codePointLess(day, request.today) {
                result.daysSkipped += 1
                continue
            }
            let onDay = planned.filter { $0.day == day }
            let empty = chosen.filter { word in !onDay.contains { $0.slot == word } }
            result.slotsAsked += empty.count
            guard let goal else { continue }

            var running = Sum()
            for word in mealWords {
                for meal in onDay where meal.slot == word && PlanDayTotals.hasNutrition(meal.figures) {
                    running.add(meal.figures!, scale: 1)
                }
            }
            for meal in onDay where !mealWords.contains(meal.slot) && PlanDayTotals.hasNutrition(meal.figures) {
                running.add(meal.figures!, scale: 1)
            }
            var used = Set(onDay.map(\.recipeID))

            for (index, slot) in empty.enumerated() {
                if running.calories >= finite(goal.calories) {
                    result.leftGoalReached += 1
                    continue
                }
                let k = Double(empty.count - index)
                let goals = [goal.calories, goal.proteinG, goal.carbsG, goal.fatG].map(finite)
                let targets = zip(goals, running.values).map { ($0 - $1) / k }
                var best: Candidate?
                for recipe in eligible[slot] ?? [] where !used.contains(recipe.id)
                    && uses[recipe.id, default: 0] < maxUsesPerWeek {
                    let per = recipe.perServing!
                    let figures = [per.calories, per.proteinG, per.carbsG, per.fatG].map(finite)
                    for servings in servingSteps {
                        var d = 0.0
                        for i in 0..<4 where goals[i] > 0 {
                            let x = (servings * figures[i] - targets[i]) / goals[i]
                            d += x * x
                        }
                        let candidate = Candidate(recipe: recipe, servings: servings, d: d,
                                                  uses: uses[recipe.id, default: 0])
                        if best.map({ candidate.isBetter(than: $0) }) ?? true { best = candidate }
                    }
                }
                guard let best else {
                    result.leftNoRecipe += 1
                    continue
                }
                result.picks.append(Pick(day: day, slot: slot, recipeID: best.recipe.id, servings: best.servings))
                uses[best.recipe.id, default: 0] += 1
                used.insert(best.recipe.id)
                running.add(best.recipe.perServing!, scale: best.servings)
            }
        }
        return result
    }

    /// The review's summary lines, each only when its count is above 0.
    public static func summary(_ result: Result) -> [String] {
        var lines: [String] = []
        let n = result.picks.count
        if n > 0 {
            var days: [String] = []
            for pick in result.picks where !days.contains(pick.day) { days.append(pick.day) }
            lines.append(kitText("Suggested \(n == 1 ? kitText("\(n) meal") : kitText("\(n) meals")) for \(days.count == 1 ? kitText("\(days.count) day") : kitText("\(days.count) days"))."))
        } else if result.slotsAsked == 0 {
            lines.append(kitText("Nothing to suggest: every meal you picked is already planned."))
        } else {
            lines.append(kitText("Nothing to suggest."))
        }
        let e = result.leftNoRecipe
        if e > 0 {
            lines.append((e == 1 ? kitText("\(e) meal left empty: no recipe was left for it.") : kitText("\(e) meals left empty: no recipe was left for them.")))
        }
        let g = result.leftGoalReached
        if g > 0 {
            lines.append((g == 1 ? kitText("\(g) meal left empty: its day already reaches the calorie goal.") : kitText("\(g) meals left empty: their days already reach the calorie goal.")))
        }
        let m = result.recipesWithoutMacros
        if m > 0 {
            lines.append((m == 1 ? kitText("\(m) recipe has no macros, so it was not used.") : kitText("\(m) recipes have no macros, so they were not used.")))
        }
        let s = result.daysSkipped
        if s > 0 {
            lines.append((s == 1 ? kitText("\(s) day before today was skipped.") : kitText("\(s) days before today were skipped.")))
        }
        return lines
    }

    // MARK: - Private

    private static func finite(_ v: Double) -> Double { v.isFinite ? v : 0 }

    /// A running total, summed figure by figure in the order meals are added.
    private struct Sum {
        var calories = 0.0, proteinG = 0.0, carbsG = 0.0, fatG = 0.0
        var values: [Double] { [calories, proteinG, carbsG, fatG] }

        mutating func add(_ f: PlanDayTotals.Figures, scale: Double) {
            calories += finite(f.calories) * scale
            proteinG += finite(f.proteinG) * scale
            carbsG += finite(f.carbsG) * scale
            fatG += finite(f.fatG) * scale
        }
    }

    private struct Candidate {
        let recipe: Recipe
        let servings: Double
        let d: Double
        let uses: Int

        /// Smallest distance; ties to fewer uses, servings nearer 1, fewer
        /// servings, the name lowercased, the id lowercased (code-point order).
        func isBetter(than other: Candidate) -> Bool {
            if d != other.d { return d < other.d }
            if uses != other.uses { return uses < other.uses }
            let near = abs(servings - 1), otherNear = abs(other.servings - 1)
            if near != otherNear { return near < otherNear }
            if servings != other.servings { return servings < other.servings }
            let name = recipe.name.lowercased(), otherName = other.recipe.name.lowercased()
            if name != otherName { return RecipeTags.codePointLess(name, otherName) }
            return RecipeTags.codePointLess(recipe.id.lowercased(), other.recipe.id.lowercased())
        }
    }
}
