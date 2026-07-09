import Testing
@testable import RecipeBox

struct HeuristicRecipeParserTests {

    @Test func parsesLabeledCaption() throws {
        let caption = """
        This Creamy Garlic Pasta is the weeknight dinner you need!

        Ingredients:
        - 8 oz spaghetti
        - 4 cloves garlic
        - 1 cup heavy cream
        - 1/2 cup parmesan

        Directions:
        1. Boil the pasta until al dente.
        2. Sauté the garlic in butter.
        3. Add cream and parmesan, then toss with pasta.

        #pasta #dinner #easyrecipe
        """

        let result = try #require(HeuristicRecipeParser.parse(caption))
        #expect(result.title == "Creamy Garlic Pasta")
        #expect(result.ingredients.count == 4)
        #expect(result.ingredients.first?.name == "spaghetti")
        #expect(result.steps.count == 3)
        #expect(result.steps.first?.text == "Boil the pasta until al dente.")
    }

    @Test func returnsNilWithoutIngredientSection() {
        #expect(HeuristicRecipeParser.parse("Just some chatter about food, no recipe here.") == nil)
    }

    @Test func returnsNilWithTooFewIngredients() {
        let caption = "Ingredients: 1 cup water"
        #expect(HeuristicRecipeParser.parse(caption) == nil)
    }

    @Test func derivesShortTitleFromLeadSentence() {
        let title = HeuristicRecipeParser.deriveTitle(
            from: "This Watermelon Cucumber Salad with Feta is the summer dish of my dreams."
        )
        #expect(title == "Watermelon Cucumber Salad with Feta")
    }

    @Test func rejectsOverlongTitles() {
        let rambling = String(repeating: "very ", count: 30) + "long caption"
        #expect(HeuristicRecipeParser.deriveTitle(from: rambling) == nil)
    }
}
