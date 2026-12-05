import Foundation
@testable import Crave_IOS

/// Shared test fixtures: Sendable fakes for all repository protocols plus
/// builders for domain models, so ViewModel business logic can be tested
/// without the network. Only the members exercised by current tests are
/// functional; everything else returns empty values.

final class FakeOrders: OrderRepository, @unchecked Sendable {
    var placedOrders: [Order] = []
    var cancelledIds: [String] = []
    var placeError: Error?
    /// Throw on exactly this 1-based placement attempt (nil = never).
    var placeFailureAtAttempt: Int?
    /// Throw from cancelOrder (compensation-failure path).
    var cancelError: Error?
    var slotToReturn: PickupSlot?
    var slotsByDate: [String: [PickupSlot]] = [:]
    var slotsByOutletAndDate: [String: [PickupSlot]] = [:]
    var slotDelayNanoseconds: UInt64 = 0
    /// Optional configured order (tests that need items/status).
    var orderToReturn: Order?
    /// Instructions passed to each placement attempt (delivery composition).
    private(set) var placeInstructions: [String?] = []
    var reserveSlotsError: Error?
    private(set) var reservedSelections: [[BatchCheckoutSlotSelection]] = []
    private(set) var placedBatchGroups: [CheckoutGroup] = []
    var childCancelReasonById: [String: String] = [:]
    private var placeAttempts = 0

    private func makeOrder(id: String = UUID().uuidString) -> Order {
        Order(
            id: id, orderNumber: "GAG-TEST-1", userId: "user-1", vendorId: "vendor-1",
            outletId: "outlet-1", outletName: "Java Green", items: [],
            subtotal: 100, tax: 5, total: 105, status: .placed, pickupSlot: nil,
            estimatedPrepMinutes: 10, actualPrepMinutes: nil, createdAt: "",
            placedAt: nil, acceptedAt: nil, preparingAt: nil, readyAt: nil,
            pickedUpAt: nil, cancelledAt: nil, cancellationReason: nil,
            paymentStatus: .pending, paymentMethod: .online,
            specialInstructions: nil, qrToken: nil
        )
    }

    func observeOrders() -> AsyncStream<[Order]> {
        AsyncStream { $0.finish() }
    }

    func refreshOrders() async throws -> [Order] { placedOrders }
    func clearLocalCache() async { placedOrders = [] }
    func getOrderById(_ orderId: String) async throws -> Order {
        if let orderToReturn { return orderToReturn }
        return makeOrder(id: orderId)
    }
    func activeOrder() async -> Order? { placedOrders.first }

