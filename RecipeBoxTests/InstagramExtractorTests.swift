import Testing
@testable import RecipeBox

struct InstagramExtractorTests {

    @Test func pullsCaptionOutOfOGDescription() {
        let description = #"1,234 likes, 56 comments - chef on July 1, 2026: "Creamy garlic pasta! Ingredients: …""#
        let caption = InstagramExtractor.captionFromOGDescription(description)
        #expect(caption == "Creamy garlic pasta! Ingredients: …")
    }

    @Test func fallsBackWhenDescriptionHasNoQuotedCaption() {
        #expect(InstagramExtractor.captionFromOGDescription("Just a plain description") == nil)
        #expect(InstagramExtractor.captionFromOGDescription(nil) == nil)
    }

    @Test func findsLongestEmbeddedCaption() {
        let html = #"{"caption":"short"},{"caption":"A much longer caption with the full recipe\nline two"}"#
        let caption = InstagramExtractor.embeddedCaption(in: html)
        #expect(caption == "A much longer caption with the full recipe\nline two")
    }

    @Test func unescapesJSONStringBodies() {
        #expect(InstagramExtractor.unescapeJSONString(#"hello\nworld"#) == "hello\nworld")
        #expect(InstagramExtractor.unescapeJSONString(#"quote: \" done"#) == #"quote: " done"#)
    }
}
