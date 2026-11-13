import XCTest
@testable import Crave_IOS

// MARK: - Address formatting (Android parity)

final class HostelAddressTests: XCTestCase {
    private let complete = HostelAddress(
        hostel: "Krishna Hostel",
        block: "B Block",
        room: "204",
        notes: "Call on arrival"
    )

    func testIncompleteAddressRequiresHostelBlockAndRoom() {
        XCTAssertFalse(HostelAddress().isComplete)
        XCTAssertFalse(HostelAddress(hostel: "Krishna", block: "B", room: " ").isComplete)
        XCTAssertFalse(HostelAddress(hostel: "Krishna", block: " ", room: "204").isComplete)
        XCTAssertFalse(HostelAddress(hostel: " ", block: "B", room: "204").isComplete)
        // Notes alone never complete an address.
        XCTAssertFalse(HostelAddress(hostel: "", block: "", room: "", notes: "Call").isComplete)
        XCTAssertTrue(complete.isComplete)
    }

    func testDisplaySummaryMatchesAndroid() {
        XCTAssertEqual(complete.displaySummary, "Krishna Hostel • B Block • Room 204")
        XCTAssertEqual(HostelAddress().displaySummary, "")
    }

    func testDeliveryInstructionsMatchAndroid() {
        XCTAssertEqual(
            complete.deliveryInstructions(),
            "DELIVERY: Krishna Hostel, B Block, Room 204. Note: Call on arrival"
        )
        let withoutNotes = HostelAddress(
            hostel: "Krishna Hostel", block: "B Block", room: "204"
        )
        XCTAssertEqual(
            withoutNotes.deliveryInstructions(),
            "DELIVERY: Krishna Hostel, B Block, Room 204"
        )
        XCTAssertEqual(HostelAddress().deliveryInstructions(), "")
    }

    func testCombinedInstructionsJoinAddressAndNoteWithPipe() {
        XCTAssertEqual(
            complete.combinedInstructions(with: "Ring the bell"),
            "DELIVERY: Krishna Hostel, B Block, Room 204. Note: Call on arrival | Ring the bell"
        )
        let addressOnly = HostelAddress(hostel: "Krishna", block: "B", room: "204")
        XCTAssertEqual(
            addressOnly.combinedInstructions(with: "   "),
            "DELIVERY: Krishna, B, Room 204"
        )
        // Pickup: no delivery prefix, just the free-text note.
        XCTAssertEqual(HostelAddress().combinedInstructions(with: " Less spicy "), "Less spicy")
        XCTAssertEqual(HostelAddress().combinedInstructions(with: ""), "")
    }

    func testTrimmedNormalisesEveryField() {
        let messy = HostelAddress(
            hostel: "  Krishna Hostel ",
            block: " B Block ",
            room: " 204 ",
            notes: " Call on arrival "
        )
        XCTAssertEqual(
            messy.trimmed(),
            HostelAddress(
                hostel: "Krishna Hostel",
                block: "B Block",
                room: "204",
                notes: "Call on arrival"
            )
        )
    }
}

// MARK: - Persistence (UserDefaults replaces Android DataStore)

@MainActor
final class OrderingModeStoreTests: XCTestCase {
    private func makeDefaults() -> (UserDefaults, String) {
        let suite = "crave.tests.ordering-mode.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (defaults, suite)
    }

    func testDefaultsToPickupWithEmptyAddress() {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = OrderingModeStore(defaults: defaults)

        XCTAssertEqual(store.mode, .pickup)
        XCTAssertEqual(store.hostelAddress, HostelAddress())
    }

    func testModeAndAddressSurviveANewStoreInstance() {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let address = HostelAddress(
            hostel: "Krishna Hostel", block: "B Block", room: "204", notes: "Gate 2"
        )
        let first = OrderingModeStore(defaults: defaults)
        first.setMode(.delivery)
        first.setHostelAddress(address)

        let restored = OrderingModeStore(defaults: defaults)

        XCTAssertEqual(restored.mode, .delivery)
        XCTAssertEqual(restored.hostelAddress, address)
    }

    func testSavingTrimsTheAddress() {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = OrderingModeStore(defaults: defaults)
        store.setHostelAddress(
            HostelAddress(hostel: " Krishna ", block: " B ", room: " 204 ", notes: "")
        )

        XCTAssertEqual(store.hostelAddress.hostel, "Krishna")
        XCTAssertEqual(store.hostelAddress.block, "B")
        XCTAssertEqual(store.hostelAddress.room, "204")
        XCTAssertEqual(OrderingModeStore(defaults: defaults).hostelAddress.room, "204")
    }

    func testUnknownPersistedModeFallsBackToPickup() {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("SOMETHING_ELSE", forKey: "crave.orderingMode")

        XCTAssertEqual(OrderingModeStore(defaults: defaults).mode, .pickup)
    }
}

// MARK: - Checkout delivery gating + instruction composition