    func getPickupSlots(outletId: String, date: String) async throws -> [PickupSlot] {
        if slotDelayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: slotDelayNanoseconds)
        }
        if let slots = slotsByOutletAndDate["\(outletId)|\(date)"] { return slots }
        if let slots = slotsByDate[date] { return slots }
        if let slot = slotToReturn { return [slot] }
        return []
    }

    func backendCartId() async throws -> String { "cart-1" }

    func backendCartIdsByOutlet() async throws -> [String: String] {
        var map: [String: String] = [:]
        for slotKey in slotsByOutletAndDate.keys {
            let outlet = String(slotKey.split(separator: "|").first ?? "")
            if !outlet.isEmpty { map[outlet] = "cart-\(outlet)" }
        }
        if map.isEmpty { return ["outlet-1": "cart-1"] }
        return map
    }

    func reservePickupSlots(_ selections: [BatchCheckoutSlotSelection]) async throws {
        reservedSelections.append(selections)
        if let reserveSlotsError { throw reserveSlotsError }
    }

    func placeOrdersBatch(
        selections: [BatchCheckoutSlotSelection],
        paymentMethod: PaymentMethod,
        clientSessionId: String,
        rewardRuleId: String?
    ) async throws -> CheckoutGroup {
        placeAttempts += 1
        if let placeError { throw placeError }
        if placeFailureAtAttempt == placeAttempts {
            throw AppError.message("placement failed")
        }
        let groupId = "group-\(placedBatchGroups.count + 1)"
        let children = selections.enumerated().map { idx, sel in
            let child = Order(
                id: "child-\(idx + 1)-\(sel.outletId)",
                orderNumber: "GAG-GRP-\(idx + 1)",
                userId: "user-1",
                vendorId: "vendor-\(idx + 1)",
                outletId: sel.outletId,
                outletName: "Outlet \(sel.outletId)",
                items: [],
                subtotal: 100,
                tax: 5,
                total: 105,
                status: .placed,
                pickupSlot: nil,
                estimatedPrepMinutes: 10,
                actualPrepMinutes: nil,
                createdAt: "",
                placedAt: nil,
                acceptedAt: nil,
                preparingAt: nil,
                readyAt: nil,
                pickedUpAt: nil,
                cancelledAt: nil,
                cancellationReason: nil,
                paymentStatus: paymentMethod == .payAtCounter ? .pending : .pending,
                paymentMethod: paymentMethod,
                specialInstructions: sel.specialInstructions,
                qrToken: nil,
                checkoutGroupId: groupId
            )
            placedOrders.append(child)
            return child
        }
        let group = CheckoutGroup(
            id: groupId,
            groupNumber: "CRAVE-GRP-\(placedBatchGroups.count + 1)",
            userId: "user-1",
            subtotal: Double(children.count) * 100,
            discountAmount: rewardRuleId != nil ? 20 : 0,
            tax: Double(children.count) * 5,
            total: max(0, Double(children.count) * 100 - (rewardRuleId != nil ? 20 : 0)) + Double(children.count) * 5,
            paymentMethod: paymentMethod,
            paymentStatus: .pending,
            status: CheckoutGroupStatus.aggregate(from: children),
            orders: children,
            createdAt: ""
        )
        placedBatchGroups.append(group)
        return group
    }

    func getCheckoutGroup(id: String) async throws -> CheckoutGroup {
        if let existing = placedBatchGroups.first(where: { $0.id == id }) {
            return existing
        }
        throw AppError.message("group not found")
    }

    func cancelChildOrder(orderId: String, reason: String) async throws -> Order {
        if let cancelError { throw cancelError }
        cancelledIds.append(orderId)
        childCancelReasonById[orderId] = reason
        return makeOrder(id: orderId)
    }

    func placeOrder(
        cartId: String,
        pickupSlotId: String,
        paymentMethod: PaymentMethod,
        specialInstructions: String?
    ) async throws -> Order {
        placeAttempts += 1
        placeInstructions.append(specialInstructions)
        if let placeError { throw placeError }
        if placeFailureAtAttempt == placeAttempts {
            throw AppError.message("placement failed")
        }
        let order = makeOrder()
        placedOrders.append(order)
        return order
    }

    func cancelOrder(orderId: String, reason: String) async throws -> Order {
        if let cancelError { throw cancelError }
        cancelledIds.append(orderId)
        return makeOrder(id: orderId)
    }

    func getPickupToken(orderId: String) async throws -> (token: String, expiresAt: String?) {
        ("token", nil)
    }

    func observeOrderStatus(orderId: String) -> AsyncStream<OrderStatus> {
        AsyncStream { $0.finish() }
    }

    func getVendorOrders(status: OrderStatus?) async throws -> [Order] { [] }
    func acceptOrder(orderId: String) async throws -> Order { makeOrder(id: orderId) }
    func rejectOrder(orderId: String, reason: String) async throws -> Order { makeOrder(id: orderId) }
    func startPreparing(orderId: String) async throws -> Order { makeOrder(id: orderId) }
    func markReady(orderId: String) async throws -> Order { makeOrder(id: orderId) }
    func confirmPickup(qrToken: String) async throws -> Order { makeOrder() }
}

final class FakePayments: PaymentRepository, @unchecked Sendable {
    var verifyCalls: [PaymentVerificationRequest] = []
    var groupVerifyCalls: [GroupPaymentVerificationRequest] = []
    /// Fail the next `count` verify calls, then succeed.
    var verifyFailuresRemaining = 0
    /// Throw from create on exactly this 1-based attempt (nil = never).
    var createFailureAtAttempt: Int?
    var isOnlinePaymentConfigured = true
    private var createAttempts = 0

    func createRazorpayOrder(orderId: String) async throws -> RazorpayOrderDetails {
        createAttempts += 1
        if createFailureAtAttempt == createAttempts {
            throw AppError.message("create failed")
        }
        return RazorpayOrderDetails(razorpayOrderId: "rzp-order-1", amount: 10500, keyId: "key-test", currency: "INR")
    }

    func createRazorpayOrder(checkoutGroupId: String) async throws -> RazorpayOrderDetails {
        createAttempts += 1
        if createFailureAtAttempt == createAttempts {
            throw AppError.message("create failed")
        }
        return RazorpayOrderDetails(razorpayOrderId: "rzp-group-\(checkoutGroupId)", amount: 21000, keyId: "key-test", currency: "INR")
    }

    func verifyRazorpayPayment(_ request: PaymentVerificationRequest) async throws {
        verifyCalls.append(request)
        if verifyFailuresRemaining > 0 {
            verifyFailuresRemaining -= 1
            throw AppError.message("verify timeout")
        }
    }

