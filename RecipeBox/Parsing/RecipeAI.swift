import Foundation
import FoundationModels

/// On-device AI helpers that operate on an existing recipe: transforming it
/// (e.g. "make it vegetarian") and generating metadata (tags, cuisine,
/// difficulty). Reuses the same `LanguageModelSession` machinery as
/// `RecipeParser` and the shared availability checks.
struct RecipeAI {

    enum AIError: LocalizedError {
        case modelUnavailable(reason: String)
        case generationFailed(String)

        var errorDescription: String? {
            switch self {
            case .modelUnavailable(let reason):
                return "🤖 On-device AI isn't available right now.\n\n\(reason)"
            case .generationFailed(let detail):
                return "🤖 \(detail)"
            }
        }
    }

    /// Preset transformations surfaced in the UI.
    enum Transform: String, CaseIterable, Identifiable {
        case vegetarian = "Make it vegetarian"
        case vegan = "Make it vegan"
        case healthier = "Make it healthier"
        case halveSugar = "Halve the sugar"
        case doubleIt = "Double it and rewrite the steps"
        case simplify = "Simplify for beginners"

        var id: String { rawValue }
        var instruction: String { rawValue }
        var emoji: String {
            switch self {
            case .vegetarian: return "🥗"
            case .vegan: return "🌱"
            case .healthier: return "💪"
            case .halveSugar: return "🍬"
            case .doubleIt: return "✖️"
            case .simplify: return "✨"
            }
        }
        var cuteLabel: String { "\(emoji) \(rawValue)" }
        var systemImage: String {
            switch self {
            case .vegetarian, .vegan: return "leaf"
            case .healthier: return "heart"
            case .halveSugar: return "minus.circle"
            case .doubleIt: return "plus.forwardslash.minus"
            case .simplify: return "wand.and.stars"
            }
        }
    }

    static var isAvailable: Bool { RecipeParser.isAvailable }
    static var unavailableReason: String { RecipeParser.unavailableReason }

    /// Runs a generation request through the shared engine and maps its
    /// classified failures to this feature's error type.
    private func generate<T: Generable>(
        instructions: String,
        prompt: String,
        shorterPrompt: String? = nil,
        as type: T.Type,
        model: SystemLanguageModel = AIGeneration.contentModel
    ) async throws -> T {
        do {
            return try await AIGeneration.generate(
                type,
                model: model,
                instructions: instructions,
                prompt: prompt,
                shorterPrompt: shorterPrompt
            )
        } catch let failure as AIGeneration.Failure {
            throw AIError.generationFailed(failure.friendlyMessage)
        }
    }

    // MARK: - Transform

    private static let transformInstructions = """
    You revise an existing recipe according to the user's instruction, producing \
    a complete, coherent new recipe in the structured format.

    Rules:
    - Apply the requested change faithfully (e.g. substitute ingredients, adjust \
      quantities, rewrite steps to match).
    - Keep the recipe realistic and cookable; adjust dependent steps and amounts \
      so everything stays consistent.
    - Preserve the original's spirit and any parts not affected by the change.
    - If a value (servings, times) is unknown, use 0.
    """

    func transform(recipe: Recipe, instruction: String) async throws -> RecipeDraft {
        guard Self.isAvailable else {
            throw AIError.modelUnavailable(reason: Self.unavailableReason)
        }
        func prompt(stepCharacterLimit: Int?) -> String {
            """
            INSTRUCTION: \(instruction)

            ORIGINAL RECIPE:
            \(Self.serialize(recipe, stepCharacterLimit: stepCharacterLimit))
            """
        }
        let parsed = try await generate(
            instructions: Self.transformInstructions,
            prompt: prompt(stepCharacterLimit: nil),
            shorterPrompt: prompt(stepCharacterLimit: 160),
            as: ParsedRecipe.self
        )
        var draft = RecipeDraft(
            parsed: parsed,
            sourceType: recipe.sourceType,
            sourceURLString: recipe.sourceURLString
        )
        // Carry over context the transform doesn't produce.
        draft.cuisine = recipe.cuisine
        draft.tags = recipe.tags
        return draft
    }

    // MARK: - Metadata

