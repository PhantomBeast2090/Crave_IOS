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

// MARK: - Search Query Parser

@MainActor
final class SearchQueryParserTests: XCTestCase {
    private let outlets: [Outlet] = [
        Outlet(
            id: "outlet-ev",
            name: "Evergreen - Java Green Food Court",
            description: "Biryani and rolls",
            imageUrl: nil,
            location: OutletLocation(building: "Java Green", floor: "G", description: "", latitude: nil, longitude: nil),
            isOpen: true,
            operatingHours: OperatingHours(openTime: "08:00", closeTime: "22:00", daysOpen: ["Mon"]),
            currentQueueSize: 2,
            estimatedWaitMinutes: 8,
            categories: ["Biryani", "Rolls"],
            rating: 4.4,
            totalReviews: 120,
            vendorId: "v-1",
            isActive: true,
            phone: nil,
            campusZone: "Java Green"
        ),
        Outlet(
            id: "outlet-bt",
            name: "Butty - The Food Paradise",
            description: "South Indian & Burgers",
            imageUrl: nil,
            location: OutletLocation(building: "Main Block", floor: "1", description: "", latitude: nil, longitude: nil),
            isOpen: true,
            operatingHours: OperatingHours(openTime: "08:00", closeTime: "21:00", daysOpen: ["Mon"]),
            currentQueueSize: 0,
            estimatedWaitMinutes: 5,
            categories: ["Signature Dosa", "Burger"],
            rating: 4.1,
            totalReviews: 40,
            vendorId: "v-2",
            isActive: true,
            phone: nil,
            campusZone: "Main Block"
        ),
    ]

    private let categories: [FoodCategory] = [
        FoodCategory(id: "c1", name: "Biryani", emoji: "🍛", imageUrl: nil),
        FoodCategory(id: "c2", name: "Signature Dosa", emoji: "🥞", imageUrl: nil),
        FoodCategory(id: "c3", name: "ZZ-SYNTH test", emoji: "X", imageUrl: nil),
    ]

    func testExactDishQueryClassifiesAsDish() {
        let parsed = SearchQueryParser.parse("chicken biryani", outlets: outlets, categories: categories)
        XCTAssertEqual(parsed.intent, .dish)
        XCTAssertEqual(parsed.dishSearchTerm, "chicken biryani")
        XCTAssertNil(parsed.extractedVeg)
        XCTAssertNil(parsed.extractedMaxPrice)
        XCTAssertTrue(parsed.matchedOutletIds.isEmpty)
    }

    func testIndianTransliterationsNormalizeCleanly() {
        XCTAssertEqual(
            SearchQueryParser.parse("biriyani", outlets: outlets, categories: categories).canonicalQuery,
            "biryani"
        )
        XCTAssertEqual(
            SearchQueryParser.parse("panner chilly", outlets: outlets, categories: categories).canonicalQuery,
            "paneer chilli"
        )
        XCTAssertEqual(
            SearchQueryParser.parse("dossa", outlets: outlets, categories: categories).canonicalQuery,
            "dosa"
        )
    }

    func testCombinedDishAndOutletQuerySplitsCleanly() {
        let parsed = SearchQueryParser.parse(
            "chicken biryani Java Green",
            outlets: outlets,
            categories: categories
        )
        XCTAssertEqual(parsed.intent, .combined)
        XCTAssertEqual(parsed.dishSearchTerm, "chicken biryani")
        XCTAssertEqual(parsed.matchedOutletIds, ["outlet-ev"])
    }

    func testVegAndPriceConstraintExtraction() {
        let parsed = SearchQueryParser.parse("veg pizza under 150", outlets: outlets, categories: categories)
        XCTAssertEqual(parsed.intent, .combined)
        XCTAssertEqual(parsed.extractedVeg, true)
        XCTAssertEqual(parsed.extractedMaxPrice, 150)
        XCTAssertEqual(parsed.dishSearchTerm, "pizza")
    }

    func testNonVegNeverTriggersVegConstraint() {
        let parsed = SearchQueryParser.parse("non veg rolls below 120", outlets: outlets, categories: categories)
        XCTAssertEqual(parsed.extractedVeg, false)
        XCTAssertEqual(parsed.extractedMaxPrice, 120)
        XCTAssertEqual(parsed.dishSearchTerm, "rolls")
    }

