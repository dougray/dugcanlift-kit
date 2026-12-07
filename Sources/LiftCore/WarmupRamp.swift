import Foundation

/// The warm-up ramp (1.22.0): the bar for 10, then 40% x 5, 60% x 3 and 80% x 2
/// of the working weight, each rounded down to what the gym can make.
///
/// Checked against `data/warmup-cases.json`, the hand-written cases the Kotlin
/// kit and LIFT web are checked against, through `warmup-reference.mjs`. Spec:
/// LIFT superproject `docs/superpowers/specs/2026-12-02-train-from-alpha-progression-design.md`,
/// rule 1. Unit-blind: the numbers are in whatever unit the caller's are.
public enum WarmupRamp {

    public struct Step: Equatable, Sendable {
        public let weight: Double
        public let reps: Int

        public init(weight: Double, reps: Int) {
            self.weight = weight
            self.reps = reps
        }
    }

    /// Tenths of the working weight, and reps.
    private static let ramp: [(tenths: Double, reps: Int)] = [(4, 5), (6, 3), (8, 2)]

    /// The ramp for working weight `working`.
    ///
    /// - `barWeight`: the bar for a bar lift, nil otherwise. A bar lift with
    ///   `working` at or under the bar gets no ramp.
    /// - `roundDown`: the heaviest load the current gym can make at or under a
    ///   weight (plate math for a bar, the dumbbells owned, or whole steps), 0
    ///   when it can make none.
    ///
    /// Each percent is `working x n / 10`, multiplied first so 225 x 6 / 10 is
    /// exactly 135. A step is kept only above 0, above the last kept step and
    /// below `working`, so a light weight gets fewer steps, never a repeat.
    public static func sets(working: Double, barWeight: Double?,
                            roundDown: (Double) -> Double) -> [Step] {
        guard working > 0 else { return [] }
        var steps: [Step] = []
        if let barWeight {
            guard working > barWeight else { return [] }
            steps.append(Step(weight: barWeight, reps: 10))
        }
        for (tenths, reps) in ramp {
            let weight = roundDown(working * tenths / 10)
            if weight > 0, weight > (steps.last?.weight ?? 0), weight < working {
                steps.append(Step(weight: weight, reps: reps))
            }
        }
        return steps
    }

    /// "Warmups for 225 lb: 45 x 10 · 90 x 5 · 135 x 3 · 180 x 2", or nil for no ramp.
    public static func line(_ steps: [Step], working: Double, unit: String) -> String? {
        guard !steps.isEmpty else { return nil }
        let ramp = steps.map { "\(TrainText.number($0.weight)) x \($0.reps)" }.joined(separator: " · ")
        return kitText("Warmups for \(TrainText.number(working)) \(unit): \(ramp)")
    }
}

/// Number text for the Train rules: at most two decimals, half away from zero
/// on the value's shortest decimal string, trailing zeros dropped (185, 2.5,
/// 1.25). Volume is whole and grouped with "," in every locale.
enum TrainText {
    static func number(_ value: Double) -> String { CookRounding.text(value, places: 2) }
    static func whole(_ value: Double) -> String { DoughFormula.grouped(CookRounding.text(value, places: 0)) }
}
