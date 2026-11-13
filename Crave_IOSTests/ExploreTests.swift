import XCTest
@testable import Crave_IOS

/// Waits until the view model leaves `.loading` (results or error), so tests
/// don't depend on the exact debounce duration.
@MainActor
private func waitForSearchResults(_ viewModel: SearchViewModel, timeout: TimeInterval = 2) async {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        switch viewModel.state {
        case .results, .error:
            return
        case .idle, .loading:
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
    }
}

@MainActor
private func waitUntil(
    timeout: TimeInterval = 2,
    _ condition: () -> Bool
) async {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if condition() { return }
        try? await Task.sleep(nanoseconds: 20_000_000)
    }
}

// MARK: - Query gating

@MainActor
final class ExploreSearchGatingTests: XCTestCase {
    private func makeViewModel(_ food: StubFood) -> SearchViewModel {
        SearchViewModel(repository: DefaultAppRepository(
            outlets: StubOutlets(), food: food, cart: FakeCart(),
            orders: FakeOrders(), notifications: StubNotifications(),
            payments: FakePayments(), admin: StubAdmin(), reviews: FakeReviews()
        ))
    }

    func testOneCharacterQueryNeverHitsTheBackend() async {
        let food = StubFood()
        let vm = makeViewModel(food)

        vm.updateQuery("d")
        try? await Task.sleep(nanoseconds: 600_000_000)

        XCTAssertEqual(food.searchCount, 0)
        XCTAssertEqual(vm.state, .idle)
    }

    func testTwoCharacterQuerySearchesAndTrimsWhitespace() async {
        let food = StubFood()
        let item = Fixtures.foodItem()
        food.searchResults = [item]
        let vm = makeViewModel(food)

        vm.updateQuery("  do  ")
        await waitForSearchResults(vm)

        XCTAssertEqual(food.searchCount, 1)
        XCTAssertEqual(food.searchFilters.first?.query, "do")
        XCTAssertEqual(vm.state, .results([item]))
    }

    func testCategorySelectionSearchesEvenWithBlankQuery() async {
        let food = StubFood()
        let vm = makeViewModel(food)

        vm.selectCategory("Biryani")
        await waitForSearchResults(vm)

        XCTAssertEqual(food.searchCount, 1)
        XCTAssertEqual(food.searchFilters.first?.category, "Biryani")
        XCTAssertEqual(food.searchFilters.first?.query, "")
    }

    func testClearingCategoryBrowsesWholeCatalogue() async {
        let food = StubFood()
        let vm = makeViewModel(food)

        vm.selectCategory("Biryani")
        await waitForSearchResults(vm)
        vm.selectCategory(nil)
        await waitUntil { food.searchCount == 2 }

        XCTAssertEqual(food.searchCount, 2)
        XCTAssertNil(food.searchFilters.last?.category)
    }

    func testFilterChangeOnIdleHubDoesNotSearch() async {
        let food = StubFood()
        let vm = makeViewModel(food)

        vm.setVegOnly(true)
        try? await Task.sleep(nanoseconds: 150_000_000)

        XCTAssertEqual(food.searchCount, 0)
        XCTAssertEqual(vm.state, .idle)
        XCTAssertEqual(vm.filter.isVeg, true)
    }

    func testFilterChangeDuringActiveSearchReRuns() async {
        let food = StubFood()
        let vm = makeViewModel(food)

        vm.updateQuery("do")
        await waitForSearchResults(vm)
        vm.setSort(.rating)
        await waitUntil { food.searchCount == 2 }

        XCTAssertEqual(food.searchFilters.last?.sortBy, .rating)
    }

    func testClearFiltersKeepsQueryAndSearches() async {
        let food = StubFood()
        let vm = makeViewModel(food)

        vm.updateQuery("dosa")
        await waitForSearchResults(vm)
        vm.setVegOnly(true)
        await waitUntil { food.searchCount == 2 }
        vm.selectCategory("South Indian")
        await waitUntil { food.searchCount == 3 }
        vm.clearFilters()
        await waitUntil { food.searchCount == 4 }

        XCTAssertNil(vm.filter.isVeg)
        XCTAssertNil(vm.filter.category)
        XCTAssertEqual(vm.filter.sortBy, .relevance)
        XCTAssertEqual(food.searchFilters.last?.query, "dosa")
    }

    func testSearchFailureUsesAndroidCopy() async {
        let food = StubFood()
        food.searchError = AppError.message("row-level security")
        let vm = makeViewModel(food)

        vm.updateQuery("do")
        await waitForSearchResults(vm)

        XCTAssertEqual(vm.state, .error("Couldn't load the menu. Try again."))
    }