    func verifyRazorpayGroupPayment(_ request: GroupPaymentVerificationRequest) async throws {
        groupVerifyCalls.append(request)
        if verifyFailuresRemaining > 0 {
            verifyFailuresRemaining -= 1
            throw AppError.message("verify timeout")
        }
    }
}

final class FakeCart: CartRepository, @unchecked Sendable {
    var pushCount = 0
    var clearCount = 0
    var cart: Cart?
    var addRequests: [CartAddRequest] = []
    var replaceRequests: [CartAddRequest] = []
    var addError: Error?
    var legacyNotice: String?
    /// Legacy opt-in for unit testing `.conflict` mapping in `CartAddFlow`.
    var enforceSingleOutletConflict = false

    func observeCart() -> AsyncStream<Cart?> {
        AsyncStream { $0.finish() }
    }

    func currentCart() async -> Cart? { cart }
    func cartOutletId() async -> String? { cart?.outletId }
    func syncFromBackend() async throws {}

    private func rebuildSnapshot(from lines: [CartItem], primaryOutletId: String, primaryOutletName: String) -> Cart {
        let grouped = Dictionary(grouping: lines, by: \.outletId)
        let orderedKeys = lines.reduce(into: [String]()) { acc, item in
            if !acc.contains(item.outletId) { acc.append(item.outletId) }
        }
        let sections: [CartOutletSection] = orderedKeys.compactMap { oid in
            guard let sectionItems = grouped[oid], !sectionItems.isEmpty else { return nil }
            let totals = CartMath.totals(for: sectionItems)
            let name = sectionItems.first(where: { !$0.outletName.isEmpty })?.outletName
                ?? (oid == primaryOutletId ? primaryOutletName : "Outlet \(oid)")
            return CartOutletSection(
                outletId: oid,
                outletName: name,
                items: sectionItems,
                subtotal: totals.subtotal,
                tax: totals.tax,
                total: totals.total,
                estimatedPrepMinutes: max(5, sectionItems.count * 5)
            )
        }
        return CartMath.snapshot(sections: sections)
    }

    func addItem(_ request: CartAddRequest) async throws -> Cart {
        if let addError { throw addError }
        if enforceSingleOutletConflict, let cart, !cart.isEmpty, cart.outletId != request.foodItem.outletId {
            throw CartError.differentOutlet(outletName: cart.outletName)
        }
        addRequests.append(request)
        let newLine = CartItem(
            id: "line-\(addRequests.count)",
            foodItemId: request.foodItem.id,
            foodName: request.foodItem.name,
            foodImageUrl: request.foodItem.imageUrl,
            outletId: request.foodItem.outletId,
            outletName: request.outletName,
            price: request.foodItem.price,
            quantity: request.quantity,
            selectedCustomizations: request.customizations,
            isVeg: request.foodItem.isVeg,
            specialInstructions: request.specialInstructions
        )
        let updated = rebuildSnapshot(
            from: (cart?.items ?? []) + [newLine],
            primaryOutletId: request.foodItem.outletId,
            primaryOutletName: request.outletName
        )
        cart = updated
        return updated
    }

    func replaceCart(with request: CartAddRequest) async throws -> Cart {
        if let addError { throw addError }
        replaceRequests.append(request)
        let updated = Fixtures.cart(
            outletId: request.foodItem.outletId,
            outletName: request.outletName,
            items: [
                Fixtures.cartItem(
                    id: "replacement",
                    foodItemId: request.foodItem.id,
                    foodName: request.foodItem.name,
                    outletId: request.foodItem.outletId,
                    price: request.foodItem.price,
                    quantity: request.quantity
                )
            ]
        )
        cart = updated
        return updated
    }

    func updateQuantity(cartItemId: String, quantity: Int) async throws -> Cart {
        guard let cart else { throw AppError.message("unimplemented in fake") }
        var lines = cart.items
        guard let idx = lines.firstIndex(where: { $0.id == cartItemId }) else {
            throw CartError.emptyCart
        }
        if quantity <= 0 {
            lines.remove(at: idx)
        } else {
            let old = lines[idx]
            lines[idx] = CartItem(
                id: old.id, foodItemId: old.foodItemId, foodName: old.foodName,
                foodImageUrl: old.foodImageUrl, outletId: old.outletId, price: old.price,
                quantity: min(quantity, CartMath.maxQuantity),
                selectedCustomizations: old.selectedCustomizations, isVeg: old.isVeg,
                specialInstructions: old.specialInstructions
            )
        }
        if lines.isEmpty {
            self.cart = nil
            throw CartError.emptyCart
        }
        let updated = rebuildSnapshot(from: lines, primaryOutletId: cart.outletId, primaryOutletName: cart.outletName)
        self.cart = updated
        return updated
    }

