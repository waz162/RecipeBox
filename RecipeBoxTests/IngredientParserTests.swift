import Testing
@testable import RecipeBox

struct IngredientParserTests {

    @Test func splitsQuantityUnitAndName() {
        let result = IngredientParser.parse("2 cups flour")
        #expect(result.quantity == "2")
        #expect(result.unit == "cups")
        #expect(result.name == "flour")
        #expect(result.note == nil)
    }

    @Test func movesSizeDescriptorToNote() {
        let result = IngredientParser.parse("1 large egg")
        #expect(result.quantity == "1")
        #expect(result.unit == nil)
        #expect(result.name == "egg")
        #expect(result.note == "large")
    }

    @Test func capturesTrailingCommaNote() {
        let result = IngredientParser.parse("onion, diced")
        #expect(result.quantity == nil)
        #expect(result.name == "onion")
        #expect(result.note == "diced")
    }

    @Test func capturesParentheticalNote() {
        let result = IngredientParser.parse("1/2 tsp salt (fine)")
        #expect(result.quantity == "1/2")
        #expect(result.unit == "tsp")
        #expect(result.name == "salt")
        #expect(result.note == "fine")
    }

    @Test func normalizesRanges() {
        let result = IngredientParser.parse("1 to 2 tbsp olive oil")
        #expect(result.quantity == "1\u{2013}2")
        #expect(result.unit == "tbsp")
        #expect(result.name == "olive oil")
    }

    @Test func keepsFreeTextNameWithoutQuantity() {
        let result = IngredientParser.parse("salt to taste")
        #expect(result.quantity == nil)
        #expect(result.unit == nil)
        #expect(result.name == "salt to taste")
    }
}
