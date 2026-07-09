import Foundation

/// Extracts recipe content from a generic web page. Prefers schema.org
/// `Recipe` JSON-LD (which yields a complete draft with no AI needed) and falls
/// back to readable page text for the model to parse.
struct WebExtractor {

    func extract(from url: URL) async throws -> SourceContent {
        let html = try await HTTPClient.fetchString(from: url)
        let urlString = url.absoluteString

        // 1. Try schema.org Recipe JSON-LD for a clean, free, structured result.
        if let draft = jsonLDRecipeDraft(in: html, sourceURLString: urlString) {
            return SourceContent(
                title: draft.title,
                text: "",
                imageURLString: draft.imageURLString,
                sourceType: .web,
                sourceURLString: urlString,
                prebuiltDraft: draft
            )
        }

        // 2. Fallback: readable text for the model.
        let title = HTMLUtilities.metaContent(property: "og:title", in: html)
            ?? extractTitleTag(in: html)
        let image = HTMLUtilities.metaContent(property: "og:image", in: html)
        let text = HTMLUtilities.plainText(fromHTML: html)

        return SourceContent(
            title: title,
            text: text,
            imageURLString: image,
            sourceType: .web,
            sourceURLString: urlString,
            prebuiltDraft: nil
        )
    }

    private func extractTitleTag(in html: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: "<title[^>]*>([\\s\\S]*?)</title>", options: .caseInsensitive) else {
            return nil
        }
        let range = NSRange(html.startIndex..., in: html)
        if let match = regex.firstMatch(in: html, range: range),
           let r = Range(match.range(at: 1), in: html) {
            return HTMLUtilities.decodeEntities(String(html[r])).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    // MARK: - JSON-LD

    private func jsonLDRecipeDraft(in html: String, sourceURLString: String) -> RecipeDraft? {
        for block in HTMLUtilities.jsonLDBlocks(in: html) {
            guard let data = block.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) else { continue }
            if let recipeDict = findRecipeObject(in: json) {
                return draft(from: recipeDict, sourceURLString: sourceURLString)
            }
        }
        return nil
    }

    /// Walk arbitrary JSON-LD (object, array, or @graph) to find a Recipe node.
    private func findRecipeObject(in json: Any) -> [String: Any]? {
        if let dict = json as? [String: Any] {
            if isRecipeType(dict["@type"]) {
                return dict
            }
            if let graph = dict["@graph"] {
                return findRecipeObject(in: graph)
            }
        }
        if let array = json as? [Any] {
            for element in array {
                if let found = findRecipeObject(in: element) {
                    return found
                }
            }
        }
        return nil
    }

    private func isRecipeType(_ type: Any?) -> Bool {
        if let string = type as? String {
            return string.caseInsensitiveCompare("Recipe") == .orderedSame
        }
        if let array = type as? [String] {
            return array.contains { $0.caseInsensitiveCompare("Recipe") == .orderedSame }
        }
        return false
    }

    private func draft(from dict: [String: Any], sourceURLString: String) -> RecipeDraft {
        var draft = RecipeDraft(
            title: (dict["name"] as? String).map(HTMLUtilities.decodeEntities) ?? "Untitled Recipe",
            summary: (dict["description"] as? String).map(HTMLUtilities.decodeEntities) ?? "",
            sourceType: .web,
            sourceURLString: sourceURLString
        )
        draft.imageURLString = parseImage(dict["image"])
        draft.servings = parseServings(dict["recipeYield"])
        draft.prepMinutes = parseISODurationMinutes(dict["prepTime"])
        draft.cookMinutes = parseISODurationMinutes(dict["cookTime"])
            ?? parseISODurationMinutes(dict["totalTime"])
        draft.ingredients = parseIngredients(dict["recipeIngredient"] ?? dict["ingredients"])
        draft.steps = parseInstructions(dict["recipeInstructions"])
        return draft
    }

    private func parseImage(_ value: Any?) -> String? {
        if let string = value as? String { return string }
        if let dict = value as? [String: Any] { return dict["url"] as? String }
        if let array = value as? [Any] {
            for element in array {
                if let string = element as? String { return string }
                if let dict = element as? [String: Any], let url = dict["url"] as? String { return url }
            }
        }
        return nil
    }

    private func parseServings(_ value: Any?) -> Int? {
        if let int = value as? Int { return int }
        if let string = value as? String {
            return firstInteger(in: string)
        }
        if let array = value as? [Any], let first = array.first {
            return parseServings(first)
        }
        return nil
    }

    private func firstInteger(in string: String) -> Int? {
        let scanner = Scanner(string: string)
        _ = scanner.scanUpToCharacters(from: .decimalDigits)
        if let value = scanner.scanInt() { return value }
        return nil
    }

    /// Parse ISO 8601 durations like "PT1H30M" or "PT45M" into minutes.
    private func parseISODurationMinutes(_ value: Any?) -> Int? {
        guard let string = value as? String, string.hasPrefix("P") else { return nil }
        let pattern = "P(?:(\\d+)D)?T?(?:(\\d+)H)?(?:(\\d+)M)?"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(string.startIndex..., in: string)
        guard let match = regex.firstMatch(in: string, range: range) else { return nil }
        func group(_ index: Int) -> Int {
            guard let r = Range(match.range(at: index), in: string) else { return 0 }
            return Int(string[r]) ?? 0
        }
        let days = group(1), hours = group(2), minutes = group(3)
        let total = days * 24 * 60 + hours * 60 + minutes
        return total > 0 ? total : nil
    }

    private func parseIngredients(_ value: Any?) -> [IngredientDraft] {
        guard let array = value as? [Any] else { return [] }
        return array.compactMap { element in
            guard let raw = (element as? String) ?? ((element as? [String: Any])?["name"] as? String) else {
                return nil
            }
            let text = HTMLUtilities.decodeEntities(raw).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            return IngredientParser.parse(text)
        }
    }

    private func parseInstructions(_ value: Any?) -> [StepDraft] {
        var steps: [StepDraft] = []
        collectInstructions(value, into: &steps)
        return steps
    }

    private func collectInstructions(_ value: Any?, into steps: inout [StepDraft]) {
        if let string = value as? String {
            // A single block of text — split on newlines / sentences.
            for line in string.components(separatedBy: .newlines) {
                let text = HTMLUtilities.decodeEntities(line).trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { steps.append(StepDraft(text: text)) }
            }
            return
        }
        if let dict = value as? [String: Any] {
            // HowToSection contains nested itemListElement.
            if let nested = dict["itemListElement"] {
                collectInstructions(nested, into: &steps)
                return
            }
            if let text = (dict["text"] as? String) ?? (dict["name"] as? String) {
                let clean = HTMLUtilities.decodeEntities(text).trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty {
                    var step = StepDraft(text: clean)
                    step.imageURLString = parseImage(dict["image"])
                    steps.append(step)
                }
            }
            return
        }
        if let array = value as? [Any] {
            for element in array {
                collectInstructions(element, into: &steps)
            }
        }
    }
}
