import SwiftUI
import SwiftData
import StoreKit

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var recipes: [Recipe]

    @AppStorage(SettingsKeys.theme) private var theme: AppTheme = .system
    @AppStorage(SettingsKeys.autoTagOnImport) private var autoTagOnImport = true
    @AppStorage(SettingsKeys.autoFetchImages) private var autoFetchImages = true
    @AppStorage(SettingsKeys.keepScreenAwake) private var keepScreenAwake = true

    @State private var tipStore = TipStore()
    @State private var showThankYou = false

    private var favoritesCount: Int { recipes.filter(\.isFavorite).count }

    var body: some View {
        NavigationStack {
            Form {
                appearanceSection
                smartSection
                cookModeSection
                librarySection
                syncSection
                tipSection
                aboutSection
            }
            .navigationTitle("Settings ⚙️")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .preferredColorScheme(theme.colorScheme)
            .task { await tipStore.load() }
            .onChange(of: tipStore.lastTip) { _, tip in
                if tip != nil { showThankYou = true }
            }
            .alert("Thank You! 🥰", isPresented: $showThankYou) {
                Button("You're welcome 💛") { tipStore.lastTip = nil }
            } message: {
                Text("Your tip means the world and keeps Recippy simmering. Happy cooking! 🍳")
            }
            .alert(
                "Tip Didn't Go Through 😔",
                isPresented: Binding(
                    get: { tipStore.lastError != nil },
                    set: { if !$0 { tipStore.lastError = nil } }
                )
            ) {
                Button("OK", role: .cancel) { tipStore.lastError = nil }
            } message: {
                Text(tipStore.lastError ?? "")
            }
        }
    }

    // MARK: - Sections

    private var appearanceSection: some View {
        Section {
            Picker(selection: $theme) {
                ForEach(AppTheme.allCases) { option in
                    Text("\(option.emoji) \(option.label)").tag(option)
                }
            } label: {
                Label("Theme", systemImage: "paintbrush.pointed")
            }
        } header: {
            Text("Appearance 🎨")
        }
    }

    private var smartSection: some View {
        Section {
            Toggle(isOn: $autoTagOnImport) {
                Label("Auto-tag on import", systemImage: "tag")
            }
            Toggle(isOn: $autoFetchImages) {
                Label("Fetch cover images", systemImage: "photo")
            }
            HStack {
                Label("Apple Intelligence", systemImage: "sparkles")
                Spacer()
                Text(RecipeParser.isAvailable ? "Ready ✨" : "Off")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Smart Import 🪄")
        } footer: {
            Text(RecipeParser.isAvailable
                 ? "Recippy uses on-device AI to structure and tag imported recipes. Nothing leaves your device."
                 : "On-device AI is unavailable (\(RecipeParser.unavailableReason)). Imports fall back to a built-in parser.")
        }
    }

    private var cookModeSection: some View {
        Section {
            Toggle(isOn: $keepScreenAwake) {
                Label("Keep screen awake", systemImage: "sun.max")
            }
        } header: {
            Text("Cook Mode 🍳")
        } footer: {
            Text("Stops the screen from dimming while you're following steps with messy hands. 👐")
        }
    }

    private var librarySection: some View {
        Section {
            HStack {
                Label("Recipes", systemImage: "books.vertical")
                Spacer()
                Text("\(recipes.count) 🍲").foregroundStyle(.secondary)
            }
            HStack {
                Label("Favorites", systemImage: "heart")
                Spacer()
                Text("\(favoritesCount) 💖").foregroundStyle(.secondary)
            }
        } header: {
            Text("Library 📚")
        }
    }

    private var syncSection: some View {
        Section {
            HStack(alignment: .top) {
                Label("iCloud", systemImage: syncStatusIcon)
                Spacer()
                Text(syncStatusLabel).foregroundStyle(.secondary)
            }
        } header: {
            Text("Sync")
        } footer: {
            Text(syncStatusFooter)
        }
    }

    private var syncStatusIcon: String {
        switch PersistenceController.activeStoreKind {
        case .cloud: return "icloud"
        case .localOnly: return "icloud.slash"
        case .inMemory: return "exclamationmark.icloud"
        }
    }

    private var syncStatusLabel: String {
        switch PersistenceController.activeStoreKind {
        case .cloud: return "Auto-sync ☁️"
        case .localOnly: return "On this device only 📱"
        case .inMemory: return "Not saving ⚠️"
        }
    }

    private var syncStatusFooter: String {
        switch PersistenceController.activeStoreKind {
        case .cloud:
            return "Your recipes sync across your devices automatically when you're signed in to iCloud."
        case .localOnly:
            return "iCloud isn't available right now, so recipes are stored on this device only. Sign in to iCloud to sync them across devices."
        case .inMemory:
            return "Something went wrong opening the recipe database — changes will be lost when you close the app. Try restarting the app."
        }
    }

    private var tipSection: some View {
        Section {
            switch tipStore.state {
            case .loading:
                HStack {
                    ProgressView()
                    Text("Loading tips…").foregroundStyle(.secondary)
                }
            case .unavailable:
                Text("Tips aren't available right now. 🙈")
                    .foregroundStyle(.secondary)
            case .loaded:
                ForEach(tipStore.products, id: \.id) { product in
                    tipRow(product)
                }
            }
        } header: {
            Text("Leave a Tip 💛")
        } footer: {
            Text("Recippy is free and runs entirely on your device. If it's saved you from a recipe screenshot graveyard, a tip keeps the kitchen running. Thank you! 🧑‍🍳")
        }
    }

    private func tipRow(_ product: Product) -> some View {
        Button {
            Task { await tipStore.purchase(product) }
        } label: {
            HStack {
                Text(tipStore.emoji(for: product))
                Text(product.displayName)
                Spacer()
                if tipStore.purchasingID == product.id {
                    ProgressView()
                } else {
                    Text(product.displayPrice)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.tint)
                }
            }
        }
        .disabled(tipStore.purchasingID != nil)
    }

    private var aboutSection: some View {
        Section {
            HStack {
                Label("Version", systemImage: "info.circle")
                Spacer()
                Text(Self.appVersion).foregroundStyle(.secondary)
            }
            VStack(spacing: 4) {
                Text("Recippy: Cookbook and Recipe Manager")
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.center)
                Text("Made with 🧡 for home cooks")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        } header: {
            Text("About")
        }
    }

    private static var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}

#Preview {
    SettingsView()
        .modelContainer(PersistenceController.previewContainer())
}
