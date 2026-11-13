import XCTest
@testable import Crave_IOS

/// Checkout state-machine tests: payment verification is authoritative, the
/// cart survives until verification, verify-stage failures re-verify the same
/// order (never cancel a possibly-captured order), and pickup slots follow
/// Android's four-day / IST-expiry rules.
@MainActor
final class CheckoutViewModelTests: XCTestCase {
    /// 2026-09-15 12:00 IST (06:30 UTC). Fixed so date/slot logic is stable.
    private let fixedNow = ISO8601DateFormatter().date(from: "2026-09-15T06:30:00Z")!
    private let today = "2026-09-15"
    private var tomorrow: String { "2026-09-16" }

    /// Repository wired to the exact fakes a test configured.
    private func makeRepository(
        orders: FakeOrders,
        payments: FakePayments = FakePayments(),
        cartRepo: FakeCart = FakeCart()
    ) -> DefaultAppRepository {
        DefaultAppRepository(
            outlets: StubOutlets(), food: StubFood(), cart: cartRepo,
            orders: orders, notifications: StubNotifications(),
            payments: payments, admin: StubAdmin(), reviews: FakeReviews()
        )
    }

    private func makeVM(
        orders: FakeOrders? = nil,
        payments: FakePayments? = nil,
        cartRepo: FakeCart? = nil,
        sheet: FakeSheet? = nil,
        slotTimeout: Duration = .seconds(1),
        preselectSlot: Bool = true
    ) async -> (CheckoutViewModel, FakeOrders, FakePayments, FakeCart, FakeSheet) {
        let set = makeFakeRepositories()
        let resolvedOrders = orders ?? set.orders
        let resolvedPayments = payments ?? set.payments
        let resolvedCart = cartRepo ?? set.cart
        let resolvedSheet = sheet ?? set.sheet
        let repo = makeRepository(
            orders: resolvedOrders,
            payments: resolvedPayments,
            cartRepo: resolvedCart
        )
        let now = fixedNow
        let vm = CheckoutViewModel(
            cart: Fixtures.cart(),
            repository: repo,
            sheet: resolvedSheet,
            now: { now },
            slotTimeout: slotTimeout
        )
        // Payment-flow tests need a selectable slot up front; slot-loading
        // tests must start empty so auto-selection is observable.
        if preselectSlot {
            vm.selectSlot(Fixtures.slot(date: today))
        }
        return (vm, resolvedOrders, resolvedPayments, resolvedCart, resolvedSheet)
    }

    func testHappyPathClearsCartOnlyAfterVerification() async {
        let (vm, orders, payments, cartRepo, sheet) = await makeVM()
        sheet.result = .success(paymentId: "pay-1", orderId: "rzp-order-1", signature: "sig")

        await vm.placeOrder()

        if case .success = vm.flowState {} else {
            return XCTFail("expected success, got \(vm.flowState)")
        }
        XCTAssertEqual(orders.placedOrders.count, 1)
        XCTAssertEqual(payments.verifyCalls.count, 1)
        XCTAssertEqual(cartRepo.clearCount, 1, "cart cleared exactly once, after verification")
        XCTAssertEqual(cartRepo.pushCount, 1)
    }

    func testVerifyTimeoutRetryReverifiesSameOrderWithoutCancelling() async {
        let (vm, orders, payments, cartRepo, sheet) = await makeVM()
        sheet.result = .success(paymentId: "pay-1", orderId: "rzp-order-1", signature: "sig")
        payments.verifyFailuresRemaining = 1 // first verify attempt times out

        await vm.placeOrder()

        if case .error = vm.flowState {} else {
            return XCTFail("expected error after failed verify, got \(vm.flowState)")
        }
        XCTAssertEqual(cartRepo.clearCount, 0, "cart must survive failed verification")
        XCTAssertTrue(orders.cancelledIds.isEmpty)

        await vm.retryAfterError() // must re-verify, not cancel + re-place

        if case .success = vm.flowState {} else {
            return XCTFail("expected success after re-verify, got \(vm.flowState)")
        }
        XCTAssertTrue(orders.cancelledIds.isEmpty, "must not cancel a possibly-captured order")
        XCTAssertEqual(orders.placedOrders.count, 1, "must not place a second order")
        XCTAssertEqual(payments.verifyCalls.count, 2)
        XCTAssertEqual(cartRepo.clearCount, 1)
    }

