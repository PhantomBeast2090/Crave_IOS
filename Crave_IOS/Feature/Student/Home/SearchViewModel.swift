import Foundation
import Observation

/// Backs both the pushed Search screen (Home search bar) and the Explore tab.
/// Mirrors Android's `SearchViewModel`: the same filter/search pipeline feeds
/// both entry points, so behaviour can never drift between them.
@MainActor
@Observable
final class SearchViewModel {
    /// Generic phase for the Explore discovery hub's two independent
    /// sections, so one failing never blanks the other.
    enum Discovery<Value: Equatable>: Equatable {
        case idle
        case loading
        case loaded(Value)
        case empty
    }

    enum State: Equatable {
        case idle
        case loading
        case results([FoodItem])
        case error(String)
    }

    /// Android refuses to hit the search RPC until the query is at least
    /// this long (a category selection searches immediately).
    static let minQuery = 2
    /// Android shows at most 8 campus favourites.
    static let campusFavoritesLimit = 8

    private(set) var state: State = .idle
    private(set) var categories: Discovery<[FoodCategory]> = .idle
    private(set) var campusFavorites: Discovery<[FoodItem]> = .idle

    private let repository: AppRepository
    var filter = FoodSearchFilter()
    private var searchTask: Task<Void, Never>?
    private var searchGeneration = 0
    private var didLoadDiscovery = false

    init(repository: AppRepository) {
        self.repository = repository
    }

    // MARK: - Derived state

