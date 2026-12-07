import Foundation

/// A duplicate's name: "Turkey chili copy", then "Turkey chili copy 2", the
/// Finder's rule compared ignoring case. The Kotlin kit's `CopyName` and the
/// web's `cook/web/copy-name.js` hold the same rule, and
/// `data/copy-name-cases.json` pins all three. Spec: LIFT superproject
/// `docs/superpowers/specs/2026-12-02-cook-fill-week-drag-collections-duplicate-design.md`,
/// section 31.
public enum CopyName {

    /// 1. Trim (the parsers' whitespace set, JavaScript's `\s`); blank reads "Untitled".
    /// 2. Drop one trailing " copy" or " copy N" (one space, copy in any ASCII
    ///    case, optionally one space and ASCII digits) and trim again, so a
    ///    copy of "Chili copy" is "Chili copy 2".
    /// 3. The first of "base copy", "base copy 2", ... that no `existing` name
    ///    equals, each trimmed, both lowercased.
    ///
    /// `existing` is every name of the same kind: every recipe, or every
    /// routine in every folder.
    public static func next(_ name: String, existing: [String]) -> String {
        var base = IngredientParser.trimmedOfWhitespace(name)
        if base.isEmpty { base = "Untitled" }
        let stripped = IngredientParser.trimmedOfWhitespace(droppingSuffix(base))
        if !stripped.isEmpty { base = stripped }
        let taken = Set(existing.map { IngredientParser.trimmedOfWhitespace($0).lowercased() })
        var candidate = "\(base) copy"
        var n = 2
        while taken.contains(candidate.lowercased()) {
            candidate = "\(base) copy \(n)"
            n += 1
        }
        return candidate
    }

    /// `name` without a trailing " copy" or " copy N", matched on Unicode
    /// scalars so only ASCII letters and digits count.
    private static func droppingSuffix(_ name: String) -> String {
        var scalars = Array(name.unicodeScalars)
        // " N": one space and one or more ASCII digits, optional.
        var end = scalars.count
        while end > 0, ("0"..."9").contains(scalars[end - 1]) { end -= 1 }
        if end < scalars.count, end > 0, scalars[end - 1] == " " {
            end -= 1
        } else {
            end = scalars.count
        }
        let word = Array(" copy".unicodeScalars)
        guard end >= word.count else { return name }
        let tail = scalars[(end - word.count)..<end]
        let matches = zip(tail, word).allSatisfy { a, b in
            a == b || (("A"..."Z").contains(a) && a.value + 32 == b.value)
        }
        guard matches else { return name }
        scalars.removeSubrange((end - word.count)...)
        return String(String.UnicodeScalarView(scalars))
    }
}
