import Foundation
import FoundationModels

/// Structured output schema the on-device model fills in directly.
/// `@Generable` lets `LanguageModelSession` emit this type via guided generation.
@Generable
struct ParsedRecipe: Equatable {
    @Guide(description: "A short, appetizing title for the dish, in title case.")
    var title: String

    @Guide(description: "One or two sentence description of the dish. Empty string if none is obvious.")
    var summary: String

    @Guide(description: "Number of servings as an integer. Use 0 if not stated.")
    var servings: Int

    @Guide(description: "Total hands-on prep time in minutes. Use 0 if not stated.")
    var prepMinutes: Int

    @Guide(description: "Total cooking or baking time in minutes. Use 0 if not stated.")
    var cookMinutes: Int

    @Guide(description: "Every ingredient with its measurement, in the order used.")
    var ingredients: [ParsedIngredient]

    @Guide(description: "The ordered preparation steps, each a clear instruction.")
    var steps: [ParsedStep]
}

@Generable
struct ParsedIngredient: Equatable {
    @Guide(description: "The ingredient name only, e.g. 'all-purpose flour'. No amounts here.")
    var name: String

    @Guide(description: "The numeric amount as text, e.g. '2' or '1 1/2'. Empty string if none.")
    var quantity: String

    @Guide(description: "The unit of measure, e.g. 'cups', 'tbsp', 'g'. Empty string if none.")
    var unit: String

    @Guide(description: "Any extra prep note, e.g. 'finely chopped'. Empty string if none.")
    var note: String
}

@Generable
struct ParsedStep: Equatable {
    @Guide(description: "A single, self-contained instruction step written in clear imperative voice.")
    var text: String

    @Guide(description: "Minutes this step takes, if a time is mentioned. Use 0 otherwise.")
    var durationMinutes: Int
}

extension RecipeDraft {
    /// Map a model-produced `ParsedRecipe` into an editable draft, normalizing
    /// the model's "use 0 when unknown" convention into proper optionals.
    init(parsed: ParsedRecipe, sourceType: RecipeSourceType, sourceURLString: String?) {
        self.init(
            title: parsed.title,
            summary: parsed.summary,
            sourceType: sourceType,
            sourceURLString: sourceURLString
        )
        self.servings = parsed.servings > 0 ? parsed.servings : nil
        self.prepMinutes = parsed.prepMinutes > 0 ? parsed.prepMinutes : nil
        self.cookMinutes = parsed.cookMinutes > 0 ? parsed.cookMinutes : nil
        self.ingredients = parsed.ingredients.map { Self.normalizedIngredient($0) }
        self.steps = parsed.steps.map {
            StepDraft(text: $0.text, durationMinutes: $0.durationMinutes > 0 ? $0.durationMinutes : nil)
        }
    }

    /// Re-run the heuristic parser on AI output so odd splits (e.g. qty `1` with
    /// name `+ 1/4 cup feta`) get corrected consistently with JSON-LD imports.
    private static func normalizedIngredient(_ ing: ParsedIngredient) -> IngredientDraft {
        var parts: [String] = []
        if let q = ing.quantity.nilIfBlank { parts.append(q) }
        if let u = ing.unit.nilIfBlank { parts.append(u) }
        if !ing.name.isEmpty { parts.append(ing.name) }
        var draft = IngredientParser.parse(parts.joined(separator: " "))
        if let aiNote = ing.note.nilIfBlank {
            if let existing = draft.note?.nilIfBlank, existing != aiNote {
                draft.note = "\(existing), \(aiNote)"
            } else if draft.note?.nilIfBlank == nil {
                draft.note = aiNote
            }
        }
        return draft
    }
}
