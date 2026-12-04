import Foundation

// =============================================================================
// Core Unified Search & Discovery Domain Models
// Explicitly `nonisolated` because project enables SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor.
// =============================================================================

/// Three unified search result modes matching Swiggy/Zomato multi-entity search.
nonisolated enum SearchResultTab: String, CaseIterable, Identifiable, Sendable {
    case all = "ALL"
    case dishes = "DISHES"
    case outlets = "OUTLETS"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "All"
        case .dishes: return "Dishes"
        case .outlets: return "Outlets"
        }
    }
}

/// Detected primary user intent extracted from natural-language or keyword queries.
nonisolated enum SearchIntent: String, Sendable, Equatable {
    case empty = "EMPTY"
    case dish = "DISH"
    case outlet = "OUTLET"
    case cuisine = "CUISINE"
    case category = "CATEGORY"
    case combined = "COMBINED"
    case attribute = "ATTRIBUTE"
    case exploratory = "EXPLORATORY"
}

/// Dish result sort modes.
nonisolated enum DishSortOption: String, CaseIterable, Identifiable, Sendable {
    case relevance = "RELEVANCE"
    case popularity = "POPULARITY"
    case priceLowToHigh = "PRICE_LOW_TO_HIGH"
    case priceHighToLow = "PRICE_HIGH_TO_LOW"
    case rating = "RATING"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .relevance: return "Relevance"
        case .popularity: return "Popularity"
        case .priceLowToHigh: return "Price: Low to High"
        case .priceHighToLow: return "Price: High to Low"
        case .rating: return "Rating"
        }
    }
}

/// Outlet result sort modes.
nonisolated enum OutletSortOption: String, CaseIterable, Identifiable, Sendable {
    case relevance = "RELEVANCE"
    case popularity = "POPULARITY"
    case rating = "RATING"
    case availability = "AVAILABILITY"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .relevance: return "Relevance"
        case .popularity: return "Most Matching"
        case .rating: return "Rating"
        case .availability: return "Open First"
        }
    }
}

/// Contextual filter state for dish search (retained across tab switches).
nonisolated struct DishSearchFilterState: Sendable, Equatable {
    var isVeg: Bool? = nil
    var maxPrice: Double? = nil
    var bestsellerOnly: Bool = false
    var availableOnly: Bool = true
    var category: String? = nil
    var outletId: String? = nil
    var sortBy: DishSortOption = .relevance

    var hasActiveFilters: Bool {
        isVeg != nil
            || maxPrice != nil
            || bestsellerOnly
            || !availableOnly
            || category != nil
            || outletId != nil
            || sortBy != .relevance
    }

    mutating func clear() {
        isVeg = nil
        maxPrice = nil
        bestsellerOnly = false
        availableOnly = true
        category = nil
        outletId = nil
        sortBy = .relevance
    }
}

/// Contextual filter state for outlet search (retained across tab switches).
nonisolated struct OutletSearchFilterState: Sendable, Equatable {
    var openOnly: Bool = false
    var category: String? = nil
    var minRating: Double? = nil
    var popularOnly: Bool = false
    var sortBy: OutletSortOption = .relevance

    var hasActiveFilters: Bool {
        openOnly
            || category != nil
            || minRating != nil
            || popularOnly
            || sortBy != .relevance
    }

    mutating func clear() {
        openOnly = false
        category = nil
        minRating = nil
        popularOnly = false
        sortBy = .relevance
    }
}

/// Human-readable pill describing an automatically extracted query constraint.
nonisolated struct SearchConstraintPill: Identifiable, Hashable, Sendable {
    enum Kind: String, Sendable, Hashable {
        case veg
        case maxPrice
        case outlet
        case availableNow
        case bestseller
        case exploratory
        case cuisine
    }

    let key: String
    let kind: Kind
    let label: String

    var id: String { key }
}

/// Output of `SearchQueryParser.parse(...)`.
nonisolated struct ParsedSearchQuery: Sendable, Equatable {
    let rawQuery: String
    let normalizedQuery: String
    let canonicalQuery: String
    let dishSearchTerm: String
    let tokens: [String]
    let expandedTokens: [String]
    let intent: SearchIntent
    let extractedVeg: Bool?
    let extractedMaxPrice: Double?
    let extractedAvailableNow: Bool
    let extractedBestseller: Bool
    let matchedOutletIds: [String]
    let matchedOutletNames: [String]
    let matchedCategoryHints: [String]
    let cuisineKeywords: [String]
    let exploratoryTags: [String]
    let exploratoryKeywords: [String]
    let activeConstraintPills: [SearchConstraintPill]

    static let empty = ParsedSearchQuery(
        rawQuery: "",
        normalizedQuery: "",
        canonicalQuery: "",
        dishSearchTerm: "",
        tokens: [],
        expandedTokens: [],
        intent: .empty,
        extractedVeg: nil,
        extractedMaxPrice: nil,
        extractedAvailableNow: false,
        extractedBestseller: false,
        matchedOutletIds: [],
        matchedOutletNames: [],
        matchedCategoryHints: [],
        cuisineKeywords: [],
        exploratoryTags: [],
        exploratoryKeywords: [],
        activeConstraintPills: []
    )
}

