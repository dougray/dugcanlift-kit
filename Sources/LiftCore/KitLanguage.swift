import Foundation

/// Which language the kit's own words are read in.
///
/// The kit's words live in a String Catalog per target (`Localizable.xcstrings`
/// in LiftCore and LiftMap), English with a Spanish table beside it. Every
/// Spanish entry is "Needs Review" until one of Doug's testers has read it
/// (LIFT superproject `docs/superpowers/specs/2026-12-05-languages-design.md`,
/// and its glossary, which every build translates from).
///
/// **The kit follows the app around it.** The language is the best match for
/// the app's own (`Bundle.main.preferredLocalizations`) among the ones the kit
/// has, not the phone's list read afresh, so an app that has no Spanish yet
/// never shows a Spanish line from the kit among its English ones, and the
/// iPhone's per-app Language setting reaches the kit's words with the app's.
///
/// **Tests pin English.** Six builds' fixtures hold the kit's English byte for
/// byte, so a test that reads kit text sets `pinned` to "en" rather than
/// following the Mac it runs on. No app sets it.
package enum KitLanguage {

    /// A localization identifier ("en", "es") that overrides the app's
    /// language. nil in every app; tests set it.
    package static var pinned: String?

    /// The kit localization for the app's own language, worked out once: an
    /// app's language does not change while it runs.
    private static let appLocalization: String = {
        let kit = Bundle.module.localizations.filter { $0 != "Base" }
        return Bundle.preferredLocalizations(from: kit.isEmpty ? ["en"] : kit,
                                             forPreferences: Bundle.main.preferredLocalizations).first ?? "en"
    }()

    /// The localization the kit reads now.
    package static var localization: String { pinned ?? appLocalization }

    /// The locale an entry is formatted with: the language read, in the
    /// person's own region, so a count in a sentence groups its digits the way
    /// the rest of their phone does.
    static func locale(for localization: String) -> Locale {
        if Locale.current.language.languageCode?.identifier == localization { return .current }
        guard let region = Locale.current.region?.identifier else { return Locale(identifier: localization) }
        return Locale(identifier: "\(localization)_\(region)")
    }

    /// `key` read from `bundle`'s catalog in the kit's language. A key the
    /// catalog does not hold reads as the English it was written in.
    package static func string(_ key: String.LocalizationValue, bundle: Bundle) -> String {
        var resource = LocalizedStringResource(key, bundle: .atURL(bundle.bundleURL))
        resource.locale = locale(for: localization)
        return String(localized: resource)
    }

    /// Whether `bundle` holds a compiled Spanish catalog. `swift test` on
    /// Xcode 26 copies a String Catalog without compiling it; Xcode 27 and
    /// every xcodebuild compile it. English never depends on this: a key
    /// reads as the English it was written in.
    package static func hasSpanish(_ bundle: Bundle) -> Bool {
        bundle.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: "es") != nil
    }

    /// LiftCore's own catalog was compiled.
    package static var liftCoreHasSpanish: Bool { hasSpanish(.module) }
}

/// A line of LiftCore's own text, from its catalog.
func kitText(_ key: String.LocalizationValue) -> String {
    KitLanguage.string(key, bundle: .module)
}
