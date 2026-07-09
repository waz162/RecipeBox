import Foundation
import SwiftData

@Model
final class Ingredient {
    var name: String = ""
    var quantity: String?
    var unit: String?
    var note: String?
    var sortIndex: Int = 0
    /// Ticked off on the detail-view checklist. Persisted so a shopping trip
    /// or cooking session survives leaving the screen.
    var isChecked: Bool = false

    var recipe: Recipe?

    init(
        name: String = "",
        quantity: String? = nil,
        unit: String? = nil,
        note: String? = nil,
        sortIndex: Int = 0,
        isChecked: Bool = false
    ) {
        self.name = name
        self.quantity = quantity
        self.unit = unit
        self.note = note
        self.sortIndex = sortIndex
        self.isChecked = isChecked
    }

    /// Human-readable single-line representation, e.g. "2 cups flour (sifted)".
    var displayText: String {
        displayText(scaledBy: 1)
    }

    /// Human-readable representation with the quantity scaled by `factor`.
    /// Non-numeric quantities (e.g. "to taste") are left unchanged.
    func displayText(scaledBy factor: Double) -> String {
        var parts: [String] = []
        let scaledQuantity = factor == 1 ? quantity : QuantityMath.scaled(quantity, by: factor)
        if let scaledQuantity, !scaledQuantity.trimmingCharacters(in: .whitespaces).isEmpty {
            parts.append(scaledQuantity.trimmingCharacters(in: .whitespaces))
        }
        if let unit, !unit.trimmingCharacters(in: .whitespaces).isEmpty {
            parts.append(unit.trimmingCharacters(in: .whitespaces))
        }
        if !name.trimmingCharacters(in: .whitespaces).isEmpty {
            parts.append(name.trimmingCharacters(in: .whitespaces))
        }
        var result = parts.joined(separator: " ")
        if let note, !note.trimmingCharacters(in: .whitespaces).isEmpty {
            result += " (\(note.trimmingCharacters(in: .whitespaces)))"
        }
        return result
    }
}
