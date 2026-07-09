import Foundation

/// Best-effort splitting of a free-text ingredient line (e.g. from JSON-LD's
/// `recipeIngredient`) into quantity / unit / name / note. This is heuristic;
/// the user can always fix it in the editor.
enum IngredientParser {
    private static let units: Set<String> = [
        // Volume
        "cup", "cups", "tablespoon", "tablespoons", "tbsp", "tbsps", "tbs",
        "teaspoon", "teaspoons", "tsp", "tsps", "milliliter", "milliliters",
        "ml", "liter", "liters", "litre", "litres", "l", "quart", "quarts", "qt",
        "pint", "pints", "pt", "gallon", "gallons", "gal", "floz",
        // Weight
        "ounce", "ounces", "oz", "pound", "pounds", "lb", "lbs", "gram",
        "grams", "g", "gr", "kilogram", "kilograms", "kg", "kgs", "mg",
        // Small/approximate amounts
        "pinch", "pinches", "dash", "dashes", "handful", "handfuls", "drop",
        "drops", "splash", "splashes", "knob", "knobs", "sprinkle", "smidgen",
        // Countable pieces
        "clove", "cloves", "slice", "slices", "stick", "sticks", "sprig",
        "sprigs", "stalk", "stalks", "bunch", "bunches", "head", "heads",
        "piece", "pieces", "sheet", "sheets", "strip", "strips", "fillet",
        "fillets", "ear", "ears", "rib", "ribs", "leaf", "leaves", "scoop",
        "scoops", "square", "squares", "cube", "cubes", "wedge", "wedges",
        "ball", "balls", "round", "rounds", "segment", "segments",
        // Packaging / containers
        "can", "cans", "package", "packages", "pkg", "pkgs", "packet",
        "packets", "pack", "packs", "sachet", "sachets", "jar", "jars", "bag",
        "bags", "box", "boxes", "bottle", "bottles", "container", "containers",
        "tin", "tins", "carton", "cartons", "tub", "tubs", "block", "blocks",
        "bar", "bars", "loaf", "loaves", "glass", "glasses", "roll", "rolls",
        // Servings / portions
        "serving", "servings", "portion", "portions", "batch", "batches",
        "dozen",
    ]

    /// Size words that belong in the note, not the unit or name — e.g.
    /// "1 large egg" → qty 1, name "egg", note "large".
    private static let sizeDescriptors: Set<String> = [
        "large", "small", "medium", "extra-large", "extra", "jumbo",
        "xl", "lg", "sm", "med", "baby", "mini",
    ]

    static func parse(_ line: String) -> IngredientDraft {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)

        // Pull a trailing parenthetical note, e.g. "(finely chopped)".
        var working = trimmed
        var note: String?
        if let open = working.lastIndex(of: "("), working.hasSuffix(")") {
            let noteStart = working.index(after: open)
            let noteEnd = working.index(before: working.endIndex)
            if noteStart < noteEnd {
                note = String(working[noteStart..<noteEnd]).trimmingCharacters(in: .whitespaces)
                working = String(working[working.startIndex..<open]).trimmingCharacters(in: .whitespaces)
            }
        }
        // A trailing comma note, e.g. "onion, diced".
        if note == nil, let commaIndex = working.firstIndex(of: ",") {
            let after = String(working[working.index(after: commaIndex)...]).trimmingCharacters(in: .whitespaces)
            if !after.isEmpty {
                note = after
                working = String(working[working.startIndex..<commaIndex]).trimmingCharacters(in: .whitespaces)
            }
        }

        var tokens = working.split(separator: " ").map(String.init)
        guard !tokens.isEmpty else {
            return IngredientDraft(name: trimmed, note: note)
        }

