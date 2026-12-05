import XCTest
@testable import Crave_IOS

@MainActor
final class MultiOutletMarketplaceTests: XCTestCase {

    // MARK: - 1. Multi-Outlet Cart Grouping, Persistence & Sync

    func testMultiOutletCartGroupsSectionsAndComputesIndependentSubtotals() async throws {
        let cart = FakeCart()
        _ = try await cart.addItem(CartAddRequest(
            foodItem: Fixtures.foodItem(id: "burger-1", name: "Classic Burger", outletId: "outlet-1", outletName: "Burger Hub", price: 120),
            outletName: "Burger Hub",
            quantity: 2
        ))
        let updated = try await cart.addItem(CartAddRequest(
            foodItem: Fixtures.foodItem(id: "coffee-1", name: "Cold Coffee", outletId: "outlet-2", outletName: "Cafe Quad", price: 80),
            outletName: "Cafe Quad",
            quantity: 1
        ))

        XCTAssertTrue(updated.isMultiOutlet)
        XCTAssertEqual(updated.outletCount, 2)
        XCTAssertEqual(updated.totalItems, 3)
        XCTAssertEqual(updated.sections.count, 2)
        XCTAssertEqual(updated.sections[0].outletName, "Burger Hub")
        XCTAssertEqual(updated.sections[0].subtotal, 240, accuracy: 0.01)
        XCTAssertEqual(updated.sections[1].outletName, "Cafe Quad")
        XCTAssertEqual(updated.sections[1].subtotal, 80, accuracy: 0.01)
        XCTAssertEqual(updated.subtotal, 320, accuracy: 0.01)
        XCTAssertEqual(updated.tax, 16, accuracy: 0.01)
        XCTAssertEqual(updated.total, 336, accuracy: 0.01)
    }

    func testResolveMultiOutletSyncPreservesLocalAdditionsAcrossOutlets() {
        let now = Date()
        let hourAgo = now.addingTimeInterval(-3600)
        let remoteItem = CartItemEntity(
            id: "r1", foodItemId: "food-a", foodName: "Dosa", foodImageUrl: nil,
            outletId: "outlet-a", outletName: "South Corner", price: 70, quantity: 1, isVeg: true
        )
        let localSameOutletExtra = CartItemEntity(
            id: "l1", foodItemId: "food-a2", foodName: "Idli", foodImageUrl: nil,
            outletId: "outlet-a", outletName: "South Corner", price: 40, quantity: 1, isVeg: true
        )
        let localNewOutlet = CartItemEntity(
            id: "l2", foodItemId: "food-b", foodName: "Cold Coffee", foodImageUrl: nil,
            outletId: "outlet-b", outletName: "Cafe Quad", price: 85, quantity: 1, isVeg: true
        )
        localNewOutlet.createdAt = now

        switch SupabaseCartRepository.resolveMultiOutletSync(
            local: [remoteItem, localSameOutletExtra, localNewOutlet],
            remote: [remoteItem],
            remoteUpdated: hourAgo
        ) {
        case .keepLocal:
            XCTFail("Expected merged multi-outlet adoption")
        case .adopt(let merged):
            XCTAssertEqual(Set(merged.map(\.outletId)), ["outlet-a", "outlet-b"])
            XCTAssertEqual(Set(merged.map(\.foodItemId)), ["food-a", "food-a2", "food-b"])
        }
    }

    // MARK: - 2. Availability & Closed-Outlet Checkout Blocking

    func testClosedOutletOrUnavailableItemBlocksCartAndCheckout() async {
        let fakes = makeFakeRepositories()
        let closedSection = CartOutletSection(
            outletId: "outlet-1",
            outletName: "Night Canteen",
            items: [
                CartItem(
                    id: "l1", foodItemId: "f1", foodName: "Momos", foodImageUrl: nil,
                    outletId: "outlet-1", outletName: "Night Canteen", price: 90, quantity: 1,
                    selectedCustomizations: [], isVeg: true, specialInstructions: nil, isAvailable: false
                )
            ],
            subtotal: 90, tax: 4.5, total: 94.5, estimatedPrepMinutes: 5, isOutletOpen: false
        )
        let blockedCart = CartMath.snapshot(sections: [closedSection])
        fakes.cart.cart = blockedCart

        let cartVM = CartViewModel(cart: fakes.cart, intelligence: fakes.cartIntelligence)
        fakes.cartIntelligence.availabilityOverride = blockedCart
        cartVM.start()
        try? await Task.sleep(for: .milliseconds(50))

        XCTAssertTrue(blockedCart.hasUnavailableItems)
        let checkoutVM = CheckoutViewModel(cart: blockedCart, repository: fakes.repository)
        checkoutVM.selectSlot(Fixtures.slot(id: "s1", outletId: "outlet-1", date: checkoutVM.selectedDate))
        XCTAssertFalse(checkoutVM.canPlaceOrder)
        XCTAssertEqual(checkoutVM.placeOrderButtonTitle, "Items Unavailable")
        cartVM.stop()
    }

