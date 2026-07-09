import Foundation

/// Pulls an Instagram post/reel's caption for parsing. Logged-out Instagram
/// pages still carry og: meta tags whose description embeds (a possibly
/// truncated version of) the caption; embedded JSON blobs often contain the
/// full text, so we mine those too — same best-effort approach as
/// `TikTokExtractor`.
struct InstagramExtractor {

    func extract(from url: URL) async throws -> SourceContent {
        var title: String?
        var caption: String?
        var image: String?

        if let html = try? await HTTPClient.fetchString(from: url) {
            title = HTMLUtilities.metaContent(property: "og:title", in: html)
            image = HTMLUtilities.metaContent(property: "og:image", in: html)

            let description = HTMLUtilities.metaContent(property: "og:description", in: html)
            caption = Self.captionFromOGDescription(description) ?? description

            // Embedded JSON often has the full caption where og:description is
            // truncated; prefer it when it's longer.
            if let embedded = Self.embeddedCaption(in: html),
               embedded.count > (caption?.count ?? 0) {
                caption = embedded
            }
        }

        return SourceContent(
            title: title,
            text: caption.map { "CAPTION:\n\($0)" } ?? "",
            imageURLString: image,
            sourceType: .instagram,
            sourceURLString: url.absoluteString
        )
    }

    /// og:description usually looks like
    /// `123 likes, 4 comments - chef on July 1, 2026: "Full caption text…"`.
    /// Pull out just the quoted caption when that shape matches.
    static func captionFromOGDescription(_ description: String?) -> String? {
        guard let description else { return nil }
        let pattern = #":\s*[“"](.+)[”"]\s*$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .dotMatchesLineSeparators) else {
            return nil
        }
        let range = NSRange(description.startIndex..., in: description)
        guard let match = regex.firstMatch(in: description, range: range),
              let captionRange = Range(match.range(at: 1), in: description) else {
            return nil
        }
        return String(description[captionRange]).nilIfBlank
    }

    /// Best-effort scan of the page's embedded JSON for a `"caption":"…"`
    /// string value (the full, untruncated caption).
    static func embeddedCaption(in html: String) -> String? {
        let pattern = #""caption"\s*:\s*"((?:[^"\\]|\\.)+)""#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(html.startIndex..., in: html)
        var best: String?
        for match in regex.matches(in: html, range: range) {
            guard let r = Range(match.range(at: 1), in: html) else { continue }
            guard let decoded = Self.unescapeJSONString(String(html[r]))?.nilIfBlank else { continue }
            if decoded.count > (best?.count ?? 0) { best = decoded }
        }
        return best
    }

    /// Decode a raw escaped JSON string body (e.g. `Best pasta\ud83c\udf5d\nRecipe:`)
    /// by round-tripping it through the JSON decoder.
    static func unescapeJSONString(_ raw: String) -> String? {
        let wrapped = "[\"\(raw)\"]"
        guard let data = wrapped.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String].self, from: data) else {
            return nil
        }
        return decoded.first
    }
}
