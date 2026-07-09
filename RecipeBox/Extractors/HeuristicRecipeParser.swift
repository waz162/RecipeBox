import Foundation

/// A no-AI, regex/heuristic recipe parser. Many recipe captions (especially on
/// TikTok/Instagram) follow a predictable "Ingredients: … Directions: …" shape.
/// When the on-device model is unavailable or fails, this recovers a genuinely
/// structured recipe instead of dumping raw text into the steps.
enum HeuristicRecipeParser {

    struct Result {
        var title: String?
        var summary: String
        var ingredients: [IngredientDraft]
        var steps: [StepDraft]
    }

    private static let directionLabels = [
        "directions", "instructions", "method", "steps", "preparation",
        "procedure", "how to make", "how to",
    ]

    /// Attempt to parse `text` into a structured recipe. Returns `nil` if no
    /// recognizable ingredient section is found.
    static func parse(_ rawText: String) -> Result? {
        let text = stripStructuralLabels(rawText)

        guard let ingredientsLabel = firstRange(of: ["ingredients"], in: text) else {
            return nil
        }

        // Find a directions-style label that appears after the ingredients label.
        let afterIngredients = ingredientsLabel.upperBound
        let directionsLabel = firstRange(of: directionLabels, in: text, from: afterIngredients)

        let leadText = String(text[text.startIndex..<ingredientsLabel.lowerBound])

        let ingredientsBlob: String
        let directionsBlob: String
        if let directionsLabel {
            ingredientsBlob = String(text[ingredientsLabel.upperBound..<directionsLabel.lowerBound])
            directionsBlob = String(text[directionsLabel.upperBound...])
        } else {
            ingredientsBlob = String(text[ingredientsLabel.upperBound...])
            directionsBlob = ""
        }

        let ingredients = splitIngredients(stripLeadingColon(ingredientsBlob))
        guard ingredients.count >= 2 else { return nil }

        let steps = splitSteps(stripLeadingColon(directionsBlob))

        let summary = cleanInline(leadText)
        let title = deriveTitle(from: summary)

        return Result(title: title, summary: summary, ingredients: ingredients, steps: steps)
    }

    // MARK: - Section splitting

    private static func splitIngredients(_ blob: String) -> [IngredientDraft] {
        let lines = nonEmptyLines(blob)
        // If the source itemized ingredients on their own lines, trust that.
        let items: [String]
        if lines.count >= 3 {
            items = lines.map(stripBullet)
        } else {
            items = splitRunOnByQuantity(lines.joined(separator: " "))
        }
        return items
            .map { cleanInline($0) }
            .filter { isPlausibleIngredient($0) }
            .map { IngredientParser.parse($0) }
    }

    private static func splitSteps(_ blob: String) -> [StepDraft] {
        // Cut anything after a transcript marker so spoken narration doesn't
        // pollute clean numbered directions.
        var working = blob
        if let cut = firstRange(of: ["video transcript", "transcript"], in: working) {
            working = String(working[working.startIndex..<cut.lowerBound])
        }
        working = stripTrailingHashtags(working)

        // Prefer explicit numbered steps ("1. …  2. …").
        if let numbered = splitNumberedSteps(working), numbered.count >= 2 {
            return numbered.map { StepDraft(text: $0) }
        }

        let lines = nonEmptyLines(working).map(stripBullet)
        if lines.count >= 2 {
            return lines.map { cleanInline($0) }.filter { $0.count >= 3 }.map { StepDraft(text: $0) }
        }

        // Last resort: sentence split.
        let sentences = splitSentences(lines.joined(separator: " "))
        return sentences.filter { $0.count >= 4 }.map { StepDraft(text: $0) }
    }

    private static func splitNumberedSteps(_ text: String) -> [String]? {
        let pattern = "(?:(?<=\\s)|^)(\\d{1,2})[.)]\\s+"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let nsRange = NSRange(text.startIndex..., in: text)
        let matches = regex.matches(in: text, range: nsRange)
        guard matches.count >= 2 else { return nil }

        var steps: [String] = []
        for (index, match) in matches.enumerated() {
            guard let markerRange = Range(match.range, in: text) else { continue }
            let contentStart = markerRange.upperBound
            let contentEnd: String.Index
            if index + 1 < matches.count, let next = Range(matches[index + 1].range, in: text) {
                contentEnd = next.lowerBound
            } else {
                contentEnd = text.endIndex
            }
            let piece = cleanInline(String(text[contentStart..<contentEnd]))
            if !piece.isEmpty { steps.append(piece) }
        }
        return steps
    }