    func testExploratoryNaturalLanguageMappings() {
        let spicy = SearchQueryParser.parse("something spicy", outlets: outlets, categories: categories)
        XCTAssertEqual(spicy.intent, .exploratory)
        XCTAssertTrue(spicy.exploratoryTags.contains("spicy"))
        XCTAssertTrue(spicy.exploratoryKeywords.contains("schezwan"))

        let snacks = SearchQueryParser.parse("quick snacks", outlets: outlets, categories: categories)
        XCTAssertEqual(snacks.intent, .exploratory)
        XCTAssertTrue(snacks.exploratoryTags.contains("quick"))

        let sweet = SearchQueryParser.parse("something sweet", outlets: outlets, categories: categories)
        XCTAssertEqual(sweet.intent, .exploratory)
        XCTAssertTrue(sweet.exploratoryTags.contains("sweet"))
    }

    func testOutletOnlyQueryClassifiesAsOutlet() {
        let parsed = SearchQueryParser.parse("Evergreen", outlets: outlets, categories: categories)
        XCTAssertEqual(parsed.intent, .outlet)
        XCTAssertEqual(parsed.matchedOutletIds, ["outlet-ev"])
        XCTAssertTrue(parsed.dishSearchTerm.isEmpty)
    }
}

// MARK: - Search Ranking Engine

@MainActor
final class SearchRankingEngineTests: XCTestCase {
    private let engine = SearchRankingEngine()

    private func makeOutlet(id: String, name: String, isOpen: Bool = true, rating: Double = 4.2) -> Outlet {
        Outlet(
            id: id,
            name: name,
            description: "Campus stall",
            imageUrl: nil,
            location: OutletLocation(building: "Java Green", floor: "1", description: "", latitude: nil, longitude: nil),
            isOpen: isOpen,
            operatingHours: OperatingHours(openTime: "08:00", closeTime: "22:00", daysOpen: ["Mon"]),
            currentQueueSize: 2,
            estimatedWaitMinutes: 5,
            categories: ["Biryani"],
            rating: rating,
            totalReviews: 20,
            vendorId: "v-1",
            isActive: true,
            phone: nil,
            campusZone: "Java Green"
        )
    }

    private func makeDish(
        id: String,
        name: String,
        outletId: String = "o-1",
        outletName: String = "Evergreen",
        price: Double = 120,
        isVeg: Bool = false,
        isAvailable: Bool = true,
        isPopular: Bool = false,
        category: String = "Biryani"
    ) -> FoodItem {
        FoodItem(
            id: id,
            name: name,
            description: "",
            imageUrl: nil,
            price: price,
            outletId: outletId,
            outletName: outletName,
            category: category,
            isVeg: isVeg,
            isAvailable: isAvailable,
            prepTimeMinutes: 10,
            rating: 4.3,
            totalReviews: 12,
            ingredients: [],
            customizations: [],
            tags: [],
            calories: nil,
            isPopular: isPopular,
            isRecommended: false
        )
    }

    func testExactMatchOutranksHighPopularityPartialMatch() {
        let outlets = [makeOutlet(id: "o-1", name: "Evergreen")]
        let partialPopular = makeDish(id: "partial", name: "Chicken 65 Biryani", isPopular: true)
        let exact = makeDish(id: "exact", name: "Chicken Biryani", isPopular: false)

        let parsed = SearchQueryParser.parse("chicken biryani", outlets: outlets, categories: [])
        let ranked = engine.rankDishes(
            items: [partialPopular, exact],
            outlets: outlets,
            parsed: parsed,
            filter: DishSearchFilterState()
        )

        XCTAssertEqual(ranked.results.map(\.id), ["exact", "partial"])
    }