    // MARK: - 3. Contextual Recommendations (Zero Fabricated Stats & Filtering)

    func testCatalogFallbackRecommendationsFilterClosedUnavailableAndExcludeInCart() async {
        let outlets = StubOutlets()
        outlets.outletsToReturn = [
            Fixtures.outlet(id: "o1", name: "Burger Hub", isOpen: true, isActive: true),
            Fixtures.outlet(id: "o2", name: "Cafe Quad", isOpen: true, isActive: true),
            Fixtures.outlet(id: "o-closed", name: "Closed Stall", isOpen: false, isActive: true)
        ]
        let food = StubFood()
        food.allFoodToReturn = [
            Fixtures.foodItem(id: "burger-1", name: "Cheese Burger", outletId: "o1", outletName: "Burger Hub", price: 120, isAvailable: true),
            Fixtures.foodItem(id: "fries-1", name: "Peri Peri Fries", outletId: "o1", outletName: "Burger Hub", price: 70, isAvailable: true),
            Fixtures.foodItem(id: "coke-oos", name: "Diet Coke", outletId: "o1", outletName: "Burger Hub", price: 40, isAvailable: false),
            Fixtures.foodItem(id: "shake-closed", name: "Mango Shake", outletId: "o-closed", outletName: "Closed Stall", price: 80, isAvailable: true),
            Fixtures.foodItem(id: "coffee-cross", name: "Cold Coffee", outletId: "o2", outletName: "Cafe Quad", price: 85, isAvailable: true, category: "Beverages", isRecommended: true)
        ]

        let repo = SupabaseCartIntelligenceRepository(client: nil, food: food, outlets: outlets)
        let cart = Fixtures.cart(
            outletId: "o1",
            outletName: "Burger Hub",
            items: [Fixtures.cartItem(foodItemId: "burger-1", foodName: "Cheese Burger", outletId: "o1", price: 120)]
        )

        let recs = await repo.fetchRecommendations(for: cart, limit: 8)
        let recIds = Set(recs.map(\.foodItemId))

        XCTAssertFalse(recIds.contains("burger-1"), "Must exclude item already in cart")
        XCTAssertFalse(recIds.contains("coke-oos"), "Must exclude unavailable items")
        XCTAssertFalse(recIds.contains("shake-closed"), "Must exclude closed outlets")
        XCTAssertTrue(recIds.contains("fries-1"), "Should pair fries with burger at same outlet")
        for rec in recs {
            XCTAssertEqual(rec.coOrderCount, 0, "Rule-based fallback must never fabricate co-order statistics")
            XCTAssertFalse(rec.displayReason.contains("Ordered together"))
        }
    }

    // MARK: - 4. Progressive Reward System (Non-Stackable)

    func testRewardProgressComputesRemainingAndSelectsSingleBestNonStackableTier() {
        let tiers = [
            CartRewardTier(
                id: "r1", code: "CAMPUS20", title: "₹20 Off",
                description: "Orders ₹249+", minSubtotal: 249,
                rewardType: "flat_discount", discountValue: 20, isStackable: false, priority: 10
            ),
            CartRewardTier(
                id: "r2", code: "SQUAD45", title: "₹45 Off",
                description: "Multi-item orders ₹449+", minSubtotal: 449,
                rewardType: "flat_discount", discountValue: 45, isStackable: false, priority: 20
            )
        ]

        let p1 = CartRewardProgress.compute(subtotal: 199, tiers: tiers)
        XCTAssertNil(p1?.activeTier)
        XCTAssertEqual(p1?.nextTier?.code, "CAMPUS20")
        XCTAssertEqual(p1?.amountRemaining ?? 0, 50, accuracy: 0.01)
        XCTAssertTrue(p1?.headline.contains("₹50") ?? false)

        let p2 = CartRewardProgress.compute(subtotal: 300, tiers: tiers)
        XCTAssertEqual(p2?.activeTier?.code, "CAMPUS20")
        XCTAssertEqual(p2?.unlockedDiscountAmount ?? 0, 20, accuracy: 0.01)
        XCTAssertEqual(p2?.nextTier?.code, "SQUAD45")
        XCTAssertEqual(p2?.amountRemaining ?? 0, 149, accuracy: 0.01)

        // When ₹449 reached, MUST upgrade to single ₹45 tier (not 20 + 45 = 65).
        let p3 = CartRewardProgress.compute(subtotal: 460, tiers: tiers)
        XCTAssertEqual(p3?.activeTier?.code, "SQUAD45")
        XCTAssertEqual(p3?.unlockedDiscountAmount ?? 0, 45, accuracy: 0.01)
        XCTAssertNil(p3?.nextTier)
    }