    func removeItem(cartItemId: String) async throws -> Cart {
        guard let cart else { throw CartError.emptyCart }
        let lines = cart.items.filter { $0.id != cartItemId }
        if lines.isEmpty {
            self.cart = nil
            throw CartError.emptyCart
        }
        let updated = rebuildSnapshot(from: lines, primaryOutletId: cart.outletId, primaryOutletName: cart.outletName)
        self.cart = updated
        return updated
    }

    func clearCart() async throws {
        clearCount += 1
        cart = nil
    }

    func clearLocal() async throws { clearCount += 1 }
    func pushToBackend() async throws { pushCount += 1 }
    func takeLegacyCartNotice() async -> String? {
        defer { legacyNotice = nil }
        return legacyNotice
    }
}

@MainActor
final class FakeSheet: PaymentSheetProvider {
    var result: RazorpaySheetResult = .cancelled
    var abandonCount = 0
    private(set) var lastKeyId: String?
    private(set) var lastAmountPaise: Int?
    private(set) var lastCurrency: String?
    private(set) var lastOrderId: String?
    private(set) var lastOutletName: String?
    private(set) var lastEmail: String?
    private(set) var lastPhone: String?
    nonisolated init() {}
    func pay(keyId: String, amountPaise: Int, currency: String, razorpayOrderId: String,
             outletName: String, email: String?, phone: String?) async -> RazorpaySheetResult {
        lastKeyId = keyId
        lastAmountPaise = amountPaise
        lastCurrency = currency
        lastOrderId = razorpayOrderId
        lastOutletName = outletName
        lastEmail = email
        lastPhone = phone
        return result
    }
    func abandon() { abandonCount += 1 }
}

final class StubOutlets: OutletRepository, @unchecked Sendable {
    /// Optional configured outlet (tests that need a loadable detail screen).
    var outletToReturn: Outlet?
    var outletsToReturn: [Outlet] = []
    func observeOutlets() -> AsyncStream<[Outlet]> { AsyncStream { $0.finish() } }
    func refreshOutlets() async throws -> [Outlet] { outletsToReturn }
    func refreshAllOutlets() async throws -> [Outlet] { [] }
    func getOutletById(_ outletId: String) async throws -> Outlet {
        if let outletToReturn { return outletToReturn }
        throw AppError.message("unimplemented in stub")
    }
    func getNearbyOutlets(lat: Double, lng: Double) async throws -> [Outlet] { [] }
}

final class StubFood: FoodRepository, @unchecked Sendable {
    var categorySections: [CategoryOutlet]?
    var categoryError: Error?
    /// Optional configured values (tests that need a loadable detail screen).
    var foodToReturn: FoodItem?
    var menuToReturn: [FoodItem] = []
    /// Search double: results, optional failure, and call recording.
    var searchResults: [FoodItem] = []
    var searchError: Error?
    private(set) var searchCount = 0
    private(set) var searchFilters: [FoodSearchFilter] = []
    /// Discovery doubles.
    var popularToReturn: [FoodItem] = []
    var allFoodToReturn: [FoodItem] = []
    var categoriesToReturn: [FoodCategory] = []

    func searchFood(filter: FoodSearchFilter) async throws -> [FoodItem] {
        searchCount += 1
        searchFilters.append(filter)
        if let searchError { throw searchError }
        return searchResults
    }
    func getFoodById(_ foodId: String) async throws -> FoodItem {
        if let foodToReturn { return foodToReturn }
        throw AppError.message("unimplemented in stub")
    }
    func getMenuByOutlet(_ outletId: String) async throws -> [FoodItem] { menuToReturn }
    func getPopularFood() async throws -> [FoodItem] { popularToReturn }
    func getRecommendedFood() async throws -> [FoodItem] { [] }
    func getAllFood() async throws -> [FoodItem] { allFoodToReturn }
    func getCategories() async throws -> [FoodCategory] { categoriesToReturn }
    func observeFavorites() -> AsyncStream<[FoodItem]> { AsyncStream { $0.finish() } }
    func syncFavorites() async throws -> [FoodItem] { [] }
    func toggleFavorite(foodItemId: String) async throws -> Bool { false }
    func isFavorite(foodItemId: String) async throws -> Bool { false }
    func getVendorFoodItems() async throws -> [FoodItem] { [] }
    func updateFoodAvailability(foodId: String, isAvailable: Bool) async throws {}
    func updateFoodPrice(foodId: String, price: Double) async throws {}
    func updateFoodDiet(foodId: String, isVeg: Bool) async throws {}
    func getOutletsForCategory(_ categoryId: String, categoryName: String) async throws -> [CategoryOutlet] {
        if let categoryError { throw categoryError }
        return categorySections ?? []
    }
}