    func testTypoToleranceFindsDishesForBiriyaniAndPanner() {
        let outlets = [makeOutlet(id: "o-1", name: "Evergreen")]
        let items = [
            makeDish(id: "b1", name: "Chicken Biryani"),
            makeDish(id: "p1", name: "Paneer Butter Masala", isVeg: true, category: "Indian Veg Gravy"),
        ]

        let parsedBiriyani = SearchQueryParser.parse("biriyani", outlets: outlets, categories: [])
        let resBiriyani = engine.rankDishes(items: items, outlets: outlets, parsed: parsedBiriyani, filter: DishSearchFilterState())
        XCTAssertEqual(resBiriyani.results.map(\.id), ["b1"])

        let parsedPanner = SearchQueryParser.parse("panner", outlets: outlets, categories: [])
        let resPanner = engine.rankDishes(items: items, outlets: outlets, parsed: parsedPanner, filter: DishSearchFilterState())
        XCTAssertEqual(resPanner.results.map(\.id), ["p1"])
    }

    func testAvailableAtOpenOutletOutranksClosedOutlet() {
        let openOutlet = makeOutlet(id: "o-open", name: "Open Stall", isOpen: true)
        let closedOutlet = makeOutlet(id: "o-closed", name: "Closed Stall", isOpen: false)
        let dClosed = makeDish(id: "d-closed", name: "Chicken Biryani", outletId: "o-closed", outletName: "Closed Stall")
        let dOpen = makeDish(id: "d-open", name: "Chicken Biryani", outletId: "o-open", outletName: "Open Stall")

        let parsed = SearchQueryParser.parse("chicken biryani", outlets: [openOutlet, closedOutlet], categories: [])
        let ranked = engine.rankDishes(
            items: [dClosed, dOpen],
            outlets: [openOutlet, closedOutlet],
            parsed: parsed,
            filter: DishSearchFilterState()
        )

        XCTAssertEqual(ranked.results.map(\.id), ["d-open", "d-closed"])
    }

    func testOutletRankingPrioritizesOpenMatchedOutletAndCountsMatchingDishes() {
        let classic = makeOutlet(id: "o-ev", name: "Classic Biryani Express", isOpen: true, rating: 4.5)
        let closed = makeOutlet(id: "o-cl", name: "Old Biryani Point", isOpen: false, rating: 4.6)
        let items = [
            makeDish(id: "d1", name: "Chicken Biryani", outletId: "o-ev", outletName: "Classic Biryani Express"),
            makeDish(id: "d2", name: "Mutton Biryani", outletId: "o-ev", outletName: "Classic Biryani Express"),
            makeDish(id: "d3", name: "Egg Biryani", outletId: "o-cl", outletName: "Old Biryani Point"),
        ]

        let parsed = SearchQueryParser.parse("biryani", outlets: [classic, closed], categories: [])
        let ranked = engine.rankOutlets(outlets: [closed, classic], items: items, parsed: parsed, filter: OutletSearchFilterState())

        XCTAssertEqual(ranked.results.first?.id, "o-ev")
        XCTAssertEqual(ranked.results.first?.matchingDishCount, 2)
    }

    func testGroupedAutocompleteExcludesSyntheticCategories() {
        let outlets = [makeOutlet(id: "o-1", name: "Biryani House")]
        let items = [
            makeDish(id: "d1", name: "Chicken Biryani", outletId: "o-1"),
            makeDish(id: "d2", name: "Chicken Biryani", outletId: "o-2"),
        ]
        let cats = [
            FoodCategory(id: "c1", name: "Biryani", emoji: "🍛", imageUrl: nil),
            FoodCategory(id: "c2", name: "ZZ-SYNTH Biryani", emoji: "X", imageUrl: nil),
        ]

        let group = engine.buildSuggestions(query: "biry", items: items, outlets: outlets, categories: cats)
        XCTAssertEqual(group.dishes.count, 1)
        XCTAssertTrue(group.dishes[0].subtitle.contains("2 outlets"))
        XCTAssertEqual(group.outlets.count, 1)
        XCTAssertEqual(group.categories.map(\.title), ["Biryani"])
    }

