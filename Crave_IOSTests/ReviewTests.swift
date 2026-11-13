import XCTest
@testable import Crave_IOS

// MARK: - Rules

@MainActor
final class ReviewRulesTests: XCTestCase {
    func testRatingMustBeBetweenOneAndFive() {
        XCTAssertEqual(ReviewRules.validate(rating: 0, text: ""), "Please select a rating")
        XCTAssertNil(ReviewRules.validate(rating: 1, text: ""))
        XCTAssertNil(ReviewRules.validate(rating: 5, text: ""))
        XCTAssertEqual(ReviewRules.validate(rating: 6, text: ""), "Please select a rating")
    }

    func testTextIsCappedAt2000Characters() {
        let atLimit = String(repeating: "a", count: 2000)
        let overLimit = String(repeating: "a", count: 2001)
        XCTAssertNil(ReviewRules.validate(rating: 4, text: atLimit))
        XCTAssertEqual(
            ReviewRules.validate(rating: 4, text: overLimit),
            "Review must be 2000 characters or fewer"
        )
    }

    func testWhitespaceOnlyTextBecomesNil() {
        XCTAssertNil(ReviewRules.normalizedText("   \n\t "))
        XCTAssertEqual(ReviewRules.normalizedText("  Nice food  "), "Nice food")
    }
}

// MARK: - Composer

@MainActor
final class ReviewComposerViewModelTests: XCTestCase {
    private func makeRepo(reviews: FakeReviews) -> DefaultAppRepository {
        DefaultAppRepository(
            outlets: StubOutlets(), food: StubFood(), cart: FakeCart(),
            orders: FakeOrders(), notifications: StubNotifications(),
            payments: FakePayments(), admin: StubAdmin(), reviews: reviews
        )
    }

    private func foodTarget(existing: ExistingReviewSnapshot?) -> ReviewComposerTarget {
        .food(
            orderId: "order-1",
            orderItemId: "item-1",
            foodItemId: "food-1",
            foodName: "Masala Dosa",
            existing: existing
        )
    }

    func testCannotSubmitWithoutRating() async {
        let reviews = FakeReviews()
        let vm = ReviewComposerViewModel(
            target: foodTarget(existing: nil),
            repository: makeRepo(reviews: reviews)
        )

        XCTAssertFalse(vm.canSubmit)
        let saved = await vm.submit()

        XCTAssertFalse(saved)
        XCTAssertEqual(vm.errorMessage, "Please select a rating")
        XCTAssertTrue(reviews.createFoodCalls.isEmpty)
    }

    func testCreateFoodReviewWhenNoExistingReview() async {
        let reviews = FakeReviews()
        let vm = ReviewComposerViewModel(
            target: foodTarget(existing: nil),
            repository: makeRepo(reviews: reviews)
        )
        vm.rating = 4
        vm.text = "  Loved it  "

        let saved = await vm.submit()

        XCTAssertTrue(saved)
        XCTAssertNil(vm.errorMessage)
        XCTAssertEqual(reviews.createFoodCalls.count, 1)
        XCTAssertEqual(reviews.createFoodCalls.first?.orderItemId, "item-1")
        XCTAssertEqual(reviews.createFoodCalls.first?.foodItemId, "food-1")
        XCTAssertEqual(reviews.createFoodCalls.first?.rating, 4)
        XCTAssertEqual(reviews.createFoodCalls.first?.text, "Loved it")
        XCTAssertTrue(reviews.updateFoodCalls.isEmpty)
    }

    func testUpdateFoodReviewWhenExistingReview() async {
        let reviews = FakeReviews()
        reviews.foodReviews = [Fixtures.foodReview(id: "review-9", rating: 3, text: "Okay")]

        let vm = ReviewComposerViewModel(
            target: foodTarget(existing: ExistingReviewSnapshot(
                id: "review-9", rating: 3, text: "Okay"
            )),
            repository: makeRepo(reviews: reviews)
        )
        XCTAssertTrue(vm.isEditing)
        XCTAssertEqual(vm.rating, 3)
        XCTAssertEqual(vm.text, "Okay")

        vm.rating = 5
        vm.text = "Even better"
        let saved = await vm.submit()

        XCTAssertTrue(saved)
        XCTAssertEqual(reviews.updateFoodCalls.count, 1)
        XCTAssertEqual(reviews.updateFoodCalls.first?.reviewId, "review-9")
        XCTAssertEqual(reviews.updateFoodCalls.first?.rating, 5)
        XCTAssertEqual(reviews.updateFoodCalls.first?.text, "Even better")
        XCTAssertTrue(reviews.createFoodCalls.isEmpty)
    }