@MainActor
final class CheckoutDeliveryTests: XCTestCase {
    /// 2026-09-15 12:00 IST (06:30 UTC), matching the other checkout tests.
    private let fixedNow = ISO8601DateFormatter().date(from: "2026-09-15T06:30:00Z")!
    private let today = "2026-09-15"

    private let completeAddress = HostelAddress(
        hostel: "Krishna Hostel", block: "B Block", room: "204", notes: "Call on arrival"
    )

    private func makeVM(
        mode: OrderingMode,
        address: HostelAddress,
        specialInstructions: String = "",
        preselectSlot: Bool = true
    ) -> (CheckoutViewModel, FakeOrders, FakeCart, FakeSheet) {
        let set = makeFakeRepositories()
        let now = fixedNow
        let vm = CheckoutViewModel(
            cart: Fixtures.cart(),
            repository: set.repository,
            sheet: set.sheet,
            now: { now },
            slotTimeout: .seconds(1),
            orderingMode: mode,
            hostelAddress: address
        )
        if preselectSlot {
            vm.selectSlot(Fixtures.slot(date: today))
        }
        vm.specialInstructions = specialInstructions
        return (vm, set.orders, set.cart, set.sheet)
    }

    func testDeliveryWithoutAddressCannotPlaceAndUsesAndroidCopy() async {
        let (vm, orders, cart, _) = makeVM(mode: .delivery, address: HostelAddress())

        XCTAssertTrue(vm.isDelivery)
        XCTAssertTrue(vm.needsHostelAddress)
        XCTAssertFalse(vm.canPlaceOrder)
        XCTAssertEqual(vm.placeOrderButtonTitle, "Add Hostel Address")

        await vm.placeOrder()

        XCTAssertEqual(
            vm.flowState,
            .error(message: "Please add your hostel delivery address before placing the order.")
        )
        XCTAssertTrue(orders.placeInstructions.isEmpty, "no backend call without an address")
        XCTAssertTrue(orders.placedOrders.isEmpty)
        XCTAssertEqual(cart.pushCount, 0, "cart must not be pushed before validation")
    }

    func testDeliveryPlacesWithComposedInstructions() async {
        let (vm, orders, _, sheet) = makeVM(
            mode: .delivery,
            address: completeAddress,
            specialInstructions: "Ring the bell"
        )
        sheet.result = .success(paymentId: "pay-1", orderId: "rzp-order-1", signature: "sig")

        XCTAssertFalse(vm.needsHostelAddress)
        XCTAssertTrue(vm.canPlaceOrder)
        XCTAssertEqual(vm.placeOrderButtonTitle, "Place Order")

        await vm.placeOrder()

        if case .success = vm.flowState {} else {
            return XCTFail("expected success, got \(vm.flowState)")
        }
        XCTAssertEqual(
            orders.placeInstructions,
            ["DELIVERY: Krishna Hostel, B Block, Room 204. Note: Call on arrival | Ring the bell"]
        )
    }

    func testPickupUsesOnlyTheFreeTextNote() async {
        let (vm, orders, _, sheet) = makeVM(
            mode: .pickup,
            address: completeAddress,
            specialInstructions: " Less spicy "
        )
        sheet.result = .success(paymentId: "pay-1", orderId: "rzp-order-1", signature: "sig")

        XCTAssertFalse(vm.needsHostelAddress)
        await vm.placeOrder()

        XCTAssertEqual(orders.placeInstructions, ["Less spicy"])
    }

    func testSavingTheAddressUnblocksPlacement() async {
        let (vm, orders, _, sheet) = makeVM(mode: .delivery, address: HostelAddress())
        XCTAssertFalse(vm.canPlaceOrder)

        vm.updateHostelAddress(completeAddress)

        XCTAssertFalse(vm.needsHostelAddress)
        XCTAssertTrue(vm.canPlaceOrder)
        XCTAssertEqual(vm.placeOrderButtonTitle, "Place Order")

        sheet.result = .success(paymentId: "pay-1", orderId: "rzp-order-1", signature: "sig")
        await vm.placeOrder()

        XCTAssertEqual(
            orders.placeInstructions,
            ["DELIVERY: Krishna Hostel, B Block, Room 204. Note: Call on arrival"]
        )
    }

    func testDeliveryStillRequiresAPickupSlot() {
        let (vm, _, _, _) = makeVM(
            mode: .delivery,
            address: completeAddress,
            preselectSlot: false
        )

        XCTAssertFalse(vm.canPlaceOrder)
        XCTAssertEqual(vm.placeOrderButtonTitle, "Select a Pickup Slot")
    }

    func testSwitchingToPickupRemovesTheAddressGate() {
        let (vm, _, _, _) = makeVM(mode: .delivery, address: HostelAddress())
        XCTAssertTrue(vm.needsHostelAddress)

        vm.updateOrderingMode(.pickup)

        XCTAssertFalse(vm.isDelivery)
        XCTAssertFalse(vm.needsHostelAddress)
        XCTAssertTrue(vm.canPlaceOrder)
        XCTAssertEqual(vm.placeOrderButtonTitle, "Place Order")
    }
}
