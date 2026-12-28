import Foundation

/// Shared presentation arithmetic. Always pass values in their display unit, after unit conversion.
/// Use the original value for scoring, comparisons and storage.
public enum ReadingNumber {
    /// Round like the Charge comparison, with halves away from zero. Reject nonfinite or
    /// unrepresentable inputs and normalize tiny negative readings to zero.
    public static func tenths(_ value: Double) -> Int64? {
        let magnitude = abs(value)
        let scaled = magnitude * 10
        guard let base = Int64(exactly: scaled.rounded(.down)) else { return nil }
        let fraction = scaled - Double(base)
        // A multiplication can turn the next representable value below a half into
        // an exact half, e.g. 0.45.nextDown * 10. Compare the original in that case.
        let roundUp = fraction > 0.5 || (fraction == 0.5 && magnitude >= scaled / 10)
        let n = base + (roundUp ? 1 : 0)
        return value < 0 ? -n : n
    }

    /// Keep a caller's locale for decimal separators. Fixed-point displays use integer digits
    /// so the system formatter cannot choose a different direction at a half step.
    public static func oneDecimal(_ value: Double, signed: Bool = false, locale: Locale? = nil) -> String {
        guard let n = tenths(value) else { return "—" }
        if let locale {
            return String(format: signed ? "%+.1f" : "%.1f", locale: locale, Double(n) / 10)
        }
        let prefix = n < 0 ? "-" : (signed ? "+" : "")
        return "\(prefix)\(n.magnitude / 10).\(n.magnitude % 10)"
    }
}
