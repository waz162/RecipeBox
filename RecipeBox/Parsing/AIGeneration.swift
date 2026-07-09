import Foundation
import FoundationModels

/// Shared engine for every on-device generation request in the app.
///
/// Centralizes the three things that were making AI features flaky:
/// 1. Model selection — scraped recipe text regularly trips the default safety
///    guardrails, so parsing/transforms use Apple's permissive
///    content-transformation guardrails; tagging uses the specialized model.
/// 2. Context-window management — the on-device model has a small window, so
///    on overflow we retry once with a shorter prompt instead of failing.
/// 3. Error classification — transient errors are retried, fatal ones fail
///    fast with a specific, actionable message.
enum AIGeneration {

    /// User-facing error shared by every on-device AI feature (import parsing,
    /// transforms, and tagging).
    enum AIError: LocalizedError {
        case modelUnavailable(reason: String)
        case emptyInput
        case generationFailed(String)

        var errorDescription: String? {
            switch self {
            case .modelUnavailable(let reason):
                return "On-device AI isn't available right now: \(reason)."
            case .emptyInput:
                return "There wasn't any text to parse."
            case .generationFailed(let detail):
                return detail
            }
        }
    }

    /// General model for parsing and transforming recipe text. Web pages and
    /// video transcripts are user-provided content to transform, which is
    /// exactly what the permissive guardrail mode exists for; it avoids
    /// false-positive guardrail rejections on harmless cooking text.
    static let contentModel: SystemLanguageModel = {
        let permissive = SystemLanguageModel(guardrails: .permissiveContentTransformations)
        if case .available = permissive.availability { return permissive }
        return .default
    }()

    /// Model specialized for classification/tagging. Falls back to the general
    /// model if the content-tagging use case isn't available on this device.
    static let taggingModel: SystemLanguageModel = {
        let model = SystemLanguageModel(useCase: .contentTagging)
        if case .available = model.availability { return model }
        return .default
    }()

    enum FailureKind {
        case contextOverflow
        case guardrail
        case unsupportedLanguage
        case assetsUnavailable
        case transient
    }

    struct Failure: Error {
        var kind: FailureKind
        var underlying: Error

        var friendlyMessage: String {
            switch kind {
            case .contextOverflow:
                return "This recipe is too long for the on-device model, even after trimming. Try removing some text and running it again."
            case .guardrail:
                return "The on-device safety filter flagged this content and refused to process it. That's usually a false alarm on scraped text — you can still edit the recipe by hand."
            case .unsupportedLanguage:
                return "The on-device model doesn't support this language yet. Try translating the text first."
            case .assetsUnavailable:
                return "The Apple Intelligence model isn't fully downloaded yet. Check Settings → Apple Intelligence, then try again in a bit."
            case .transient:
                return "The on-device model hiccuped mid-thought. This happens occasionally (especially in the Simulator) — trying again usually works."
            }
        }
    }

    /// Greedy decoding makes structured extraction far more consistent than
    /// random sampling — we want the same recipe in, same recipe out.
    private static let options = GenerationOptions(sampling: .greedy)

    /// Run a guided-generation request with smart retries:
    /// - context overflow → retry once with `shorterPrompt` (if provided)
    /// - transient failure (rate limit, concurrent requests, decode hiccup,
    ///   the generic `-1`) → retry once after a short pause
    /// - fatal failure (guardrails, language, missing assets) → fail fast
    static func generate<T: Generable>(
        _ type: T.Type,
        model: SystemLanguageModel,
        instructions: String,
        prompt: String,
        shorterPrompt: String? = nil
    ) async throws -> T {
        var prompt = prompt
        var didShrink = false
        var didRetryTransient = false

        while true {
            // A fresh session per attempt avoids carrying over a wedged state.
            let session = LanguageModelSession(model: model, instructions: instructions)
            do {
                return try await session.respond(
                    to: prompt,
                    generating: type,
                    options: Self.options
                ).content
            } catch {
                let kind = classify(error)
                switch kind {
                case .contextOverflow:
                    if let shorter = shorterPrompt, !didShrink {
                        didShrink = true
                        prompt = shorter
                        continue
                    }
                    throw Failure(kind: .contextOverflow, underlying: error)
                case .transient:
                    if !didRetryTransient {
                        didRetryTransient = true
                        try? await Task.sleep(for: .milliseconds(500))
                        continue
                    }
                    throw Failure(kind: .transient, underlying: error)
                case .guardrail, .unsupportedLanguage, .assetsUnavailable:
                    throw Failure(kind: kind, underlying: error)
                }
            }
        }
    }

    private static func classify(_ error: Error) -> FailureKind {
        guard let generationError = error as? LanguageModelSession.GenerationError else {
            return .transient
        }
        switch generationError {
        case .exceededContextWindowSize:
            return .contextOverflow
        case .guardrailViolation, .refusal:
            return .guardrail
        case .unsupportedLanguageOrLocale:
            return .unsupportedLanguage
        case .assetsUnavailable:
            return .assetsUnavailable
        case .rateLimited, .concurrentRequests, .decodingFailure, .unsupportedGuide:
            return .transient
        @unknown default:
            return .transient
        }
    }
}
