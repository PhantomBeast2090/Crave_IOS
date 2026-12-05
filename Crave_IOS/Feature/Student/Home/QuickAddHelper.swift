import Foundation
import Observation

private final class ObserveTaskHolder: @unchecked Sendable {
    var task: Task<Void, Never>?
    deinit { task?.cancel() }
}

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
    /// Live cart item counts keyed by `foodItemId` for inline stepper controls.
    private(set) var quantitiesByFoodId: [String: Int] = [:]
    private(set) var mutatingFoodIds: Set<String> = []

    private let repository: CartRepository
    private let intelligence: CartIntelligenceRepository?
    private let onItemAdded: (@MainActor (FoodItem, Cart) -> Void)?
    private var latestCartItemByFoodId: [String: CartItem] = [:]
    private var toastTask: Task<Void, Never>?
    @ObservationIgnored private let observeHolder = ObserveTaskHolder()

    init(
        repository: CartRepository,
        intelligence: CartIntelligenceRepository? = nil,
        onItemAdded: (@MainActor (FoodItem, Cart) -> Void)? = nil
    ) {
        self.repository = repository
        self.intelligence = intelligence
        self.onItemAdded = onItemAdded
        observeHolder.task = Task { @MainActor [weak self] in
            guard let self else { return }
            let initial = await self.repository.currentCart()
            self.applyCart(initial)
            for await cart in self.repository.observeCart() {
                if Task.isCancelled { break }
                self.applyCart(cart)
            }
        }
    }

    func quantity(for foodId: String) -> Int {
        quantitiesByFoodId[foodId] ?? 0
    }

    func isMutating(_ foodId: String) -> Bool {
        mutatingFoodIds.contains(foodId)
    }

    func quickAdd(_ item: FoodItem) {
        errorMessage = nil
        guard item.isAvailable, !mutatingFoodIds.contains(item.id) else { return }
        if let existing = latestCartItemByFoodId[item.id] {
            guard existing.quantity < CartMath.maxQuantity else { return }
            Task { [weak self] in await self?.incrementExisting(existing, item: item) }
            return
        }
        guard !isAdding else { return }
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

    func decrement(_ item: FoodItem) {
        errorMessage = nil
        guard !mutatingFoodIds.contains(item.id),
              let existing = latestCartItemByFoodId[item.id] else { return }
        Task { [weak self] in await self?.decrementExisting(existing, item: item) }
    }

    /// User confirmed clearing the existing outlet's cart.
    func confirmConflict() {
        guard let request = pendingConflict, !isAdding else { return }
        clearConflict()
        Task { [weak self] in
            guard let self else { return }
            self.isAdding = true
            self.mutatingFoodIds.insert(request.foodItem.id)
            defer {
                self.isAdding = false
                self.mutatingFoodIds.remove(request.foodItem.id)
            }
            let outcome = await CartAddFlow.confirmReplace(request, repository: self.repository)
            if case .added = outcome {
                let latest = await self.repository.currentCart()
                self.applyCart(latest)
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

    private func incrementExisting(_ existing: CartItem, item: FoodItem) async {
        mutatingFoodIds.insert(item.id)
        defer { mutatingFoodIds.remove(item.id) }
        do {
            let updated = try await repository.updateQuantity(
                cartItemId: existing.id,
                quantity: existing.quantity + 1
            )
            applyCart(updated)
            await logAddEvent(item: item, cart: updated)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func decrementExisting(_ existing: CartItem, item: FoodItem) async {
        mutatingFoodIds.insert(item.id)
        defer { mutatingFoodIds.remove(item.id) }
        do {
            if existing.quantity > 1 {
                let updated = try await repository.updateQuantity(
                    cartItemId: existing.id,
                    quantity: existing.quantity - 1
                )
                applyCart(updated)
                await logRemoveEvent(item: item, cart: updated)
            } else {
                let updated = try await repository.removeItem(cartItemId: existing.id)
                applyCart(updated)
                await logRemoveEvent(item: item, cart: updated)
            }
        } catch CartError.emptyCart {
            // Removing the last item clears the cart (`SupabaseCartRepository.removeItem` throws `.emptyCart`).
            applyCart(nil)
            await logRemoveEvent(item: item, cart: nil)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func perform(_ request: CartAddRequest) async {
        isAdding = true
        mutatingFoodIds.insert(request.foodItem.id)
        defer {
            isAdding = false
            mutatingFoodIds.remove(request.foodItem.id)
        }
        switch await CartAddFlow.request(request, repository: repository) {
        case .added:
            let latest = await repository.currentCart()
            applyCart(latest)
            showToast("Added \(request.foodItem.name) to cart")
            if let latest {
                await logAddEvent(item: request.foodItem, cart: latest)
                onItemAdded?(request.foodItem, latest)
            }
        case .conflict:
            pendingConflict = request
        case .cancelled:
            break
        case .failed(let message):
            errorMessage = message
        }
    }

    private func applyCart(_ cart: Cart?) {
        guard let cart, !cart.isEmpty else {
            quantitiesByFoodId = [:]
            latestCartItemByFoodId = [:]
            return
        }
        var counts: [String: Int] = [:]
        var latestByFood: [String: CartItem] = [:]
        for line in cart.items {
            counts[line.foodItemId, default: 0] += line.quantity
            latestByFood[line.foodItemId] = line
        }
        quantitiesByFoodId = counts
        latestCartItemByFoodId = latestByFood
    }

    private func logAddEvent(item: FoodItem, cart: Cart) async {
        guard let intelligence else { return }
        await intelligence.logEvent(
            CartAnalyticsEventPayload(
                eventType: .productAddedToCart,
                foodItemId: item.id,
                outletId: item.outletId,
                cartSubtotal: cart.subtotal,
                cartItemCount: cart.totalItems,
                outletCount: cart.outletCount
            )
        )
    }

    private func logRemoveEvent(item: FoodItem, cart: Cart?) async {
        guard let intelligence else { return }
        await intelligence.logEvent(
            CartAnalyticsEventPayload(
                eventType: .productRemovedFromCart,
                foodItemId: item.id,
                outletId: item.outletId,
                cartSubtotal: cart?.subtotal ?? 0,
                cartItemCount: cart?.totalItems ?? 0,
                outletCount: cart?.outletCount ?? 0
            )
        )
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