/// Grouped live autocomplete suggestion item.
nonisolated struct SearchSuggestion: Identifiable, Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case dish(foodItem: FoodItem, outletCount: Int)
        case outlet(outlet: Outlet)
        case category(category: FoodCategory, dishCount: Int)
    }

    let id: String
    let title: String
    let subtitle: String
    let kind: Kind
}

/// Grouped autocomplete payload separated into Dishes, Outlets, Categories.
nonisolated struct SearchSuggestionGroup: Sendable, Equatable {
    let dishes: [SearchSuggestion]
    let outlets: [SearchSuggestion]
    let categories: [SearchSuggestion]

    var isEmpty: Bool {
        dishes.isEmpty && outlets.isEmpty && categories.isEmpty
    }

    static let empty = SearchSuggestionGroup(dishes: [], outlets: [], categories: [])
}

/// Ranked dish result with computed score, explainable match badge, and outlet open flag.
nonisolated struct RankedDishResult: Identifiable, Hashable, Sendable {
    let item: FoodItem
    let score: Double
    let matchReason: String?
    let isOutletOpen: Bool

    var id: String { item.id }
}

/// Ranked outlet result with matching dish summary for cross-entity browsing.
nonisolated struct RankedOutletResult: Identifiable, Hashable, Sendable {
    let outlet: Outlet
    let score: Double
    let matchingDishCount: Int
    let sampleDishes: [FoodItem]
    let matchReason: String?

    var id: String { outlet.id }
}

/// Actionable recovery suggestions when a search yields zero results.
nonisolated struct EmptySearchRecovery: Sendable, Equatable {
    let didYouMean: [String]
    let relatedDishes: [FoodItem]
    let relatedCategories: [FoodCategory]
}

/// Aggregated trending search term backed exclusively by real `search_events` telemetry.
nonisolated struct TrendingSearchItem: Identifiable, Hashable, Sendable {
    let query: String
    let searchCount: Int
    let isRealSearchTrend: Bool

    var id: String { query.lowercased() }
}

/// Complete response object returned by `SearchRepository.search(...)`.
nonisolated struct UnifiedSearchResults: Sendable, Equatable {
    let parsedQuery: ParsedSearchQuery
    let dishes: [RankedDishResult]
    let outlets: [RankedOutletResult]
    let matchingCategories: [FoodCategory]
    let totalDishCount: Int
    let totalOutletCount: Int
    let hasMoreDishes: Bool
    let hasMoreOutlets: Bool
    let recovery: EmptySearchRecovery?
    let latencyMs: Int

    var isCompletelyEmpty: Bool {
        dishes.isEmpty && outlets.isEmpty && matchingCategories.isEmpty
    }
}

/// Analytics event emitted for query funnel, click-through, and latency monitoring.
nonisolated struct SearchAnalyticsEvent: Sendable, Equatable {
    enum EventType: String, Sendable {
        case searchInitiated = "search_initiated"
        case suggestionSelected = "suggestion_selected"
        case tabSelected = "tab_selected"
        case resultClicked = "result_clicked"
        case addToCart = "add_to_cart"
        case zeroResults = "zero_results"
    }

    let eventType: EventType
    let query: String
    let intent: SearchIntent?
    let activeTab: SearchResultTab?
    let resultCount: Int
    let selectedEntityType: String?
    let selectedEntityId: String?
    let latencyMs: Int?

    init(
        eventType: EventType,
        query: String,
        intent: SearchIntent? = nil,
        activeTab: SearchResultTab? = nil,
        resultCount: Int = 0,
        selectedEntityType: String? = nil,
        selectedEntityId: String? = nil,
        latencyMs: Int? = nil
    ) {
        self.eventType = eventType
        self.query = query
        self.intent = intent
        self.activeTab = activeTab
        self.resultCount = resultCount
        self.selectedEntityType = selectedEntityType
        self.selectedEntityId = selectedEntityId
        self.latencyMs = latencyMs
    }
}