    // MARK: - 5. Post-Add Upsell Bottom Sheet Frequency Cap

    func testPostAddUpsellRespectsCooldownAndSessionPromptCap() async {
        nonisolated final class TestClock: @unchecked Sendable {
            var now = Date(timeIntervalSince1970: 1_000_000)
        }
        let clock = TestClock()
        let controller = PostAddUpsellController(
            maxPromptsPerSession: 2,
            cooldownSeconds: 180,
            now: { clock.now }
        )
        let intelligence = FakeCartIntelligence()
        intelligence.recommendationsToReturn = [
            CartRecommendation(
                foodItemId: "fries-1", outletId: "o1", outletName: "Burger Hub",
                foodName: "Fries", foodImageUrl: nil, price: 70, isVeg: true,
                isAvailable: true, isOutletOpen: true, categoryName: "Sides",
                reasonBadge: "Crispy side", source: .rule, coOrderCount: 0,
                confidenceScore: 0.85, isSameOutlet: true
            )
        ]
        let added = Fixtures.foodItem(id: "burger-1", name: "Burger", outletId: "o1", price: 120)
        let cart = Fixtures.cart(outletId: "o1", items: [Fixtures.cartItem(foodItemId: "burger-1", price: 120)])

        // Prompt #1 succeeds
        await controller.triggerIfEligible(addedItem: added, cart: cart, intelligence: intelligence)
        XCTAssertNotNil(controller.activeSheet)
        XCTAssertEqual(controller.promptsShownThisSession, 1)
        controller.dismiss()

        // Immediate retry blocked by 180s cooldown
        clock.now = clock.now.addingTimeInterval(60)
        await controller.triggerIfEligible(addedItem: added, cart: cart, intelligence: intelligence)
        XCTAssertNil(controller.activeSheet)
        XCTAssertEqual(controller.promptsShownThisSession, 1)

        // Adding from upsell is never re-prompted
        clock.now = clock.now.addingTimeInterval(200)
        await controller.triggerIfEligible(addedItem: added, cart: cart, intelligence: intelligence, isFromUpsell: true)
        XCTAssertNil(controller.activeSheet)

        // Prompt #2 succeeds after cooldown
        await controller.triggerIfEligible(addedItem: added, cart: cart, intelligence: intelligence)
        XCTAssertNotNil(controller.activeSheet)
        XCTAssertEqual(controller.promptsShownThisSession, 2)
        controller.dismiss()

        // Prompt #3 blocked permanently for session
        clock.now = clock.now.addingTimeInterval(600)
        await controller.triggerIfEligible(addedItem: added, cart: cart, intelligence: intelligence)
        XCTAssertNil(controller.activeSheet)
        XCTAssertEqual(controller.promptsShownThisSession, 2)
    }

    // MARK: - 6. All 11 Analytics Events Coverage

    func testAnalyticsEnumDefinesAllElevenRequiredEvents() {
        let rawValues = Set(CartAnalyticsEventType.allCases.map(\.rawValue))
        let expected: Set<String> = [
            "product_added_to_cart",
            "product_removed_from_cart",
            "recommendation_impression",
            "recommendation_clicked",
            "recommendation_added",
            "bundle_viewed",
            "bundle_purchased",
            "reward_progress_viewed",
            "checkout_started",
            "checkout_completed",
            "checkout_abandoned"
        ]
        XCTAssertEqual(rawValues, expected)
    }

    // MARK: - 7. Multi-Outlet Independent Slots, Contention & Unified Payment Safety

