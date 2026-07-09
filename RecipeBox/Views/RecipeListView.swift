import SwiftUI
import SwiftData

struct RecipeListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query private var recipes: [Recipe]
    @Query private var shoppingItems: [ShoppingItem]

    @State private var searchText = ""
    @State private var showingFavoritesOnly = false
    @State private var showingAddSheet = false
    @State private var showingSettings = false
    @State private var showingShoppingList = false
    @State private var selectedTags: Set<String> = []
    @State private var selectedCuisine: String?
    @AppStorage(SettingsKeys.defaultSort) private var sortOption: SortOption = .updated
    @State private var selection: Recipe?
    /// URL waiting to be imported, from the share extension or a deep link.
    @State private var pendingImportURL: String?

    enum SortOption: String, CaseIterable, Identifiable {
        case updated = "Recently Updated"
        case added = "Recently Added"
        case title = "Title A–Z"
        case time = "Total Time"
        case favorites = "Favorites First"

        var id: String { rawValue }
        var systemImage: String {
            switch self {
            case .updated: return "clock.arrow.circlepath"
            case .added: return "calendar.badge.plus"
            case .title: return "textformat.abc"
            case .time: return "timer"
            case .favorites: return "heart"
            }
        }
    }

    private var displayedRecipes: [Recipe] {
        let filtered = recipes.filter { recipe in
            let matchesFavorite = !showingFavoritesOnly || recipe.isFavorite
            let matchesTags = selectedTags.isEmpty
                || selectedTags.allSatisfy { selected in
                    recipe.tags.contains { $0.caseInsensitiveCompare(selected) == .orderedSame }
                }
            let matchesCuisine = selectedCuisine == nil
                || recipe.cuisine?.caseInsensitiveCompare(selectedCuisine!) == .orderedSame
            let matchesSearch = searchText.isEmpty
                || recipe.title.localizedCaseInsensitiveContains(searchText)
                || recipe.summary.localizedCaseInsensitiveContains(searchText)
                || recipe.tags.contains { $0.localizedCaseInsensitiveContains(searchText) }
                || (recipe.ingredients ?? []).contains {
                    $0.name.localizedCaseInsensitiveContains(searchText)
                }
            return matchesFavorite && matchesTags && matchesCuisine && matchesSearch
        }
        return sorted(filtered)
    }

    /// Every distinct tag across the library, alphabetized.
    private var allTags: [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for tag in recipes.flatMap(\.tags) {
            let key = tag.lowercased()
            if seen.insert(key).inserted { result.append(tag) }
        }
        return result.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    /// Every distinct cuisine across the library, alphabetized.
    private var allCuisines: [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for cuisine in recipes.compactMap(\.cuisine) where !cuisine.isEmpty {
            let key = cuisine.lowercased()
            if seen.insert(key).inserted { result.append(cuisine) }
        }
        return result.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private var hasActiveFilters: Bool {
        !selectedTags.isEmpty || selectedCuisine != nil
    }

    private func sorted(_ recipes: [Recipe]) -> [Recipe] {
        switch sortOption {
        case .updated:
            return recipes.sorted { $0.updatedAt > $1.updatedAt }
        case .added:
            return recipes.sorted { $0.createdAt > $1.createdAt }
        case .title:
            return recipes.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .time:
            return recipes.sorted { ($0.totalMinutes ?? .max) < ($1.totalMinutes ?? .max) }
        case .favorites:
            return recipes.sorted {
                if $0.isFavorite != $1.isFavorite { return $0.isFavorite }
                return $0.updatedAt > $1.updatedAt
            }
        }
    }

    var body: some View {
        NavigationSplitView {
            Group {
                if recipes.isEmpty {
                    emptyState
                } else if displayedRecipes.isEmpty {
                    if searchText.isEmpty {
                        ContentUnavailableView(
                            "No Matching Recipes 🧐",
                            systemImage: "line.3.horizontal.decrease.circle",
                            description: Text("Nothing matches the selected filters. Try removing some.")
                        )
                    } else {
                        ContentUnavailableView.search(text: searchText)
                    }
                } else {
                    recipeList
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if !recipes.isEmpty && (!allTags.isEmpty || !allCuisines.isEmpty) {
                    filterChips
                }
            }
            .navigationTitle("Recippy 🍳")
            .searchable(text: $searchText, prompt: "Search recipes, tags & ingredients 🔍")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingSettings = true
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        withAnimation { showingFavoritesOnly.toggle() }
                    } label: {
                        Image(systemName: showingFavoritesOnly ? "heart.fill" : "heart")
                    }
                    .tint(.pink)
                    .accessibilityLabel(showingFavoritesOnly ? "Show all recipes" : "Show favorites only")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    shoppingListButton
                }
                ToolbarItem(placement: .topBarTrailing) {
                    sortMenu
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAddSheet = true
                    } label: {
                        Label("Add Recipe", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingAddSheet, onDismiss: { pendingImportURL = nil }) {
                AddRecipeView(onOpenExisting: { selection = $0 }, initialURL: pendingImportURL)
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
            .sheet(isPresented: $showingShoppingList) {
                ShoppingListView()
            }
        } detail: {
            NavigationStack {
                if let selection {
                    RecipeDetailView(recipe: selection)
                } else {
                    ContentUnavailableView(
                        "Pick Something Yummy 😋",
                        systemImage: "fork.knife",
                        description: Text("Choose a recipe from the list to see its details.")
                    )
                }
            }
        }
        .onOpenURL { url in
            if let shared = Self.importURL(fromDeepLink: url) {
                presentImport(of: shared)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, let shared = SharedImportInbox.take() {
                presentImport(of: shared)
            }
        }
        .task {
            if let shared = SharedImportInbox.take() {
                presentImport(of: shared)
            }
        }
    }

    // MARK: - Shared/deep-linked imports

    private func presentImport(of url: String) {
        pendingImportURL = url
        showingSettings = false
        showingShoppingList = false
        showingAddSheet = true
    }

    /// Extracts the target URL from a `recippy://import?url=…` deep link.
    static func importURL(fromDeepLink url: URL) -> String? {
        guard url.scheme?.lowercased() == "recippy",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        return components.queryItems?
            .first { $0.name == "url" }?
            .value?.nilIfBlank
    }

    private var shoppingListButton: some View {
        let uncheckedCount = shoppingItems.filter { !$0.isChecked }.count
        return Button {
            showingShoppingList = true
        } label: {
            Image(systemName: "cart")
                .overlay(alignment: .topTrailing) {
                    if uncheckedCount > 0 {
                        Text("\(min(uncheckedCount, 99))")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(3)
                            .background(Color.red, in: Circle())
                            .offset(x: 9, y: -8)
                    }
                }
        }
        .accessibilityLabel("Shopping list, \(uncheckedCount) items to buy")
    }

    /// Horizontally scrolling cuisine + tag filters shown under the search bar.
    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if hasActiveFilters {
                    Button {
                        withAnimation(.snappy) {
                            selectedTags.removeAll()
                            selectedCuisine = nil
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear filters")
                }
                ForEach(allCuisines, id: \.self) { cuisine in
                    let isSelected = selectedCuisine?.caseInsensitiveCompare(cuisine) == .orderedSame
                    filterChip(text: "🌍 \(cuisine)", isSelected: isSelected) {
                        selectedCuisine = isSelected ? nil : cuisine
                    }
                }
                ForEach(allTags, id: \.self) { tag in
                    let isSelected = selectedTags.contains { $0.caseInsensitiveCompare(tag) == .orderedSame }
                    filterChip(text: "#\(tag)", isSelected: isSelected) {
                        if isSelected {
                            selectedTags = selectedTags.filter { $0.caseInsensitiveCompare(tag) != .orderedSame }
                        } else {
                            selectedTags.insert(tag)
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .background(.bar)
    }

    private func filterChip(text: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy) { action() }
        } label: {
            Text(text)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(isSelected ? Color.accentColor : Color.accentColor.opacity(0.12))
                .foregroundStyle(isSelected ? .white : .primary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort", selection: $sortOption) {
                ForEach(SortOption.allCases) { option in
                    Label(option.rawValue, systemImage: option.systemImage).tag(option)
                }
            }
        } label: {
            Label("Sort", systemImage: "arrow.up.arrow.down")
        }
    }

    private var recipeList: some View {
        List(selection: $selection) {
            ForEach(displayedRecipes) { recipe in
                RecipeRow(recipe: recipe)
                    .tag(recipe)
                    .swipeActions(edge: .leading) {
                        Button {
                            toggleFavorite(recipe)
                        } label: {
                            Label("Favorite", systemImage: recipe.isFavorite ? "heart.slash" : "heart")
                        }
                        .tint(.pink)
                    }
            }
            .onDelete(perform: deleteRecipes)
        }
        .listStyle(.plain)
        .animation(.snappy, value: sortOption)
        .animation(.snappy, value: showingFavoritesOnly)
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No Recipes Yet 🍽️", systemImage: "fork.knife")
        } description: {
            Text("Import yummy recipes from the web 🌐, YouTube 📺, or TikTok 🎵 — or whip one up from scratch ✍️.")
        } actions: {
            Button {
                showingAddSheet = true
            } label: {
                Label("Add Your First Recipe 🎉", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private func toggleFavorite(_ recipe: Recipe) {
        withAnimation {
            recipe.isFavorite.toggle()
            recipe.updatedAt = Date()
        }
    }

    private func deleteRecipes(at offsets: IndexSet) {
        withAnimation {
            let toDelete = offsets.map { displayedRecipes[$0] }
            for recipe in toDelete {
                if selection == recipe { selection = nil }
                modelContext.delete(recipe)
            }
        }
    }
}

private struct RecipeRow: View {
    let recipe: Recipe

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            thumbnail
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(recipe.title.isEmpty ? "Untitled Recipe" : recipe.title)
                        .font(.headline)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                    if recipe.isFavorite {
                        Image(systemName: "heart.fill")
                            .foregroundStyle(.pink)
                            .font(.caption)
                    }
                }
                if !recipe.summary.isEmpty {
                    Text(recipe.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                HStack(spacing: 14) {
                    Label { Text(recipe.sourceType.displayName) } icon: { Text(recipe.sourceType.emoji) }
                    if let minutes = recipe.totalMinutes {
                        Label { Text("\(minutes) min") } icon: { Text("⏱️") }
                    }
                    if let servings = recipe.servings {
                        Label { Text("\(servings)") } icon: { Text("🍽️") }
                    }
                    if let difficulty = recipe.difficulty {
                        Label { Text(difficulty.displayName) } icon: { Text(difficulty.emoji) }
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .labelStyle(.compactLabel)
                .padding(.top, 2)

                if !recipe.tags.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(recipe.tags.prefix(3), id: \.self) { tag in
                            Text("#\(tag)")
                                .font(.caption2.weight(.medium))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color.accentColor.opacity(0.12))
                                .clipShape(Capsule())
                        }
                    }
                    .padding(.top, 2)
                }
            }
        }
        .padding(.vertical, 8)
    }

    private var thumbnail: some View {
        RecipeImageView(imageData: recipe.imageData, imageURL: recipe.imageURL)
            .frame(width: 68, height: 68)
            .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

/// A tighter icon+text label used for the metadata row.
private struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            configuration.title
        }
    }
}

private extension LabelStyle where Self == CompactLabelStyle {
    static var compactLabel: CompactLabelStyle { CompactLabelStyle() }
}

#Preview {
    RecipeListView()
        .modelContainer(PersistenceController.previewContainer())
}
