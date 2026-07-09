import Foundation
import SwiftData

/// Sample recipes for SwiftUI previews only.
enum SampleData {
    @MainActor
    static func insert(into context: ModelContext) {
        let pancakes = Recipe(
            title: "Fluffy Buttermilk Pancakes",
            summary: "Light, tall, golden pancakes perfect for a weekend brunch.",
            sourceType: .web,
            servings: 4,
            prepMinutes: 10,
            cookMinutes: 15,
            isFavorite: true
        )
        let pIngredients = [
            Ingredient(name: "all-purpose flour", quantity: "2", unit: "cups", sortIndex: 0),
            Ingredient(name: "baking powder", quantity: "2", unit: "tsp", sortIndex: 1),
            Ingredient(name: "buttermilk", quantity: "1 3/4", unit: "cups", sortIndex: 2),
            Ingredient(name: "eggs", quantity: "2", sortIndex: 3),
            Ingredient(name: "melted butter", quantity: "3", unit: "tbsp", sortIndex: 4),
        ]
        let pSteps = [
            RecipeStep(text: "Whisk the dry ingredients together in a large bowl.", sortIndex: 0),
            RecipeStep(text: "In another bowl, beat the eggs with buttermilk and melted butter.", sortIndex: 1),
            RecipeStep(text: "Fold the wet into the dry until just combined; leave it lumpy.", sortIndex: 2),
            RecipeStep(text: "Cook on a buttered griddle until bubbles form, then flip.", sortIndex: 3, durationMinutes: 4),
        ]
        for i in pIngredients { i.recipe = pancakes }
        for s in pSteps { s.recipe = pancakes }
        pancakes.ingredients = pIngredients
        pancakes.steps = pSteps
        context.insert(pancakes)

        let pasta = Recipe(
            title: "10-Minute Garlic Butter Pasta",
            summary: "A weeknight rescue dinner with pantry staples.",
            sourceType: .tiktok,
            servings: 2,
            prepMinutes: 2,
            cookMinutes: 10
        )
        let paIngredients = [
            Ingredient(name: "spaghetti", quantity: "200", unit: "g", sortIndex: 0),
            Ingredient(name: "garlic", quantity: "4", unit: "cloves", note: "thinly sliced", sortIndex: 1),
            Ingredient(name: "butter", quantity: "4", unit: "tbsp", sortIndex: 2),
            Ingredient(name: "parmesan", quantity: "1/2", unit: "cup", sortIndex: 3),
        ]
        let paSteps = [
            RecipeStep(text: "Boil the spaghetti in well-salted water until al dente.", sortIndex: 0),
            RecipeStep(text: "Melt butter and gently sizzle the garlic until fragrant.", sortIndex: 1),
            RecipeStep(text: "Toss pasta with the garlic butter and a splash of pasta water.", sortIndex: 2),
            RecipeStep(text: "Finish with parmesan and black pepper.", sortIndex: 3),
        ]
        for i in paIngredients { i.recipe = pasta }
        for s in paSteps { s.recipe = pasta }
        pasta.ingredients = paIngredients
        pasta.steps = paSteps
        context.insert(pasta)
    }
}
