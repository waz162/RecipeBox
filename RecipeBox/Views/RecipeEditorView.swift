import SwiftUI
import PhotosUI
import UIKit

/// A full editor for a `RecipeDraft`. Reused for manual creation, editing an
/// existing recipe, and reviewing an AI-parsed import before saving.
struct RecipeEditorView: View {
    @State private var draft: RecipeDraft
    @State private var servingsText: String
    @State private var prepText: String
    @State private var cookText: String
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var isLoadingPhoto = false
    @State private var newTag = ""
    @FocusState private var focusedField: Field?

    let navigationTitle: String
    let saveButtonTitle: String
    let importNote: String?
    let onSave: (RecipeDraft) -> Void
    let onCancel: () -> Void

    fileprivate enum Field: Hashable {
        case title, summary, ingredient(UUID), step(UUID)
    }

    init(
        draft: RecipeDraft,
        navigationTitle: String = "New Recipe",
        saveButtonTitle: String = "Save",
        importNote: String? = nil,
        onSave: @escaping (RecipeDraft) -> Void,
        onCancel: @escaping () -> Void
    ) {
        _draft = State(initialValue: draft)
        _servingsText = State(initialValue: draft.servings.map(String.init) ?? "")
        _prepText = State(initialValue: draft.prepMinutes.map(String.init) ?? "")
        _cookText = State(initialValue: draft.cookMinutes.map(String.init) ?? "")
        self.navigationTitle = navigationTitle
        self.saveButtonTitle = saveButtonTitle
        self.importNote = importNote
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        Form {
            if let importNote {
                Section {
                    Label(importNote, systemImage: "wand.and.stars")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            photoSection
            detailsSection
            organizeSection
            ingredientsSection
            stepsSection
            notesSection
        }
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            loadPickedPhotos(items)
        }
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel, action: onCancel)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(saveButtonTitle) { commit() }
                    .fontWeight(.semibold)
                    .disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focusedField = nil }
            }
        }
    }

    // MARK: - Photos

    /// Cover image first, then gallery photos, as a single ordered list.
    private var combinedPhotos: [Data] {
        (draft.imageData.map { [$0] } ?? []) + draft.galleryImageData
    }

    private func setCombinedPhotos(_ photos: [Data]) {
        draft.imageData = photos.first
        draft.galleryImageData = Array(photos.dropFirst())
    }

    private var photoSection: some View {
        Section {
            if !combinedPhotos.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(combinedPhotos.enumerated()), id: \.offset) { index, data in
                            photoThumbnail(data: data, index: index)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            }

            PhotosPicker(
                selection: $photoItems,
                maxSelectionCount: 0,
                matching: .images,
                photoLibrary: .shared()
            ) {
                HStack {
                    Label(combinedPhotos.isEmpty ? "Add Photos" : "Add More Photos", systemImage: "photo.on.rectangle.angled")
                    if isLoadingPhoto {
                        Spacer()
                        ProgressView()
                    }
                }
            }
        } header: {
            Text("Photos 📸")
        } footer: {
            if !combinedPhotos.isEmpty {
                Text("The first photo is the cover ⭐️. Tap a photo to make it the cover or remove it.")
            }
        }
    }

    private func photoThumbnail(data: Data, index: Int) -> some View {
        Group {
            if let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.secondary.opacity(0.2)
            }
        }
        .frame(width: 92, height: 92)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(alignment: .topLeading) {
            if index == 0 {
                Text("Cover")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.thinMaterial, in: Capsule())
                    .padding(4)
            }
        }
        .overlay(alignment: .topTrailing) {
            Button {
                var photos = combinedPhotos
                photos.remove(at: index)
                setCombinedPhotos(photos)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .black.opacity(0.5))
                    .font(.title3)
            }
            .padding(4)
        }
        .contextMenu {
            if index != 0 {
                Button {
                    var photos = combinedPhotos
                    let moved = photos.remove(at: index)
                    photos.insert(moved, at: 0)
                    setCombinedPhotos(photos)
                } label: {
                    Label("Set as Cover", systemImage: "star")
                }
            }
            Button(role: .destructive) {
                var photos = combinedPhotos
                photos.remove(at: index)
                setCombinedPhotos(photos)
            } label: {
                Label("Remove", systemImage: "trash")
            }
        }
        .onTapGesture {
            guard index != 0 else { return }
            var photos = combinedPhotos
            let moved = photos.remove(at: index)
            photos.insert(moved, at: 0)
            setCombinedPhotos(photos)
        }
    }

    private func loadPickedPhotos(_ items: [PhotosPickerItem]) {
        isLoadingPhoto = true
        Task {
            var prepared: [Data] = []
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let ready = RecipeImageProcessing.prepared(from: data) {
                    prepared.append(ready)
                }
            }
            await MainActor.run {
                setCombinedPhotos(combinedPhotos + prepared)
                photoItems = []
                isLoadingPhoto = false
            }
        }
    }

    // MARK: - Details

    private var detailsSection: some View {
        Section("Details 📋") {
            TextField("Title", text: $draft.title, axis: .vertical)
                .font(.headline)
                .focused($focusedField, equals: .title)
            TextField("Short description", text: $draft.summary, axis: .vertical)
                .focused($focusedField, equals: .summary)
                .lineLimit(1...4)

            HStack {
                Label("Servings", systemImage: "person.2")
                Spacer()
                TextField("—", text: $servingsText)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 70)
            }
            HStack {
                Label("Prep (min)", systemImage: "timer")
                Spacer()
                TextField("—", text: $prepText)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 70)
            }
            HStack {
                Label("Cook (min)", systemImage: "flame")
                Spacer()
                TextField("—", text: $cookText)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 70)
            }

            if let source = draft.sourceURLString, !source.isEmpty {
                Label(source, systemImage: draft.sourceType.systemImage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    // MARK: - Organize (tags / cuisine / difficulty)

    private var organizeSection: some View {
        Section("Organize 🏷️") {
            if !draft.tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(draft.tags.enumerated()), id: \.offset) { index, tag in
                            HStack(spacing: 4) {
                                Text(tag)
                                Button {
                                    draft.tags.remove(at: index)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                }
                            }
                            .font(.caption)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.accentColor.opacity(0.15))
                            .clipShape(Capsule())
                        }
                    }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            }
            TextField("Add tag", text: $newTag)
                .submitLabel(.done)
                .onSubmit(addTag)
            HStack {
                Label("Cuisine", systemImage: "globe")
                Spacer()
                TextField("e.g. Italian", text: Binding($draft.cuisine, default: ""))
                    .multilineTextAlignment(.trailing)
            }
            Picker(selection: $draft.difficulty) {
                Text("Not set").tag(Difficulty?.none)
                ForEach(Difficulty.allCases, id: \.self) { difficulty in
                    Text(difficulty.displayName).tag(Optional(difficulty))
                }
            } label: {
                Label("Difficulty", systemImage: "gauge.with.dots.needle.50percent")
            }
        }
    }

    private func addTag() {
        let cleaned = newTag.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleaned.isEmpty, !draft.tags.contains(cleaned) else {
            newTag = ""
            return
        }
        draft.tags.append(cleaned)
        newTag = ""
    }

    // MARK: - Notes

    private var notesSection: some View {
        Section("My Notes 📝") {
            TextField("Personal notes, tweaks, reminders…", text: $draft.notes, axis: .vertical)
                .lineLimit(2...8)
        }
    }

    // MARK: - Ingredients

    private var ingredientsSection: some View {
        Section {
            ForEach($draft.ingredients) { $ingredient in
                IngredientEditorRow(ingredient: $ingredient, focus: $focusedField)
            }
            .onDelete { draft.ingredients.remove(atOffsets: $0) }
            .onMove { draft.ingredients.move(fromOffsets: $0, toOffset: $1) }

            Button {
                let new = IngredientDraft()
                draft.ingredients.append(new)
                focusedField = .ingredient(new.id)
            } label: {
                Label("Add Ingredient", systemImage: "plus.circle.fill")
            }
        } header: {
            HStack {
                Text("Ingredients 🧺")
                Spacer()
                if !draft.ingredients.isEmpty {
                    EditButton().textCase(nil).font(.caption)
                }
            }
        }
    }

    // MARK: - Steps

    private var stepsSection: some View {
        Section {
            ForEach(Array($draft.steps.enumerated()), id: \.element.id) { index, $step in
                StepEditorRow(step: $step, number: index + 1, focus: $focusedField)
            }
            .onDelete { draft.steps.remove(atOffsets: $0) }
            .onMove { draft.steps.move(fromOffsets: $0, toOffset: $1) }

            Button {
                let new = StepDraft()
                draft.steps.append(new)
                focusedField = .step(new.id)
            } label: {
                Label("Add Step", systemImage: "plus.circle.fill")
            }
        } header: {
            HStack {
                Text("Steps 👩‍🍳")
                Spacer()
                if !draft.steps.isEmpty {
                    EditButton().textCase(nil).font(.caption)
                }
            }
        }
    }

    // MARK: - Commit

    private func commit() {
        var result = draft
        result.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        result.summary = draft.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        result.servings = Int(servingsText.trimmingCharacters(in: .whitespaces))
        result.prepMinutes = Int(prepText.trimmingCharacters(in: .whitespaces))
        result.cookMinutes = Int(cookText.trimmingCharacters(in: .whitespaces))
        // Drop empty ingredient/step rows.
        result.ingredients = draft.ingredients.filter {
            !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        result.steps = draft.steps.filter {
            !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        onSave(result)
    }
}

private struct StepEditorRow: View {
    @Binding var step: StepDraft
    let number: Int
    var focus: FocusState<RecipeEditorView.Field?>.Binding
    @State private var photoItem: PhotosPickerItem?
    @State private var isLoading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Text("\(number)")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 22, alignment: .trailing)
                    .padding(.top, 8)
                TextField("Step instructions", text: $step.text, axis: .vertical)
                    .lineLimit(1...10)
                    .focused(focus, equals: .step(step.id))
            }
            HStack(spacing: 12) {
                if let data = step.imageData, let uiImage = UIImage(data: data) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(alignment: .topTrailing) {
                            Button {
                                step.imageData = nil
                                photoItem = nil
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, .black.opacity(0.5))
                            }
                            .padding(2)
                        }
                }
                PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
                    Label(step.imageData == nil ? "Add step photo" : "Replace photo", systemImage: "camera")
                        .font(.caption)
                }
                if isLoading { ProgressView() }
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    Image(systemName: "timer")
                        .foregroundStyle(.secondary)
                    TextField("min", text: durationBinding)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 44)
                }
                .font(.caption)
            }
            .padding(.leading, 32)
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            isLoading = true
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                await MainActor.run {
                    if let data, let prepared = RecipeImageProcessing.prepared(from: data) {
                        step.imageData = prepared
                    }
                    isLoading = false
                }
            }
        }
    }

    /// Bridges the optional minutes to a numeric text field; non-positive or
    /// non-numeric input clears the timer.
    private var durationBinding: Binding<String> {
        Binding(
            get: { step.durationMinutes.map(String.init) ?? "" },
            set: { text in
                if let minutes = Int(text.trimmingCharacters(in: .whitespaces)), minutes > 0 {
                    step.durationMinutes = minutes
                } else {
                    step.durationMinutes = nil
                }
            }
        )
    }
}

private struct IngredientEditorRow: View {
    @Binding var ingredient: IngredientDraft
    var focus: FocusState<RecipeEditorView.Field?>.Binding

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                TextField("Qty", text: Binding($ingredient.quantity, default: ""))
                    .frame(width: 50)
                TextField("Unit", text: Binding($ingredient.unit, default: ""))
                    .frame(width: 60)
                TextField("Ingredient", text: $ingredient.name)
                    .focused(focus, equals: .ingredient(ingredient.id))
            }
            TextField("Note (optional)", text: Binding($ingredient.note, default: ""))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

extension Binding where Value == String {
    /// Bridge an optional string binding to a non-optional one for TextField.
    init(_ source: Binding<String?>, default defaultValue: String) {
        self.init(
            get: { source.wrappedValue ?? defaultValue },
            set: { source.wrappedValue = $0.isEmpty ? nil : $0 }
        )
    }
}

#Preview {
    NavigationStack {
        RecipeEditorView(
            draft: RecipeDraft(title: "Test Recipe", summary: "A sample"),
            onSave: { _ in },
            onCancel: {}
        )
    }
}
