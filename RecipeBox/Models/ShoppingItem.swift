import Foundation
import SwiftData

/// One line on the shopping list. Items are standalone (no relationship to
/// `Recipe`) so a recipe can be deleted without touching the list; the recipe
/// title is copied for grouping. All properties have defaults so the schema
/// stays CloudKit-safe.
@Model
final class ShoppingItem {
    var name: String = ""
    /// Display quantity, already scaled at the time it was added (e.g. "1½").
    var quantity: String?
    var unit: String?
    var note: String?
    /// Title of the recipe this came from; empty for hand-added items.
    var recipeTitle: String = ""
    var isChecked: Bool = false
    var sortIndex: Int = 0
    var createdAt: Date = Date()

    init(
        name: String = "",
        quantity: String? = nil,
        unit: String? = nil,
        note: String? = nil,
        recipeTitle: String = "",
        isChecked: Bool = false,
        sortIndex: Int = 0,
        createdAt: Date = Date()
    ) {
        self.name = name
        self.quantity = quantity
        self.unit = unit
        self.note = note
        self.recipeTitle = recipeTitle
        self.isChecked = isChecked
        self.sortIndex = sortIndex
        self.createdAt = createdAt
    }

    /// Human-readable single line, e.g. "2 cups flour (sifted)".
    var displayText: String {
        var parts: [String] = []
        if let quantity = quantity?.nilIfBlank { parts.append(quantity) }
        if let unit = unit?.nilIfBlank { parts.append(unit) }
        if let cleanName = name.nilIfBlank { parts.append(cleanName) }
        var result = parts.joined(separator: " ")
        if let note = note?.nilIfBlank { result += " (\(note))" }
        return result
    }
}
