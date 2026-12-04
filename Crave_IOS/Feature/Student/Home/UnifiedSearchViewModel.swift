import Foundation
import Observation

// =============================================================================
// UnifiedSearchViewModel
// Powers both `SearchView` and `ExploreView` with debounced autocomplete,
// query understanding, weighted dish + outlet ranking, 3-mode tab switching
// (`ALL | DISHES | OUTLETS`), pagination, empty-result recovery, and analytics.
// =============================================================================

@MainActor
@Observable
final class UnifiedSearchViewModel {
    enum Phase: Equatable {
        case landing
        case loading
        case results(UnifiedSearchResults)
        case error(String)
    }

    static let minQueryLength = 2
    static let defaultPageSize = 20

    static let rotatingPlaceholders: [String] = [
        "Try 'chicken biryani'",
        "Try 'paneer under 150'",
        "Try 'something spicy'",
        "Try 'Evergreen' or 'Java Green'",
        "Try 'veg snacks' or 'cold coffee'",
    ]

    // MARK: - Observable UI State

    var query: String = ""
    var activeTab: SearchResultTab = .all
    var dishFilter = DishSearchFilterState()
    var outletFilter = OutletSearchFilterState()
    var isEditingSearch: Bool = false

    private(set) var phase: Phase = .landing
    private(set) var suggestions: SearchSuggestionGroup = .empty
    private(set) var recentSearches: [String] = []
    private(set) var trendingSearches: [TrendingSearchItem] = []
    private(set) var popularDishes: [FoodItem] = []
    private(set) var popularOutlets: [Outlet] = []
    private(set) var categories: [FoodCategory] = []
    private(set) var orderAgainDishes: [FoodItem] = []

    private(set) var isLoadingLanding: Bool = false
    private(set) var isLoadingMoreDishes: Bool = false
    private(set) var isLoadingMoreOutlets: Bool = false
    private(set) var dismissedAutoConstraints: Set<String> = []

    private var dishPage = 0
    private var outletPage = 0

    // MARK: - Dependencies & Cancellation State

    private let repository: AppRepository
    private let recentStore: RecentSearchStore
    private let autocompleteDebounceNs: UInt64
    private let searchDebounceNs: UInt64

    private var autocompleteTask: Task<Void, Never>?
    private var autocompleteGeneration = 0
    private var searchTask: Task<Void, Never>?
    private var searchGeneration = 0

    init(
        repository: AppRepository,
        recentStore: RecentSearchStore? = nil,
        autocompleteDebounceNs: UInt64 = 220_000_000,
        searchDebounceNs: UInt64 = 280_000_000
    ) {
        self.repository = repository
        self.recentStore = recentStore ?? RecentSearchStore()
        self.autocompleteDebounceNs = autocompleteDebounceNs
        self.searchDebounceNs = searchDebounceNs
        self.recentSearches = self.recentStore.load()
    }

    // MARK: - Computed Helpers

    var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var hasAnyFilterOrQuery: Bool {
        trimmedQuery.count >= Self.minQueryLength
            || dishFilter.hasActiveFilters
            || outletFilter.hasActiveFilters
    }

    var shouldShowAutocomplete: Bool {
        isEditingSearch && !trimmedQuery.isEmpty && !suggestions.isEmpty
    }

    var foodTypeLabel: String {
        switch dishFilter.isVeg {
        case .none: return "Food Type"
        case .some(true): return "Veg"
        case .some(false): return "Non-Veg"
        }
    }

    var priceLabel: String {
        guard let maxPrice = dishFilter.maxPrice else { return "Price" }
        return "Under ₹\(Int(maxPrice))"
    }

    var hasActiveFilters: Bool {
        dishFilter.hasActiveFilters || outletFilter.hasActiveFilters
    }

    var visibleAutoConstraintPills: [SearchConstraintPill] {
        guard case .results(let results) = phase else { return [] }
        return results.parsedQuery.activeConstraintPills.filter {
            !dismissedAutoConstraints.contains($0.key)
        }
    }

    // MARK: - Landing Discovery Load

