import Foundation

/// Parses, scales, and pretty-prints recipe quantities. Handles decimals,
/// simple fractions ("1/2"), mixed numbers ("1 1/2"), and Unicode vulgar
/// fractions ("½", "1½"). When a quantity can't be understood it is left
/// untouched so free-text like "to taste" survives scaling.
enum QuantityMath {

    private static let unicodeFractions: [Character: Double] = [
        "½": 1.0 / 2, "⅓": 1.0 / 3, "⅔": 2.0 / 3, "¼": 1.0 / 4, "¾": 3.0 / 4,
        "⅕": 1.0 / 5, "⅖": 2.0 / 5, "⅗": 3.0 / 5, "⅘": 4.0 / 5,
        "⅙": 1.0 / 6, "⅚": 5.0 / 6, "⅛": 1.0 / 8, "⅜": 3.0 / 8,
        "⅝": 5.0 / 8, "⅞": 7.0 / 8, "⅐": 1.0 / 7, "⅑": 1.0 / 9, "⅒": 1.0 / 10,
    ]

    /// Parse a quantity string into a numeric value, or `nil` if it isn't numeric.
    static func parse(_ raw: String?) -> Double? {
        guard let raw else { return nil }
        var string = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !string.isEmpty else { return nil }

        // Insert a space between a digit and a trailing unicode fraction ("1½").
        var spaced = ""
        for char in string {
            if unicodeFractions[char] != nil, let last = spaced.last, last.isNumber {
                spaced.append(" ")
            }
            spaced.append(char)
        }
        string = spaced

        var total = 0.0
        var matchedAny = false
        for token in string.split(separator: " ") {
            let piece = String(token)
            if let value = valueForToken(piece) {
                total += value
                matchedAny = true
            } else {
                // An unrecognized token (e.g. "to", "taste") — bail out.
                return nil
            }
        }
        return matchedAny ? total : nil
    }

    private static func valueForToken(_ token: String) -> Double? {
        if token.count == 1, let char = token.first, let value = unicodeFractions[char] {
            return value
        }
        if token.contains("/") {
            let parts = token.split(separator: "/")
            guard parts.count == 2,
                  let numerator = Double(parts[0]),
                  let denominator = Double(parts[1]),
                  denominator != 0 else { return nil }
            return numerator / denominator
        }
        return Double(token)
    }

    /// Scale a quantity string by `factor`. Returns the original string when it
    /// isn't a parseable amount.
    static func scaled(_ raw: String?, by factor: Double) -> String? {
        guard let value = parse(raw) else { return raw }
        return format(value * factor)
    }

    /// Format a numeric amount as a friendly cooking quantity (whole + fraction).
    static func format(_ value: Double) -> String {
        guard value.isFinite, value > 0 else { return "" }

        let units = 24.0 // captures halves, thirds, quarters, sixths, eighths
        let total = Int((value * units).rounded())
        guard total > 0 else { return "" }

        let whole = total / Int(units)
        let remainder = total % Int(units)
        if remainder == 0 { return "\(whole)" }

        let divisor = gcd(remainder, Int(units))
        let numerator = remainder / divisor
        let denominator = Int(units) / divisor

        let niceDenominators: Set<Int> = [2, 3, 4, 6, 8, 12, 24]
        guard niceDenominators.contains(denominator) else {
            return decimalString(value)
        }

        if whole == 0 { return "\(numerator)/\(denominator)" }
        return "\(whole) \(numerator)/\(denominator)"
    }

    /// Format servings (an integer-ish value) after scaling.
    static func formatServings(_ value: Double) -> String {
        guard value.isFinite, value > 0 else { return "" }
        let rounded = (value * 2).rounded() / 2 // nearest half
        if rounded == rounded.rounded() {
            return String(Int(rounded))
        }
        return format(rounded)
    }

    private static func decimalString(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        return String(format: "%g", rounded)
    }

    private static func gcd(_ a: Int, _ b: Int) -> Int {
        var a = abs(a), b = abs(b)
        while b != 0 { (a, b) = (b, a % b) }
        return max(a, 1)
    }
}
