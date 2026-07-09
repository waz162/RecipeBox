import Foundation

/// Pulls a TikTok video's content for parsing. TikTok captions are often just a
/// teaser ("full recipe on my website!"), so we go beyond the caption and also
/// mine the page's embedded JSON for the full description and — crucially — the
/// auto-generated subtitle (caption) track, which usually contains the spoken
/// recipe narration.
struct TikTokExtractor {

    private struct OEmbedResponse: Decodable {
        let title: String?
        let author_name: String?
        let thumbnail_url: String?
    }

    func extract(from url: URL) async throws -> SourceContent {
        var title: String?
        var caption: String?
        var image: String?
        var author: String?
        var transcript: String?

        // 1. oEmbed (clean, JSON, no scraping needed) — caption, author, thumb.
        if let oembedURL = oembedURL(for: url),
           let data = try? await HTTPClient.fetchData(from: oembedURL),
           let response = try? JSONDecoder().decode(OEmbedResponse.self, from: data) {
            caption = response.title
            author = response.author_name
            image = response.thumbnail_url
            title = response.title
        }

        // 2. Fetch the page once and mine it for richer content.
        if let html = try? await HTTPClient.fetchString(from: url) {
            // og: tags as a baseline / fallback.
            if caption == nil || (caption?.isEmpty ?? true) {
                caption = HTMLUtilities.metaContent(property: "og:description", in: html)
            }
            title = title ?? HTMLUtilities.metaContent(property: "og:title", in: html)
            image = image ?? HTMLUtilities.metaContent(property: "og:image", in: html)

            // The embedded rehydration blob has the full description and the
            // subtitle track URLs.
            if let root = rehydrationJSON(in: html) {
                if let desc = Self.findFirstString(forKey: "desc", in: root)?.nilIfBlank {
                    // Prefer the full desc over the (often truncated) oEmbed title.
                    caption = desc
                }
                if let subtitleURL = bestSubtitleURL(in: root) {
                    transcript = try? await fetchTranscript(from: subtitleURL)
                }
            }
        }

        var parts: [String] = []
        if let author, !author.isEmpty { parts.append("Creator: \(author)") }
        if let caption, !caption.isEmpty { parts.append("CAPTION:\n\(caption)") }
        if let transcript, !transcript.isEmpty {
            parts.append("VIDEO TRANSCRIPT (spoken):\n\(transcript)")
        }

        return SourceContent(
            title: title,
            text: parts.joined(separator: "\n\n"),
            imageURLString: image,
            sourceType: .tiktok,
            sourceURLString: url.absoluteString
        )
    }

    // MARK: - Page JSON

    private func rehydrationJSON(in html: String) -> [String: Any]? {
        guard let raw = HTMLUtilities.scriptContents(id: "__UNIVERSAL_DATA_FOR_REHYDRATION__", in: html)
                ?? HTMLUtilities.scriptContents(id: "SIGI_STATE", in: html),
              let data = raw.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return object
    }

    /// Choose the best subtitle track: prefer an English track, then any
    /// WebVTT, then anything with a URL.
    private func bestSubtitleURL(in root: [String: Any]) -> URL? {
        let infos = Self.findFirstArray(forKey: "subtitleInfos", in: root)
            ?? Self.findFirstArray(forKey: "captionInfos", in: root)
            ?? []
        let tracks = infos.compactMap { $0 as? [String: Any] }
        guard !tracks.isEmpty else { return nil }

        func urlString(_ t: [String: Any]) -> String? {
            (t["Url"] ?? t["url"] ?? t["captionUrl"]) as? String
        }
        func language(_ t: [String: Any]) -> String {
            ((t["LanguageCodeName"] ?? t["languageCodeName"] ?? t["Language"]) as? String ?? "").lowercased()
        }

        let english = tracks.first { language($0).hasPrefix("en") && urlString($0) != nil }
        let chosen = english ?? tracks.first { urlString($0) != nil }
        guard let str = chosen.flatMap(urlString) else { return nil }
        return URL(string: str)
    }

    /// Download a WebVTT/subtitle file and flatten it into plain narration text.
    private func fetchTranscript(from url: URL) async throws -> String? {
        guard let vtt = try? await HTTPClient.fetchString(from: url) else { return nil }
        return Self.plainTextFromWebVTT(vtt).nilIfBlank
    }

    static func plainTextFromWebVTT(_ vtt: String) -> String {
        var lines: [String] = []
        for rawLine in vtt.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line == "WEBVTT" || line.hasPrefix("WEBVTT") { continue }
            if line.hasPrefix("NOTE") || line.hasPrefix("STYLE") { continue }
            if line.contains("-->") { continue }                 // timestamps
            if Int(line) != nil { continue }                     // cue numbers
            // Strip inline cue tags like <00:00:01.000> or <c>…</c>.
            let cleaned = HTMLUtilities.decodeEntities(HTMLUtilities.stripTags(line))
                .trimmingCharacters(in: .whitespaces)
            if cleaned.isEmpty { continue }
            // Skip consecutive duplicate lines (auto-captions repeat a lot).
            if cleaned.caseInsensitiveCompare(lines.last ?? "") == .orderedSame { continue }
            lines.append(cleaned)
        }
        return lines.joined(separator: " ")
    }

    // MARK: - JSON search helpers

    /// Recursively find the first string value for `key` anywhere in the object.
    static func findFirstString(forKey key: String, in object: Any) -> String? {
        if let dict = object as? [String: Any] {
            if let value = dict[key] as? String { return value }
            for value in dict.values {
                if let found = findFirstString(forKey: key, in: value) { return found }
            }
        } else if let array = object as? [Any] {
            for value in array {
                if let found = findFirstString(forKey: key, in: value) { return found }
            }
        }
        return nil
    }

    /// Recursively find the first array value for `key` anywhere in the object.
    static func findFirstArray(forKey key: String, in object: Any) -> [Any]? {
        if let dict = object as? [String: Any] {
            if let value = dict[key] as? [Any], !value.isEmpty { return value }
            for value in dict.values {
                if let found = findFirstArray(forKey: key, in: value) { return found }
            }
        } else if let array = object as? [Any] {
            for value in array {
                if let found = findFirstArray(forKey: key, in: value) { return found }
            }
        }
        return nil
    }

    private func oembedURL(for url: URL) -> URL? {
        var components = URLComponents(string: "https://www.tiktok.com/oembed")
        components?.queryItems = [URLQueryItem(name: "url", value: url.absoluteString)]
        return components?.url
    }
}
