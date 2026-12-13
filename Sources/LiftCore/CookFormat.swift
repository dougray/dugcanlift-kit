import Foundation

/// The small formatters Cook screens share across LIFT and Coach.
///
/// Namespaced rather than free functions: made public in a package, a
/// file-scope `trimmed(_:)` would land in every file that imports LiftCore.
public enum CookFormat {

    /// "4" rather than "4.0"; "2.5" stays "2.5".
    public static func trimmed(_ value: Double) -> String {
        // `String(Int(value))` traps on NaN, on infinity, and past Int.max,
        // and this is reached from user-entered macro fields — a mistyped
        // 1e30 crashed the app before this guard.
        guard value.isFinite, value.magnitude < 1e15 else { return String(format: "%g", value) }
        return value == value.rounded() ? String(Int(value)) : String(format: "%g", value)
    }

    public static func servingsLabel(_ value: Double) -> String {
        value == 1 ? kitText("1 serving") : kitText("\(trimmed(value)) servings")
    }

    /// Counts print bare — "2", not "2 x banana". See `IngredientParser.countUnit`.
    public static func amountsLabel(_ amounts: [String: Double]) -> String {
        amounts
            .sorted { $0.key < $1.key }
            .map { unit, value in
                IngredientParser.isCount(unit)
                    ? trimmed(value)
                    : "\(trimmed(value)) \(unit)"
            }
            .joined(separator: " + ")
    }

    /// "Today", "Tomorrow", or the weekday, in the kit's language. It heads a
    /// card or a row, so it starts with a capital there as "Today" does:
    /// Spanish writes "martes" only mid-sentence.
    public static func dayLabel(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return kitText("Today") }
        if Calendar.current.isDateInTomorrow(date) { return kitText("Tomorrow") }
        let f = DateFormatter()
        f.locale = KitLanguage.locale(for: KitLanguage.localization)
        f.dateFormat = "EEEE"
        let weekday = f.string(from: date)
        return weekday.prefix(1).uppercased(with: f.locale) + weekday.dropFirst()
    }

    /// Day-key overload, for the screens that hold local `yyyy-MM-dd` keys
    /// rather than `Date`s. An unparseable key is shown as itself rather than
    /// silently relabelled as today.
    public static func dayLabel(dayKey: String) -> String {
        guard let date = DayKey.date(from: dayKey) else { return dayKey }
        return dayLabel(date)
    }
}

/// How the shopping list prints an amount: at most two decimals, trailing
/// zeros dropped, a whole number bare -- "416.67 g", "1.67", "3", "2.5".
///
/// LIFT web's `trimNum` and LIFT Android's `cookDisplay` print exactly this.
/// Scaling a recipe by planned servings rarely divides evenly (one serving of
/// a three-serving recipe with five eggs is 1.6666666666666665 of them), and
/// `CookFormat.trimmed`'s `%g` shows six significant figures of it.
///
/// **Display only.** `CookFormat.trimmed` is not changed and must not be: it
/// writes numbers back into text that `IngredientParser` reads again, where
/// rounding would alter a recipe. This never writes anything -- the amount it
/// is given is not rounded, so adding lines together stays exact. It is the
/// one amount formatter for a shopping list on screen, in `ShoppingListText`
/// and in `ShoppingList.addedItemText`, so the three cannot disagree. Moved
/// here from LIFT iPhone unchanged.
public enum ShoppingAmountFormat {

    /// Rounded half away from zero on the value's shortest decimal form, as
    /// Android's `BigDecimal.valueOf(...).setScale(2, HALF_UP)` does -- so
    /// 1.005 is "1.01", where rounding the binary value would give "1".
    /// Always a `.` decimal and no grouping, like the other two builds.
    public static func amount(_ value: Double) -> String {
        guard value.isFinite else { return String(value) }
        var exact = Decimal(string: String(value), locale: Locale(identifier: "en_US_POSIX"))
            ?? Decimal(value)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &exact, 2, .plain)
        if rounded.isZero { return "0" }
        return NSDecimalNumber(decimal: rounded).stringValue
    }

    /// `CookFormat.amountsLabel`'s layout with this rounding: units sorted,
    /// joined with " + ", and a count printed bare -- "2", not "2 x banana".
    public static func label(_ amounts: [String: Double]) -> String {
        amounts
            .sorted { $0.key < $1.key }
            .map { unit, value in
                IngredientParser.isCount(unit)
                    ? amount(value)
                    : "\(amount(value)) \(unit)"
            }
            .joined(separator: " + ")
    }
}