    /// Split a single run-on line of ingredients by detecting where a new
    /// quantity begins (outside of parentheses).
    private static func splitRunOnByQuantity(_ line: String) -> [String] {
        let tokens = line.split(separator: " ").map(String.init)
        var items: [String] = []
        var current: [String] = []
        var parenDepth = 0

        for token in tokens {
            let startsNewQuantity = parenDepth == 0 && beginsWithQuantity(token) && !current.isEmpty
            if startsNewQuantity {
                items.append(current.joined(separator: " "))
                current = []
            }
            current.append(token)
            parenDepth += token.filter { $0 == "(" }.count
            parenDepth -= token.filter { $0 == ")" }.count
            if parenDepth < 0 { parenDepth = 0 }
        }
        if !current.isEmpty { items.append(current.joined(separator: " ")) }
        return items
    }

    // MARK: - Title

    /// Derive a short dish name from the lead-in sentence, e.g.
    /// "This Watermelon Cucumber Salad with Feta is the summer dish…" →
    /// "Watermelon Cucumber Salad with Feta".
    static func deriveTitle(from summary: String) -> String? {
        var lead = summary
        // Take only the first sentence.
        if let end = lead.firstIndex(where: { $0 == "." || $0 == "!" || $0 == "\n" }) {
            lead = String(lead[lead.startIndex..<end])
        }
        lead = lead.trimmingCharacters(in: .whitespaces)

        // Drop a leading filler word.
        for prefix in ["this ", "these ", "my ", "the ", "here's ", "heres ", "a "] {
            if lead.lowercased().hasPrefix(prefix) {
                lead = String(lead.dropFirst(prefix.count))
                break
            }
        }

        // Cut at a verb/connector that introduces description rather than name.
        let cutters = [" is the ", " are the ", " is my ", " is so ", " that ",
                       " which ", " you ", " is ", " are ", " - ", " — ", ":"]
        for cutter in cutters {
            if let range = lead.range(of: cutter, options: .caseInsensitive) {
                lead = String(lead[lead.startIndex..<range.lowerBound])
            }
        }

        lead = stripTrailingHashtags(lead).trimmingCharacters(in: .whitespaces)
        lead = lead.trimmingCharacters(in: CharacterSet(charactersIn: " .,!-—"))

        let words = lead.split(separator: " ")
        guard words.count >= 2, words.count <= 9, lead.count <= 70 else { return nil }
        return lead
    }

    // MARK: - Text helpers

    /// Remove the "Creator:"/"CAPTION:" labels this app injects during
    /// extraction. The "VIDEO TRANSCRIPT" marker is intentionally preserved so
    /// `splitSteps` can trim spoken narration out of the directions section.
    private static func stripStructuralLabels(_ text: String) -> String {
        var result = text.replacingOccurrences(of: "CAPTION:", with: " ", options: .caseInsensitive)
        // Drop a leading "Creator: …" line.
        let lines = result.components(separatedBy: .newlines).filter {
            !$0.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("creator:")
        }
        result = lines.joined(separator: "\n")
        return result
    }

    private static func nonEmptyLines(_ text: String) -> [String] {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private static func stripBullet(_ line: String) -> String {
        var s = line
        for bullet in ["- ", "• ", "* ", "– ", "▢ ", "□ "] {
            if s.hasPrefix(bullet) { s = String(s.dropFirst(bullet.count)); break }
        }
        return s.trimmingCharacters(in: .whitespaces)
    }

    private static func stripLeadingColon(_ text: String) -> String {
        var s = text.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix(":") { s = String(s.dropFirst()) }
        return s.trimmingCharacters(in: .whitespaces)
    }

    private static func cleanInline(_ text: String) -> String {
        text.replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func stripTrailingHashtags(_ text: String) -> String {
        // Remove a run of hashtags (typically at the very end of captions).
        let pattern = "(?:#[\\p{L}0-9_]+\\s*)+$"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: "")
            .trimmingCharacters(in: .whitespaces)
    }

    private static func splitSentences(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet(charactersIn: ".\n"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// Find the earliest occurrence of any of `labels` (case-insensitive),
    /// optionally starting from `from`.
    private static func firstRange(
        of labels: [String],
        in text: String,
        from: String.Index? = nil
    ) -> Range<String.Index>? {
        let searchRange = (from ?? text.startIndex)..<text.endIndex
        var best: Range<String.Index>?
        for label in labels {
            if let range = text.range(of: label, options: .caseInsensitive, range: searchRange) {
                if best == nil || range.lowerBound < best!.lowerBound {
                    best = range
                }
            }
        }
        return best
    }

    private static func beginsWithQuantity(_ token: String) -> Bool {
        guard let first = token.unicodeScalars.first else { return false }
        if CharacterSet.decimalDigits.contains(first) { return true }
        // Unicode vulgar fractions (½ ¼ ¾ and the ⅐–⅞ block).
        if ("\u{00BC}"..."\u{00BE}").contains(first) || ("\u{2150}"..."\u{215E}").contains(first) {
            return true
        }
        return false
    }

    private static func isPlausibleIngredient(_ text: String) -> Bool {
        guard text.count >= 2 else { return false }
        // Reject fragments that are only punctuation/hashtags/emoji.
        return text.unicodeScalars.contains { CharacterSet.letters.contains($0) }
            && !text.hasPrefix("#")
    }
}
