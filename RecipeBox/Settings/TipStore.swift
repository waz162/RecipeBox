import Foundation
import StoreKit

/// A small StoreKit 2 "tip jar". Loads consumable tip products and processes
/// purchases. Works against a local `Products.storekit` configuration in the
/// Simulator/dev, and real App Store Connect products in production.
@MainActor
@Observable
final class TipStore {

    enum LoadState: Equatable {
        case loading
        case loaded
        case unavailable
    }

    /// Consumable tip product identifiers (mirrored in `Products.storekit`).
    static let productIDs = [
        "com.recipebox.tip.small",
        "com.recipebox.tip.medium",
        "com.recipebox.tip.large",
    ]

    private(set) var products: [Product] = []
    private(set) var state: LoadState = .loading
    /// Set to the product the user just tipped, to trigger a thank-you.
    var lastTip: Product?
    /// ID of an in-flight purchase, for per-button progress.
    var purchasingID: String?
    /// Message for a purchase that failed, so the UI can surface it.
    var lastError: String?

    /// Background listener for transactions that arrive outside the direct
    /// purchase call (Ask to Buy approvals, interrupted/renewed purchases, or
    /// transactions synced from another device).
    private nonisolated(unsafe) var updatesTask: Task<Void, Never>?

    init() {
        updatesTask = Task { @MainActor [weak self] in
            for await update in Transaction.updates {
                guard let self else { continue }
                if case .verified(let transaction) = update {
                    await transaction.finish()
                    if let product = self.products.first(where: { $0.id == transaction.productID }) {
                        self.lastTip = product
                    }
                }
            }
        }
    }

    deinit {
        updatesTask?.cancel()
    }

    /// A friendly emoji for a tip tier, smallest → largest.
    func emoji(for product: Product) -> String {
        switch products.firstIndex(where: { $0.id == product.id }) {
        case 0: return "☕️"
        case 1: return "🍰"
        case 2: return "🎁"
        default: return "💛"
        }
    }

    func load() async {
        state = .loading
        do {
            let fetched = try await Product.products(for: Self.productIDs)
            products = fetched.sorted { $0.price < $1.price }
            state = products.isEmpty ? .unavailable : .loaded
        } catch {
            products = []
            state = .unavailable
        }
    }

    func purchase(_ product: Product) async {
        purchasingID = product.id
        defer { purchasingID = nil }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    // Tips are consumable — finish immediately.
                    await transaction.finish()
                    lastTip = product
                }
            case .userCancelled, .pending:
                break
            @unknown default:
                break
            }
        } catch {
            if case StoreKitError.userCancelled = error { return }
            lastError = error.localizedDescription
        }
    }
}