    func testEmptyRecoveryProvidesDidYouMeanAndAlternatives() {
        let items = [
            makeDish(id: "d1", name: "Chicken Biryani", isPopular: true),
            makeDish(id: "d2", name: "Paneer Tikka", isVeg: true, isPopular: true),
        ]
        let cats = [FoodCategory(id: "c1", name: "Biryani", emoji: "🍛", imageUrl: nil)]
        let parsed = SearchQueryParser.parse("bryani", outlets: [], categories: cats)

        let recovery = engine.buildRecovery(parsed: parsed, items: items, categories: cats)
        XCTAssertFalse(recovery.didYouMean.isEmpty)
        XCTAssertTrue(recovery.didYouMean.contains("Chicken Biryani"))
        XCTAssertFalse(recovery.relatedDishes.isEmpty)
    }

    func testPaginationReturnsDisjointSlices() {
        let outlets = [makeOutlet(id: "o-1", name: "Evergreen")]
        let items = (1...25).map { idx in
            makeDish(id: "id-\(idx)", name: String(format: "Biryani %02d", idx))
        }
        let parsed = SearchQueryParser.parse("biryani", outlets: outlets, categories: [])
        let page0 = engine.rankDishes(items: items, outlets: outlets, parsed: parsed, filter: DishSearchFilterState(), page: 0, pageSize: 10)
        let page1 = engine.rankDishes(items: items, outlets: outlets, parsed: parsed, filter: DishSearchFilterState(), page: 1, pageSize: 10)
        let page2 = engine.rankDishes(items: items, outlets: outlets, parsed: parsed, filter: DishSearchFilterState(), page: 2, pageSize: 10)

        XCTAssertEqual(page0.totalCount, 25)
        XCTAssertEqual(page0.results.count, 10)
        XCTAssertTrue(page0.hasMore)
        XCTAssertEqual(page1.results.count, 10)
        XCTAssertTrue(page1.hasMore)
        XCTAssertEqual(page2.results.count, 5)
        XCTAssertFalse(page2.hasMore)
        XCTAssertTrue(Set(page0.results.map(\.id)).isDisjoint(with: Set(page1.results.map(\.id))))
    }
}

// MARK: - UnifiedSearchViewModel & Repository Tests

@MainActor
private final class RecordingSearchRepository: SearchRepository, @unchecked Sendable {
    var delegate: SearchRepository
    var loggedEvents: [SearchAnalyticsEvent] = []
    var trendingToReturn: [TrendingSearchItem] = []

    init(delegate: SearchRepository) {
        self.delegate = delegate
    }

    func search(
        query: String,
        dishFilter: DishSearchFilterState,
        outletFilter: OutletSearchFilterState,
        dismissedAutoConstraints: Set<String>,
        dishPage: Int,
        outletPage: Int,
        pageSize: Int
    ) async throws -> UnifiedSearchResults {
        try await delegate.search(
            query: query,
            dishFilter: dishFilter,
            outletFilter: outletFilter,
            dismissedAutoConstraints: dismissedAutoConstraints,
            dishPage: dishPage,
            outletPage: outletPage,
            pageSize: pageSize
        )
    }

    func suggestions(for query: String, limit: Int) async throws -> SearchSuggestionGroup {
        try await delegate.suggestions(for: query, limit: limit)
    }

    func trendingSearches(limit: Int) async throws -> [TrendingSearchItem] {
        trendingToReturn
    }

    func personalizedOrderAgain(limit: Int) async throws -> [FoodItem] {
        try await delegate.personalizedOrderAgain(limit: limit)
    }

    func logEvent(_ event: SearchAnalyticsEvent) async {
        loggedEvents.append(event)
    }

    func invalidateCache() async {
        await delegate.invalidateCache()
    }
}

