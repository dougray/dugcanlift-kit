import Foundation

/// Where a tape measurement is taken (1.22.0), in display order. The raw value
/// is the backup name (BACKUP-FORMAT `data.tape`); `wireCode` is the
/// SHARE-FORMAT `tm` key. Inches on the wire and in the backup, always.
/// Checked against `data/tape-sites.json`. Spec: LIFT superproject
/// `docs/superpowers/specs/2026-12-02-train-from-alpha-progression-design.md`, item 25.
public enum TapeSite: String, CaseIterable, Sendable {
    case neck, shoulders, chest, waist, hips, leftArm, rightArm, leftForearm,
         rightForearm, leftThigh, rightThigh, leftCalf, rightCalf

    public var label: String {
        switch self {
        case .neck: kitText("Neck")
        case .shoulders: kitText("Shoulders")
        case .chest: kitText("Chest")
        case .waist: kitText("Waist")
        case .hips: kitText("Hips")
        case .leftArm: kitText("Left arm")
        case .rightArm: kitText("Right arm")
        case .leftForearm: kitText("Left forearm")
        case .rightForearm: kitText("Right forearm")
        case .leftThigh: kitText("Left thigh")
        case .rightThigh: kitText("Right thigh")
        case .leftCalf: kitText("Left calf")
        case .rightCalf: kitText("Right calf")
        }
    }

    public var wireCode: String {
        switch self {
        case .neck: "n"
        case .shoulders: "sh"
        case .chest: "ch"
        case .waist: "wa"
        case .hips: "hi"
        case .leftArm: "la"
        case .rightArm: "ra"
        case .leftForearm: "lf"
        case .rightForearm: "rf"
        case .leftThigh: "lt"
        case .rightThigh: "rt"
        case .leftCalf: "lc"
        case .rightCalf: "rc"
        }
    }

    /// The site for a wire code, or nil for one this build does not know.
    public init?(wireCode: String) {
        guard let site = Self.allCases.first(where: { $0.wireCode == wireCode }) else { return nil }
        self = site
    }

    public static let centimetersPerInch = 2.54

    /// Rounded to 0.01, half away from zero on the value's shortest decimal string.
    public static func inches(centimeters: Double) -> Double {
        Double(TrainText.number(centimeters / centimetersPerInch)) ?? 0
    }

    /// Unrounded; a screen shows centimeters to one decimal.
    public static func centimeters(inches: Double) -> Double { inches * centimetersPerInch }
}
