import Foundation

/// The text blob (and optional metadata) pulled from a source, handed to the
/// parser. Extractors may also produce a fully-formed draft directly (e.g. from
/// schema.org JSON-LD) in which case `prebuiltDraft` is set and the AI step can
/// be skipped.
struct SourceContent {
    var title: String?
    var text: String
    var imageURLString: String?
    var sourceType: RecipeSourceType
    var sourceURLString: String?

    /// When an extractor already produced structured data without needing the
    /// model (e.g. schema.org Recipe JSON-LD), this holds the finished draft.
    var prebuiltDraft: RecipeDraft?

    var combinedText: String {
        if let title, !title.isEmpty {
            return title + "\n\n" + text
        }
        return text
    }

    var hasUsableText: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// Detects which extractor to use for a given URL.
enum SourceDetector {
    static func detectType(for url: URL) -> RecipeSourceType {
        let host = (url.host ?? "").lowercased()
        if host.contains("youtube.com") || host.contains("youtu.be") {
            return .youtube
        }
        if host.contains("tiktok.com") {
            return .tiktok
        }
        if host.contains("instagram.com") {
            return .instagram
        }
        return .web
    }

    /// Normalize/validate a user-entered string into a URL, adding https:// if
    /// the scheme is missing.
    static func normalizedURL(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let url = URL(string: trimmed), url.scheme != nil, url.host != nil {
            return url
        }
        if let url = URL(string: "https://" + trimmed), url.host != nil {
            return url
        }
        return nil
    }

    /// Canonical form for duplicate comparison: scheme-agnostic, "www."-less
    /// lowercased host, no trailing slash. `nil` when the string isn't a URL.
    static func canonicalString(from raw: String?) -> String? {
        guard let raw, let url = normalizedURL(from: raw) else { return nil }
        var host = (url.host ?? "").lowercased()
        if host.hasPrefix("www.") { host.removeFirst(4) }
        var path = url.path
        if path.hasSuffix("/") { path.removeLast() }
        let query = url.query.map { "?\($0)" } ?? ""
        return host + path + query
    }
}
