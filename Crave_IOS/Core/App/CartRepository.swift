import Foundation

// MARK: - Cart Repository Protocol
//
// - Local SwiftData is the source of truth for the UI.
// - Every mutation syncs to the backend (carts / cart_items /
//   cart_item_customizations) so the cart survives app restarts and is
//   visible to `place_order`.
// - A cart belongs to exactly one outlet (Android parity). `addItem` throws
//   `.differentOutlet` instead of silently mixing outlets; callers show the
//   "clear cart and add?" confirmation and then call `replaceCart(with:)`.

protocol CartRepository: Sendable {
    /// Stream cart snapshots (emits on every local mutation + backend sync).
    func observeCart() -> AsyncStream<Cart?>

    /// Current snapshot without subscribing.
    func currentCart() async -> Cart?

    /// Outlet id of the current cart, if any.
    func cartOutletId() async -> String?

    /// Pull the backend cart into the local store (call after login).
    func syncFromBackend() async throws

    /// Add an item to the cart. Throws `CartError.differentOutlet` when the
    /// cart already holds lines from another outlet; the caller must confirm
    /// and use `replaceCart(with:)` in that case.
    @discardableResult
    func addItem(_ request: CartAddRequest) async throws -> Cart

    /// Clear the current cart, then add this item. Used only after the user
    /// confirms the "Different outlet — clear cart and add?" prompt.
    @discardableResult
    func replaceCart(with request: CartAddRequest) async throws -> Cart

    /// Set quantity (<= 0 removes the line).
    @discardableResult
    func updateQuantity(cartItemId: String, quantity: Int) async throws -> Cart

    /// Remove a line.
    @discardableResult
    func removeItem(cartItemId: String) async throws -> Cart

    /// Clear local + backend cart.
    func clearCart() async throws

    /// Clear the local store only (sign-out). Never touches the backend —
    /// the server cart belongs to the user and survives sign-out.
    func clearLocal() async throws

    /// Push the local cart to the backend. Throws on failure — checkout
    /// calls this authoritatively before `place_order`.
    func pushToBackend() async throws

    /// One-time notice produced when a cart persisted under the old
    /// multi-outlet implementation is collapsed to its most recent outlet.
    /// Returns nil when there is nothing to tell the user.
    func takeLegacyCartNotice() async -> String?
}

// MARK: - Cart Errors

nonisolated enum CartError: LocalizedError, Sendable, Equatable {
    case invalidQuantity
    case unavailable
    case emptyCart
    case notSignedIn
    case differentOutlet(outletName: String)

    var errorDescription: String? {
        switch self {
        case .invalidQuantity:
            return "Quantity must be at least 1."
        case .unavailable:
            return "This food item is not available right now."
        case .emptyCart:
            return "Your cart is empty."
        case .notSignedIn:
            return "Please sign in to use the cart."
        case .differentOutlet(let name):
            return "Your cart already has items from \(name). Clear it first to add this item."
        }
    }
}

// MARK: - Local Store (protocol for testability)

@MainActor
protocol CartLocalStore: Sendable {
    func loadAll() async -> [CartItemEntity]
    func upsert(_ item: CartItemEntity) async throws
    func delete(id: String) async throws
    func clear() async throws
    /// Stream cart snapshots. The element is the Sendable `Cart?` value (not
    /// `CartItemEntity`): SwiftData `@Model` instances are context-confined
    /// and must never cross actor/Sendable boundaries.
    func observe() -> AsyncStream<Cart?>
    func notifyChanged() async
}

// MARK: - Snapshot from persisted lines

@MainActor
enum CartSnapshot {
    /// Build the single-outlet snapshot from persisted lines. If a cart was
    /// written while multi-outlet carts existed, the most recently added
    /// outlet wins; older lines are ignored here (and pruned on sync).
    static func make(from entities: [CartItemEntity]) -> Cart? {
        guard let active = entities.max(by: { $0.createdAt < $1.createdAt }) else { return nil }
        let lines = entities
            .filter { $0.outletId == active.outletId }
            .map { $0.toCartItem() }
        guard !lines.isEmpty else { return nil }
        return CartMath.snapshot(
            outletId: active.outletId,
            outletName: active.outletName,
            items: lines
        )
    }
}

// MARK: - Cart math (single source of truth, unit-tested)

nonisolated enum CartMath: Sendable {
    /// GST applied client-side for display; the server recomputes authoritatively.
    static let taxRate = 0.05
    static let maxQuantity = 10

    static func totals(for items: [CartItem]) -> (subtotal: Double, tax: Double, total: Double) {
        let subtotal = items.reduce(0) { $0 + $1.itemTotal }
        let tax = subtotal * taxRate
        return (subtotal, tax, subtotal + tax)
    }

    static func snapshot(outletId: String, outletName: String, items: [CartItem]) -> Cart {
        let t = totals(for: items)
        return Cart(
            outletId: outletId,
            outletName: outletName,
            items: items,
            subtotal: t.subtotal,
            tax: t.tax,
            total: t.total,
            estimatedPrepMinutes: items.count * 5
        )
    }

    /// Dedup key: same food + same customization options merge quantities.
    static func customizationKey(_ customizations: [SelectedCustomization]) -> String {
        customizations.map { $0.optionId }.sorted().joined(separator: ",")
    }
}