    /// Trimmed query, matching Android's `query.trim()`.
    var trimmedQuery: String {
        filter.query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether a search is "active" for re-search-on-filter-change purposes.
    /// Android uses this (not the debounce gate) so filters applied on the
    /// idle discovery hub never trigger a surprise search.
    var isSearchActive: Bool {
        filter.category != nil || trimmedQuery.count >= Self.minQuery
    }

    var hasActiveFilters: Bool {
        filter.isVeg != nil
            || filter.maxPrice != nil
            || filter.category != nil
            || filter.sortBy != .relevance
    }

    /// Food Type chip label (Android: "Food Type" / "Veg" / "Non-Veg").
    var foodTypeLabel: String {
        switch filter.isVeg {
        case true: return "Veg"
        case false: return "Non-Veg"
        case nil: return "Food Type"
        }
    }

    var priceLabel: String {
        guard let maxPrice = filter.maxPrice else { return "Price" }
        return "Under ₹\(Int(maxPrice))"
    }

    // MARK: - Discovery hub

    /// Loads the Explore hub's categories and campus favourites exactly once.
    /// Each section fails independently.
    func loadDiscovery() async {
        guard !didLoadDiscovery else { return }
        didLoadDiscovery = true

        async let categoriesLoad: Void = loadCategories()
        async let favoritesLoad: Void = loadCampusFavorites()
        _ = await (categoriesLoad, favoritesLoad)
    }

    /// Pull-to-refresh / retry for the discovery hub.
    func refreshDiscovery() async {
        didLoadDiscovery = true
        async let categoriesLoad: Void = loadCategories()
        async let favoritesLoad: Void = loadCampusFavorites()
        _ = await (categoriesLoad, favoritesLoad)
    }

    private func loadCategories() async {
        categories = .loading
        do {
            let items = try await repository.food.getCategories()
            categories = items.isEmpty ? .empty : .loaded(items)
        } catch is CancellationError {
            categories = .idle
        } catch {
            // Android hides a failed category strip rather than blocking
            // Explore; search + favourites stay usable.
            categories = .empty
        }
    }

    private func loadCampusFavorites() async {
        campusFavorites = .loading

        // Android: popular food first, whole catalogue as fallback, then rank.
        var items: [FoodItem] = []
        if let popular = try? await repository.food.getPopularFood(), !popular.isEmpty {
            items = popular
        } else if let all = try? await repository.food.getAllFood() {
            items = all
        }
        guard !Task.isCancelled else {
            campusFavorites = .idle
            return
        }

        let ranked = Self.rankCampusFavorites(items, limit: Self.campusFavoritesLimit)
        campusFavorites = ranked.isEmpty ? .empty : .loaded(ranked)
    }

    /// Android's ordering: popular first, then most reviewed, then highest
    /// rated, then A–Z. Unavailable dishes never appear.
    static func rankCampusFavorites(
        _ items: [FoodItem],
        limit: Int
    ) -> [FoodItem] {
        items
            .filter(\.isAvailable)
            .sorted { lhs, rhs in
                if lhs.isPopular != rhs.isPopular { return lhs.isPopular }
                if lhs.totalReviews != rhs.totalReviews {
                    return lhs.totalReviews > rhs.totalReviews
                }
                if lhs.rating != rhs.rating { return lhs.rating > rhs.rating }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
            .prefix(limit)
            .map { $0 }
    }

    // MARK: - Query

    func updateQuery(_ query: String) {
        filter.query = query
        debouncedSearch()
    }

    private func debouncedSearch() {
        searchTask?.cancel()
        // Invalidate any in-flight response immediately: a slow request for
        // the previous query must never paint while the user is typing.
        searchGeneration += 1

        let query = trimmedQuery
        let hasCategory = filter.category != nil
        // Android's gate: search at >= 2 chars, or a blank query inside a
        // selected category. A 1-char query with a category keeps old results.
        guard query.count >= Self.minQuery || (hasCategory && query.isEmpty) else {
            if !hasCategory { state = .idle }
            return
        }

        searchTask = Task {
            try? await Task.sleep(nanoseconds: 400_000_000) // 400 ms (Android)
            if !Task.isCancelled {
                await performSearch()
            }
        }
    }

    /// Existing filter sheet entry point (Search screen).
    func updateFilter(_ newFilter: FoodSearchFilter) {
        filter = newFilter
        searchTask?.cancel()
        if isSearchActive {
            searchTask = Task { await performSearch() }
        } else {
            searchGeneration += 1
            state = .idle
        }
    }

    // MARK: - Filters

    func setVegOnly(_ value: Bool?) {
        filter.isVeg = value
        researchIfActive()
    }

    func setMaxPrice(_ value: Double?) {
        filter.maxPrice = value
        researchIfActive()
    }

    func setSort(_ value: SortOption) {
        filter.sortBy = value
        researchIfActive()
    }

    /// Android always searches on category change — including clearing the
    /// category, which browses the whole catalogue.
    func selectCategory(_ category: String?) {
        filter.category = category
        searchTask?.cancel()
        searchTask = Task { await performSearch(force: true) }
    }

    /// Clears veg / price / category / sort but keeps the query (Android).
    func clearFilters() {
        filter.isVeg = nil
        filter.maxPrice = nil
        filter.category = nil
        filter.sortBy = .relevance
        searchTask?.cancel()
        searchTask = Task { await performSearch(force: true) }
    }

    private func researchIfActive() {
        searchTask?.cancel()
        guard isSearchActive else { return }
        searchTask = Task { await performSearch() }
    }

    // MARK: - Search

    /// - Parameter force: bypasses the MIN_QUERY gate for explicit actions
    ///   (category selection, clear filters) that Android always executes.
    func performSearch(force: Bool = false) async {
        guard force || isSearchActive else {
            state = .idle
            return
        }

        // Generation guard: cancelling a Task does not abort the in-flight
        // RPC, so a slow earlier query must never overwrite newer results.
        searchGeneration += 1
        let generation = searchGeneration
        var request = filter
        request.query = trimmedQuery

        state = .loading

        do {
            let results = try await repository.food.searchFood(filter: request)
            guard generation == searchGeneration, !Task.isCancelled else { return }
            state = .results(results)
        } catch is CancellationError {
            guard generation == searchGeneration else { return }
            state = .idle
        } catch {
            guard generation == searchGeneration, !Task.isCancelled else { return }
            // Android never surfaces raw backend text here.
            state = .error("Couldn't load the menu. Try again.")
        }
    }

    func clear() {
        searchTask?.cancel()
        searchGeneration += 1
        filter = FoodSearchFilter()
        state = .idle
    }
}