@MainActor
final class UnifiedSearchViewModelTests: XCTestCase {
    private func makeTestEnvironment() -> (
        vm: UnifiedSearchViewModel,
        recorder: RecordingSearchRepository,
        recent: RecentSearchStore
    ) {
        let food = StubFood()
        food.allFoodToReturn = [
            Fixtures.foodItem(id: "d1", name: "Chicken Biryani", outletId: "o1", outletName: "Evergreen", price: 140, isPopular: true),
            Fixtures.foodItem(id: "d2", name: "Paneer Tikka Roll", outletId: "o1", outletName: "Evergreen", price: 110, isPopular: false),
            Fixtures.foodItem(id: "d3", name: "Masala Dosa", outletId: "o2", outletName: "Butty", price: 70, isPopular: true),
        ]
        food.popularToReturn = [food.allFoodToReturn[0], food.allFoodToReturn[2]]
        food.categoriesToReturn = [
            FoodCategory(id: "c1", name: "Biryani", emoji: "🍛", imageUrl: nil),
            FoodCategory(id: "c2", name: "South Indian", emoji: "🥞", imageUrl: nil),
        ]

        let outlets = StubOutlets()
        outlets.outletsToReturn = [
            Fixtures.outlet(id: "o1", name: "Evergreen"),
            Fixtures.outlet(id: "o2", name: "Butty"),
        ]

        let orders = FakeOrders()
        orders.placedOrders = [
            Fixtures.order(
                id: "ord-1",
                outletId: "o2",
                outletName: "Butty",
                items: [Fixtures.orderItem(id: "oi-1", foodItemId: "d3", foodName: "Masala Dosa")]
            )
        ]

        let baseSearch = SupabaseSearchRepository(client: nil, food: food, outlets: outlets, orders: orders)
        let recorder = RecordingSearchRepository(delegate: baseSearch)
        let suiteName = "crave.search.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        let recent = RecentSearchStore(defaults: defaults, storageKey: "recent.test")

        let appRepo = DefaultAppRepository(
            outlets: outlets,
            food: food,
            cart: FakeCart(),
            orders: orders,
            notifications: StubNotifications(),
            payments: FakePayments(),
            admin: StubAdmin(),
            reviews: FakeReviews(),
            search: recorder
        )
        let vm = UnifiedSearchViewModel(
            repository: appRepo,
            recentStore: recent,
            autocompleteDebounceNs: 20_000_000,
            searchDebounceNs: 30_000_000
        )
        return (vm, recorder, recent)
    }

    func testTabSwitchPreservesQueryAndFilters() async {
        let env = makeTestEnvironment()
        await env.vm.submitSearch("Evergreen")
        env.vm.setMaxPrice(150)
        await waitUntil {
            if case .results = env.vm.phase { return true }
            return false
        }

        env.vm.selectTab(.outlets)
        XCTAssertEqual(env.vm.activeTab, .outlets)
        XCTAssertEqual(env.vm.trimmedQuery, "Evergreen")
        XCTAssertEqual(env.vm.dishFilter.maxPrice, 150)

        env.vm.selectTab(.dishes)
        XCTAssertEqual(env.vm.activeTab, .dishes)
        XCTAssertEqual(env.vm.trimmedQuery, "Evergreen")
    }

    func testRecentSearchesPersistDeduplicateAndClear() async {
        let env = makeTestEnvironment()
        await env.vm.submitSearch("biryani")
        await env.vm.submitSearch("dosa")
        await env.vm.submitSearch("Biryani")

        XCTAssertEqual(env.vm.recentSearches, ["Biryani", "dosa"])
        env.vm.removeRecentSearch("dosa")
        XCTAssertEqual(env.vm.recentSearches, ["Biryani"])
        env.vm.clearRecentSearches()
        XCTAssertTrue(env.vm.recentSearches.isEmpty)
    }

    func testTrendingIsNeverFabricatedAndOrderAgainUsesRealHistory() async {
        let env = makeTestEnvironment()
        await env.vm.loadLandingData()

        XCTAssertTrue(env.vm.trendingSearches.isEmpty, "Must not fabricate trending searches when backend returns none")
        XCTAssertEqual(env.vm.orderAgainDishes.map(\.id), ["d3"])
    }

    func testDebounceCancelsSupersededQuery() async {
        let env = makeTestEnvironment()
        env.vm.updateQuery("biryani")
        env.vm.updateQuery("dosa")

        await waitUntil {
            if case .results(let r) = env.vm.phase {
                return r.parsedQuery.rawQuery == "dosa"
            }
            return false
        }

        guard case .results(let results) = env.vm.phase else {
            return XCTFail("Expected results")
        }
        XCTAssertEqual(results.dishes.map(\.id), ["d3"])
    }

