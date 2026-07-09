import SwiftUI
import SwiftData

@main
struct RecipeBoxApp: App {
    let container: ModelContainer
    @AppStorage(SettingsKeys.theme) private var theme: AppTheme = .system

    init() {
        container = PersistenceController.makeContainer()
    }

    var body: some Scene {
        WindowGroup {
            RecipeListView()
                .fontDesign(.rounded)
                .preferredColorScheme(theme.colorScheme)
            #if DEBUG
                .task { Self.seedSampleDataIfRequested(container.mainContext) }
            #endif
        }
        .modelContainer(container)
    }

    #if DEBUG
    /// Seeds preview recipes into the running app when launched with the
    /// `SEED_SAMPLE_DATA=1` environment variable. DEBUG-only and a no-op
    /// otherwise, so it never affects shipping builds.
    @MainActor
    static func seedSampleDataIfRequested(_ context: ModelContext) {
        guard ProcessInfo.processInfo.environment["SEED_SAMPLE_DATA"] == "1" else { return }
        let existing = (try? context.fetchCount(FetchDescriptor<Recipe>())) ?? 0
        guard existing == 0 else { return }
        SampleData.insert(into: context)
    }
    #endif
}