    func testOutletReviewCreateAndUpdate() async {
        let reviews = FakeReviews()
        let repo = makeRepo(reviews: reviews)
        let createVM = ReviewComposerViewModel(
            target: .outlet(
                outletId: "outlet-1", orderId: "order-1",
                outletName: "Java Green", existing: nil
            ),
            repository: repo
        )
        createVM.rating = 4
        let created = await createVM.submit()
        XCTAssertTrue(created)
        XCTAssertEqual(reviews.createOutletCalls.count, 1)
        XCTAssertEqual(reviews.createOutletCalls.first?.outletId, "outlet-1")
        XCTAssertEqual(reviews.createOutletCalls.first?.orderId, "order-1")

        let updateVM = ReviewComposerViewModel(
            target: .outlet(
                outletId: "outlet-1", orderId: "order-1",
                outletName: "Java Green",
                existing: ExistingReviewSnapshot(id: "outlet-review-9", rating: 4, text: nil)
            ),
            repository: repo
        )
        updateVM.rating = 2
        updateVM.text = "Not today"
        let updated = await updateVM.submit()
        XCTAssertTrue(updated)
        XCTAssertEqual(reviews.updateOutletCalls.count, 1)
        XCTAssertEqual(reviews.updateOutletCalls.first?.reviewId, "outlet-review-9")
        XCTAssertEqual(reviews.updateOutletCalls.first?.rating, 2)
        XCTAssertEqual(reviews.createOutletCalls.count, 1, "create call count unchanged")
    }

    func testFailureUsesGenericMessage() async {
        let reviews = FakeReviews()
        reviews.createError = AppError.message("row-level security")
        let vm = ReviewComposerViewModel(
            target: foodTarget(existing: nil),
            repository: makeRepo(reviews: reviews)
        )
        vm.rating = 5

        let saved = await vm.submit()

        XCTAssertFalse(saved)
        // Raw backend errors must never reach the student.
        XCTAssertEqual(vm.errorMessage, "Unable to submit your review.")
    }
}

// MARK: - Page + display mapping

@MainActor
final class ReviewPageTests: XCTestCase {
    func testHasMoreOnlyWhenServerTotalExceedsPage() {
        XCTAssertTrue(ReviewPage(reviews: [Fixtures.foodReview()], total: 2).hasMore)
        XCTAssertFalse(ReviewPage(reviews: [Fixtures.foodReview()], total: 1).hasMore)
        XCTAssertFalse(ReviewPage<FoodReview>.empty.hasMore)
    }

    func testDisplayTrimsTextAndKeepsVendorReply() {
        let reply = ReviewReply(
            id: "reply-1", vendorId: "vendor-1", replyText: "  Thanks!  ",
            createdAt: "", updatedAt: nil
        )
        let display = Fixtures.foodReview(text: "  Nice  ", reply: reply).display

        XCTAssertEqual(display.author, "Test Student")
        XCTAssertEqual(display.text, "Nice")
        XCTAssertEqual(display.vendorReply, "Thanks!")
        XCTAssertEqual(display.rating, 5)
    }

    func testDisplayTreatsBlankTextAsNil() {
        let display = Fixtures.outletReview(text: "   ").display
        XCTAssertNil(display.text)
        XCTAssertNil(display.vendorReply)
    }
}

// MARK: - Screen loading

@MainActor
final class ReviewLoadingTests: XCTestCase {
    private func makeRepo(
        food: StubFood = StubFood(),
        outlets: StubOutlets = StubOutlets(),
        orders: FakeOrders = FakeOrders(),
        reviews: FakeReviews = FakeReviews()
    ) -> DefaultAppRepository {
        DefaultAppRepository(
            outlets: outlets, food: food, cart: FakeCart(),
            orders: orders, notifications: StubNotifications(),
            payments: FakePayments(), admin: StubAdmin(), reviews: reviews
        )
    }

    func testFoodDetailLoadsFirst20VisibleReviews() async {
        let food = StubFood()
        food.foodToReturn = Fixtures.foodItem(id: "food-1")
        let reviews = FakeReviews()
        reviews.foodReviews = (1...25).map { index in
            Fixtures.foodReview(id: "review-\(index)")
        }

        let vm = FoodDetailViewModel(
            foodId: "food-1", repository: makeRepo(food: food, reviews: reviews)
        )
        await vm.load()

        guard case .loaded(let items) = vm.reviewsState else {
            return XCTFail("expected reviews to load, got \(vm.reviewsState)")
        }
        XCTAssertEqual(FoodDetailViewModel.reviewLimit, 20)
        XCTAssertEqual(items.count, 20)
    }