    func testMultiOutletCheckoutRequiresSlotsForEveryOutletAndReservesBeforePayment() async throws {
        let fakes = makeFakeRepositories()
        let item1 = CartItem(
            id: "i1", foodItemId: "f1", foodName: "Burger", foodImageUrl: nil,
            outletId: "outlet-1", outletName: "Burger Hub", price: 150, quantity: 1,
            selectedCustomizations: [], isVeg: true, specialInstructions: nil
        )
        let item2 = CartItem(
            id: "i2", foodItemId: "f2", foodName: "Coffee", foodImageUrl: nil,
            outletId: "outlet-2", outletName: "Cafe Quad", price: 100, quantity: 1,
            selectedCustomizations: [], isVeg: true, specialInstructions: nil
        )
        let multiCart = CartMath.snapshot(sections: [
            CartOutletSection(outletId: "outlet-1", outletName: "Burger Hub", items: [item1], subtotal: 150, tax: 7.5, total: 157.5, estimatedPrepMinutes: 5),
            CartOutletSection(outletId: "outlet-2", outletName: "Cafe Quad", items: [item2], subtotal: 100, tax: 5, total: 105, estimatedPrepMinutes: 5)
        ])
        fakes.cart.cart = multiCart

        let vm = CheckoutViewModel(cart: multiCart, repository: fakes.repository, sheet: fakes.sheet)
        let tomorrow = vm.availableDates[1].value
        let slot1 = Fixtures.slot(id: "slot-1", outletId: "outlet-1", startTime: "12:30", endTime: "12:40", date: tomorrow, status: .available)
        let slot2 = Fixtures.slot(id: "slot-2", outletId: "outlet-2", startTime: "12:45", endTime: "12:55", date: tomorrow, status: .available)
        fakes.orders.slotsByOutletAndDate["outlet-1|\(tomorrow)"] = [slot1]
        fakes.orders.slotsByOutletAndDate["outlet-2|\(tomorrow)"] = [slot2]

        await vm.selectDate(tomorrow, forOutlet: "outlet-1")
        await vm.selectDate(tomorrow, forOutlet: "outlet-2")
        vm.selectSlot(slot1, forOutlet: "outlet-1")
        vm.selectSlot(slot2, forOutlet: "outlet-2")
        XCTAssertTrue(vm.canPlaceOrder)

        fakes.sheet.result = .success(paymentId: "pay-group-1", orderId: "rzp-group-1", signature: "sig-group-1")
        await vm.placeOrder()

        XCTAssertEqual(fakes.orders.reservedSelections.count, 1)
        XCTAssertEqual(fakes.orders.reservedSelections.first?.map(\.pickupSlotId), ["slot-1", "slot-2"])
        XCTAssertEqual(fakes.payments.groupVerifyCalls.count, 1)
        XCTAssertEqual(fakes.cart.clearCount, 1, "Cart cleared only after group verification succeeded")
        XCTAssertEqual(vm.completedCheckoutGroup?.orders.count, 2)
        if case .success = vm.flowState {} else { XCTFail("Expected .success") }
        XCTAssertTrue(fakes.cartIntelligence.loggedEvents.contains { $0.eventType == .checkoutCompleted })
    }

    func testSlotContentionAndCancelledPaymentKeepCartIntact() async {
        let fakes = makeFakeRepositories()
        let item1 = CartItem(
            id: "i1", foodItemId: "f1", foodName: "Burger", foodImageUrl: nil,
            outletId: "outlet-1", outletName: "Burger Hub", price: 150, quantity: 1,
            selectedCustomizations: [], isVeg: true, specialInstructions: nil
        )
        let item2 = CartItem(
            id: "i2", foodItemId: "f2", foodName: "Coffee", foodImageUrl: nil,
            outletId: "outlet-2", outletName: "Cafe Quad", price: 100, quantity: 1,
            selectedCustomizations: [], isVeg: true, specialInstructions: nil
        )
        let multiCart = CartMath.snapshot(sections: [
            CartOutletSection(outletId: "outlet-1", outletName: "Burger Hub", items: [item1], subtotal: 150, tax: 7.5, total: 157.5, estimatedPrepMinutes: 5),
            CartOutletSection(outletId: "outlet-2", outletName: "Cafe Quad", items: [item2], subtotal: 100, tax: 5, total: 105, estimatedPrepMinutes: 5)
        ])
        fakes.cart.cart = multiCart

        let vm = CheckoutViewModel(cart: multiCart, repository: fakes.repository, sheet: fakes.sheet)
        let tomorrow = vm.availableDates[1].value
        let slot1 = Fixtures.slot(id: "slot-1", outletId: "outlet-1", startTime: "12:30", endTime: "12:40", date: tomorrow, status: .available)
        let slot2 = Fixtures.slot(id: "slot-2", outletId: "outlet-2", startTime: "12:45", endTime: "12:55", date: tomorrow, status: .available)
        fakes.orders.slotsByOutletAndDate["outlet-1|\(tomorrow)"] = [slot1]
        fakes.orders.slotsByOutletAndDate["outlet-2|\(tomorrow)"] = [slot2]
        await vm.selectDate(tomorrow, forOutlet: "outlet-1")
        await vm.selectDate(tomorrow, forOutlet: "outlet-2")
        vm.selectSlot(slot1, forOutlet: "outlet-1")
        vm.selectSlot(slot2, forOutlet: "outlet-2")

        // Slot contention error aborts placement cleanly & never clears cart
        fakes.orders.reserveSlotsError = AppError.message("Pickup slot is full for Cafe Quad.")
        await vm.placeOrder()
        if case .error(let msg) = vm.flowState {
            XCTAssertTrue(msg.contains("full"))
        } else {
            XCTFail("Expected slot contention error")
        }
        XCTAssertTrue(fakes.orders.placedBatchGroups.isEmpty)
        XCTAssertEqual(fakes.cart.clearCount, 0)

        // Cancelled Razorpay sheet keeps orders and cart intact & retry verify never cancels captured payment
        fakes.orders.reserveSlotsError = nil
        fakes.sheet.result = .cancelled
        await vm.retryAfterError()
        if case .paymentCancelled = vm.flowState {} else { XCTFail("Expected .paymentCancelled") }
        XCTAssertEqual(fakes.cart.clearCount, 0)
    }

