import Foundation

// MARK: - Cart Repository Protocol
//
// - Local SwiftData is the source of truth for the UI.
// - Every mutation syncs to the backend (carts / cart_items /
//   cart_item_customizations) so the cart survives app restarts and is
//   visible to unified checkout (`place_orders_batch_v2`).
// - Supports multi-outlet carts grouped into `CartOutletSection` partitions:
//   students can mix dishes from multiple campus stalls without losing items.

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
    /// Build a multi-outlet cart snapshot from persisted lines, grouped by
    /// `outletId` in stable first-added order.
    static func make(from entities: [CartItemEntity]) -> Cart? {
        guard !entities.isEmpty else { return nil }
        let grouped = Dictionary(grouping: entities, by: \.outletId)
        let orderedOutletIds = grouped.keys.sorted { lhs, rhs in
            let lDate = grouped[lhs]?.map(\.createdAt).min() ?? .distantFuture
            let rDate = grouped[rhs]?.map(\.createdAt).min() ?? .distantFuture
            if lDate != rDate { return lDate < rDate }
            return lhs < rhs
        }

        var sections: [CartOutletSection] = []
        for outletId in orderedOutletIds {
            guard let groupEntities = grouped[outletId], !groupEntities.isEmpty else { continue }
            let sortedEntities = groupEntities.sorted { $0.createdAt < $1.createdAt }
            let outletName = sortedEntities.first(where: { !$0.outletName.isEmpty })?.outletName ?? ""
            let items = sortedEntities.map { $0.toCartItem() }
            let totals = CartMath.totals(for: items)
            sections.append(
                CartOutletSection(
                    outletId: outletId,
                    outletName: outletName,
                    items: items,
                    subtotal: totals.subtotal,
                    tax: totals.tax,
                    total: totals.total,
                    estimatedPrepMinutes: max(5, items.count * 5)
                )
            )
        }
        guard !sections.isEmpty else { return nil }
        return CartMath.snapshot(sections: sections)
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
        let prep = items.isEmpty ? 0 : max(5, items.count * 5)
        let section = CartOutletSection(
            outletId: outletId,
            outletName: outletName,
            items: items,
            subtotal: t.subtotal,
            tax: t.tax,
            total: t.total,
            estimatedPrepMinutes: prep
        )
        return Cart(
            outletId: outletId,
            outletName: outletName,
            items: items,
            subtotal: t.subtotal,
            tax: t.tax,
            total: t.total,
            estimatedPrepMinutes: prep,
            sections: items.isEmpty ? [] : [section]
        )
    }

    static func snapshot(sections: [CartOutletSection]) -> Cart {
        let allItems = sections.flatMap(\.items)
        let t = totals(for: allItems)
        let primary = sections.first
        let title: String
        if sections.count > 1 {
            title = "\(sections.count) Campus Stalls"
        } else {
            title = primary?.outletName ?? ""
        }
        return Cart(
            outletId: primary?.outletId ?? "",
            outletName: title,
            items: allItems,
            subtotal: t.subtotal,
            tax: t.tax,
            total: t.total,
            estimatedPrepMinutes: sections.map(\.estimatedPrepMinutes).max() ?? 0,
            sections: sections
        )
    }

    /// Dedup key: same food + same customization options merge quantities.
    static func customizationKey(_ customizations: [SelectedCustomization]) -> String {
        customizations.map { $0.optionId }.sorted().joined(separator: ",")
    }
}