final class StubNotifications: NotificationRepository, @unchecked Sendable {
    func observeNotifications() -> AsyncStream<[AppNotification]> { AsyncStream { $0.finish() } }
    func refreshNotifications() async throws -> [AppNotification] { [] }
    func unreadCount() async -> Int { 0 }
    func markAsRead(_ notificationId: String) async throws {}
}

final class StubAdmin: AdminRepository, @unchecked Sendable {
    func getSystemStats() async throws -> SystemStats {
        throw AppError.message("unimplemented in stub")
    }
    func toggleOutletStatus(outletId: String, isOpen: Bool) async throws {}
}

// MARK: - Domain fixture builders

nonisolated enum Fixtures {
    static func cartItem(
        id: String = "line-1",
        foodItemId: String = "food-1",
        foodName: String = "Masala Dosa",
        outletId: String = "outlet-1",
        price: Double = 100,
        quantity: Int = 1
    ) -> CartItem {
        CartItem(
            id: id, foodItemId: foodItemId, foodName: foodName,
            foodImageUrl: nil, outletId: outletId, price: price,
            quantity: quantity, selectedCustomizations: [], isVeg: true,
            specialInstructions: nil
        )
    }

    static func cart(
        outletId: String = "outlet-1",
        outletName: String = "Java Green",
        items: [CartItem]? = nil
    ) -> Cart {
        let lines = items ?? [cartItem(outletId: outletId)]
        let subtotal = lines.reduce(0) { $0 + $1.price * Double($1.quantity) }
        let tax = (subtotal * 0.05 * 100).rounded() / 100
        return Cart(
            outletId: outletId, outletName: outletName, items: lines,
            subtotal: subtotal, tax: tax, total: subtotal + tax,
            estimatedPrepMinutes: 10
        )
    }

    static func slot(
        id: String = "slot-1",
        outletId: String = "outlet-1",
        startTime: String = "12:30",
        endTime: String = "12:40",
        date: String = "2026-09-15",
        status: SlotStatus = .available
    ) -> PickupSlot {
        PickupSlot(
            id: id, outletId: outletId, startTime: startTime,
            endTime: endTime, date: date, capacity: 10,
            bookedCount: 0, status: status
        )
    }

    static func foodItem(
        id: String = "food-1",
        name: String = "Masala Dosa",
        outletId: String = "outlet-1",
        outletName: String = "Java Green",
        price: Double = 100,
        isAvailable: Bool = true,
        customizations: [FoodCustomization] = [],
        category: String = "South Indian",
        totalReviews: Int = 10,
        rating: Double = 4.5,
        isPopular: Bool = false,
        isRecommended: Bool = false
    ) -> FoodItem {
        FoodItem(
            id: id, name: name, description: "", imageUrl: nil, price: price,
            outletId: outletId, outletName: outletName, category: category,
            isVeg: true, isAvailable: isAvailable, prepTimeMinutes: 10,
            rating: rating, totalReviews: totalReviews, ingredients: [],
            customizations: customizations, tags: [], calories: nil,
            isPopular: isPopular, isRecommended: isRecommended
        )
    }

    static func outlet(
        id: String = "outlet-1",
        name: String = "Java Green",
        rating: Double = 4.5,
        totalReviews: Int = 10,
        isOpen: Bool = true,
        isActive: Bool = true
    ) -> Outlet {
        Outlet(
            id: id, name: name, description: "Campus canteen",
            imageUrl: nil,
            location: OutletLocation(
                building: "Main Block", floor: "1", description: "",
                latitude: nil, longitude: nil
            ),
            isOpen: isOpen,
            operatingHours: OperatingHours(
                openTime: "08:00", closeTime: "22:00",
                daysOpen: ["Mon", "Tue", "Wed", "Thu", "Fri"]
            ),
            currentQueueSize: 0, estimatedWaitMinutes: 5,
            categories: [], rating: rating, totalReviews: totalReviews,
            vendorId: "vendor-1", isActive: isActive, phone: nil
        )
    }

    static func orderItem(
        id: String = "item-1",
        foodItemId: String = "food-1",
        foodName: String = "Masala Dosa"
    ) -> OrderItem {
        OrderItem(
            id: id, foodItemId: foodItemId, foodName: foodName,
            foodImageUrl: nil, quantity: 1, unitPrice: 100, totalPrice: 100,
            customizations: [], isVeg: true
        )
    }

    static func order(
        id: String = "order-1",
        outletId: String = "outlet-1",
        outletName: String = "Java Green",
        status: OrderStatus = .pickedUp,
        items: [OrderItem]? = nil
    ) -> Order {
        Order(
            id: id, orderNumber: "GAG-TEST-1", userId: "user-1",
            vendorId: "vendor-1", outletId: outletId, outletName: outletName,
            items: items ?? [orderItem()],
            subtotal: 100, tax: 5, total: 105, status: status,
            pickupSlot: nil, estimatedPrepMinutes: 10, actualPrepMinutes: nil,
            createdAt: "2026-09-15T06:30:00+00:00", placedAt: nil,
            acceptedAt: nil, preparingAt: nil, readyAt: nil,
            pickedUpAt: status == .pickedUp ? "2026-09-15T07:00:00+00:00" : nil,
            cancelledAt: nil, cancellationReason: nil,
            paymentStatus: .paid, paymentMethod: .online,
            specialInstructions: nil, qrToken: nil
        )
    }

    static func foodReview(
        id: String = "review-1",
        foodItemId: String = "food-1",
        orderItemId: String = "item-1",
        rating: Int = 5,
        text: String? = "Great",
        reply: ReviewReply? = nil
    ) -> FoodReview {
        FoodReview(
            id: id, studentId: "student-1", studentName: "Test Student",
            foodItemId: foodItemId, orderId: "order-1",
            orderItemId: orderItemId, rating: rating, reviewText: text,
            isVisible: true, createdAt: "2026-09-15T07:05:00+00:00",
            updatedAt: nil, vendorReply: reply
        )
    }

    static func outletReview(
        id: String = "outlet-review-1",
        outletId: String = "outlet-1",
        orderId: String = "order-1",
        rating: Int = 4,
        text: String? = "Good",
        reply: ReviewReply? = nil
    ) -> OutletReview {
        OutletReview(
            id: id, studentId: "student-1", studentName: "Test Student",
            outletId: outletId, orderId: orderId, rating: rating,
            reviewText: text, isVisible: true,
            createdAt: "2026-09-15T07:05:00+00:00", updatedAt: nil,
            vendorReply: reply
        )
    }
}

