import Foundation
import SwiftData

@Model
final class RecipeStep {
    var text: String = ""
    var sortIndex: Int = 0
    var durationMinutes: Int?
    /// Optional photo illustrating this step.
    @Attribute(.externalStorage) var imageData: Data?

    var recipe: Recipe?

    init(text: String = "", sortIndex: Int = 0, durationMinutes: Int? = nil, imageData: Data? = nil) {
        self.text = text
        self.sortIndex = sortIndex
        self.durationMinutes = durationMinutes
        self.imageData = imageData
    }
}