    func testFoodDetailKeepsDishWhenReviewsFail() async {
        let food = StubFood()
        food.foodToReturn = Fixtures.foodItem(id: "food-1")
        let reviews = FakeReviews()
        reviews.listError = AppError.message("network")

        let vm = FoodDetailViewModel(
            foodId: "food-1", repository: makeRepo(food: food, reviews: reviews)
        )
        await vm.load()

        guard case .loaded(let item) = vm.state else {
            return XCTFail("dish must stay visible")
        }
        XCTAssertEqual(item.id, "food-1")
        XCTAssertEqual(
            vm.reviewsState,
            .error(message: "Reviews are temporarily unavailable.")
        )
    }

    func testOutletDetailLoadsFirst5Reviews() async {
        let outlets = StubOutlets()
        outlets.outletToReturn = Fixtures.outlet(id: "outlet-1")
        let food = StubFood()
        food.menuToReturn = [Fixtures.foodItem()]
        let reviews = FakeReviews()
        reviews.outletReviews = (1...8).map { index in
            Fixtures.outletReview(id: "outlet-review-\(index)")
        }

        let vm = OutletDetailViewModel(
            outletId: "outlet-1",
            repository: makeRepo(food: food, outlets: outlets, reviews: reviews)
        )
        await vm.load()

        guard case .loaded(let items) = vm.reviewsState else {
            return XCTFail("expected reviews to load, got \(vm.reviewsState)")
        }
        XCTAssertEqual(OutletDetailViewModel.reviewLimit, 5)
        XCTAssertEqual(items.count, 5)
    }

    func testOrderDetailSkipsReviewsUntilPickedUp() async {
        let orders = FakeOrders()
        orders.orderToReturn = Fixtures.order(status: .ready)
        let reviews = FakeReviews()
        reviews.foodReviewByOrderItem["item-1"] = Fixtures.foodReview()
        reviews.outletReviewByOrder["order-1"] = Fixtures.outletReview()

        let vm = OrderDetailViewModel(
            orderId: "order-1", repository: makeRepo(orders: orders, reviews: reviews)
        )
        await vm.load()

        XCTAssertEqual(vm.order?.status, .ready)
        XCTAssertFalse(vm.reviewsLoaded)
        XCTAssertTrue(vm.itemReviews.isEmpty)
        XCTAssertNil(vm.outletReview)
        XCTAssertEqual(reviews.foodLookupCount, 0)
        XCTAssertEqual(reviews.outletLookupCount, 0)
    }

    func testOrderDetailPrefetchesItemAndOutletReviewsAfterPickup() async {
        let orders = FakeOrders()
        orders.orderToReturn = Fixtures.order(
            status: .pickedUp,
            items: [
                Fixtures.orderItem(id: "item-1", foodItemId: "food-1"),
                Fixtures.orderItem(id: "item-2", foodItemId: "food-2")
            ]
        )
        let reviews = FakeReviews()
        reviews.foodReviewByOrderItem["item-2"] = Fixtures.foodReview(
            id: "review-2", foodItemId: "food-2", orderItemId: "item-2"
        )
        reviews.outletReviewByOrder["order-1"] = Fixtures.outletReview()

        let vm = OrderDetailViewModel(
            orderId: "order-1", repository: makeRepo(orders: orders, reviews: reviews)
        )
        await vm.load()

        XCTAssertTrue(vm.reviewsLoaded)
        XCTAssertEqual(vm.itemReviews.count, 1)
        XCTAssertNotNil(vm.itemReviews["item-2"])
        XCTAssertNil(vm.itemReviews["item-1"])
        XCTAssertEqual(vm.outletReview?.id, "outlet-review-1")
        XCTAssertEqual(reviews.foodLookupCount, 2)
        XCTAssertEqual(reviews.outletLookupCount, 1)
    }

    func testRefreshReviewsPicksUpNewlyCreatedReview() async {
        let orders = FakeOrders()
        orders.orderToReturn = Fixtures.order(status: .pickedUp)
        let reviews = FakeReviews()

        let vm = OrderDetailViewModel(
            orderId: "order-1", repository: makeRepo(orders: orders, reviews: reviews)
        )
        await vm.load()
        XCTAssertNil(vm.itemReviews["item-1"])

        // The composer just saved a row; the screen must show "Edit Review"
        // without a full order reload.
        reviews.foodReviewByOrderItem["item-1"] = Fixtures.foodReview(id: "review-new")
        await vm.refreshReviews()

        XCTAssertEqual(vm.itemReviews["item-1"]?.id, "review-new")
        XCTAssertEqual(reviews.foodLookupCount, 2)
    }
}
