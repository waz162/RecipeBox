import Testing
@testable import RecipeBox

struct QuantityMathTests {

    // MARK: - Parsing

    @Test func parsesWholeNumbers() {
        #expect(QuantityMath.parse("2") == 2)
        #expect(QuantityMath.parse(" 10 ") == 10)
    }

    @Test func parsesSimpleFractions() {
        #expect(QuantityMath.parse("1/2") == 0.5)
        #expect(QuantityMath.parse("3/4") == 0.75)
    }

    @Test func parsesMixedNumbers() {
        #expect(QuantityMath.parse("1 1/2") == 1.5)
        #expect(QuantityMath.parse("2 1/4") == 2.25)
    }

    @Test func parsesUnicodeFractions() {
        #expect(QuantityMath.parse("½") == 0.5)
        #expect(QuantityMath.parse("¾") == 0.75)
        #expect(QuantityMath.parse("1½") == 1.5)
    }

    @Test func rejectsNonNumericText() {
        #expect(QuantityMath.parse("to taste") == nil)
        #expect(QuantityMath.parse("a splash") == nil)
        #expect(QuantityMath.parse(nil) == nil)
        #expect(QuantityMath.parse("") == nil)
    }

    // MARK: - Scaling

    @Test func scalesNumericQuantities() {
        #expect(QuantityMath.scaled("2", by: 2) == "4")
        #expect(QuantityMath.scaled("1/2", by: 2) == "1")
        #expect(QuantityMath.scaled("1 1/2", by: 2) == "3")
        #expect(QuantityMath.scaled("1", by: 0.5) == "1/2")
        #expect(QuantityMath.scaled("1/3", by: 0.5) == "1/6")
    }

    @Test func leavesFreeTextUntouched() {
        #expect(QuantityMath.scaled("to taste", by: 2) == "to taste")
        #expect(QuantityMath.scaled(nil, by: 2) == nil)
    }

    // MARK: - Formatting

    @Test func formatsFriendlyFractions() {
        #expect(QuantityMath.format(1.5) == "1 1/2")
        #expect(QuantityMath.format(0.25) == "1/4")
        #expect(QuantityMath.format(2) == "2")
        #expect(QuantityMath.format(2.0 / 3.0) == "2/3")
    }

    @Test func formatsServingsToNearestHalf() {
        #expect(QuantityMath.formatServings(6) == "6")
        #expect(QuantityMath.formatServings(1.5) == "1 1/2")
        #expect(QuantityMath.formatServings(0) == "")
    }
}