    func testChipLabelsReflectFilterState() {
        let vm = makeViewModel(StubFood())
        XCTAssertEqual(vm.foodTypeLabel, "Food Type")
        XCTAssertEqual(vm.priceLabel, "Price")
        XCTAssertFalse(vm.hasActiveFilters)

        vm.setVegOnly(false)
        vm.setMaxPrice(100)
        vm.setSort(.rating)

        XCTAssertEqual(vm.foodTypeLabel, "Non-Veg")
        XCTAssertEqual(vm.priceLabel, "Under ₹100")
        XCTAssertTrue(vm.hasActiveFilters)
    }
}

// MARK: - Discovery hub

@MainActor
final class ExploreDiscoveryTests: XCTestCase {
    private func makeViewModel(_ food: StubFood) -> SearchViewModel {
        SearchViewModel(repository: DefaultAppRepository(
            outlets: StubOutlets(), food: food, cart: FakeCart(),
            orders: FakeOrders(), notifications: StubNotifications(),
            payments: FakePayments(), admin: StubAdmin(), reviews: FakeReviews()
        ))
    }

    func testCampusFavoritesRankingMatchesAndroid() {
        let a = Fixtures.foodItem(id: "a", name: "Alpha", totalReviews: 1, rating: 1, isPopular: true)
        let b = Fixtures.foodItem(id: "b", name: "Beta", totalReviews: 9, rating: 1, isPopular: true)
        let c = Fixtures.foodItem(id: "c", name: "Gamma", totalReviews: 100, rating: 5)
        let d = Fixtures.foodItem(id: "d", name: "Delta", totalReviews: 9, rating: 5, isPopular: true)

        let ranked = SearchViewModel.rankCampusFavorites([a, b, c, d], limit: 8)

        // Popular first → reviews desc → rating desc → name.
        XCTAssertEqual(ranked.map(\.id), ["d", "b", "a", "c"])
    }

    func testCampusFavoritesExcludeUnavailableAndCapAtEight() {
        var items = (1...10).map {
            Fixtures.foodItem(id: "food-\($0)", name: String(format: "Item %02d", $0))
        }
        items.append(Fixtures.foodItem(id: "sold-out", name: "AAA sold out", isAvailable: false))

        let ranked = SearchViewModel.rankCampusFavorites(items, limit: 8)

        XCTAssertEqual(ranked.count, 8)
        XCTAssertFalse(ranked.contains { $0.id == "sold-out" })
    }

    func testPopularFoodDrivesCampusFavouritesAndCategoriesLoad() async {
        let food = StubFood()
        food.popularToReturn = [Fixtures.foodItem(id: "popular")]
        food.allFoodToReturn = [Fixtures.foodItem(id: "all")]
        food.categoriesToReturn = [
            FoodCategory(id: "cat-1", name: "Biryani", emoji: "🍛", imageUrl: nil)
        ]

        let vm = makeViewModel(food)
        await vm.loadDiscovery()

        guard case .loaded(let favorites) = vm.campusFavorites else {
            return XCTFail("expected favourites, got \(vm.campusFavorites)")
        }
        XCTAssertEqual(favorites.map(\.id), ["popular"])
        XCTAssertEqual(food.searchCount, 0, "loading discovery must not search")

        guard case .loaded(let categories) = vm.categories else {
            return XCTFail("expected categories, got \(vm.categories)")
        }
        XCTAssertEqual(categories.map(\.name), ["Biryani"])
    }

    func testFallsBackToAllFoodWhenPopularIsEmpty() async {
        let food = StubFood()
        food.allFoodToReturn = [Fixtures.foodItem(id: "all")]

        let vm = makeViewModel(food)
        await vm.loadDiscovery()

        guard case .loaded(let favorites) = vm.campusFavorites else {
            return XCTFail("expected favourites, got \(vm.campusFavorites)")
        }
        XCTAssertEqual(favorites.map(\.id), ["all"])
    }

    func testEmptyDiscoveryUsesEmptyStates() async {
        let vm = makeViewModel(StubFood())

        await vm.loadDiscovery()

        XCTAssertEqual(vm.categories, .empty)
        XCTAssertEqual(vm.campusFavorites, .empty)
        XCTAssertEqual(vm.state, .idle)
    }

    func testUnavailablePopularItemsNeverSurface() async {
        let food = StubFood()
        food.popularToReturn = [
            Fixtures.foodItem(id: "available"),
            Fixtures.foodItem(id: "unavailable", isAvailable: false)
        ]

        let vm = makeViewModel(food)
        await vm.loadDiscovery()

        guard case .loaded(let favorites) = vm.campusFavorites else {
            return XCTFail("expected favourites, got \(vm.campusFavorites)")
        }
        XCTAssertEqual(favorites.map(\.id), ["available"])
    }
}
