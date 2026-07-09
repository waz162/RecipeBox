import Testing
@testable import RecipeBox

struct WebExtractorTests {

    private let fixtureHTML = """
    <html>
    <head>
    <title>Best Pasta Ever - Some Blog</title>
    <script type="application/ld+json">
    {
      "@context": "https://schema.org",
      "@graph": [
        { "@type": "WebPage", "name": "Best Pasta Ever" },
        {
          "@type": "Recipe",
          "name": "Best Pasta Ever",
          "description": "A weeknight classic.",
          "image": ["https://example.com/pasta.jpg"],
          "recipeYield": "4 servings",
          "prepTime": "PT15M",
          "cookTime": "PT1H30M",
          "recipeIngredient": [
            "8 oz spaghetti",
            "2 cups marinara sauce",
            "1/2 cup parmesan"
          ],
          "recipeInstructions": [
            { "@type": "HowToStep", "text": "Boil the spaghetti." },
            { "@type": "HowToStep", "text": "Warm the marinara sauce." },
            { "@type": "HowToStep", "text": "Combine and top with parmesan." }
          ]
        }
      ]
    }
    </script>
    </head>
    <body><p>Blog chatter…</p></body>
    </html>
    """

    @Test func parsesRecipeJSONLDInsideGraph() throws {
        let extractor = WebExtractor()
        let draft = try #require(
            extractor.jsonLDRecipeDraft(in: fixtureHTML, sourceURLString: "https://example.com/pasta")
        )

        #expect(draft.title == "Best Pasta Ever")
        #expect(draft.summary == "A weeknight classic.")
        #expect(draft.imageURLString == "https://example.com/pasta.jpg")
        #expect(draft.servings == 4)
        #expect(draft.prepMinutes == 15)
        #expect(draft.cookMinutes == 90)
        #expect(draft.sourceURLString == "https://example.com/pasta")

        #expect(draft.ingredients.count == 3)
        #expect(draft.ingredients[0].quantity == "8")
        #expect(draft.ingredients[0].unit == "oz")
        #expect(draft.ingredients[0].name == "spaghetti")

        #expect(draft.steps.count == 3)
        #expect(draft.steps[0].text == "Boil the spaghetti.")
    }

    @Test func returnsNilWithoutRecipeNode() {
        let html = """
        <html><head><script type="application/ld+json">
        { "@type": "Article", "name": "Not a recipe" }
        </script></head></html>
        """
        #expect(WebExtractor().jsonLDRecipeDraft(in: html, sourceURLString: "https://example.com") == nil)
    }
}
