import Foundation

/// Recipe tags' rules. Tags are app-side (a `UserDefaults` side-car on the
/// iPhones, a field on the Android and web recipes), never on the shared
/// `Recipe` model, so these are rules over plain strings. The Kotlin kit's
/// `RecipeTags` and the web's `cook/web/tags.js` hold the same rules under the
/// same names.
///
/// A tag is trimmed (the parsers' whitespace set, JavaScript's `\s`); a blank
/// one is dropped; it keeps the case first typed; two tags equal ignoring case
/// (`lowercased()`, no locale) are one tag, the first kept; the order is the
/// order entered. The rule never cuts a tag: the editor field stops at
/// `editorMaxLength`, and a tag arriving in a backup is kept whole.
///
/// Tags never reach a plan link, a total, an amount or a shopping list.
public enum RecipeTags {

    /// Where the editor's field stops accepting text.
    public static let editorMaxLength = 40

    /// Trimmed, blank dropped, one per spelling ignoring case (the first kept), in order.
    public static func normalize(_ tags: [String]) -> [String] {
        var seen: Set<String> = []
        var out: [String] = []
        for raw in tags {
            let tag = IngredientParser.trimmedOfWhitespace(raw)
            guard !tag.isEmpty, seen.insert(tag.lowercased()).inserted else { continue }
            out.append(tag)
        }
        return out
    }

    /// A backup's `tags`, read leniently: not an array is none; non-strings dropped.
    public static func lenient(_ json: Any?) -> [String] {
        guard let array = json as? [Any] else { return [] }
        return normalize(array.compactMap { $0 as? String })
    }

    /// Local first, then the incoming tags not already there ignoring case. Nothing removed.
    public static func union(local: [String], incoming: [String]) -> [String] {
        normalize(local + incoming)
    }

    /// The chips after All: most-used first (a recipe counts a tag once), ties
    /// by the shown spelling in code-point order; each in the spelling most
    /// recipes use, ties the same way.
    public static func chips(_ tagsByRecipe: [[String]]) -> [String] {
        var counts: [String: Int] = [:]
        var spellings: [String: [String: Int]] = [:]
        for tags in tagsByRecipe {
            for tag in normalize(tags) {
                let key = tag.lowercased()
                counts[key, default: 0] += 1
                spellings[key, default: [:]][tag, default: 0] += 1
            }
        }
        let shown = counts.map { key, count -> (tag: String, count: Int) in
            let forms = spellings[key] ?? [:]
            let tag = forms.sorted { $0.value != $1.value ? $0.value > $1.value : codePointLess($0.key, $1.key) }
                .first?.key ?? key
            return (tag: tag, count: count)
        }
        return shown.sorted { $0.count != $1.count ? $0.count > $1.count : codePointLess($0.tag, $1.tag) }
            .map(\.tag)
    }

    /// Whether a recipe's tags pass the chip; a nil chip is All.
    public static func matches(_ tags: [String], chip: String?) -> Bool {
        guard let chip else { return true }
        let key = chip.lowercased()
        return normalize(tags).contains { $0.lowercased() == key }
    }

    /// The chip still selected after the chips changed: its current spelling,
    /// or nil (All) when it is gone.
    public static func selection(after chip: String?, chips: [String]) -> String? {
        guard let chip else { return nil }
        let key = chip.lowercased()
        return chips.first { $0.lowercased() == key }
    }

    /// Chips containing what is typed, ignoring case, less the recipe's own
    /// tags, in chip order.
    public static func suggestions(typed: String, existing: [String], chips: [String]) -> [String] {
        let want = IngredientParser.trimmedOfWhitespace(typed).lowercased()
        let have = Set(normalize(existing).map { $0.lowercased() })
        return chips.filter { chip in
            let c = chip.lowercased()
            return !have.contains(c) && (want.isEmpty || c.contains(want))
        }
    }

    /// Code-point order, so every build sorts alike (Swift's own `<` is not
    /// JavaScript's, which compares UTF-16 code units).
    static func codePointLess(_ a: String, _ b: String) -> Bool {
        a.unicodeScalars.map(\.value).lexicographicallyPrecedes(b.unicodeScalars.map(\.value))
    }
}
