import Foundation
import Testing
@testable import RecipeBox

struct SourceDetectorTests {

    // MARK: - Type detection

    @Test func detectsVideoAndSocialPlatforms() throws {
        func type(_ string: String) throws -> RecipeSourceType {
            SourceDetector.detectType(for: try #require(URL(string: string)))
        }
        #expect(try type("https://www.youtube.com/watch?v=abc123") == .youtube)
        #expect(try type("https://youtu.be/abc123") == .youtube)
        #expect(try type("https://www.tiktok.com/@chef/video/1") == .tiktok)
        #expect(try type("https://www.instagram.com/reel/xyz/") == .instagram)
        #expect(try type("https://cooking.example.com/best-pasta") == .web)
    }

    // MARK: - URL normalization

    @Test func addsMissingScheme() {
        #expect(SourceDetector.normalizedURL(from: "example.com/recipe")?.scheme == "https")
        #expect(SourceDetector.normalizedURL(from: "https://example.com/recipe")?.host == "example.com")
    }

    @Test func rejectsNonURLs() {
        #expect(SourceDetector.normalizedURL(from: "") == nil)
        #expect(SourceDetector.normalizedURL(from: "   ") == nil)
    }

    // MARK: - Canonicalization (duplicate detection)

    @Test func canonicalFormIgnoresSchemeWWWAndTrailingSlash() {
        let a = SourceDetector.canonicalString(from: "https://www.example.com/recipes/pasta/")
        let b = SourceDetector.canonicalString(from: "http://example.com/recipes/pasta")
        #expect(a != nil)
        #expect(a == b)
    }

    @Test func canonicalFormKeepsQueryAndDifferentPathsDistinct() {
        let withQuery = SourceDetector.canonicalString(from: "https://youtube.com/watch?v=abc")
        let otherQuery = SourceDetector.canonicalString(from: "https://youtube.com/watch?v=def")
        #expect(withQuery == "youtube.com/watch?v=abc")
        #expect(withQuery != otherQuery)

        let pastaURL = SourceDetector.canonicalString(from: "https://example.com/pasta")
        let pizzaURL = SourceDetector.canonicalString(from: "https://example.com/pizza")
        #expect(pastaURL != pizzaURL)
    }

    @Test func canonicalFormOfGarbageIsNil() {
        #expect(SourceDetector.canonicalString(from: nil) == nil)
        #expect(SourceDetector.canonicalString(from: "") == nil)
    }
}
