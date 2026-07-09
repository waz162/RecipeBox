import Foundation
import SwiftData

/// Where a recipe originally came from. Stored as a raw `String` so the
/// schema stays CloudKit-safe (CloudKit cannot store Swift enums directly).
enum RecipeSourceType: String, CaseIterable, Codable, Sendable {
    case web
    case youtube
    case tiktok
    case instagram
    case manual

    var displayName: String {
        switch self {
        case .web: return "Web"
        case .youtube: return "YouTube"
        case .tiktok: return "TikTok"
        case .instagram: return "Instagram"
        case .manual: return "Manual"
        }
    }

    var systemImage: String {
        switch self {
        case .web: return "safari"
        case .youtube: return "play.rectangle"
        case .tiktok: return "music.note"
        case .instagram: return "camera"
        case .manual: return "square.and.pencil"
        }
    }

    var emoji: String {
        switch self {
        case .web: return "🌐"
        case .youtube: return "📺"
        case .tiktok: return "🎵"
        case .instagram: return "📸"
        case .manual: return "✍️"
        }
    }
}

/// How involved a recipe is. Stored as a raw `String` for CloudKit safety.
enum Difficulty: String, CaseIterable, Codable, Sendable {
    case easy
    case medium
    case hard

    var displayName: String {
        switch self {
        case .easy: return "Easy"
        case .medium: return "Medium"
        case .hard: return "Hard"
        }
    }

    var systemImage: String {
        switch self {
        case .easy: return "gauge.with.dots.needle.0percent"
        case .medium: return "gauge.with.dots.needle.50percent"
        case .hard: return "gauge.with.dots.needle.100percent"
        }
    }

    var emoji: String {
        switch self {
        case .easy: return "🟢"
        case .medium: return "🟡"
        case .hard: return "🔴"
        }
    }

    /// A cute label combining emoji + name, e.g. "🟢 Easy".
    var cuteLabel: String { "\(emoji) \(displayName)" }

    /// Lenient parse from free-form model output ("Easy", "beginner", etc.).
    init?(loose raw: String) {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "easy", "simple", "beginner", "quick": self = .easy
        case "medium", "moderate", "intermediate": self = .medium
        case "hard", "difficult", "advanced", "challenging", "complex": self = .hard
        default: return nil
        }
    }
}

@Model
final class Recipe {
    // CloudKit requires every property to have a default value (or be optional)
    // and forbids `@Attribute(.unique)`.
    var title: String = ""
    var summary: String = ""
    var imageURLString: String?
    /// A user-attached photo, stored outside the main store (and synced as a
    /// CKAsset via CloudKit). Optional, so the schema stays CloudKit-safe.
    @Attribute(.externalStorage) var imageData: Data?
    var sourceURLString: String?
    var sourceTypeRaw: String = RecipeSourceType.manual.rawValue
    var servings: Int?
    var prepMinutes: Int?
    var cookMinutes: Int?
    var isFavorite: Bool = false
    /// Free-form personal notes the user keeps separate from the parsed summary.
    var notes: String = ""
    /// User/AI-assigned tags. Array of primitives is CloudKit-compatible.
    var tags: [String] = []
    var cuisine: String?
    var difficultyRaw: String?
    /// Ingredient scale last chosen on the detail screen (1 = as written).
    var cookScale: Double = 1.0
    /// Cook Mode step the user last left off on; reset when they finish.
    var cookStepIndex: Int = 0
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    // Relationships must be optional for CloudKit.
    @Relationship(deleteRule: .cascade, inverse: \Ingredient.recipe)
    var ingredients: [Ingredient]?

    @Relationship(deleteRule: .cascade, inverse: \RecipeStep.recipe)
    var steps: [RecipeStep]?

    /// Additional gallery photos beyond the cover (`imageData`).
    @Relationship(deleteRule: .cascade, inverse: \RecipePhoto.recipe)
    var photos: [RecipePhoto]?

    init(
        title: String = "",
        summary: String = "",
        imageURLString: String? = nil,
        imageData: Data? = nil,
        sourceURLString: String? = nil,
        sourceType: RecipeSourceType = .manual,
        servings: Int? = nil,
        prepMinutes: Int? = nil,
        cookMinutes: Int? = nil,
        isFavorite: Bool = false,
        notes: String = "",
        tags: [String] = [],
        cuisine: String? = nil,
        difficulty: Difficulty? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.title = title
        self.summary = summary
        self.imageURLString = imageURLString
        self.imageData = imageData
        self.sourceURLString = sourceURLString
        self.sourceTypeRaw = sourceType.rawValue
        self.servings = servings
        self.prepMinutes = prepMinutes
        self.cookMinutes = cookMinutes
        self.isFavorite = isFavorite
        self.notes = notes
        self.tags = tags
        self.cuisine = cuisine
        self.difficultyRaw = difficulty?.rawValue
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.ingredients = []
        self.steps = []
        self.photos = []
    }

    var sourceType: RecipeSourceType {
        get { RecipeSourceType(rawValue: sourceTypeRaw) ?? .manual }
        set { sourceTypeRaw = newValue.rawValue }
    }

    var difficulty: Difficulty? {
        get { difficultyRaw.flatMap(Difficulty.init(rawValue:)) }
        set { difficultyRaw = newValue?.rawValue }
    }

    /// Gallery photos in stable display order.
    var sortedPhotos: [RecipePhoto] {
        (photos ?? []).sorted { $0.sortIndex < $1.sortIndex }
    }

    /// The cover image plus all gallery photos, as raw `Data`, for display.
    var allImageData: [Data] {
        var result: [Data] = []
        if let imageData { result.append(imageData) }
        result.append(contentsOf: sortedPhotos.compactMap(\.imageData))
        return result
    }

    /// Ingredients in stable display order.
    var sortedIngredients: [Ingredient] {
        (ingredients ?? []).sorted { $0.sortIndex < $1.sortIndex }
    }

    /// Steps in stable display order.
    var sortedSteps: [RecipeStep] {
        (steps ?? []).sorted { $0.sortIndex < $1.sortIndex }
    }

    var totalMinutes: Int? {
        switch (prepMinutes, cookMinutes) {
        case let (prep?, cook?): return prep + cook
        case let (prep?, nil): return prep
        case let (nil, cook?): return cook
        case (nil, nil): return nil
        }
    }

    var sourceURL: URL? {
        guard let sourceURLString else { return nil }
        return URL(string: sourceURLString)
    }

    var imageURL: URL? {
        guard let imageURLString else { return nil }
        return URL(string: imageURLString)
    }
}
