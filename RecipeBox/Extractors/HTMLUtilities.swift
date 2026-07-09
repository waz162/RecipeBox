import Foundation

/// Lightweight HTML helpers — no third-party dependencies. Good enough to pull
/// readable text and structured blocks out of a page for the model.
enum HTMLUtilities {

    /// Decode common HTML/numeric entities into plain characters.
    static func decodeEntities(_ string: String) -> String {
        var result = string
        let named: [String: String] = [
            "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"",
            "&#39;": "'", "&apos;": "'", "&nbsp;": " ", "&frac12;": "½",
            "&frac14;": "¼", "&frac34;": "¾", "&deg;": "°", "&hellip;": "…",
            "&mdash;": "—", "&ndash;": "–", "&rsquo;": "’", "&lsquo;": "‘",
            "&ldquo;": "“", "&rdquo;": "”",
        ]
        for (entity, replacement) in named {
            result = result.replacingOccurrences(of: entity, with: replacement)
        }
        // Numeric decimal entities like &#160;
        result = replaceNumericEntities(in: result, hex: false)
        // Numeric hex entities like &#x27;
        result = replaceNumericEntities(in: result, hex: true)
        return result
    }

    private static func replaceNumericEntities(in string: String, hex: Bool) -> String {
        let pattern = hex ? "&#[xX]([0-9A-Fa-f]+);" : "&#([0-9]+);"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return string }
        let nsRange = NSRange(string.startIndex..., in: string)
        var result = string
        let matches = regex.matches(in: string, range: nsRange).reversed()
        for match in matches {
            guard let fullRange = Range(match.range, in: result),
                  let codeRange = Range(match.range(at: 1), in: result) else { continue }
            let codeString = String(result[codeRange])
            let radix = hex ? 16 : 10
            if let scalarValue = UInt32(codeString, radix: radix),
               let scalar = Unicode.Scalar(scalarValue) {
                result.replaceSubrange(fullRange, with: String(scalar))
            }
        }
        return result
    }

    /// Strip scripts/styles and tags to produce readable plain text.
    static func plainText(fromHTML html: String) -> String {
        var text = html

        // Remove script/style/noscript/head blocks entirely.
        for tag in ["script", "style", "noscript", "head", "svg"] {
            text = removeBlock(tag: tag, in: text)
        }

        // Turn block-level closers into newlines so structure survives.
        let blockBreaks = ["</p>", "</li>", "</div>", "</h1>", "</h2>", "</h3>",
                           "</h4>", "</tr>", "<br>", "<br/>", "<br />", "</section>"]
        for token in blockBreaks {
            text = text.replacingOccurrences(of: token, with: "\n", options: .caseInsensitive)
        }
        text = text.replacingOccurrences(of: "<li>", with: "\n- ", options: .caseInsensitive)

        // Remove all remaining tags.
        text = stripTags(text)
        text = decodeEntities(text)

        // Collapse excessive whitespace while keeping line breaks.
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return lines.joined(separator: "\n")
    }

    static func stripTags(_ html: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "<[^>]+>") else { return html }
        let range = NSRange(html.startIndex..., in: html)
        return regex.stringByReplacingMatches(in: html, range: range, withTemplate: " ")
    }

    private static func removeBlock(tag: String, in html: String) -> String {
        let pattern = "<\(tag)[^>]*>[\\s\\S]*?</\(tag)>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return html
        }
        let range = NSRange(html.startIndex..., in: html)
        return regex.stringByReplacingMatches(in: html, range: range, withTemplate: " ")
    }

    /// Extract all `<script type="application/ld+json">` payloads.
    static func jsonLDBlocks(in html: String) -> [String] {
        let pattern = "<script[^>]*type=[\"']application/ld\\+json[\"'][^>]*>([\\s\\S]*?)</script>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return []
        }
        let range = NSRange(html.startIndex..., in: html)
        var blocks: [String] = []
        for match in regex.matches(in: html, range: range) {
            if let r = Range(match.range(at: 1), in: html) {
                blocks.append(String(html[r]))
            }
        }
        return blocks
    }

    /// Extract the raw contents of a `<script id="...">` tag (e.g. TikTok's
    /// `__UNIVERSAL_DATA_FOR_REHYDRATION__` JSON blob).
    static func scriptContents(id: String, in html: String) -> String? {
        let escaped = NSRegularExpression.escapedPattern(for: id)
        let pattern = "<script[^>]*id=[\"']\(escaped)[\"'][^>]*>([\\s\\S]*?)</script>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return nil
        }
        let range = NSRange(html.startIndex..., in: html)
        if let match = regex.firstMatch(in: html, range: range),
           let r = Range(match.range(at: 1), in: html) {
            return String(html[r])
        }
        return nil
    }

    /// Pull a `<meta>` content value by property or name (e.g. og:title).
    static func metaContent(property: String, in html: String) -> String? {
        let patterns = [
            "<meta[^>]*(?:property|name)=[\"']\(NSRegularExpression.escapedPattern(for: property))[\"'][^>]*content=[\"']([^\"']*)[\"']",
            "<meta[^>]*content=[\"']([^\"']*)[\"'][^>]*(?:property|name)=[\"']\(NSRegularExpression.escapedPattern(for: property))[\"']",
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
            let range = NSRange(html.startIndex..., in: html)
            if let match = regex.firstMatch(in: html, range: range),
               let r = Range(match.range(at: 1), in: html) {
                return decodeEntities(String(html[r]))
            }
        }
        return nil
    }
}