    func loadLandingData(forceRefresh: Bool = false) async {
        if forceRefresh {
            await repository.search.invalidateCache()
        }
        isLoadingLanding = true
        recentSearches = recentStore.load()
        defer { isLoadingLanding = false }

        async let fetchedOutlets = try? repository.outlets.refreshOutlets()
        async let fetchedPopular = try? repository.food.getPopularFood()
        async let fetchedAll = try? repository.food.getAllFood()
        async let fetchedCategories = try? repository.food.getCategories()
        async let fetchedTrending = try? repository.search.trendingSearches(limit: 8)
        async let fetchedOrderAgain = try? repository.search.personalizedOrderAgain(limit: 8)

        let (outlets, popular, all, cats, trending, orderAgain) = await (
            fetchedOutlets,
            fetchedPopular,
            fetchedAll,
            fetchedCategories,
            fetchedTrending,
            fetchedOrderAgain
        )

        let activeOutlets = (outlets ?? []).filter(\.isActive)
        self.popularOutlets = activeOutlets.sorted { lhs, rhs in
            if lhs.isOpen != rhs.isOpen { return lhs.isOpen && !rhs.isOpen }
            if lhs.rating != rhs.rating { return lhs.rating > rhs.rating }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }

        let cleanCategories = (cats ?? []).filter { !DishPhotoCatalog.isSyntheticCategory($0.name) }
        self.categories = cleanCategories

        let candidateDishes: [FoodItem]
        if let popular, !popular.isEmpty {
            candidateDishes = popular
        } else {
            candidateDishes = all ?? []
        }
        self.popularDishes = SearchViewModel.rankCampusFavorites(candidateDishes, limit: 8)

        // Never fabricate trending searches — only surface real aggregated backend trends.
        self.trendingSearches = (trending ?? []).filter(\.isRealSearchTrend)
        self.orderAgainDishes = orderAgain ?? []
    }

    // MARK: - Query & Autocomplete

    func updateQuery(_ newValue: String) {
        query = newValue
        dismissedAutoConstraints = []

        autocompleteTask?.cancel()
        searchTask?.cancel()

        let trimmed = trimmedQuery
        if trimmed.isEmpty {
            suggestions = .empty
            if hasAnyFilterOrQuery {
                scheduleSearch(immediate: false)
            } else {
                phase = .landing
            }
            return
        }

        scheduleAutocomplete(for: trimmed)

        if trimmed.count >= Self.minQueryLength || dishFilter.hasActiveFilters || outletFilter.hasActiveFilters {
            scheduleSearch(immediate: false)
        }
    }

    func submitSearch(_ overrideQuery: String? = nil) async {
        if let overrideQuery {
            query = overrideQuery
            dismissedAutoConstraints = []
        }
        isEditingSearch = false
        suggestions = .empty
        autocompleteTask?.cancel()
        searchTask?.cancel()

        let trimmed = trimmedQuery
        guard !trimmed.isEmpty || hasActiveFilters else {
            phase = .landing
            return
        }

        if trimmed.count >= Self.minQueryLength {
            recentSearches = recentStore.record(trimmed)
        }
        await performSearch(force: true)
    }

    func selectRecentSearch(_ term: String) async {
        await submitSearch(term)
    }

    func removeRecentSearch(_ term: String) {
        recentSearches = recentStore.remove(term)
    }

    func clearRecentSearches() {
        recentStore.clearAll()
        recentSearches = []
    }

    func applyDidYouMean(_ term: String) async {
        await submitSearch(term)
    }

    // MARK: - Tabs & Filters (Retain Query & Context)

    func selectTab(_ tab: SearchResultTab) {
        guard activeTab != tab else { return }
        activeTab = tab
        let count: Int
        if case .results(let results) = phase {
            switch tab {
            case .all: count = results.totalDishCount + results.totalOutletCount
            case .dishes: count = results.totalDishCount
            case .outlets: count = results.totalOutletCount
            }
        } else {
            count = 0
        }
        logAnalytics(SearchAnalyticsEvent(
            eventType: .tabSelected,
            query: trimmedQuery,
            activeTab: tab,
            resultCount: count
        ))
    }

    func setVegOnly(_ veg: Bool?) {
        dishFilter.isVeg = veg
        if veg == nil { dismissedAutoConstraints.insert("veg") } else { dismissedAutoConstraints.remove("veg") }
        refreshSearchOnFilterChange()
    }

    func toggleVeg(_ veg: Bool) {
        setVegOnly(dishFilter.isVeg == veg ? nil : veg)
    }

    func setMaxPrice(_ price: Double?) {
        dishFilter.maxPrice = price
        if price == nil { dismissedAutoConstraints.insert("price") } else { dismissedAutoConstraints.remove("price") }
        refreshSearchOnFilterChange()
    }

    func toggleMaxPrice(_ price: Double) {
        setMaxPrice(dishFilter.maxPrice == price ? nil : price)
    }

    func toggleBestseller() {
        dishFilter.bestsellerOnly.toggle()
        refreshSearchOnFilterChange()
    }