    func testCancelledSheetKeepsOrderAndCart() async {
        let (vm, orders, _, cartRepo, sheet) = await makeVM()
        sheet.result = .cancelled

        await vm.placeOrder()

        if case .paymentCancelled = vm.flowState {} else {
            return XCTFail("expected paymentCancelled, got \(vm.flowState)")
        }
        XCTAssertEqual(orders.placedOrders.count, 1)
        XCTAssertEqual(cartRepo.clearCount, 0)
    }

    func testPlacementGatedBySlot() async {
        let repo = makeFakeRepositories().repository
        let now = fixedNow
        let vm = CheckoutViewModel(
            cart: Fixtures.cart(), repository: repo, sheet: FakeSheet(),
            now: { now }
        )
        XCTAssertFalse(vm.canPlaceOrder, "no slot selected yet")
        vm.selectSlot(Fixtures.slot(date: today))
        XCTAssertTrue(vm.canPlaceOrder)
    }

    func testSlotFromAnotherDateIsRejected() async {
        let (vm, _, _, _, _) = await makeVM(preselectSlot: false)
        vm.selectSlot(Fixtures.slot(date: tomorrow))
        XCTAssertNil(vm.selectedSlot, "a slot from a different date must never be selectable")
        XCTAssertFalse(vm.canPlaceOrder)
    }

    func testMainButtonReverifiesInsteadOfCancellingPaidOrder() async {
        let (vm, orders, payments, _, sheet) = await makeVM()
        sheet.result = .success(paymentId: "pay-1", orderId: "rzp-order-1", signature: "sig")
        payments.verifyFailuresRemaining = 1

        await vm.placeOrder() // verify fails → .error with context retained
        if case .error = vm.flowState {} else {
            return XCTFail("expected error, got \(vm.flowState)")
        }

        await vm.placeOrder() // main button: must re-verify, not cancel + re-place

        if case .success = vm.flowState {} else {
            return XCTFail("expected success, got \(vm.flowState)")
        }
        XCTAssertTrue(orders.cancelledIds.isEmpty, "main button must never cancel a possibly-captured order")
        XCTAssertEqual(orders.placedOrders.count, 1)
        XCTAssertEqual(payments.verifyCalls.count, 2)
    }

    func testCreateFailureKeepsUnpaidOrderAndRetryCancelsIt() async {
        let payments = FakePayments()
        payments.createFailureAtAttempt = 1 // first create fails before any sheet
        let (vm, orders, _, cartRepo, sheet) = await makeVM(payments: payments)
        sheet.result = .success(paymentId: "pay-1", orderId: "rzp-order-1", signature: "sig")

        await vm.placeOrder()

        if case .error(let message) = vm.flowState {
            XCTAssertTrue(message.contains("Payment setup failed"), message)
        } else {
            return XCTFail("expected error, got \(vm.flowState)")
        }
        XCTAssertEqual(orders.placedOrders.count, 1, "unpaid order is kept (Android parity)")
        XCTAssertTrue(orders.cancelledIds.isEmpty)
        XCTAssertEqual(cartRepo.clearCount, 0)

        await vm.retryAfterError() // cancels the stale order, places + verifies fresh

        if case .success = vm.flowState {} else {
            return XCTFail("expected success, got \(vm.flowState)")
        }
        XCTAssertEqual(orders.cancelledIds.count, 1)
        XCTAssertEqual(orders.placedOrders.count, 2)
        XCTAssertEqual(cartRepo.clearCount, 1)
    }

    func testCancelAwaitingPaymentAbandonsHungSheet() async {
        @MainActor
        final class HungSheet: PaymentSheetProvider {
            private(set) var abandoned = false
            func pay(keyId: String, amountPaise: Int, razorpayOrderId: String,
                     outletName: String, email: String?) async -> RazorpaySheetResult {
                // Never resolves until abandoned (killed native sheet).
                while !abandoned { try? await Task.sleep(nanoseconds: 10_000_000) }
                return .cancelled
            }
            func abandon() { abandoned = true }
        }
        let orders = FakeOrders()
        let repo = DefaultAppRepository(
            outlets: StubOutlets(), food: StubFood(), cart: FakeCart(),
            orders: orders, notifications: StubNotifications(),
            payments: FakePayments(), admin: StubAdmin(), reviews: FakeReviews()
        )
        let now = fixedNow
        let cart = Fixtures.cart()
        let hungVM = CheckoutViewModel(
            cart: cart, repository: repo, sheet: HungSheet(),
            now: { now }
        )
        hungVM.selectSlot(Fixtures.slot(date: today))
        let placing = Task { await hungVM.placeOrder() }
        // Wait until the VM reaches awaitingPayment, then cancel.
        for _ in 0..<200 {
            try? await Task.sleep(nanoseconds: 50_000_000)
            if case .awaitingPayment = hungVM.flowState { break }
        }
        if case .awaitingPayment = hungVM.flowState {} else {
            placing.cancel()
            return XCTFail("never reached awaitingPayment, got \(hungVM.flowState)")
        }
        hungVM.cancelAwaitingPayment()
        await placing.value
        if case .paymentCancelled = hungVM.flowState {} else {
            return XCTFail("expected paymentCancelled, got \(hungVM.flowState)")
        }
        XCTAssertTrue(orders.cancelledIds.isEmpty)
    }

