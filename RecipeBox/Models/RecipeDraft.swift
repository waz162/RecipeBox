import Foundation
import SwiftData

/// A mutable, value-type representation of a recipe used while importing,
/// parsing, or editing — before it is committed to SwiftData.
struct RecipeDraft: Identifiable, Equatable {
    let id = UUID()
    var title: String = ""
    var summary: String = ""
    var imageURLString: String?
    var imageData: Data?
    /// Additional gallery photos beyond the cover (`imageData`).
    var galleryImageData: [Data] = []
    var sourceURLString: String?
    var sourceType: RecipeSourceType = .manual
    var servings: Int?
    var prepMinutes: Int?
    var cookMinutes: Int?
    var notes: String = ""
    var tags: [String] = []
    var cuisine: String?
    var difficulty: Difficulty?
    var ingredients: [IngredientDraft] = []
    var steps: [StepDraft] = []

    var isMeaningful: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !ingredients.isEmpty
            || !steps.isEmpty
    }

    /// Build a draft seeded from an existing persisted `Recipe`, for editing.
    init(recipe: Recipe) {
        self.title = recipe.title
        self.summary = recipe.summary
        self.imageURLString = recipe.imageURLString
        self.imageData = recipe.imageData
        self.galleryImageData = recipe.sortedPhotos.compactMap(\.imageData)
        self.sourceURLString = recipe.sourceURLString
        self.sourceType = recipe.sourceType
        self.servings = recipe.servings
        self.prepMinutes = recipe.prepMinutes
        self.cookMinutes = recipe.cookMinutes
        self.notes = recipe.notes
        self.tags = recipe.tags
        self.cuisine = recipe.cuisine
        self.difficulty = recipe.difficulty
        self.ingredients = recipe.sortedIngredients.map {
            IngredientDraft(name: $0.name, quantity: $0.quantity, unit: $0.unit, note: $0.note)
        }
        self.steps = recipe.sortedSteps.map {
            StepDraft(text: $0.text, durationMinutes: $0.durationMinutes, imageData: $0.imageData)
        }
    }

    init(
        title: String = "",
        summary: String = "",
        sourceType: RecipeSourceType = .manual,
        sourceURLString: String? = nil
    ) {
        self.title = title
        self.summary = summary
        self.sourceType = sourceType
        self.sourceURLString = sourceURLString
    }
}

struct IngredientDraft: Identifiable, Equatable {
    var id = UUID()
    var name: String = ""
    var quantity: String?
    var unit: String?
    var note: String?
}

struct StepDraft: Identifiable, Equatable {
    var id = UUID()
    var text: String = ""
    var durationMinutes: Int?
    var imageData: Data?
    /// Remote image for this step (e.g. from schema.org `HowToStep.image`).
    /// Fetched into `imageData` in the background after the recipe is saved.
    var imageURLString: String?
}

extension RecipeDraft {
    /// Apply this draft onto a persisted `Recipe`, replacing its child rows.
    /// `context` is needed to delete removed children.
    func apply(to recipe: Recipe, in context: ModelContext) {
        recipe.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        recipe.summary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        recipe.imageURLString = imageURLString
        recipe.imageData = imageData
        recipe.sourceURLString = sourceURLString
        recipe.sourceType = sourceType
        recipe.servings = servings
        recipe.prepMinutes = prepMinutes
        recipe.cookMinutes = cookMinutes
        recipe.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        recipe.tags = tags
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        recipe.cuisine = cuisine?.nilIfBlank
        recipe.difficulty = difficulty
        recipe.updatedAt = Date()

        // Replace gallery photos.
        for existing in recipe.photos ?? [] {
            context.delete(existing)
        }
        recipe.photos = galleryImageData.enumerated().map { index, data in
            let photo = RecipePhoto(imageData: data, sortIndex: index)
            photo.recipe = recipe
            return photo
        }

        // Replace ingredients.
        for existing in recipe.ingredients ?? [] {
            context.delete(existing)
        }
        recipe.ingredients = ingredients.enumerated().map { index, draft in
            let ingredient = Ingredient(
                name: draft.name.trimmingCharacters(in: .whitespacesAndNewlines),
                quantity: draft.quantity?.nilIfBlank,
                unit: draft.unit?.nilIfBlank,
                note: draft.note?.nilIfBlank,
                sortIndex: index
            )
            ingredient.recipe = recipe
            return ingredient
        }

        // Replace steps.
        for existing in recipe.steps ?? [] {
            context.delete(existing)
        }
        recipe.steps = steps.enumerated().map { index, draft in
            let step = RecipeStep(
                text: draft.text.trimmingCharacters(in: .whitespacesAndNewlines),
                sortIndex: index,
                durationMinutes: draft.durationMinutes,
                imageData: draft.imageData
            )
            step.recipe = recipe
            return step
        }
    }
}

extension String {
    var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
