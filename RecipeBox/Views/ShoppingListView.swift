import SwiftUI
import SwiftData

/// The grocery list: ingredients added from recipes (plus any hand-added
/// items), grouped by the recipe they came from, with tap-to-check-off.
struct ShoppingListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ShoppingItem.sortIndex) private var items: [ShoppingItem]

    @State private var newItemName = ""

    /// Group titles in the order their first item was added.
    private var groupedItems: [(title: String, items: [ShoppingItem])] {
        var order: [String] = []
        var groups: [String: [ShoppingItem]] = [:]
        for item in items {
            let title = item.recipeTitle.nilIfBlank ?? "Other Items"
            if groups[title] == nil { order.append(title) }
            groups[title, default: []].append(item)
        }
        return order.map { (title: $0, items: groups[$0] ?? []) }
    }

    private var checkedCount: Int { items.filter(\.isChecked).count }

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing to Buy Yet 🛒", systemImage: "cart")
                    } description: {
                        Text("Open a recipe and tap “Add to Shopping List” to pull its ingredients in here.")
                    }
                } else {
                    list
                }
            }
            .navigationTitle("Shopping List 🛒")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
                if !items.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        Menu {
                            Button("Clear checked items", systemImage: "checkmark.circle") {
                                clear(onlyChecked: true)
                            }
                            .disabled(checkedCount == 0)
                            Button("Clear everything", systemImage: "trash", role: .destructive) {
                                clear(onlyChecked: false)
                            }
                        } label: {
                            Label("Clear", systemImage: "ellipsis.circle")
                        }
                    }
                }
            }
        }
    }

    private var list: some View {
        List {
            ForEach(groupedItems, id: \.title) { group in
                Section(group.title) {
                    ForEach(group.items) { item in
                        row(for: item)
                    }
                    .onDelete { offsets in
                        withAnimation {
                            for offset in offsets {
                                modelContext.delete(group.items[offset])
                            }
                        }
                    }
                }
            }

            Section {
                HStack {
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(Color.accentColor)
                    TextField("Add your own item", text: $newItemName)
                        .submitLabel(.done)
                        .onSubmit(addManualItem)
                }
            }
        }
    }

    private func row(for item: ShoppingItem) -> some View {
        Button {
            withAnimation(.snappy) { item.isChecked.toggle() }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: item.isChecked ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(item.isChecked ? Color.accentColor : .secondary)
                    .contentTransition(.symbolEffect(.replace))
                Text(item.displayText)
                    .strikethrough(item.isChecked)
                    .foregroundStyle(item.isChecked ? .secondary : .primary)
                Spacer()
            }
        }
        .buttonStyle(.plain)
    }

    private func addManualItem() {
        guard let name = newItemName.nilIfBlank else { return }
        let nextIndex = (items.map(\.sortIndex).max() ?? -1) + 1
        modelContext.insert(ShoppingItem(name: name, sortIndex: nextIndex))
        newItemName = ""
    }

    private func clear(onlyChecked: Bool) {
        withAnimation {
            for item in items where !onlyChecked || item.isChecked {
                modelContext.delete(item)
            }
        }
    }
}

#Preview {
    ShoppingListView()
        .modelContainer(PersistenceController.previewContainer())
}
