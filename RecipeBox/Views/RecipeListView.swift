import SwiftUI
import SwiftData

struct RecipeListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var recipes: [Recipe]

    @State private var searchText = ""
    @State private var showingFavoritesOnly = false
    @State private var showingAddSheet = false
    @State private var showingSettings = false
    @AppStorage(SettingsKeys.defaultSort) private var sortOption: SortOption = .updated
    @State private var selection: Recipe?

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
            let matchesSearch = searchText.isEmpty
                || recipe.title.localizedCaseInsensitiveContains(searchText)
                || recipe.summary.localizedCaseInsensitiveContains(searchText)
                || recipe.tags.contains { $0.localizedCaseInsensitiveContains(searchText) }
                || (recipe.ingredients ?? []).contains {
                    $0.name.localizedCaseInsensitiveContains(searchText)
                }
            return matchesFavorite && matchesSearch
        }
        return sorted(filtered)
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
                    ContentUnavailableView.search(text: searchText)
                } else {
                    recipeList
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
            .sheet(isPresented: $showingAddSheet) {
                AddRecipeView(onOpenExisting: { selection = $0 })
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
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
                    Text("\(recipe.sourceType.emoji) \(recipe.sourceType.displayName)")
                    if let minutes = recipe.totalMinutes {
                        Text("⏱️ \(minutes) min")
                    }
                    if let servings = recipe.servings {
                        Text("🍽️ \(servings)")
                    }
                    if let difficulty = recipe.difficulty {
                        Text(difficulty.cuteLabel)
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