        // Leading quantity: numbers, fractions, ranges ("1-2"), and sums ("1 + 1/4").
        var quantityTokens: [String] = []
        while let first = tokens.first {
            if looksNumeric(first) {
                quantityTokens.append(first)
                tokens.removeFirst()
            } else if isAdditiveConnector(first),
                      !quantityTokens.isEmpty,
                      tokens.count > 1,
                      looksNumeric(tokens[1]) {
                quantityTokens.append("+")
                tokens.removeFirst()
            } else if isRangeConnector(first),
                      !quantityTokens.isEmpty,
                      tokens.count > 1,
                      looksNumeric(tokens[1]) {
                quantityTokens.append(first)
                tokens.removeFirst()
            } else {
                break
            }
        }
        let quantity = quantityTokens.isEmpty
            ? nil
            : normalizeQuantity(quantityTokens.joined(separator: " "))

        // Optional unit immediately after the quantity.
        var unit: String?
        if quantity != nil, let first = tokens.first,
           units.contains(normalizedUnit(first)) {
            unit = first
            tokens.removeFirst()
        }

        // Size descriptor before the name when there's no unit — "1 large egg".
        if unit == nil, let first = tokens.first,
           sizeDescriptors.contains(normalizedUnit(first)) {
            let size = tokens.removeFirst()
            note = note.map { "\(size), \($0)" } ?? size
        }

        let name = tokens.joined(separator: " ")
        return IngredientDraft(
            name: name.isEmpty ? working : name,
            quantity: quantity,
            unit: unit,
            note: note
        )
    }

    private static func looksNumeric(_ token: String) -> Bool {
        // A range such as "1-2", "1–2", "1/2-3/4" — split on a dash and require
        // both sides to be simple numerics.
        if let dashed = splitOnDash(token), dashed.count == 2,
           dashed.allSatisfy({ isSimpleNumeric($0) }) {
            return true
        }
        return isSimpleNumeric(token)
    }

    private static func isSimpleNumeric(_ token: String) -> Bool {
        if token.isEmpty { return false }
        if Double(token) != nil { return true }
        if token.contains("/"), token.allSatisfy({ $0.isNumber || $0 == "/" }) { return true }
        // Unicode vulgar fractions like ½ ¼ ¾.
        if token.unicodeScalars.allSatisfy({ ("\u{00BC}"..."\u{00BE}").contains($0) || ("\u{2150}"..."\u{215E}").contains($0) }) {
            return true
        }
        // Mixed like "1½".
        if let firstNonDigit = token.firstIndex(where: { !$0.isNumber }),
           token[firstNonDigit...].unicodeScalars.allSatisfy({ ("\u{00BC}"..."\u{00BE}").contains($0) }) {
            return true
        }
        return false
    }

    /// Split a token on an internal dash/hyphen/en-dash, ignoring leading or
    /// trailing dashes. Returns `nil` if there's no internal dash.
    private static func splitOnDash(_ token: String) -> [String]? {
        guard token.count >= 3 else { return nil }
        let parts = token.split(whereSeparator: { $0 == "-" || $0 == "\u{2013}" || $0 == "\u{2014}" })
        guard parts.count == 2 else { return nil }
        return parts.map(String.init)
    }

    private static func isRangeConnector(_ token: String) -> Bool {
        let t = token.lowercased()
        return t == "to" || t == "-" || t == "\u{2013}" || t == "\u{2014}"
    }

    private static func isAdditiveConnector(_ token: String) -> Bool {
        let t = token.lowercased()
        return t == "+" || t == "plus" || t == "and"
    }

    /// Tidy a quantity string, normalizing " to "/spaced dashes into a compact
    /// range (e.g. "1 to 2" → "1–2").
    private static func normalizeQuantity(_ quantity: String) -> String {
        var q = quantity
        for connector in [" to ", " - ", " \u{2013} ", " \u{2014} "] {
            q = q.replacingOccurrences(of: connector, with: "\u{2013}")
        }
        return q.trimmingCharacters(in: .whitespaces)
    }

    private static func normalizedUnit(_ token: String) -> String {
        token.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".,"))
    }
}