    func testMigration019DeclaresAllRequiredSearchPrimitives() throws {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let migrationUrl = repoRoot.appendingPathComponent("supabase/migrations/019_advanced_search_engine.sql")
        let sql = try String(contentsOf: migrationUrl, encoding: .utf8)

        for requiredToken in [
            "pg_trgm",
            "search_synonyms",
            "search_events",
            "search_dishes_v2",
            "search_outlets_v2",
            "get_search_suggestions",
            "get_trending_searches",
            "log_search_event",
            "ENABLE ROW LEVEL SECURITY",
        ] {
            XCTAssertTrue(sql.contains(requiredToken), "Missing SQL token: \(requiredToken)")
        }
    }
}

// MARK: - Outlet Menu Categorizer Tests

@MainActor
final class OutletMenuCategorizerTests: XCTestCase {
    private func dish(
        id: String,
        name: String,
        category: String,
        isVeg: Bool = true,
        isPopular: Bool = false,
        isRecommended: Bool = false
    ) -> FoodItem {
        FoodItem(
            id: id,
            name: name,
            description: "",
            imageUrl: nil,
            price: 120,
            outletId: "o1",
            outletName: "Butty",
            category: category,
            isVeg: isVeg,
            isAvailable: true,
            prepTimeMinutes: 10,
            rating: 0,
            totalReviews: 0,
            ingredients: [],
            customizations: [],
            tags: [],
            calories: nil,
            isPopular: isPopular,
            isRecommended: isRecommended
        )
    }

    func testGroupsCategoriesByCountWithAddOnsLastAndRoutesSynthetic() {
        let menu = [
            dish(id: "1", name: "Mayonnaise", category: "Roll Add-on", isVeg: true),
            dish(id: "2", name: "Cheese Dip", category: "Add-on", isVeg: true),
            dish(id: "3", name: "Chicken Shawarma", category: "Shawarma", isVeg: false),
            dish(id: "4", name: "Spicy Shawarma", category: "Shawarma", isVeg: false),
            dish(id: "5", name: "Peri Shawarma", category: "Shawarma", isVeg: false),
            dish(id: "6", name: "Paneer Tikka", category: "Veg Starter", isVeg: true),
            dish(id: "7", name: "Mystery Snack", category: "ZZ-SYNTH foo", isVeg: true),
        ]

        let sections = OutletMenuCategorizer.sections(from: menu)
        let titles = sections.map(\.title)

        // No Recommended section fabricated when no item is flagged popular/recommended.
        XCTAssertFalse(titles.contains("Recommended for you"))
        XCTAssertEqual(titles.first, "Shawarma")
        XCTAssertTrue(titles.contains("More Dishes"))
        XCTAssertFalse(titles.contains("ZZ-SYNTH foo"))
        // Add-on sections stay at the very bottom.
        XCTAssertEqual(Array(titles.suffix(2)), ["Add-on", "Roll Add-on"])
    }

    func testRecommendedSectionAppearsOnlyWhenFlaggedItemsExist() {
        let menu = [
            dish(id: "1", name: "Chicken Biryani", category: "Biryani", isVeg: false, isPopular: true),
            dish(id: "2", name: "Veg Biryani", category: "Biryani", isVeg: true, isPopular: false),
        ]

        let sections = OutletMenuCategorizer.sections(from: menu)
        XCTAssertEqual(sections.first?.title, "Recommended for you")
        XCTAssertEqual(sections.first?.items.map(\.id), ["1"])
    }

    func testDietFiltersAndSynonymInMenuSearch() {
        let menu = [
            dish(id: "1", name: "Chicken Biryani", category: "Biryani", isVeg: false),
            dish(id: "2", name: "Chicken Cheese Omelette", category: "Bread Omelette", isVeg: false),
            dish(id: "3", name: "Paneer Tikka", category: "Veg Starter", isVeg: true),
        ]

        XCTAssertTrue(OutletMenuCategorizer.hasEggItems(in: menu))

        let vegSections = OutletMenuCategorizer.sections(from: menu, dietFilter: .veg)
        XCTAssertEqual(vegSections.map(\.title), ["Veg Starter"])

        let eggSections = OutletMenuCategorizer.sections(from: menu, dietFilter: .egg)
        XCTAssertEqual(eggSections.map(\.title), ["Bread Omelette"])

        let nonVegSections = OutletMenuCategorizer.sections(from: menu, dietFilter: .nonVeg)
        XCTAssertEqual(Set(nonVegSections.map(\.title)), ["Biryani", "Bread Omelette"])

        let searchSections = OutletMenuCategorizer.sections(from: menu, searchQuery: "biriyani")
        XCTAssertEqual(searchSections.map(\.title), ["Biryani"])
        XCTAssertEqual(searchSections.first?.items.map(\.id), ["1"])
    }
}