    // MARK: - Pickup dates & slots (Android D1–D4 rules)

    func testFourPickupDatesStartToday() {
        let options = CheckoutViewModel.dateOptions(now: fixedNow)
        XCTAssertEqual(options.count, 4)
        XCTAssertEqual(options.map(\.value), [today, tomorrow, "2026-09-17", "2026-09-18"])
        XCTAssertEqual(options[0].label, "Today")
        XCTAssertEqual(options[1].label, "Tomorrow")
    }

    func testExpiredSlotsAreFilteredForTodayOnly() {
        let expired = Fixtures.slot(id: "expired", startTime: "11:45", date: today)
        let valid = Fixtures.slot(id: "valid", startTime: "12:30", date: today)
        let tomorrowSlot = Fixtures.slot(id: "tomorrow", startTime: "09:00", date: tomorrow)

        let filtered = CheckoutViewModel.validSlots(
            [expired, valid, tomorrowSlot], date: today, now: fixedNow
        )
        XCTAssertEqual(filtered.map(\.id), ["valid"])

        let future = CheckoutViewModel.validSlots(
            [tomorrowSlot], date: tomorrow, now: fixedNow
        )
        XCTAssertEqual(future.map(\.id), ["tomorrow"], "future dates keep early slots")
    }

    func testDefaultSlotRespectsLeadTimeAndSkipsFull() {
        let soon = Fixtures.slot(id: "soon", startTime: "12:05", date: today)
        let full = Fixtures.slot(id: "full", startTime: "12:20", date: today, status: .full)
        let good = Fixtures.slot(id: "good", startTime: "12:30", date: today)
        let later = Fixtures.slot(id: "later", startTime: "13:00", date: today)

        let picked = CheckoutViewModel.defaultSlot(
            in: [soon, full, good, later], date: today, now: fixedNow
        )
        XCTAssertEqual(picked?.id, "good")
    }

    func testLoadSlotsAutoSelectsFirstAvailableSlot() async {
        let orders = FakeOrders()
        orders.slotToReturn = Fixtures.slot(id: "auto", startTime: "12:30", date: today)
        let (vm, _, _, _, _) = await makeVM(orders: orders, preselectSlot: false)

        await vm.retrySlots()

        XCTAssertEqual(vm.slots.map(\.id), ["auto"])
        XCTAssertEqual(vm.selectedSlot?.id, "auto")
    }

    func testLoadSlotsDiscardsStaleDateResponse() async {
        let orders = FakeOrders()
        orders.slotDelayNanoseconds = 200_000_000
        orders.slotsByDate = [
            today: [Fixtures.slot(id: "today-slot", date: today)],
            tomorrow: [Fixtures.slot(id: "tomorrow-slot", date: tomorrow)],
        ]
        let repo = makeRepository(orders: orders)
        let now = fixedNow
        let vm = CheckoutViewModel(
            cart: Fixtures.cart(), repository: repo,
            sheet: FakeSheet(), now: { now }
        )

        let first = Task { await vm.loadSlots() }          // today, in flight
        try? await Task.sleep(nanoseconds: 50_000_000)
        let second = Task { await vm.selectDate(tomorrow) } // changes selectedDate mid-flight
        await first.value
        await second.value

        XCTAssertEqual(vm.selectedDate, tomorrow)
        XCTAssertEqual(vm.slots.map(\.id), ["tomorrow-slot"], "stale today response must be discarded")
    }

    func testSlotLoadTimesOutInsteadOfHanging() async {
        let orders = FakeOrders()
        orders.slotDelayNanoseconds = 500_000_000
        orders.slotToReturn = Fixtures.slot(date: today)
        let (vm, _, _, _, _) = await makeVM(orders: orders, slotTimeout: .milliseconds(50))

        await vm.loadSlots()

        guard case .error(let message) = vm.slotsState else {
            return XCTFail("expected timeout error, got \(vm.slotsState)")
        }
        XCTAssertTrue(message.contains("timed out"), message)
    }
}
