import Foundation

/// Downloads and downsizes a recipe's cover image in the background, so import
/// and save flows don't block on the network.
enum ImageFetchService {
    /// Fetch and prepare (downscale + compress) image bytes for a URL string.
    /// Returns `nil` on any failure.
    static func fetchPreparedImage(from urlString: String?) async -> Data? {
        guard let urlString,
              let url = URL(string: urlString),
              let data = try? await HTTPClient.fetchData(from: url) else {
            return nil
        }
        return RecipeImageProcessing.prepared(from: data)
    }
}