    private static let metadataInstructions = """
    You classify a recipe. Produce 3-6 short, lowercase, single-or-two-word tags \
    (e.g. "dinner", "high protein", "one pot"), a single cuisine label (e.g. \
    "Italian", "Mexican"; empty if unclear), and a difficulty of exactly easy, \
    medium, or hard.
    """

    func generateMetadata(for recipe: Recipe) async throws -> RecipeMetadata {
        guard Self.isAvailable else {
            throw AIError.modelUnavailable(reason: Self.unavailableReason)
        }
        return try await generate(
            instructions: Self.metadataInstructions,
            prompt: "RECIPE:\n\(Self.serialize(recipe, stepCharacterLimit: 120))",
            as: RecipeMetadata.self,
            model: AIGeneration.taggingModel
        )
    }

    /// Convenience for the import flow, which has a draft rather than a `Recipe`.
    func generateMetadata(forDraft draft: RecipeDraft) async throws -> RecipeMetadata {
        guard Self.isAvailable else {
            throw AIError.modelUnavailable(reason: Self.unavailableReason)
        }
        return try await generate(
            instructions: Self.metadataInstructions,
            prompt: "RECIPE:\n\(Self.serialize(draft, stepCharacterLimit: 120))",
            as: RecipeMetadata.self,
            model: AIGeneration.taggingModel
        )
    }

    // MARK: - Serialization

    /// Flatten a recipe into plain text for a prompt. `stepCharacterLimit`
    /// truncates each step so long recipes stay inside the model's small
    /// context window (used for the shrunken retry prompt and for tagging,
    /// which only needs the gist).
    static func serialize(_ recipe: Recipe, stepCharacterLimit: Int? = nil) -> String {
        var lines: [String] = ["Title: \(recipe.title)"]
        if !recipe.summary.isEmpty { lines.append("Summary: \(recipe.summary)") }
        if let servings = recipe.servings { lines.append("Servings: \(servings)") }
        lines.append("Ingredients:")
        lines.append(contentsOf: recipe.sortedIngredients.map { "- \($0.displayText)" })
        lines.append("Steps:")
        lines.append(contentsOf: recipe.sortedSteps.enumerated().map {
            "\($0.offset + 1). \(clamp($0.element.text, to: stepCharacterLimit))"
        })
        return lines.joined(separator: "\n")
    }

    static func serialize(_ draft: RecipeDraft, stepCharacterLimit: Int? = nil) -> String {
        var lines: [String] = ["Title: \(draft.title)"]
        if !draft.summary.isEmpty { lines.append("Summary: \(draft.summary)") }
        if let servings = draft.servings { lines.append("Servings: \(servings)") }
        lines.append("Ingredients:")
        lines.append(contentsOf: draft.ingredients.map { ingredient in
            let text = [ingredient.quantity, ingredient.unit, ingredient.name]
                .compactMap { $0?.nilIfBlank }
                .joined(separator: " ")
            return "- \(text.isEmpty ? ingredient.name : text)"
        })
        lines.append("Steps:")
        lines.append(contentsOf: draft.steps.enumerated().map {
            "\($0.offset + 1). \(clamp($0.element.text, to: stepCharacterLimit))"
        })
        return lines.joined(separator: "\n")
    }

    private static func clamp(_ text: String, to limit: Int?) -> String {
        guard let limit, text.count > limit else { return text }
        return String(text.prefix(limit)).trimmingCharacters(in: .whitespaces) + "…"
    }
}

/// Structured metadata produced by the on-device model.
@Generable
struct RecipeMetadata: Equatable {
    @Guide(description: "3 to 6 short lowercase tags describing the dish, course, diet, or method.")
    var tags: [String]

    @Guide(description: "A single cuisine label such as 'Italian' or 'Thai'. Empty string if unclear.")
    var cuisine: String

    @Guide(description: "Exactly one of: easy, medium, hard.")
    var difficulty: String
}

extension RecipeMetadata {
    var parsedDifficulty: Difficulty? { Difficulty(loose: difficulty) }
    var cleanedTags: [String] {
        tags
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
    }
    var cleanedCuisine: String? { cuisine.nilIfBlank }
}