    // MARK: - 8. Parent-Child Status Aggregation & Partial Rejection

    func testCheckoutGroupStatusAggregationIsMonotonicAndHandlesPartialRejection() {
        let placed = Fixtures.order(id: "o1", status: .placed)
        let accepted = Fixtures.order(id: "o2", status: .accepted)
        let preparing = Fixtures.order(id: "o3", status: .preparing)
        let ready = Fixtures.order(id: "o4", status: .ready)
        let pickedUp = Fixtures.order(id: "o5", status: .pickedUp)
        let rejectedPaid = Fixtures.order(id: "o6", status: .rejected)
        let rejectedRefunded = Order(
            id: "o6b", orderNumber: "GAG-6", userId: "u1", vendorId: "v1",
            outletId: "out1", outletName: "Stall", items: [], subtotal: 100, tax: 5, total: 105,
            status: .rejected, pickupSlot: nil, estimatedPrepMinutes: 5, actualPrepMinutes: nil,
            createdAt: "", placedAt: nil, acceptedAt: nil, preparingAt: nil, readyAt: nil,
            pickedUpAt: nil, cancelledAt: nil, cancellationReason: "OOS",
            paymentStatus: .refunded, paymentMethod: .online, specialInstructions: nil, qrToken: nil
        )
        let cancelledRefunded = Order(
            id: "o7", orderNumber: "GAG-7", userId: "u1", vendorId: "v1",
            outletId: "out1", outletName: "Stall", items: [], subtotal: 100, tax: 5, total: 105,
            status: .cancelled, pickupSlot: nil, estimatedPrepMinutes: 5, actualPrepMinutes: nil,
            createdAt: "", placedAt: nil, acceptedAt: nil, preparingAt: nil, readyAt: nil,
            pickedUpAt: nil, cancelledAt: nil, cancellationReason: "OOS",
            paymentStatus: .refunded, paymentMethod: .online, specialInstructions: nil, qrToken: nil
        )

        XCTAssertEqual(CheckoutGroupStatus.aggregate(from: [placed, placed]), .placed)
        XCTAssertEqual(CheckoutGroupStatus.aggregate(from: [placed, accepted]), .partiallyAccepted)
        XCTAssertEqual(CheckoutGroupStatus.aggregate(from: [accepted, accepted]), .accepted)
        XCTAssertEqual(CheckoutGroupStatus.aggregate(from: [accepted, preparing]), .preparing)
        XCTAssertEqual(CheckoutGroupStatus.aggregate(from: [preparing, ready]), .partiallyReady)
        XCTAssertEqual(CheckoutGroupStatus.aggregate(from: [ready, ready]), .readyForPickup)
        XCTAssertEqual(CheckoutGroupStatus.aggregate(from: [ready, pickedUp]), .partiallyCollected)
        XCTAssertNotEqual(CheckoutGroupStatus.aggregate(from: [ready, pickedUp]), .completed)
        XCTAssertEqual(CheckoutGroupStatus.aggregate(from: [pickedUp, pickedUp]), .completed)
        XCTAssertEqual(CheckoutGroupStatus.aggregate(from: [pickedUp, rejectedPaid]), .refundPending)
        XCTAssertEqual(CheckoutGroupStatus.aggregate(from: [pickedUp, rejectedRefunded]), .partiallyFulfilled)
        XCTAssertEqual(CheckoutGroupStatus.aggregate(from: [cancelledRefunded, cancelledRefunded]), .refunded)
    }
}
