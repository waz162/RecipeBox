import Foundation

/// Orchestrates the full import pipeline: detect source → extract content →
/// parse into a `RecipeDraft`. Used by `AddRecipeView`.
struct RecipeImporter {

    enum ImportError: LocalizedError {
        case invalidURL
        case noContent

        var errorDescription: String? {
            switch self {
            case .invalidURL: return "Please enter a valid link."
            case .noContent: return "Couldn't find any recipe content at that link."
            }
        }
    }

    /// Result of an import attempt, signalling whether AI parsing succeeded or
    /// whether the user should review raw extracted text manually.
    struct Outcome {
        var draft: RecipeDraft
        /// Set when extraction worked but AI parsing was skipped/failed, so the
        /// UI can surface a gentle note.
        var note: String?
    }

    private let web = WebExtractor()
    private let youtube = YouTubeExtractor()
    private let tiktok = TikTokExtractor()
    private let instagram = InstagramExtractor()
    private let parser = RecipeParser()
    private let ai = RecipeAI()

    /// Import from a URL string.
    func importFromURL(_ rawURL: String) async throws -> Outcome {
        guard let url = SourceDetector.normalizedURL(from: rawURL) else {
            throw ImportError.invalidURL
        }
        let type = SourceDetector.detectType(for: url)
        let content: SourceContent
        switch type {
        case .youtube: content = try await youtube.extract(from: url)
        case .tiktok: content = try await tiktok.extract(from: url)
        case .instagram: content = try await instagram.extract(from: url)
        case .web, .manual: content = try await web.extract(from: url)
        }

        return try await makeOutcome(from: content)
    }

    /// Import from raw pasted text (no extraction step).
    func importFromText(_ text: String, sourceType: RecipeSourceType = .manual) async throws -> Outcome {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ImportError.noContent }
        let content = SourceContent(
            title: nil,
            text: trimmed,
            sourceType: sourceType,
            sourceURLString: nil
        )
        return try await makeOutcome(from: content)
    }

    // MARK: - Shared

    private func makeOutcome(from content: SourceContent) async throws -> Outcome {
        // Structured extraction (JSON-LD) already gave us a complete draft.
        if let prebuilt = content.prebuiltDraft, prebuilt.isMeaningful {
            return Outcome(draft: await tagged(enriched(prebuilt, with: content)), note: nil)
        }

        guard content.hasUsableText else {
            throw ImportError.noContent
        }

        // Try the on-device model.
        if RecipeParser.isAvailable {
            do {
                let draft = try await parser.parse(content: content)
                return Outcome(draft: await tagged(enriched(draft, with: content)), note: nil)
            } catch {
                let reason: String
                if case AIGeneration.AIError.generationFailed(let detail) = error {
                    reason = detail
                } else {
                    reason = error.localizedDescription
                }
                return Outcome(
                    draft: enriched(fallbackDraft(from: content), with: content),
                    note: "🤖 The on-device chef couldn't auto-parse this one: \(reason)\n\nNo worries — everything we extracted is below, ready for you to shape into a recipe. ✍️"
                )
            }
        } else {
            return Outcome(
                draft: enriched(fallbackDraft(from: content), with: content),
                note: "🤖 On-device AI isn't available right now (\(RecipeParser.unavailableReason)). The extracted text is below — edit it into a recipe. ✍️"
            )
        }
    }

    /// Fill in anything the parser didn't capture from the page metadata —
    /// notably the page's image URL, title, and source link. The image bytes
    /// are fetched lazily in the background after saving (see `AddRecipeView`),
    /// so import returns immediately.
    private func enriched(_ draft: RecipeDraft, with content: SourceContent) -> RecipeDraft {
        var draft = draft

        if draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let title = content.title?.nilIfBlank {
            draft.title = title
        }
        if (draft.imageURLString ?? "").isEmpty {
            draft.imageURLString = content.imageURLString
        }
        if (draft.sourceURLString ?? "").isEmpty {
            draft.sourceURLString = content.sourceURLString
        }
        return draft
    }

    /// Best-effort on-device tagging (tags / cuisine / difficulty) when the
    /// draft has real content and AI is available. Never fails the import.
    private func tagged(_ draft: RecipeDraft) async -> RecipeDraft {
        guard AppSettings.autoTagOnImport, RecipeAI.isAvailable, draft.isMeaningful,
              let metadata = try? await ai.generateMetadata(forDraft: draft) else {
            return draft
        }
        var draft = draft
        if draft.tags.isEmpty { draft.tags = metadata.cleanedTags }
        if (draft.cuisine ?? "").isEmpty { draft.cuisine = metadata.cleanedCuisine }
        if draft.difficulty == nil { draft.difficulty = metadata.parsedDifficulty }
        return draft
    }

    /// When AI is unavailable/failed, try a no-AI heuristic parse first (which
    /// handles the common "Ingredients: … Directions: …" caption shape). If that
    /// can't find a recipe, hand the user a draft pre-filled with the cleaned
    /// extracted text so nothing is lost.
    private func fallbackDraft(from content: SourceContent) -> RecipeDraft {
        var draft = RecipeDraft(
            title: content.title ?? "",
            summary: "",
            sourceType: content.sourceType,
            sourceURLString: content.sourceURLString
        )
        draft.imageURLString = content.imageURLString

        // 1. Heuristic structured parse.
        if let parsed = HeuristicRecipeParser.parse(content.text) {
            if let title = parsed.title?.nilIfBlank { draft.title = title }
            draft.summary = parsed.summary
            draft.ingredients = parsed.ingredients
            draft.steps = parsed.steps
            draft.title = tidyTitle(draft.title)
            return draft
        }

        // 2. Cleaned raw-text dump: skip the structural labels we injected.
        let skipPrefixes = ["creator:", "caption:", "video transcript"]
        let lines = content.text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { line in
                guard !line.isEmpty else { return false }
                let lower = line.lowercased()
                return !skipPrefixes.contains { lower.hasPrefix($0) }
            }
        draft.steps = lines.map { StepDraft(text: $0) }
        draft.title = tidyTitle(draft.title)
        return draft
    }

    /// Keep titles short and readable — long captions make terrible titles.
    private func tidyTitle(_ title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > 70 else { return trimmed }
        if let derived = HeuristicRecipeParser.deriveTitle(from: trimmed) {
            return derived
        }
        return String(trimmed.prefix(60)).trimmingCharacters(in: .whitespaces) + "…"
    }
}
