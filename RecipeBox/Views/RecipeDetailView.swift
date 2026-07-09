import SwiftUI
import SwiftData
import UIKit

struct RecipeDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var recipe: Recipe

    @State private var checkedIngredients: Set<PersistentIdentifier> = []
    @State private var isEditing = false
    @State private var isCooking = false
    @State private var scale: Double = 1.0
    @State private var galleryIndex = 0

    @State private var aiBusy = false
    @State private var aiBusyLabel = ""
    @State private var aiError: String?
    @State private var aiRetryAction: (() -> Void)?
    @State private var transformDraft: RecipeDraft?

    private let ai = RecipeAI()
    private static let scaleOptions: [Double] = [0.5, 1, 1.5, 2, 3, 4]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                heroImage
                header
                metadataChips
                metaRow
                if !recipe.summary.isEmpty {
                    Text(recipe.summary)
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
                cookButton
                ingredientsSection
                stepsSection
                notesSection
                sourceSection
            }
            .padding()
        }
        .navigationTitle(recipe.title.isEmpty ? "Recipe" : recipe.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    withAnimation(.bouncy) {
                        recipe.isFavorite.toggle()
                        recipe.updatedAt = Date()
                    }
                } label: {
                    Image(systemName: recipe.isFavorite ? "heart.fill" : "heart")
                        .foregroundStyle(.pink)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                aiMenu
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { isEditing = true }
            }
        }
        .sheet(isPresented: $isEditing) {
            NavigationStack {
                RecipeEditorView(
                    draft: RecipeDraft(recipe: recipe),
                    navigationTitle: "Edit Recipe",
                    saveButtonTitle: "Done",
                    onSave: { updated in
                        updated.apply(to: recipe, in: modelContext)
                        isEditing = false
                    },
                    onCancel: { isEditing = false }
                )
            }
        }
        .fullScreenCover(isPresented: $isCooking) {
            CookModeView(recipe: recipe, scale: scale)
        }
        .sheet(item: $transformDraft) { draft in
            NavigationStack {
                RecipeEditorView(
                    draft: draft,
                    navigationTitle: "New Variation",
                    saveButtonTitle: "Save as New",
                    importNote: "AI-generated variation — review and tweak before saving. Your original recipe is unchanged.",
                    onSave: { saveAsNewRecipe($0) },
                    onCancel: { transformDraft = nil }
                )
            }
        }
        .overlay { if aiBusy { aiBusyOverlay } }
        .alert("Hmm… 🤖", isPresented: Binding(get: { aiError != nil }, set: { if !$0 { aiError = nil } })) {
            if let retry = aiRetryAction {
                Button("Try Again 🔁") { aiError = nil; retry() }
            }
            Button("OK", role: .cancel) { aiError = nil }
        } message: {
            Text(aiError ?? "")
        }
    }

    // MARK: - Hero gallery

    @ViewBuilder
    private var heroImage: some View {
        let images = recipe.allImageData
        if images.count > 1 {
            TabView(selection: $galleryIndex) {
                ForEach(Array(images.enumerated()), id: \.offset) { offset, data in
                    Group {
                        if let uiImage = UIImage(data: data) {
                            Image(uiImage: uiImage).resizable().scaledToFill()
                        } else {
                            Color.secondary.opacity(0.15)
                        }
                    }
                    .clipped()
                    .tag(offset)
                }
            }
            .tabViewStyle(.page)
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            .frame(maxWidth: .infinity)
            .frame(height: 240)
            .clipShape(RoundedRectangle(cornerRadius: 16))
        } else {
            RecipeImageView(imageData: recipe.imageData, imageURL: recipe.imageURL)
                .frame(maxWidth: .infinity)
                .frame(height: 240)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(recipe.title.isEmpty ? "Untitled Recipe" : recipe.title)
                .font(.largeTitle.bold())
            Text("\(recipe.sourceType.emoji) From \(recipe.sourceType.displayName)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var metadataChips: some View {
        let hasChips = recipe.difficulty != nil || recipe.cuisine?.isEmpty == false || !recipe.tags.isEmpty
        if hasChips {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if let difficulty = recipe.difficulty {
                        chip(text: "\(difficulty.emoji) \(difficulty.displayName)", systemImage: nil)
                    }
                    if let cuisine = recipe.cuisine, !cuisine.isEmpty {
                        chip(text: cuisine, systemImage: "globe")
                    }
                    ForEach(recipe.tags, id: \.self) { tag in
                        chip(text: "#\(tag)", systemImage: nil)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func chip(text: String, systemImage: String?) -> some View {
        Group {
            if let systemImage {
                Label(text, systemImage: systemImage)
            } else {
                Text(text)
            }
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.accentColor.opacity(0.12))
        .clipShape(Capsule())
    }

    private var cookButton: some View {
        Button {
            isCooking = true
        } label: {
            Label("Let's Cook! 🍳", systemImage: "frying.pan")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: 14))
        .controlSize(.large)
        .disabled(recipe.sortedSteps.isEmpty)
    }

    @ViewBuilder
    private var aiMenu: some View {
        if RecipeAI.isAvailable {
            Menu {
                Section("✨ Transform into a new recipe") {
                    ForEach(RecipeAI.Transform.allCases) { transform in
                        Button {
                            runTransform(transform.instruction, label: transform.cuteLabel)
                        } label: {
                            Label(transform.cuteLabel, systemImage: transform.systemImage)
                        }
                    }
                }
                Section {
                    Button {
                        regenerateMetadata()
                    } label: {
                        Label("Auto-tag this recipe 🏷️", systemImage: "tag")
                    }
                }
            } label: {
                Image(systemName: "wand.and.stars")
            }
            .disabled(aiBusy)
        } else {
            // Keep the wand visible so AI features are discoverable — tapping
            // explains why they're off instead of silently hiding them.
            Button {
                aiRetryAction = nil
                aiError = "On-device AI isn't available right now: \(RecipeAI.unavailableReason)."
            } label: {
                Image(systemName: "wand.and.stars")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var aiBusyOverlay: some View {
        ZStack {
            Color.black.opacity(0.25).ignoresSafeArea()
            VStack(spacing: 14) {
                ProgressView().controlSize(.large)
                Text(aiBusyLabel)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
            }
            .padding(28)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 18))
        }
    }

    @ViewBuilder
    private var notesSection: some View {
        if !recipe.notes.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("My Notes 📝")
                    .font(.title2.bold())
                Text(recipe.notes)
                    .font(.body)
            }
        }
    }

    private var metaRow: some View {
        HStack(spacing: 12) {
            if let servings = recipe.servings {
                metaPill(
                    value: QuantityMath.formatServings(Double(servings) * scale),
                    label: "servings",
                    icon: "person.2"
                )
            }
            if let prep = recipe.prepMinutes {
                metaPill(value: "\(prep)m", label: "prep", icon: "timer")
            }
            if let cook = recipe.cookMinutes {
                metaPill(value: "\(cook)m", label: "cook", icon: "flame")
            }
        }
    }

    private func metaPill(value: String, label: String, icon: String) -> some View {
        VStack(spacing: 2) {
            Image(systemName: icon)
                .foregroundStyle(Color.accentColor)
            Text(value).font(.headline)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color.accentColor.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var ingredientsSection: some View {
        let ingredients = recipe.sortedIngredients
        if !ingredients.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Ingredients 🧺")
                        .font(.title2.bold())
                    Spacer()
                    scaleMenu
                }
                if scale != 1 {
                    Text("⚖️ Scaled to \(scaleLabel(scale)) the original recipe.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ForEach(ingredients) { ingredient in
                    let isChecked = checkedIngredients.contains(ingredient.persistentModelID)
                    Button {
                        toggleCheck(ingredient)
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(isChecked ? Color.accentColor : .secondary)
                                .contentTransition(.symbolEffect(.replace))
                            Text(ingredient.displayText(scaledBy: scale))
                                .strikethrough(isChecked)
                                .foregroundStyle(isChecked ? .secondary : .primary)
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var scaleMenu: some View {
        Menu {
            Picker("Scale", selection: $scale) {
                ForEach(Self.scaleOptions, id: \.self) { option in
                    Text(scaleLabel(option)).tag(option)
                }
            }
        } label: {
            Label(scaleLabel(scale), systemImage: "slider.horizontal.3")
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.accentColor.opacity(0.12))
                .clipShape(Capsule())
        }
    }

    private func scaleLabel(_ value: Double) -> String {
        switch value {
        case 0.5: return "½×"
        case 1: return "1×"
        case 1.5: return "1½×"
        default:
            if value == value.rounded() { return "\(Int(value))×" }
            return "\(QuantityMath.format(value))×"
        }
    }

    @ViewBuilder
    private var stepsSection: some View {
        let steps = recipe.sortedSteps
        if !steps.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Text("Steps 👩‍🍳")
                    .font(.title2.bold())
                ForEach(Array(steps.enumerated()), id: \.element.persistentModelID) { index, step in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(index + 1)")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(Color.accentColor)
                            .clipShape(Circle())
                        VStack(alignment: .leading, spacing: 8) {
                            Text(step.text)
                            if let data = step.imageData, let uiImage = UIImage(data: data) {
                                Image(uiImage: uiImage)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 180)
                                    .clipped()
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            if let minutes = step.durationMinutes, minutes > 0 {
                                StepTimerView(minutes: minutes)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var sourceSection: some View {
        if let url = recipe.sourceURL {
            Link(destination: url) {
                Label("View original source 🔗", systemImage: "arrow.up.right.square")
                    .font(.subheadline)
            }
            .padding(.top, 4)
        }
    }

    private func toggleCheck(_ ingredient: Ingredient) {
        let id = ingredient.persistentModelID
        withAnimation(.snappy) {
            if checkedIngredients.contains(id) {
                checkedIngredients.remove(id)
            } else {
                checkedIngredients.insert(id)
            }
        }
    }

    // MARK: - AI actions

    private func runTransform(_ instruction: String, label: String) {
        aiBusy = true
        aiBusyLabel = "\(label)…"
        Task {
            do {
                let draft = try await ai.transform(recipe: recipe, instruction: instruction)
                await MainActor.run {
                    aiBusy = false
                    transformDraft = draft
                }
            } catch {
                await MainActor.run {
                    aiBusy = false
                    aiRetryAction = { runTransform(instruction, label: label) }
                    aiError = error.localizedDescription
                }
            }
        }
    }

    private func regenerateMetadata() {
        aiBusy = true
        aiBusyLabel = "Tagging… 🏷️"
        Task {
            do {
                let metadata = try await ai.generateMetadata(for: recipe)
                await MainActor.run {
                    recipe.tags = metadata.cleanedTags
                    recipe.cuisine = metadata.cleanedCuisine
                    recipe.difficulty = metadata.parsedDifficulty
                    recipe.updatedAt = Date()
                    aiBusy = false
                }
            } catch {
                await MainActor.run {
                    aiBusy = false
                    aiRetryAction = { regenerateMetadata() }
                    aiError = error.localizedDescription
                }
            }
        }
    }

    private func saveAsNewRecipe(_ draft: RecipeDraft) {
        let new = Recipe(
            title: draft.title,
            summary: draft.summary,
            sourceType: draft.sourceType
        )
        modelContext.insert(new)
        draft.apply(to: new, in: modelContext)
        transformDraft = nil
    }
}

#Preview {
    let container = PersistenceController.previewContainer()
    let recipe = try! container.mainContext.fetch(FetchDescriptor<Recipe>()).first!
    return NavigationStack {
        RecipeDetailView(recipe: recipe)
    }
    .modelContainer(container)
}