// MARK: - Crave Motion & Home Campaign Tests

@MainActor
final class CraveMotionAndHomeTests: XCTestCase {
    func testReduceMotionDisablesStandardAnimations() {
        XCTAssertNil(CraveMotion.resolve(CraveMotion.press, reduceMotion: true))
        XCTAssertNotNil(CraveMotion.resolve(CraveMotion.press, reduceMotion: false))
        XCTAssertEqual(CraveMotion.resolveGentle(CraveMotion.heroEntrance, reduceMotion: true), CraveMotion.reducedFallback)
    }

    func testHomeCampaignPrefersSignatureMealOverPlainDrink() {
        let juice = Fixtures.foodItem(id: "j1", name: "Sweet Lime", category: "Fresh Juice", isPopular: true)
        let biryani = Fixtures.foodItem(id: "b1", name: "Chicken Biryani", category: "Biryani", isPopular: true)
        let picked = HomeCampaignBuilder.featuredSignatureDish(from: [juice, biryani])
        XCTAssertEqual(picked?.id, "b1")
    }

    func testHomeCampaignSlotAdaptsAcrossDaylightAndNightHours() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        let morning = cal.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 8))!
        let lunch = cal.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 13))!
        let evening = cal.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 17))!
        let night = cal.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 22))!

        XCTAssertEqual(HomeCampaignSlot.current(for: morning), .morning)
        XCTAssertEqual(HomeCampaignSlot.current(for: lunch), .lunch)
        XCTAssertEqual(HomeCampaignSlot.current(for: evening), .evening)
        XCTAssertEqual(HomeCampaignSlot.current(for: night), .night)
    }
}

// MARK: - Soft-Depth Elevation & Radius Hierarchy Tests

@MainActor
final class CraveElevationTests: XCTestCase {
    func testElevationLevelsScaleMonotonicallyAcrossPrimaryTiers() {
        XCTAssertEqual(CraveElevationLevel.level0.contactRadius, 0)
        XCTAssertEqual(CraveElevationLevel.level0.ambientRadius, 0)
        XCTAssertEqual(CraveElevationLevel.level0.ambientOpacity, 0)

        XCTAssertLessThan(CraveElevationLevel.level1.ambientRadius, CraveElevationLevel.level2.ambientRadius)
        XCTAssertLessThan(CraveElevationLevel.level2.ambientRadius, CraveElevationLevel.level3.ambientRadius)
        XCTAssertLessThan(CraveElevationLevel.level1.ambientY, CraveElevationLevel.level2.ambientY)
        XCTAssertLessThan(CraveElevationLevel.level2.ambientY, CraveElevationLevel.level3.ambientY)
        XCTAssertLessThan(CraveElevationLevel.level1.contactOpacity, CraveElevationLevel.level3.contactOpacity)

        // Pressed / active state compresses ambient travel while retaining contact grounding.
        XCTAssertGreaterThan(CraveElevationLevel.level4.contactRadius, 0)
        XCTAssertLessThan(CraveElevationLevel.level4.ambientY, CraveElevationLevel.level1.ambientY)
    }

    func testSemanticRadiusHierarchyIncreasesFromControlsToFloatingChrome() {
        XCTAssertLessThan(GagShapes.radiusControl, GagShapes.radiusButton)
        XCTAssertLessThan(GagShapes.radiusButton, GagShapes.radiusCard)
        XCTAssertLessThan(GagShapes.radiusCard, GagShapes.radiusLargeCard)
        XCTAssertLessThan(GagShapes.radiusLargeCard, GagShapes.radiusSheet)
        XCTAssertLessThanOrEqual(GagShapes.radiusSheet, GagShapes.radiusFloatingNav)
    }
}