    func toggleAvailableOnly() {
        dishFilter.availableOnly.toggle()
        refreshSearchOnFilterChange()
    }

    func selectCategory(_ category: String?) {
        dishFilter.category = category
        outletFilter.category = category
        refreshSearchOnFilterChange()
    }

    func setDishSort(_ sort: DishSortOption) {
        dishFilter.sortBy = sort
        refreshSearchOnFilterChange()
    }

    func toggleOpenOnly() {
        outletFilter.openOnly.toggle()
        refreshSearchOnFilterChange()
    }

    func setOutletMinRating(_ minRating: Double?) {
        outletFilter.minRating = minRating
        refreshSearchOnFilterChange()
    }

    func toggleOutletPopularOnly() {
        outletFilter.popularOnly.toggle()
        refreshSearchOnFilterChange()
    }

    func setOutletSort(_ sort: OutletSortOption) {
        outletFilter.sortBy = sort
        refreshSearchOnFilterChange()
    }

    func dismissAutoConstraint(_ pill: SearchConstraintPill) {
        dismissedAutoConstraints.insert(pill.key)
        refreshSearchOnFilterChange()
    }

    func clearAllFilters() {
        dishFilter.clear()
        outletFilter.clear()
        dismissedAutoConstraints = []
        refreshSearchOnFilterChange()
    }

    func resetToLanding() {
        query = ""
        suggestions = .empty
        isEditingSearch = false
        dishFilter.clear()
        outletFilter.clear()
        dismissedAutoConstraints = []
        autocompleteTask?.cancel()
        searchTask?.cancel()
        phase = .landing
    }

    // MARK: - Pagination

    func loadMoreDishes() async {
        guard case .results(let current) = phase,
              current.hasMoreDishes,
              !isLoadingMoreDishes else { return }

        isLoadingMoreDishes = true
        let nextPage = dishPage + 1
        defer { isLoadingMoreDishes = false }

        do {
            let pageResults = try await repository.search.search(
                query: trimmedQuery,
                dishFilter: dishFilter,
                outletFilter: outletFilter,
                dismissedAutoConstraints: dismissedAutoConstraints,
                dishPage: nextPage,
                outletPage: 0,
                pageSize: Self.defaultPageSize
            )
            dishPage = nextPage
            let merged = UnifiedSearchResults(
                parsedQuery: current.parsedQuery,
                dishes: deduplicateDishes(current.dishes + pageResults.dishes),
                outlets: current.outlets,
                matchingCategories: current.matchingCategories,
                totalDishCount: pageResults.totalDishCount,
                totalOutletCount: current.totalOutletCount,
                hasMoreDishes: pageResults.hasMoreDishes,
                hasMoreOutlets: current.hasMoreOutlets,
                recovery: current.recovery,
                latencyMs: pageResults.latencyMs
            )
            phase = .results(merged)
        } catch {
            // Preserve loaded page smoothly on pagination failure.
        }
    }

    func loadMoreOutlets() async {
        guard case .results(let current) = phase,
              current.hasMoreOutlets,
              !isLoadingMoreOutlets else { return }

        isLoadingMoreOutlets = true
        let nextPage = outletPage + 1
        defer { isLoadingMoreOutlets = false }

        do {
            let pageResults = try await repository.search.search(
                query: trimmedQuery,
                dishFilter: dishFilter,
                outletFilter: outletFilter,
                dismissedAutoConstraints: dismissedAutoConstraints,
                dishPage: 0,
                outletPage: nextPage,
                pageSize: Self.defaultPageSize
            )
            outletPage = nextPage
            let merged = UnifiedSearchResults(
                parsedQuery: current.parsedQuery,
                dishes: current.dishes,
                outlets: deduplicateOutlets(current.outlets + pageResults.outlets),
                matchingCategories: current.matchingCategories,
                totalDishCount: current.totalDishCount,
                totalOutletCount: pageResults.totalOutletCount,
                hasMoreDishes: current.hasMoreDishes,
                hasMoreOutlets: pageResults.hasMoreOutlets,
                recovery: current.recovery,
                latencyMs: pageResults.latencyMs
            )
            phase = .results(merged)
        } catch {
            // Preserve loaded page smoothly on pagination failure.
        }
    }

    // MARK: - Analytics Helpers