// MARK: - Review fake

/// In-memory ReviewRepository double. List calls paginate over the arrays so
/// "load more" behaviour is testable; create/update/delete mutate them and
/// record the calls.
final class FakeReviews: ReviewRepository, @unchecked Sendable {
    var foodReviews: [FoodReview] = []
    var outletReviews: [OutletReview] = []
    var foodReviewByOrderItem: [String: FoodReview] = [:]
    var outletReviewByOrder: [String: OutletReview] = [:]

    var listError: Error?
    var lookupError: Error?
    var createError: Error?
    var updateError: Error?
    var deleteError: Error?

    /// Number of per-order-item / per-order lookups (asserted by prefetch tests).
    private(set) var foodLookupCount = 0
    private(set) var outletLookupCount = 0

    private(set) var createFoodCalls: [(orderId: String, orderItemId: String, foodItemId: String, rating: Int, text: String?)] = []
    private(set) var updateFoodCalls: [(reviewId: String, rating: Int, text: String?)] = []
    private(set) var deletedFoodIds: [String] = []
    private(set) var createOutletCalls: [(outletId: String, orderId: String, rating: Int, text: String?)] = []
    private(set) var updateOutletCalls: [(reviewId: String, rating: Int, text: String?)] = []
    private(set) var deletedOutletIds: [String] = []

    private var nextId = 1

    func getFoodReviews(foodItemId: String, limit: Int, offset: Int) async throws -> ReviewPage<FoodReview> {
        if let listError { throw listError }
        let all = foodReviews.filter { $0.foodItemId == foodItemId }
        return ReviewPage(reviews: Array(all.dropFirst(offset).prefix(limit)), total: all.count)
    }

    func getOutletReviews(outletId: String, limit: Int, offset: Int) async throws -> ReviewPage<OutletReview> {
        if let listError { throw listError }
        let all = outletReviews.filter { $0.outletId == outletId }
        return ReviewPage(reviews: Array(all.dropFirst(offset).prefix(limit)), total: all.count)
    }

    func getFoodReview(orderItemId: String) async throws -> FoodReview? {
        foodLookupCount += 1
        if let lookupError { throw lookupError }
        return foodReviewByOrderItem[orderItemId]
    }

    func getOutletReview(orderId: String) async throws -> OutletReview? {
        outletLookupCount += 1
        if let lookupError { throw lookupError }
        return outletReviewByOrder[orderId]
    }

    @discardableResult
    func createFoodReview(
        orderId: String,
        orderItemId: String,
        foodItemId: String,
        rating: Int,
        reviewText: String?
    ) async throws -> FoodReview {
        if let createError { throw createError }
        createFoodCalls.append((orderId, orderItemId, foodItemId, rating, reviewText))
        let review = FoodReview(
            id: "review-\(nextId)", studentId: "student-1", studentName: "Test Student",
            foodItemId: foodItemId, orderId: orderId, orderItemId: orderItemId,
            rating: rating, reviewText: ReviewRules.normalizedText(reviewText ?? ""),
            isVisible: true, createdAt: "2026-09-15T06:30:00+00:00", updatedAt: nil,
            vendorReply: nil
        )
        nextId += 1
        foodReviews.insert(review, at: 0)
        foodReviewByOrderItem[orderItemId] = review
        return review
    }

