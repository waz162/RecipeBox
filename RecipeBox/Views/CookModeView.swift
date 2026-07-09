import SwiftUI
import UIKit

/// Full-screen, step-by-step cooking experience: large text, swipeable steps,
/// per-step photo and timer, an ingredients sheet, and keep-the-screen-awake.
struct CookModeView: View {
    let recipe: Recipe

    @Environment(\.dismiss) private var dismiss
    @State private var index: Int
    @State private var showingIngredients = false

    private var steps: [RecipeStep] { recipe.sortedSteps }
    /// The scale chosen on the detail screen, so ingredients match.
    private var scale: Double { recipe.cookScale }

    init(recipe: Recipe) {
        self.recipe = recipe
        // Resume where the user left off, defensively clamped in case steps
        // were edited since.
        let stepCount = recipe.sortedSteps.count
        _index = State(initialValue: min(max(0, recipe.cookStepIndex), max(0, stepCount - 1)))
    }

    var body: some View {
        NavigationStack {
            Group {
                if steps.isEmpty {
                    ContentUnavailableView("No Steps Yet 🤷", systemImage: "list.number", description: Text("This recipe has no steps to cook through."))
                } else {
                    content
                }
            }
            .navigationTitle(recipe.title.isEmpty ? "Cook" : recipe.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingIngredients = true
                    } label: {
                        Label("Ingredients", systemImage: "list.bullet.clipboard")
                    }
                }
            }
            .sheet(isPresented: $showingIngredients) {
                ingredientsSheet
            }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = AppSettings.keepScreenAwake }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private var content: some View {
        VStack(spacing: 0) {
            ProgressView(value: Double(index + 1), total: Double(steps.count))
                .padding(.horizontal)
                .padding(.top, 8)
                .animation(.snappy, value: index)

            TabView(selection: $index) {
                ForEach(Array(steps.enumerated()), id: \.element.persistentModelID) { offset, step in
                    stepPage(step: step, offset: offset)
                        .tag(offset)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .sensoryFeedback(.selection, trigger: index)
            .onChange(of: index) { _, newValue in
                recipe.cookStepIndex = newValue
            }

            navigationControls
        }
    }

    private func stepPage(step: RecipeStep, offset: Int) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("👩‍🍳 Step \(offset + 1) of \(steps.count)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                if let data = step.imageData, let uiImage = UIImage(data: data) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 220)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                }

                Text(step.text)
                    .font(.title2)
                    .fixedSize(horizontal: false, vertical: true)

                if let minutes = step.durationMinutes, minutes > 0 {
                    StepTimerView(minutes: minutes)
                }

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
    }

    private var navigationControls: some View {
        HStack {
            Button {
                withAnimation { index = max(0, index - 1) }
            } label: {
                Label("Previous", systemImage: "chevron.left")
                    .frame(maxWidth: .infinity)
            }
            .disabled(index == 0)

            if index == steps.count - 1 {
                Button {
                    recipe.cookStepIndex = 0
                    dismiss()
                } label: {
                    Label("All Done! 🎉", systemImage: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button {
                    withAnimation { index = min(steps.count - 1, index + 1) }
                } label: {
                    Label("Next", systemImage: "chevron.right")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
    }

    private var ingredientsSheet: some View {
        NavigationStack {
            List {
                if scale != 1 {
                    Section {
                        Label("Scaled \(QuantityMath.format(scale))×", systemImage: "slider.horizontal.3")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                ForEach(recipe.sortedIngredients) { ingredient in
                    Text(ingredient.displayText(scaledBy: scale))
                }
            }
            .navigationTitle("Ingredients 🧺")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showingIngredients = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
