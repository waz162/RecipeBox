import SwiftUI
import UIKit

/// Renders a recipe's picture with a consistent fallback chain:
/// attached photo (`imageData`) → remote image (`imageURLString`) → a styled
/// placeholder, so there is always something to show when viewing a recipe.
struct RecipeImageView: View {
    let imageData: Data?
    let imageURL: URL?
    var contentMode: ContentMode = .fill

    var body: some View {
        if let imageData, let uiImage = UIImage(data: imageData) {
            Image(uiImage: uiImage)
                .resizable()
                .aspectRatio(contentMode: contentMode)
        } else if let imageURL {
            AsyncImage(url: imageURL) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: contentMode)
                case .empty:
                    placeholder.overlay { ProgressView() }
                default:
                    placeholder
                }
            }
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        LinearGradient(
            colors: [Color.accentColor.opacity(0.35), Color.accentColor.opacity(0.12)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay {
            Image(systemName: "fork.knife")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(Color.accentColor)
        }
    }
}

/// Helpers for preparing picked photos for storage.
enum RecipeImageProcessing {
    /// Downscale and JPEG-compress image data so stored photos stay small and
    /// sync efficiently. Returns `nil` if the data isn't a valid image.
    static func prepared(from data: Data, maxDimension: CGFloat = 1200, quality: CGFloat = 0.8) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let longestSide = max(image.size.width, image.size.height)
        let scale = longestSide > maxDimension ? maxDimension / longestSide : 1

        guard scale < 1 else {
            return image.jpegData(compressionQuality: quality) ?? data
        }

        let newSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: newSize, format: format)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
        return resized.jpegData(compressionQuality: quality)
    }
}
