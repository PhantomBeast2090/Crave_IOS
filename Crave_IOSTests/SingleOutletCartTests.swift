import SwiftData
import XCTest
@testable import Crave_IOS

/// Multi-outlet cart behavior & legacy conflict fallback tests.
@MainActor
final class SingleOutletCartTests: XCTestCase {
    func testAddingDifferentOutletMergesSectionsWithoutConflict() async {
        let cart = FakeCart()
        cart.cart = Fixtures.cart(outletId: "outlet-1", outletName: "Java Green")
        let request = CartAddRequest(
            foodItem: Fixtures.foodItem(id: "food-2", outletId: "outlet-2", outletName: "Biryani House"),
            outletName: "Biryani House"
        )

        let outcome = await CartAddFlow.request(request, repository: cart)

        XCTAssertEqual(outcome, .added)
        XCTAssertEqual(cart.addRequests.count, 1)
        XCTAssertTrue(cart.replaceRequests.isEmpty)
        XCTAssertEqual(cart.cart?.sections.count, 2)
    }

    func testConflictFallbackStillMapsWhenEnforced() async {
        let cart = FakeCart()
        cart.enforceSingleOutletConflict = true
        cart.cart = Fixtures.cart(outletId: "outlet-1", outletName: "Java Green")
        let request = CartAddRequest(
            foodItem: Fixtures.foodItem(id: "food-2", outletId: "outlet-2", outletName: "Biryani House"),
            outletName: "Biryani House"
        )

        let outcome = await CartAddFlow.request(request, repository: cart)

        XCTAssertEqual(outcome, .conflict(existingOutletName: "Java Green"))
        XCTAssertTrue(cart.addRequests.isEmpty)
    }

    func testConfirmReplaceClearsPreviousOutlet() async {
        let cart = FakeCart()
        cart.cart = Fixtures.cart(outletId: "outlet-1", outletName: "Java Green")
        let request = CartAddRequest(
            foodItem: Fixtures.foodItem(id: "food-2", outletId: "outlet-2", outletName: "Biryani House"),
            outletName: "Biryani House"
        )

        let outcome = await CartAddFlow.confirmReplace(request, repository: cart)

        XCTAssertEqual(outcome, .added)
        XCTAssertEqual(cart.replaceRequests.count, 1)
        XCTAssertEqual(cart.cart?.outletId, "outlet-2")
        XCTAssertEqual(cart.cart?.items.count, 1)
    }

    func testAddingSameOutletDoesNotConflict() async {
        let cart = FakeCart()
        cart.cart = Fixtures.cart(outletId: "outlet-1", outletName: "Java Green")
        let request = CartAddRequest(
            foodItem: Fixtures.foodItem(id: "food-2", outletId: "outlet-1", outletName: "Java Green"),
            outletName: "Java Green"
        )

        let outcome = await CartAddFlow.request(request, repository: cart)

        XCTAssertEqual(outcome, .added)
        XCTAssertEqual(cart.addRequests.count, 1)
        XCTAssertTrue(cart.replaceRequests.isEmpty)
    }

    func testRepositoryErrorSurfacesWithoutConflictPrompt() async {
        let cart = FakeCart()
        cart.addError = AppError.message("network down")
        let request = CartAddRequest(foodItem: Fixtures.foodItem(), outletName: "Java Green")

        let outcome = await CartAddFlow.request(request, repository: cart)

        XCTAssertEqual(outcome, .failed(message: "network down"))
    }

    func testLegacyNoticeIsConsumedOnce() async {
        let cart = FakeCart()
        cart.legacyNotice = "Kept Java Green"

        let first = await cart.takeLegacyCartNotice()
        let second = await cart.takeLegacyCartNotice()

        XCTAssertEqual(first, "Kept Java Green")
        XCTAssertNil(second)
    }

    func testSnapshotGroupsMultiOutletLinesIntoOrderedSections() {
        let old = entity(id: "old", outletId: "outlet-1", name: "Java Green", createdAt: Date(timeIntervalSince1970: 0))
        let new = entity(id: "new", outletId: "outlet-2", name: "Biryani House", createdAt: Date())

        let cart = CartSnapshot.make(from: [old, new])

        XCTAssertEqual(cart?.sections.map(\.outletId), ["outlet-1", "outlet-2"])
        XCTAssertEqual(cart?.sections.map(\.outletName), ["Java Green", "Biryani House"])
        XCTAssertEqual(cart?.items.map(\.id), ["old", "new"])
        XCTAssertEqual(cart?.isMultiOutlet, true)
    }

    func testSnapshotFromEmptyStoreIsNil() {
        XCTAssertNil(CartSnapshot.make(from: []))
    }

    private func entity(id: String, outletId: String, name: String, createdAt: Date) -> CartItemEntity {
        let entity = CartItemEntity(
            id: id,
            foodItemId: "food-\(id)",
            foodName: "Dosa",
            foodImageUrl: nil,
            outletId: outletId,
            outletName: name,
            price: 60,
            quantity: 1,
            isVeg: true
        )
        entity.createdAt = createdAt
        return entity
    }
}