    @discardableResult
    func updateFoodReview(reviewId: String, rating: Int, reviewText: String?) async throws -> FoodReview {
        if let updateError { throw updateError }
        updateFoodCalls.append((reviewId, rating, reviewText))
        let existing = foodReviews.first { $0.id == reviewId }
        let updated = FoodReview(
            id: reviewId,
            studentId: existing?.studentId ?? "student-1",
            studentName: existing?.studentName ?? "Test Student",
            foodItemId: existing?.foodItemId ?? "food-1",
            orderId: existing?.orderId ?? "order-1",
            orderItemId: existing?.orderItemId ?? "item-1",
            rating: rating, reviewText: ReviewRules.normalizedText(reviewText ?? ""),
            isVisible: true, createdAt: existing?.createdAt ?? "",
            updatedAt: "2026-09-15T07:00:00+00:00", vendorReply: existing?.vendorReply
        )
        replaceFood(updated)
        return updated
    }

    func deleteFoodReview(reviewId: String) async throws {
        if let deleteError { throw deleteError }
        deletedFoodIds.append(reviewId)
        foodReviews.removeAll { $0.id == reviewId }
        for (key, value) in foodReviewByOrderItem where value.id == reviewId {
            foodReviewByOrderItem[key] = nil
        }
    }

    @discardableResult
    func createOutletReview(
        outletId: String,
        orderId: String,
        rating: Int,
        reviewText: String?
    ) async throws -> OutletReview {
        if let createError { throw createError }
        createOutletCalls.append((outletId, orderId, rating, reviewText))
        let review = OutletReview(
            id: "outlet-review-\(nextId)", studentId: "student-1", studentName: "Test Student",
            outletId: outletId, orderId: orderId, rating: rating,
            reviewText: ReviewRules.normalizedText(reviewText ?? ""),
            isVisible: true, createdAt: "2026-09-15T06:30:00+00:00", updatedAt: nil,
            vendorReply: nil
        )
        nextId += 1
        outletReviews.insert(review, at: 0)
        outletReviewByOrder[orderId] = review
        return review
    }

    @discardableResult
    func updateOutletReview(reviewId: String, rating: Int, reviewText: String?) async throws -> OutletReview {
        if let updateError { throw updateError }
        updateOutletCalls.append((reviewId, rating, reviewText))
        let existing = outletReviews.first { $0.id == reviewId }
        let updated = OutletReview(
            id: reviewId,
            studentId: existing?.studentId ?? "student-1",
            studentName: existing?.studentName ?? "Test Student",
            outletId: existing?.outletId ?? "outlet-1",
            orderId: existing?.orderId ?? "order-1",
            rating: rating, reviewText: ReviewRules.normalizedText(reviewText ?? ""),
            isVisible: true, createdAt: existing?.createdAt ?? "",
            updatedAt: "2026-09-15T07:00:00+00:00", vendorReply: existing?.vendorReply
        )
        outletReviews.removeAll { $0.id == reviewId }
        outletReviews.insert(updated, at: 0)
        if let orderId = existing?.orderId { outletReviewByOrder[orderId] = updated }
        return updated
    }

    func deleteOutletReview(reviewId: String) async throws {
        if let deleteError { throw deleteError }
        deletedOutletIds.append(reviewId)
        outletReviews.removeAll { $0.id == reviewId }
        for (key, value) in outletReviewByOrder where value.id == reviewId {
            outletReviewByOrder[key] = nil
        }
    }

    func getVendorReviews(limit: Int, offset: Int) async throws -> ReviewPage<FoodReview> {
        if let listError { throw listError }
        return ReviewPage(reviews: Array(foodReviews.dropFirst(offset).prefix(limit)), total: foodReviews.count)
    }

    @discardableResult
    func createVendorReply(reviewId: String, vendorId: String, replyText: String) async throws -> ReviewReply {
        let reply = ReviewReply(id: "reply-\(nextId)", vendorId: vendorId, replyText: replyText,
                                createdAt: "2026-09-15T07:00:00+00:00", updatedAt: nil)
        nextId += 1
        if let index = foodReviews.firstIndex(where: { $0.id == reviewId }) {
            let review = foodReviews[index]
            foodReviews[index] = FoodReview(id: review.id, studentId: review.studentId, studentName: review.studentName,
                                            foodItemId: review.foodItemId, orderId: review.orderId, orderItemId: review.orderItemId,
                                            rating: review.rating, reviewText: review.reviewText, isVisible: review.isVisible,
                                            createdAt: review.createdAt, updatedAt: review.updatedAt, vendorReply: reply)
        }
        return reply
    }

