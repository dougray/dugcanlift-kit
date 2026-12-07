import Foundation

/// How effort is shown: RPE, or RIR (reps in reserve, 10 - RPE). Storage, the
/// backup and every wire format stay RPE.
public enum EffortScale: String, Sendable {
    case rpe, rir
}

/// Effort text (1.22.0). Checked against `data/effort-cases.json` through
/// `effort-reference.mjs`. Spec: LIFT superproject
/// `docs/superpowers/specs/2026-12-02-train-from-alpha-progression-design.md`, rule 4.
///
/// RIR is `10 - RPE` rounded to 2 decimals (half away from zero on the value's
/// shortest decimal string), so 7.3 reads 2.7, not 2.7000000000000002. An RPE
/// outside 0...10 keeps its RPE text and label in either scale.
public enum Effort {

    public static func label(_ scale: EffortScale) -> String { scale == .rir ? "RIR" : "RPE" }

    /// "8.5" as RPE, "1.5" as RIR.
    public static func text(rpe: Double, scale: EffortScale) -> String {
        TrainText.number(asRIR(rpe, scale) ? 10 - rpe : rpe)
    }

    /// "@8", or "RIR 2" (an "@2" would read as RPE).
    public static func inline(rpe: Double, scale: EffortScale) -> String {
        asRIR(rpe, scale) ? "RIR \(text(rpe: rpe, scale: scale))" : "@\(text(rpe: rpe, scale: scale))"
    }

    /// "RPE 8" or "RIR 2".
    public static func labeled(rpe: Double, scale: EffortScale) -> String {
        "\(asRIR(rpe, scale) ? "RIR" : "RPE") \(text(rpe: rpe, scale: scale))"
    }

    /// The RPE to store from a typed value: a typed RIR stores 10 - RIR.
    /// Outside 0...10, or not a number, is refused.
    public static func rpe(typed: Double, scale: EffortScale) -> Double? {
        guard typed.isFinite, (0...10).contains(typed) else { return nil }
        return scale == .rir ? Double(TrainText.number(10 - typed)) : typed
    }

    private static func asRIR(_ rpe: Double, _ scale: EffortScale) -> Bool {
        scale == .rir && (0...10).contains(rpe)
    }
}
