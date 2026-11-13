import Foundation
import Observation

/// Shared quick-add behavior for every dish list (outlet menu, search,
/// favorites, category results) — mirrors Android's card `onAddToCart`.
///
/// Rules:
/// - Dish with required variants → `detailItem` (caller navigates to the
///   detail screen so the user picks required options).
/// - Unavailable dish → no-op here (control is disabled).
/// - Different outlet → `pendingConflict` is set; callers show the
///   "Clear cart and add?" alert and call `confirmConflict()`.
/// - Otherwise add base item × 1 → toast.
@MainActor
@Observable
final class QuickAddHelper {
    /// Set for a transient success toast; nils itself out automatically.
    private(set) var toastMessage: String?
    /// Set when the dish requires detail-screen customization first.
    var detailItem: FoodItem?
    private(set) var errorMessage: String?
    /// Add request waiting on the outlet-conflict confirmation.
    private(set) var pendingConflict: CartAddRequest?
    private(set) var isAdding = false

    private let repository: CartRepository
    private var toastTask: Task<Void, Never>?

    init(repository: CartRepository) {
        self.repository = repository
    }

    func quickAdd(_ item: FoodItem) {
        errorMessage = nil
        guard item.isAvailable, !isAdding else { return }
        if item.customizations.contains(where: { $0.isRequired }) {
            detailItem = item
            return
        }
        let request = CartAddRequest(
            foodItem: item,
            outletName: item.outletName
        )
        Task { [weak self] in await self?.perform(request) }
    }

    /// User confirmed clearing the existing outlet's cart.
    func confirmConflict() {
        guard let request = pendingConflict, !isAdding else { return }
        clearConflict()
        Task { [weak self] in
            guard let self else { return }
            self.isAdding = true
            defer { self.isAdding = false }
            let outcome = await CartAddFlow.confirmReplace(request, repository: self.repository)
            if case .added = outcome {
                self.showToast("Cleared cart and added \(request.foodItem.name)")
            } else if case .failed(let message) = outcome {
                self.errorMessage = message
            }
        }
    }

    func cancelConflict() {
        clearConflict()
    }

    func consumeDetailItem() -> FoodItem? {
        defer { detailItem = nil }
        return detailItem
    }

    private func perform(_ request: CartAddRequest) async {
        isAdding = true
        defer { isAdding = false }
        switch await CartAddFlow.request(request, repository: repository) {
        case .added:
            showToast("Added \(request.foodItem.name) to cart")
        case .conflict:
            pendingConflict = request
        case .cancelled:
            break
        case .failed(let message):
            errorMessage = message
        }
    }

    private func clearConflict() {
        pendingConflict = nil
    }

    private func showToast(_ message: String) {
        toastTask?.cancel()
        toastMessage = message
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if !Task.isCancelled {
                toastMessage = nil
            }
        }
    }
}