    func trackSuggestionSelected(_ suggestion: SearchSuggestion) {
        let entityType: String
        let entityId: String?
        switch suggestion.kind {
        case .dish(let item, _):
            entityType = "dish"
            entityId = item.id
            recentSearches = recentStore.record(item.name)
        case .outlet(let outlet):
            entityType = "outlet"
            entityId = outlet.id
            recentSearches = recentStore.record(outlet.name)
        case .category(let cat, _):
            entityType = "category"
            entityId = cat.id
            recentSearches = recentStore.record(cat.name)
        }

        logAnalytics(SearchAnalyticsEvent(
            eventType: .suggestionSelected,
            query: trimmedQuery,
            activeTab: activeTab,
            selectedEntityType: entityType,
            selectedEntityId: entityId
        ))
    }

    func trackResultClick(entityType: String, entityId: String) {
        logAnalytics(SearchAnalyticsEvent(
            eventType: .resultClicked,
            query: trimmedQuery,
            activeTab: activeTab,
            selectedEntityType: entityType,
            selectedEntityId: entityId
        ))
    }

    func trackAddToCart(foodItemId: String) {
        logAnalytics(SearchAnalyticsEvent(
            eventType: .addToCart,
            query: trimmedQuery,
            activeTab: activeTab,
            selectedEntityType: "dish",
            selectedEntityId: foodItemId
        ))
    }

    // MARK: - Execution Pipeline

    private func refreshSearchOnFilterChange() {
        searchTask?.cancel()
        if !hasAnyFilterOrQuery {
            phase = .landing
            return
        }
        scheduleSearch(immediate: true)
    }

    private func scheduleAutocomplete(for text: String) {
        autocompleteGeneration += 1
        let gen = autocompleteGeneration
        autocompleteTask = Task { [weak self] in
            if let ns = self?.autocompleteDebounceNs, ns > 0 {
                try? await Task.sleep(nanoseconds: ns)
            }
            guard !Task.isCancelled, let self, gen == self.autocompleteGeneration else { return }
            do {
                let group = try await self.repository.search.suggestions(for: text, limit: 12)
                guard !Task.isCancelled, gen == self.autocompleteGeneration else { return }
                self.suggestions = group
            } catch {
                // Keep prior suggestions silent on transient failure.
            }
        }
    }

    private func scheduleSearch(immediate: Bool) {
        searchTask?.cancel()
        searchGeneration += 1
        let gen = searchGeneration

        searchTask = Task { [weak self] in
            if !immediate, let ns = self?.searchDebounceNs, ns > 0 {
                try? await Task.sleep(nanoseconds: ns)
            }
            guard !Task.isCancelled, let self, gen == self.searchGeneration else { return }
            await self.performSearch(force: false, generation: gen)
        }
    }

    func performSearch(force: Bool = false, generation: Int? = nil) async {
        guard hasAnyFilterOrQuery || force else {
            phase = .landing
            return
        }

        let activeGen: Int
        if let generation {
            activeGen = generation
        } else {
            searchGeneration += 1
            activeGen = searchGeneration
        }

        dishPage = 0
        outletPage = 0

        if case .results = phase {
            // Keep prior results visible briefly while updating if same session, or show loading when landing->results.
        } else {
            phase = .loading
        }

        do {
            let result = try await repository.search.search(
                query: trimmedQuery,
                dishFilter: dishFilter,
                outletFilter: outletFilter,
                dismissedAutoConstraints: dismissedAutoConstraints,
                dishPage: 0,
                outletPage: 0,
                pageSize: Self.defaultPageSize
            )
            guard !Task.isCancelled, activeGen == searchGeneration else { return }

            phase = .results(result)

            let totalCount = result.totalDishCount + result.totalOutletCount
            logAnalytics(SearchAnalyticsEvent(
                eventType: totalCount == 0 ? .zeroResults : .searchInitiated,
                query: trimmedQuery.isEmpty ? (dishFilter.category ?? "filtered") : trimmedQuery,
                intent: result.parsedQuery.intent,
                activeTab: activeTab,
                resultCount: totalCount,
                latencyMs: result.latencyMs
            ))
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, activeGen == searchGeneration else { return }
            phase = .error("Couldn't search menu. Tap to retry.")
        }
    }

    private func logAnalytics(_ event: SearchAnalyticsEvent) {
        let repo = repository.search
        Task.detached(priority: .utility) {
            await repo.logEvent(event)
        }
    }

    private func deduplicateDishes(_ list: [RankedDishResult]) -> [RankedDishResult] {
        var seen: Set<String> = []
        return list.filter { seen.insert($0.id).inserted }
    }

    private func deduplicateOutlets(_ list: [RankedOutletResult]) -> [RankedOutletResult] {
        var seen: Set<String> = []
        return list.filter { seen.insert($0.id).inserted }
    }
}
