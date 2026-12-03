import Foundation

/// Starter splits picked by days a week and equipment (1.22.0), over
/// `data/splits.json`. Checked against `data/split-picks-cases.json` through
/// `split-picks-reference.mjs`. Spec: LIFT superproject
/// `docs/superpowers/specs/2026-12-02-train-from-alpha-progression-design.md`, rule 5.
public enum StarterSplitPicker {

    public struct Split: Equatable, Sendable {
        public let folder: String
        public let days: ClosedRange<Int>
        /// The lowercased, non-empty equipment of its exercises: derived, never declared.
        public let needs: Set<String>

        public init(folder: String, days: ClosedRange<Int>, needs: Set<String>) {
            self.folder = folder
            self.days = days
            self.needs = needs
        }
    }

    private struct File: Decodable {
        let splits: [Listed]?
        let routines: [Routine]
        struct Listed: Decodable { let folder: String; let days: [Int] }
        struct Routine: Decodable { let folder: String; let exercises: [Exercise] }
        struct Exercise: Decodable { let equipment: String? }
    }

    /// The strength splits in the file's `splits` order. A file that does not
    /// read, or has no `splits` list, has none.
    public static func splits(from json: Data) -> [Split] {
        guard let file = try? JSONDecoder().decode(File.self, from: json) else { return [] }
        return (file.splits ?? []).compactMap { listed in
            guard listed.days.count == 2, listed.days[0] <= listed.days[1] else { return nil }
            let needs = file.routines.filter { $0.folder == listed.folder }
                .flatMap(\.exercises).compactMap { $0.equipment?.lowercased() }.filter { !$0.isEmpty }
            return Split(folder: listed.folder, days: listed.days[0]...listed.days[1], needs: Set(needs))
        }
    }

    /// The splits for `days` a week that need nothing in `notOwned` (compared
    /// lowercased), in file order.
    public static func fitting(_ splits: [Split], days: Int, notOwned: Set<String>) -> [Split] {
        let missing = Set(notOwned.map { $0.lowercased() })
        return splits.filter { $0.days.contains(days) && $0.needs.isDisjoint(with: missing) }
    }
}
