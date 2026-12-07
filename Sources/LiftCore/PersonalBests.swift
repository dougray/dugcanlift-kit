import Foundation

/// Records after a workout (1.22.0): heaviest, most reps at a weight, most
/// volume, worked out when shown and never stored.
///
/// Checked against `data/personal-bests-cases.json` through
/// `personal-bests-reference.mjs`. Spec: LIFT superproject
/// `docs/superpowers/specs/2026-12-02-train-from-alpha-progression-design.md`, rule 3.
public enum PersonalBests {

    public struct LoggedSet: Equatable, Sendable {
        public let weight: Double
        public let reps: Int
        /// A warm-up is never read, here or in an earlier day.
        public let isWarmup: Bool

        public init(weight: Double, reps: Int, isWarmup: Bool = false) {
            self.weight = weight
            self.reps = reps
            self.isWarmup = isWarmup
        }
    }

    /// One lift, keyed by the caller (name | equipment | side) and titled with
    /// its display name, plus " · Left" or " · Right" for a side.
    public struct Lift: Sendable {
        public let title: String
        /// The day's sets, its sessions pooled.
        public let today: [LoggedSet]
        /// One list per earlier day.
        public let earlierDays: [[LoggedSet]]

        public init(title: String, today: [LoggedSet], earlierDays: [[LoggedSet]]) {
            self.title = title
            self.today = today
            self.earlierDays = earlierDays
        }
    }

    public struct Result: Equatable, Sendable {
        public let title: String
        public let lines: [String]

        public init(title: String, lines: [String]) {
            self.title = title
            self.lines = lines
        }
    }

    /// Each lift with at least one record, in the order given; lines heaviest,
    /// reps, volume. A set counts when not a warm-up and with at least 1 rep;
    /// weights are read rounded to 0.25. Ties are not records, and a first
    /// session has none.
    public static func results(_ lifts: [Lift], unit: String) -> [Result] {
        lifts.compactMap { lift in
            let today = read(lift.today)
            let days = lift.earlierDays.map(read)
            let earlier = days.flatMap { $0 }
            guard !today.isEmpty, !days.isEmpty else { return nil }
            var lines: [String] = []

            let top = today.map(\.weight).max() ?? 0
            if let before = earlier.map(\.weight).max(), before > 0, top > before {
                lines.append(kitText("Heaviest: \(TrainText.number(top)) \(unit) (was \(TrainText.number(before)) \(unit))"))
            }

            let shared = Set(today.map(\.weight)).filter { w in earlier.contains { $0.weight == w } }.sorted(by: >)
            for w in shared {
                let now = most(today, at: w), was = most(earlier, at: w)
                guard now > was else { continue }
                lines.append(w == 0 ? kitText("Most reps: \(String(now)) (was \(String(was)))")
                             : kitText("Most reps at \(TrainText.number(w)) \(unit): \(String(now)) (was \(String(was)))"))
                break
            }

            let v = volume(today), vBefore = days.map(volume).max() ?? 0
            if vBefore > 0, v > vBefore {
                lines.append(kitText("Most volume: \(TrainText.whole(v)) \(unit) (was \(TrainText.whole(vBefore)) \(unit))"))
            }
            return lines.isEmpty ? nil : Result(title: lift.title, lines: lines)
        }
    }

    private static func read(_ sets: [LoggedSet]) -> [LoggedSet] {
        sets.filter { !$0.isWarmup && $0.reps >= 1 }
            .map { LoggedSet(weight: ($0.weight * 4).rounded() / 4, reps: $0.reps) }
    }

    /// Weight x reps over weights above 0, as a whole number.
    private static func volume(_ sets: [LoggedSet]) -> Double {
        sets.filter { $0.weight > 0 }.reduce(0) { $0 + $1.weight * Double($1.reps) }.rounded()
    }

    private static func most(_ sets: [LoggedSet], at weight: Double) -> Int {
        sets.filter { $0.weight == weight }.map(\.reps).max() ?? 0
    }
}
