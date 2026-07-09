import Foundation
import SwiftData

/// Builds the app's `ModelContainer`, attempting iCloud (CloudKit) sync first
/// and gracefully degrading to a local-only store when CloudKit is unavailable
/// (e.g. no signed-in iCloud account, missing entitlement, or the simulator
/// lacks an account).
enum PersistenceController {
    /// Which store `makeContainer()` actually managed to open, so the UI can
    /// tell the user whether their recipes are syncing, local-only, or (worst
    /// case) not being saved at all.
    enum StoreKind {
        case cloud
        case localOnly
        case inMemory
    }

    /// Set by `makeContainer()`; defaults to `.cloud` for previews/tests that
    /// never go through it.
    static private(set) var activeStoreKind: StoreKind = .cloud

    static let schema = Schema([
        Recipe.self,
        Ingredient.self,
        RecipeStep.self,
        RecipePhoto.self,
        ShoppingItem.self,
    ])

    /// Create the shared container. Tries CloudKit, then local-on-disk, then a
    /// last-resort in-memory store so the app always launches.
    static func makeContainer() -> ModelContainer {
        // 1. Preferred: persistent store with automatic CloudKit sync.
        let cloudConfig = ModelConfiguration(
            "RecipeBoxCloud",
            schema: schema,
            cloudKitDatabase: .automatic
        )
        if let container = try? ModelContainer(for: schema, configurations: [cloudConfig]) {
            activeStoreKind = .cloud
            return container
        }

        // 2. Fallback: local-only persistent store (no sync).
        let localConfig = ModelConfiguration(
            "RecipeBoxLocal",
            schema: schema,
            cloudKitDatabase: .none
        )
        if let container = try? ModelContainer(for: schema, configurations: [localConfig]) {
            activeStoreKind = .localOnly
            return container
        }

        // 3. Last resort: in-memory store so the UI can still run.
        do {
            let memoryConfig = ModelConfiguration(
                "RecipeBoxMemory",
                schema: schema,
                isStoredInMemoryOnly: true
            )
            activeStoreKind = .inMemory
            return try ModelContainer(for: schema, configurations: [memoryConfig])
        } catch {
            fatalError("Unable to create any ModelContainer: \(error)")
        }
    }

    /// An in-memory container for SwiftUI previews, seeded with sample data.
    @MainActor
    static func previewContainer() -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try! ModelContainer(for: schema, configurations: [config])
        SampleData.insert(into: container.mainContext)
        return container
    }
}