    @discardableResult
    func updateVendorReply(replyId: String, replyText: String) async throws -> ReviewReply {
        ReviewReply(id: replyId, vendorId: "vendor-1", replyText: replyText,
                    createdAt: "2026-09-15T07:00:00+00:00", updatedAt: "2026-09-15T07:01:00+00:00")
    }

    func deleteVendorReply(replyId: String) async throws {}

    func getVendorOutletReviews(limit: Int, offset: Int) async throws -> ReviewPage<OutletReview> {
        if let listError { throw listError }
        return ReviewPage(reviews: Array(outletReviews.dropFirst(offset).prefix(limit)), total: outletReviews.count)
    }

    @discardableResult
    func createVendorOutletReply(reviewId: String, vendorId: String, replyText: String) async throws -> ReviewReply {
        ReviewReply(id: "outlet-reply-\(nextId)", vendorId: vendorId, replyText: replyText,
                    createdAt: "2026-09-15T07:00:00+00:00", updatedAt: nil)
    }

    @discardableResult
    func updateVendorOutletReply(replyId: String, replyText: String) async throws -> ReviewReply {
        ReviewReply(id: replyId, vendorId: "vendor-1", replyText: replyText,
                    createdAt: "2026-09-15T07:00:00+00:00", updatedAt: "2026-09-15T07:01:00+00:00")
    }

    func deleteVendorOutletReply(replyId: String) async throws {}

    private func replaceFood(_ review: FoodReview) {
        foodReviews.removeAll { $0.id == review.id }
        foodReviews.insert(review, at: 0)
        foodReviewByOrderItem[review.orderItemId] = review
    }
}

// MARK: - Repository factory

/// A `DefaultAppRepository` wired with fakes, plus handles to the fakes for
/// assertions. Prefer this over hand-rolling repositories in new tests.
final class FakeCartIntelligence: CartIntelligenceRepository, @unchecked Sendable {
    var recommendationsToReturn: [CartRecommendation] = []
    var rewardTiersToReturn: [CartRewardTier] = []
    var availabilityOverride: Cart?
    private(set) var loggedEvents: [CartAnalyticsEventPayload] = []

    func fetchRecommendations(for cart: Cart, limit: Int) async -> [CartRecommendation] {
        let inCart = Set(cart.items.map(\.foodItemId))
        return Array(
            recommendationsToReturn
                .filter { !inCart.contains($0.foodItemId) && $0.isAvailable && $0.isOutletOpen }
                .prefix(limit)
        )
    }

    func buildFrequentlyBoughtTogetherBundles(
        for cart: Cart,
        recommendations: [CartRecommendation]
    ) -> [CartBundle] {
        SupabaseCartIntelligenceRepository(food: StubFood(), outlets: StubOutlets())
            .buildFrequentlyBoughtTogetherBundles(for: cart, recommendations: recommendations)
    }

    func fetchRewardTiers() async -> [CartRewardTier] { rewardTiersToReturn }

    func evaluateCartAvailability(cart: Cart) async -> Cart {
        availabilityOverride ?? cart
    }

    func logEvent(_ payload: CartAnalyticsEventPayload) async {
        loggedEvents.append(payload)
    }

    func fetchConversionMetrics(days: Int) async throws -> CartConversionMetrics {
        try await NoopCartIntelligenceRepository().fetchConversionMetrics(days: days)
    }
}

struct FakeRepositorySet {
    let repository: DefaultAppRepository
    let orders: FakeOrders
    let payments: FakePayments
    let cart: FakeCart
    let sheet: FakeSheet
    let reviews: FakeReviews
    let cartIntelligence: FakeCartIntelligence
}

@MainActor
func makeFakeRepositories() -> FakeRepositorySet {
    let orders = FakeOrders()
    let payments = FakePayments()
    let cart = FakeCart()
    let sheet = FakeSheet()
    let reviews = FakeReviews()
    let cartIntelligence = FakeCartIntelligence()
    let repository = DefaultAppRepository(
        outlets: StubOutlets(), food: StubFood(), cart: cart,
        orders: orders, notifications: StubNotifications(),
        payments: payments, admin: StubAdmin(), reviews: reviews,
        cartIntelligence: cartIntelligence
    )
    return FakeRepositorySet(
        repository: repository, orders: orders,
        payments: payments, cart: cart, sheet: sheet, reviews: reviews,
        cartIntelligence: cartIntelligence
    )
}
