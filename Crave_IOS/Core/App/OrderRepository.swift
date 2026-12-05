import Foundation

// MARK: - Order Repository Protocol (mirrors Android OrderRepository)

protocol OrderRepository: Sendable {
    // MARK: Student reads

    /// Stream cached orders (emits on refresh + realtime updates).
    func observeOrders() -> AsyncStream<[Order]>

    /// Fetch orders from the backend and refresh the cache.
    func refreshOrders() async throws -> [Order]

    /// Drop all locally cached orders (sign-out). Backend is untouched.
    func clearLocalCache() async

    /// Fetch a single order with slot + items + customizations.
    func getOrderById(_ orderId: String) async throws -> Order

    /// Active order for the home "Active Order" card, if any.
    func activeOrder() async -> Order?

    // MARK: Slots

    /// Pickup slots for an outlet on a date ("yyyy-MM-dd").
    func getPickupSlots(outletId: String, date: String) async throws -> [PickupSlot]

    // MARK: Placement

    /// Find the backend cart id for the current user (throws when missing).
    func backendCartId() async throws -> String

    /// Find backend cart ids keyed by `outlet_id` for unified multi-outlet checkout.
    func backendCartIdsByOutlet() async throws -> [String: String]

    /// Hold pickup slots temporarily before unified checkout placement.
    func reservePickupSlots(_ selections: [BatchCheckoutSlotSelection]) async throws

    /// Atomic multi-outlet checkout creating a parent `CheckoutGroup` + child `Order`s.
    func placeOrdersBatch(
        selections: [BatchCheckoutSlotSelection],
        paymentMethod: PaymentMethod,
        clientSessionId: String,
        rewardRuleId: String?
    ) async throws -> CheckoutGroup

    /// Fetch a parent checkout group with all its child orders.
    func getCheckoutGroup(id: String) async throws -> CheckoutGroup

    /// Cancel an individual child order inside a checkout group (student/vendor).
    func cancelChildOrder(orderId: String, reason: String) async throws -> Order

    /// Call `place_order` for the cart + slot and return the created order.
    /// Never clears the cart — the caller does that after confirmation.
    ///
    /// `specialInstructions` carries the delivery address / note composition.
    /// The live RPC accepts no instruction parameter, so implementations must
    /// not invent one (Android's Supabase implementation drops it too).
    func placeOrder(
        cartId: String,
        pickupSlotId: String,
        paymentMethod: PaymentMethod,
        specialInstructions: String?
    ) async throws -> Order

    /// Cancel a PLACED order (student). Reason is required by the trigger path.
    func cancelOrder(orderId: String, reason: String) async throws -> Order

    // MARK: Pickup token

    /// Backend pickup token for an order. Throws when used/missing.
    func getPickupToken(orderId: String) async throws -> (token: String, expiresAt: String?)

    // MARK: Realtime

    /// Live status updates for one order (seeded with the cached status).
    func observeOrderStatus(orderId: String) -> AsyncStream<OrderStatus>

    // MARK: Vendor

    func getVendorOrders(status: OrderStatus?) async throws -> [Order]
    func acceptOrder(orderId: String) async throws -> Order
    func rejectOrder(orderId: String, reason: String) async throws -> Order
    func startPreparing(orderId: String) async throws -> Order
    func markReady(orderId: String) async throws -> Order
    /// Verify a scanned QR token → returns the picked-up order.
    func confirmPickup(qrToken: String) async throws -> Order
}

extension OrderRepository {
    func backendCartIdsByOutlet() async throws -> [String: String] {
        let single = try await backendCartId()
        return ["": single]
    }

    func reservePickupSlots(_ selections: [BatchCheckoutSlotSelection]) async throws {}

    func placeOrdersBatch(
        selections: [BatchCheckoutSlotSelection],
        paymentMethod: PaymentMethod,
        clientSessionId: String,
        rewardRuleId: String?
    ) async throws -> CheckoutGroup {
        guard let first = selections.first else { throw CartError.emptyCart }
        let order = try await placeOrder(
            cartId: first.cartId,
            pickupSlotId: first.pickupSlotId,
            paymentMethod: paymentMethod,
            specialInstructions: first.specialInstructions
        )
        return CheckoutGroup(
            id: order.checkoutGroupId ?? order.id,
            groupNumber: order.orderNumber,
            userId: order.userId,
            subtotal: order.subtotal,
            discountAmount: order.discountAmount,
            tax: order.tax,
            total: order.total,
            paymentMethod: paymentMethod,
            paymentStatus: order.paymentStatus,
            status: CheckoutGroupStatus.aggregate(from: [order]),
            orders: [order],
            createdAt: order.createdAt
        )
    }

    func getCheckoutGroup(id: String) async throws -> CheckoutGroup {
        let orders = try await refreshOrders().filter { $0.checkoutGroupId == id || $0.id == id }
        guard let first = orders.first else {
            throw AppError.message("Order group not found.")
        }
        return CheckoutGroup(
            id: id,
            groupNumber: first.orderNumber,
            userId: first.userId,
            subtotal: orders.reduce(0) { $0 + $1.subtotal },
            discountAmount: orders.reduce(0) { $0 + $1.discountAmount },
            tax: orders.reduce(0) { $0 + $1.tax },
            total: orders.reduce(0) { $0 + $1.total },
            paymentMethod: first.paymentMethod,
            paymentStatus: first.paymentStatus,
            status: CheckoutGroupStatus.aggregate(from: orders),
            orders: orders,
            createdAt: first.createdAt
        )
    }

    func cancelChildOrder(orderId: String, reason: String) async throws -> Order {
        try await cancelOrder(orderId: orderId, reason: reason)
    }
}
