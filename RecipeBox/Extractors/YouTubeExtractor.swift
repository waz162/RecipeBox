import Foundation

/// Pulls title, description, and (when available) caption transcript text from a
/// YouTube watch page so the model has the spoken/written recipe to work with.
struct YouTubeExtractor {

    func extract(from url: URL) async throws -> SourceContent {
        let html = try await HTTPClient.fetchString(from: url)

        let title = HTMLUtilities.metaContent(property: "og:title", in: html)
            ?? HTMLUtilities.metaContent(property: "twitter:title", in: html)
        let image = HTMLUtilities.metaContent(property: "og:image", in: html)
        let description = extractDescription(from: html)
        let transcript = (try? await fetchTranscript(html: html)) ?? nil

        var parts: [String] = []
        if let description, !description.isEmpty {
            parts.append("DESCRIPTION:\n" + description)
        }
        if let transcript, !transcript.isEmpty {
            parts.append("TRANSCRIPT:\n" + transcript)
        }
        let text = parts.joined(separator: "\n\n")

        return SourceContent(
            title: title,
            text: text,
            imageURLString: image,
            sourceType: .youtube,
            sourceURLString: url.absoluteString
        )
    }

    private func extractDescription(from html: String) -> String? {
        // The watch page embeds the full description in JSON; try that first.
        if let attributed = matchFirst(
            pattern: "\"attributedDescriptionBodyText\":\\{\"content\":\"((?:[^\"\\\\]|\\\\.)*)\"",
            in: html
        ) {
            return decodeJSONString(attributed)
        }
        if let shortDesc = matchFirst(
            pattern: "\"shortDescription\":\"((?:[^\"\\\\]|\\\\.)*)\"",
            in: html
        ) {
            return decodeJSONString(shortDesc)
        }
        return HTMLUtilities.metaContent(property: "og:description", in: html)
    }

    // MARK: - Captions

    private func fetchTranscript(html: String) async throws -> String? {
        guard let baseURLEncoded = matchFirst(
            pattern: "\"captionTracks\":\\[\\{\"baseUrl\":\"((?:[^\"\\\\]|\\\\.)*)\"",
            in: html
        ) else {
            return nil
        }
        let decoded = decodeJSONString(baseURLEncoded)
        guard let captionURL = URL(string: decoded) else { return nil }

        let xml = try await HTTPClient.fetchString(from: captionURL, accept: "text/xml,application/xml")
        return parseTimedText(xml)
    }

    /// Parse YouTube timedtext XML `<text ...>line</text>` into a transcript.
    private func parseTimedText(_ xml: String) -> String? {
        let pattern = "<text[^>]*>([\\s\\S]*?)</text>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return nil
        }
        let range = NSRange(xml.startIndex..., in: xml)
        var lines: [String] = []
        for match in regex.matches(in: xml, range: range) {
            if let r = Range(match.range(at: 1), in: xml) {
                let line = HTMLUtilities.decodeEntities(String(xml[r]))
                    .replacingOccurrences(of: "\n", with: " ")
                    .trimmingCharacters(in: .whitespaces)
                if !line.isEmpty { lines.append(line) }
            }
        }
        guard !lines.isEmpty else { return nil }
        return lines.joined(separator: " ")
    }

    // MARK: - Helpers

    private func matchFirst(pattern: String, in string: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(string.startIndex..., in: string)
        if let match = regex.firstMatch(in: string, range: range),
           let r = Range(match.range(at: 1), in: string) {
            return String(string[r])
        }
        return nil
    }

    /// Decode a JSON-escaped string fragment (\\n, \\u0026, \\uXXXX, etc.).
    private func decodeJSONString(_ raw: String) -> String {
        let wrapped = "\"" + raw + "\""
        if let data = wrapped.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(String.self, from: data) {
            return decoded
        }
        return raw
            .replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\\\"", with: "\"")
            .replacingOccurrences(of: "\\/", with: "/")
    }
}
