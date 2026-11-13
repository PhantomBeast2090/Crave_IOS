import Foundation
import Observation

@MainActor
@Observable
final class CartViewModel {
    private(set) var cart: Cart?
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    /// One-time message when a legacy multi-outlet cart was collapsed.
    private(set) var legacyNotice: String?

    private let repository: CartRepository
    private var observeTask: Task<Void, Never>?

    init(cart: CartRepository) {
        self.repository = cart
    }

    var isEmpty: Bool { cart?.isEmpty ?? true }
    var itemCount: Int { cart?.totalItems ?? 0 }
    var subtotal: Double { cart?.subtotal ?? 0 }
    var tax: Double { cart?.tax ?? 0 }
    var total: Double { cart?.total ?? 0 }

    func start() {
        guard observeTask == nil else { return }
        observeTask = Task { [weak self] in
            guard let self else { return }
            for await updated in self.repository.observeCart() {
                self.cart = updated
            }
        }
        Task { [weak self] in
            guard let self else { return }
            self.isLoading = true
            defer { self.isLoading = false }
            await self.sync()
            self.legacyNotice = await self.repository.takeLegacyCartNotice()
        }
    }

    /// Pull-to-refresh entry point (also used by `start`). Sync failures are
    /// silent when local items exist (offline-friendly); when the cart ends
    /// up empty the error is shown so the user isn't left guessing.
    func sync() async {
        do {
            try await repository.syncFromBackend()
        } catch is CancellationError {
            // Ignore — view went away.
        } catch {
            print("⚠️ [CartViewModel] backend sync failed: \(error)")
            if isEmpty {
                errorMessage = error.localizedDescription
            }
        }
    }

    func stop() {
        observeTask?.cancel()
        observeTask = nil
    }

    // MARK: - Mutations

    func updateQuantity(_ item: CartItem, quantity: Int) async {
        errorMessage = nil
        do {
            _ = try await repository.updateQuantity(cartItemId: item.id, quantity: quantity)
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func removeItem(_ item: CartItem) async {
        errorMessage = nil
        do {
            _ = try await repository.removeItem(cartItemId: item.id)
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func clearCart() async {
        errorMessage = nil
        do {
            try await repository.clearCart()
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func dismissLegacyNotice() {
        legacyNotice = nil
    }
}
