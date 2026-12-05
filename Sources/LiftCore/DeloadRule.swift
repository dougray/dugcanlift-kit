import Foundation

/// Lighter weeks (1.22.0): when to suggest one, and the weight and sets in one.
/// The words say "lighter week", never "deload".
///
/// Checked against `data/deload-cases.json` through `deload-reference.mjs`.
/// Spec: LIFT superproject `docs/superpowers/specs/2026-12-02-train-from-alpha-progression-design.md`,
/// rule 2. Day arithmetic goes through `DayKey`, never seconds.
public enum DeloadRule {

    public struct Session: Equatable, Sendable {
        public let dayKey: String
        /// Epley estimate of the day's best working set.
        public let bestE1RM: Double

        public init(dayKey: String, bestE1RM: Double) {
            self.dayKey = dayKey
            self.bestE1RM = bestE1RM
        }
    }

    public struct Lift: Equatable, Sendable {
        public let name: String
        /// Newest first. Sessions inside a lighter week are left out by the caller.
        public let sessions: [Session]

        public init(name: String, sessions: [Session]) {
            self.name = name
            self.sessions = sessions
        }
    }

    public struct Suggestion: Equatable, Sendable {
        /// The stalled lifts' names, in the order given.
        public let stalled: [String]
        /// The card's body: the reason, then what a lighter week is.
        public let lines: [String]

        public init(stalled: [String], lines: [String]) {
            self.stalled = stalled
            self.lines = lines
        }
    }

    public static let lengthDays = 7, snoozeDays = 14, gapDays = 28, stallSessions = 3
    private static let eligibleSessions = 4, recentDays = 14

    public static var title: String { kitText("A lighter week?") }

    /// A lighter week to suggest, or nil.
    ///
    /// A lift is eligible with at least 4 sessions and one in the 14 days
    /// ending today (today and the 13 before). It is stalled when the best of
    /// its newest 3 is not above the best of every session before them, both
    /// read to 0.01 (half away from zero). Suggest when at least 2 eligible
    /// lifts stall and they are at least half the eligible ones, today is not
    /// before `snoozedUntil`, and today is at least `gapDays` after
    /// `lastDeloadEnd` (a lighter week ending after today is too soon).
    public static func suggestion(lifts: [Lift], today: String,
                                  lastDeloadEnd: String?, snoozedUntil: String?) -> Suggestion? {
        if let snoozedUntil, RecipeTags.codePointLess(today, snoozedUntil) { return nil }
        if let lastDeloadEnd {
            guard let gap = DayKey.daysBetween(lastDeloadEnd, today), gap >= gapDays else { return nil }
        }
        let eligible = lifts.filter { lift in
            lift.sessions.count >= eligibleSessions && lift.sessions.contains { session in
                guard let d = DayKey.daysBetween(session.dayKey, today) else { return false }
                return d >= 0 && d < recentDays
            }
        }
        let stalled = eligible.filter { lift in
            let newest = lift.sessions.prefix(stallSessions).map(\.bestE1RM).max() ?? 0
            let before = lift.sessions.dropFirst(stallSessions).map(\.bestE1RM).max() ?? 0
            return hundredths(newest) <= hundredths(before)
        }.map(\.name)
        guard stalled.count >= 2, stalled.count * 2 >= eligible.count else { return nil }
        return Suggestion(stalled: stalled, lines: [
            kitText("\(names(stalled)) haven't beaten their best in \(stallSessions) sessions."),
            kitText("A lighter week is about 10% less weight and half the sets, for \(lengthDays) days."),
        ])
    }

    /// `floor(top x 9 / 10 / step) x step`, or nil unless above 0 and below `top`.
    public static func weight(top: Double, step: Double) -> Double? {
        guard top > 0, step > 0 else { return nil }
        let weight = (top * 9 / 10 / step).rounded(.down) * step
        return weight > 0 && weight < top ? weight : nil
    }

    /// Half the routine's straight sets, rounded up.
    public static func sets(_ straightSets: Int) -> Int { (straightSets + 1) / 2 }

    /// "Lighter week: 165 lb, 2 sets of 8. About 10% under 185 lb."
    public static func line(weight: Double, from: Double, sets: Int, reps: Int, unit: String) -> String {
        // One sentence for the catalog, so a translation can reorder it.
        // swiftlint:disable:next line_length
        kitText("Lighter week: \(TrainText.number(weight)) \(unit), \(sets == 1 ? kitText("\(sets) set") : kitText("\(sets) sets")) of \(reps). About 10% under \(TrainText.number(from)) \(unit).")
    }

    private static func hundredths(_ v: Double) -> Double { (v * 100).rounded() }

    private static func names(_ list: [String]) -> String {
        switch list.count {
        case 0, 1: return list.joined()
        case 2: return kitText("\(list[0]) and \(list[1])")
        case 3: return kitText("\(list[0]), \(list[1]) and \(list[2])")
        default: return kitText("\(list[0]), \(list[1]) and \(list.count - 2) more")
        }
    }
}
