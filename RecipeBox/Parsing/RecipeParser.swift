import Foundation
import FoundationModels

/// Wraps Apple's on-device Foundation Model to turn messy extracted source text
/// into a structured `RecipeDraft`.
struct RecipeParser {

    enum ParserError: LocalizedError {
        case modelUnavailable(reason: String)
        case emptyInput
        case generationFailed(String)

        var errorDescription: String? {
            switch self {
            case .modelUnavailable(let reason):
                return "On-device AI isn't available: \(reason)"
            case .emptyInput:
                return "There wasn't any text to parse."
            case .generationFailed(let detail):
                return "The recipe couldn't be parsed: \(detail)"
            }
        }
    }

    /// Whether the system language model can be used right now.
    static var availability: SystemLanguageModel.Availability {
        SystemLanguageModel.default.availability
    }

    static var isAvailable: Bool {
        if case .available = availability { return true }
        return false
    }

    /// A human-readable explanation when the model is not available.
    static var unavailableReason: String {
        switch availability {
        case .available:
            return ""
        case .unavailable(.deviceNotEligible):
            return "this device doesn't support Apple Intelligence"
        case .unavailable(.appleIntelligenceNotEnabled):
            return "Apple Intelligence is turned off in Settings"
        case .unavailable(.modelNotReady):
            return "the model is still downloading — try again shortly"
        case .unavailable(let other):
            return "\(other)"
        @unknown default:
            return "an unknown reason"
        }
    }

    private static let instructions = """
    You convert raw, messy recipe source text (web pages, video transcripts, or \
    captions) into a clean, structured recipe.

    Rules:
    - Extract only what is genuinely a recipe. Ignore ads, navigation text, \
      sponsorships, "like and subscribe" chatter, and unrelated story-telling.
    - Separate each ingredient's amount, unit, and name. Do not invent \
      ingredients or steps that aren't supported by the source.
    - Write steps as concise, ordered imperative instructions.
    - If a value (servings, times) isn't stated, use 0 rather than guessing.
    - Keep measurements in the units used by the source.
    """

    /// Parse extracted content into a draft using the on-device model.
    func parse(content: SourceContent) async throws -> RecipeDraft {
        guard Self.isAvailable else {
            throw ParserError.modelUnavailable(reason: Self.unavailableReason)
        }

        let trimmed = content.combinedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ParserError.emptyInput }

        // The on-device model has a small context window shared by the
        // instructions, the injected output schema, AND the generated recipe.
        // Keep the source well under it, with an even shorter fallback that
        // `AIGeneration` swaps in if the first attempt still overflows.
        let prompt = Self.prompt(title: content.title, body: String(trimmed.prefix(6_500)))
        let shorterPrompt = Self.prompt(title: content.title, body: String(trimmed.prefix(3_000)))

        do {
            let parsed = try await AIGeneration.generate(
                ParsedRecipe.self,
                model: AIGeneration.contentModel,
                instructions: Self.instructions,
                prompt: prompt,
                shorterPrompt: shorterPrompt
            )
            return RecipeDraft(
                parsed: parsed,
                sourceType: content.sourceType,
                sourceURLString: content.sourceURLString
            )
        } catch let failure as AIGeneration.Failure {
            throw ParserError.generationFailed(failure.friendlyMessage)
        }
    }

    private static func prompt(title: String?, body: String) -> String {
        """
        Here is the source for a recipe. Extract the recipe into the structured \
        format.

        \(title.map { "Title hint: \($0)\n\n" } ?? "")SOURCE:
        \(body)
        """
    }
}
