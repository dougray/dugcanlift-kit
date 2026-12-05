import Foundation
import LiftCore

/// A line of LiftMap's own text, from its catalog, in the language
/// `KitLanguage` reads (the app's own, or the one a test pins).
func kitText(_ key: String.LocalizationValue) -> String {
    KitLanguage.string(key, bundle: .module)
}

/// LiftMap's own catalog was compiled (see `KitLanguage.hasSpanish`).
package var liftMapHasSpanish: Bool { KitLanguage.hasSpanish(.module) }
