import Foundation
import SwiftData

/// An additional gallery photo for a recipe (beyond the cover `imageData`).
/// Stored outside the main store and synced as a CKAsset via CloudKit.
@Model
final class RecipePhoto {
    @Attribute(.externalStorage) var imageData: Data?
    var sortIndex: Int = 0

    var recipe: Recipe?

    init(imageData: Data? = nil, sortIndex: Int = 0) {
        self.imageData = imageData
        self.sortIndex = sortIndex
    }
}