// MARK: - QuickAdd Stepper Bar State Machine Tests

@MainActor
final class QuickAddStepperTests: XCTestCase {
    func testQuickAddAndDecrementTransitionZeroOneTwoAndBackToZero() async {
        let fakeCart = FakeCart()
        let dish = Fixtures.foodItem(id: "dosa-1", name: "Masala Dosa", outletId: "outlet-1", outletName: "Java Green", price: 70)
        let helper = QuickAddHelper(repository: fakeCart)

        XCTAssertEqual(helper.quantity(for: dish.id), 0)

        helper.quickAdd(dish)
        await waitUntil { helper.quantity(for: dish.id) == 1 }
        XCTAssertEqual(helper.quantity(for: dish.id), 1)

        helper.quickAdd(dish)
        await waitUntil { helper.quantity(for: dish.id) == 2 }
        XCTAssertEqual(helper.quantity(for: dish.id), 2)

        helper.decrement(dish)
        await waitUntil { helper.quantity(for: dish.id) == 1 }
        XCTAssertEqual(helper.quantity(for: dish.id), 1)

        helper.decrement(dish)
        await waitUntil { helper.quantity(for: dish.id) == 0 }
        XCTAssertEqual(helper.quantity(for: dish.id), 0)
        XCTAssertNil(helper.errorMessage)
    }

    func testRequiredCustomizationOpensDetailWhenZeroAndStepsWhenInCart() async {
        let fakeCart = FakeCart()
        let required = FoodCustomization(
            id: "size", name: "Size",
            options: [CustomizationOption(id: "reg", name: "Regular", extraPrice: 0)],
            isRequired: true, maxSelections: 1
        )
        let customizedDish = Fixtures.foodItem(
            id: "biryani-1", name: "Chicken Biryani",
            outletId: "outlet-1", outletName: "Evergreen",
            price: 150, customizations: [required]
        )

        let helper = QuickAddHelper(repository: fakeCart)
        helper.quickAdd(customizedDish)
        XCTAssertEqual(helper.detailItem?.id, customizedDish.id)
        XCTAssertEqual(helper.quantity(for: customizedDish.id), 0)

        // When a cart line already exists for this dish, `+` / `-` steps its quantity directly.
        fakeCart.cart = Fixtures.cart(
            outletId: "outlet-1", outletName: "Evergreen",
            items: [Fixtures.cartItem(id: "line-1", foodItemId: "biryani-1", foodName: "Chicken Biryani", outletId: "outlet-1", price: 150, quantity: 1)]
        )
        let helperWithExisting = QuickAddHelper(repository: fakeCart)
        await waitUntil { helperWithExisting.quantity(for: customizedDish.id) == 1 }

        helperWithExisting.quickAdd(customizedDish)
        await waitUntil { helperWithExisting.quantity(for: customizedDish.id) == 2 }
        XCTAssertEqual(helperWithExisting.quantity(for: customizedDish.id), 2)
    }

    func testDifferentOutletAddsWithoutOverwritingPreviousOutlet() async {
        let fakeCart = FakeCart()
        fakeCart.cart = Fixtures.cart(
            outletId: "outlet-1", outletName: "Java Green",
            items: [Fixtures.cartItem(id: "line-1", foodItemId: "old-item", foodName: "Dosa", outletId: "outlet-1", price: 70, quantity: 1)]
        )
        let otherOutletDish = Fixtures.foodItem(id: "roll-2", name: "Chicken Roll", outletId: "outlet-2", outletName: "Google Food Park", price: 90)
        let helper = QuickAddHelper(repository: fakeCart)
        await waitUntil { helper.quantity(for: "old-item") == 1 }

        helper.quickAdd(otherOutletDish)
        await waitUntil { helper.quantity(for: otherOutletDish.id) == 1 }
        XCTAssertEqual(helper.quantity(for: otherOutletDish.id), 1)
        XCTAssertEqual(helper.quantity(for: "old-item"), 1)
        XCTAssertNil(helper.pendingConflict)
    }
}

