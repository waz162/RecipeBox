import SwiftUI
import SwiftData
import UIKit

struct AddRecipeView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    /// Optional hook so the caller can open an already-saved recipe when the
    /// user picks "Open existing" on a duplicate.
    var onOpenExisting: ((Recipe) -> Void)? = nil
    /// Prefills the URL field (e.g. from the share extension or a deep link).
    var initialURL: String? = nil

    enum Mode: String, CaseIterable, Identifiable {
        case link = "Link"
        case video = "Video"
        case paste = "Paste"
        case scratch = "Scratch"
        var id: String { rawValue }

        var icon: String {
            switch self {
            case .link: return "link"
            case .video: return "play.rectangle"
            case .paste: return "doc.on.clipboard"
            case .scratch: return "square.and.pencil"
            }
        }
    }

    @State private var mode: Mode = .link
    @State private var urlText = ""
    @State private var pasteText = ""
    @State private var isImporting = false
    @State private var errorMessage: String?
    @State private var pendingEdit: PendingEdit?
    @State private var duplicate: Recipe?

    private let importer = RecipeImporter()

    /// Carries a draft (and optional note) into the review/edit screen.
    private struct PendingEdit: Identifiable, Hashable {
        let id = UUID()
        var draft: RecipeDraft
        var note: String?
        var navigationTitle: String

        static func == (lhs: PendingEdit, rhs: PendingEdit) -> Bool { lhs.id == rhs.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Source", selection: $mode) {
                        ForEach(Mode.allCases) { mode in
                            Label(mode.rawValue, systemImage: mode.icon).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .disabled(isImporting)
                }

                inputSection

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                            .font(.footnote)
                    }
                }
            }
            .animation(.snappy, value: mode)
            .navigationTitle("Add a Recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isImporting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    actionButton
                }
            }
            .navigationDestination(item: $pendingEdit) { pending in
                RecipeEditorView(
                    draft: pending.draft,
                    navigationTitle: pending.navigationTitle,
                    saveButtonTitle: "Save",
                    importNote: pending.note,
                    onSave: save,
                    onCancel: { pendingEdit = nil }
                )
            }
            .overlay {
                if isImporting { LoadingOverlay(label: progressLabel) }
            }
            .confirmationDialog(
                "Already in your Recippy",
                isPresented: Binding(get: { duplicate != nil }, set: { if !$0 { duplicate = nil } }),
                titleVisibility: .visible,
                presenting: duplicate
            ) { existing in
                Button("Open existing") {
                    duplicate = nil
                    dismiss()
                    onOpenExisting?(existing)
                }
                Button("Import anyway") {
                    duplicate = nil
                    Task { await runImport() }
                }
                Button("Cancel", role: .cancel) { duplicate = nil }
            } message: { existing in
                Text("You already saved “\(existing.title.isEmpty ? "Untitled Recipe" : existing.title)” from this link.")
            }
        }
        .interactiveDismissDisabled(isImporting)
        .onAppear(perform: applyInitialURL)
    }

    /// Prefill the form from a shared/deep-linked URL, switching to the video
    /// tab when the link is a video platform.
    private func applyInitialURL() {
        guard let initialURL = initialURL?.nilIfBlank, urlText.isEmpty else { return }
        urlText = initialURL
        if let url = SourceDetector.normalizedURL(from: initialURL) {
            switch SourceDetector.detectType(for: url) {
            case .youtube, .tiktok, .instagram: mode = .video
            case .web, .manual: mode = .link
            }
        }
    }

    // MARK: - Input

    @ViewBuilder
    private var inputSection: some View {
        switch mode {
        case .link:
            Section {
                TextField("https://example.com/recipe", text: $urlText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .disabled(isImporting)
                pasteLinkButton
            } header: {
                Text("Recipe web page 🌐")
            } footer: {
                Text("We'll read the page and use on-device AI to structure it. Recipe sites with schema.org data import instantly. ⚡️")
            }
        case .video:
            Section {
                TextField("YouTube, TikTok, or Instagram link", text: $urlText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .disabled(isImporting)
                pasteLinkButton
            } header: {
                Text("Video link 🎬")
            } footer: {
                Text("Captions, description, and caption text are pulled and parsed on-device. If a video has no captions, paste its description instead. 🎵")
            }
        case .paste:
            Section {
                TextEditor(text: $pasteText)
                    .frame(minHeight: 180)
                    .disabled(isImporting)
            } header: {
                Text("Paste recipe text or transcript 📋")
            } footer: {
                Text("Paste anything — a transcript, a description, or a messy recipe — and on-device AI will tidy it up. 🪄")
            }
        case .scratch:
            Section {
                Text("Start with a blank recipe and fill in the details yourself. ✍️")
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// One-tap paste for the common share-a-link-then-open-the-app flow.
    @ViewBuilder
    private var pasteLinkButton: some View {
        if UIPasteboard.general.hasURLs || UIPasteboard.general.hasStrings {
            Button {
                if let url = UIPasteboard.general.url {
                    urlText = url.absoluteString
                } else if let text = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                          text.lowercased().hasPrefix("http") || text.contains(".") {
                    urlText = text
                }
            } label: {
                Label("Paste from Clipboard", systemImage: "doc.on.clipboard")
                    .font(.subheadline)
            }
            .disabled(isImporting)
        }
    }

    private var actionButton: some View {
        Button(mode == .scratch ? "Create ✏️" : "Import ✨") {
            Task { await performAction() }
        }
        .fontWeight(.semibold)
        .disabled(isImporting || !canSubmit)
    }

    private var canSubmit: Bool {
        switch mode {
        case .link, .video: return !urlText.trimmingCharacters(in: .whitespaces).isEmpty
        case .paste: return !pasteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .scratch: return true
        }
    }

    private var progressLabel: String {
        switch mode {
        case .link: return "Reading the page… 📖"
        case .video: return "Fetching captions & parsing… 🎬"
        case .paste: return "Parsing your text… 🪄"
        case .scratch: return "Preparing… ✨"
        }
    }

    // MARK: - Actions

    private func performAction() async {
        errorMessage = nil

        if mode == .scratch {
            pendingEdit = PendingEdit(
                draft: RecipeDraft(sourceType: .manual),
                note: nil,
                navigationTitle: "New Recipe"
            )
            return
        }

        // Warn if this exact link is already saved before doing any work.
        if mode == .link || mode == .video, let existing = existingRecipe(forURL: urlText) {
            duplicate = existing
            return
        }

        await runImport()
    }

    /// Runs the actual extraction/parse and routes to the review editor.
    private func runImport() async {
        errorMessage = nil
        isImporting = true
        defer { isImporting = false }

        do {
            let outcome: RecipeImporter.Outcome
            switch mode {
            case .link, .video:
                outcome = try await importer.importFromURL(urlText)
            case .paste:
                outcome = try await importer.importFromText(pasteText)
            case .scratch:
                return
            }
            pendingEdit = PendingEdit(
                draft: outcome.draft,
                note: outcome.note,
                navigationTitle: "Review Recipe"
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func save(_ draft: RecipeDraft) {
        let recipe = Recipe(
            title: draft.title,
            summary: draft.summary,
            imageURLString: draft.imageURLString,
            sourceURLString: draft.sourceURLString,
            sourceType: draft.sourceType
        )
        modelContext.insert(recipe)
        draft.apply(to: recipe, in: modelContext)

        // Pull image bytes in the background so saving is instant.
        if AppSettings.autoFetchImages {
            if recipe.imageData == nil, let urlString = recipe.imageURLString {
                Task {
                    if let data = await ImageFetchService.fetchPreparedImage(from: urlString) {
                        recipe.imageData = data
                    }
                }
            }
            // Per-step photos (e.g. schema.org HowToStep images).
            let stepURLs = draft.steps.map(\.imageURLString)
            for (index, step) in recipe.sortedSteps.enumerated() where index < stepURLs.count {
                guard step.imageData == nil, let urlString = stepURLs[index] else { continue }
                Task {
                    if let data = await ImageFetchService.fetchPreparedImage(from: urlString) {
                        step.imageData = data
                    }
                }
            }
        }
        dismiss()
    }

    // MARK: - Duplicate detection

    private func existingRecipe(forURL raw: String) -> Recipe? {
        guard let url = SourceDetector.normalizedURL(from: raw),
              let target = SourceDetector.canonicalString(from: raw) else { return nil }
        // Prefilter in the store: every canonical match must at least contain
        // the (www-less) host, so we never load the whole library.
        var host = (url.host ?? "").lowercased()
        if host.hasPrefix("www.") { host.removeFirst(4) }
        guard !host.isEmpty else { return nil }
        let predicate = #Predicate<Recipe> { recipe in
            recipe.sourceURLString?.localizedStandardContains(host) == true
        }
        let candidates = (try? modelContext.fetch(FetchDescriptor(predicate: predicate))) ?? []
        return candidates.first { SourceDetector.canonicalString(from: $0.sourceURLString) == target }
    }
}

#Preview {
    AddRecipeView()
        .modelContainer(PersistenceController.previewContainer())
}
