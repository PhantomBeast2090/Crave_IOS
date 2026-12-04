import Foundation
import Supabase

// =============================================================================
// SearchRepository Protocol & Resilient Dual-Path Implementation
// =============================================================================

protocol SearchRepository: Sendable {
    func search(
        query: String,
        dishFilter: DishSearchFilterState,
        outletFilter: OutletSearchFilterState,
        dismissedAutoConstraints: Set<String>,
        dishPage: Int,
        outletPage: Int,
        pageSize: Int
    ) async throws -> UnifiedSearchResults

    func suggestions(for query: String, limit: Int) async throws -> SearchSuggestionGroup

    func trendingSearches(limit: Int) async throws -> [TrendingSearchItem]

    func personalizedOrderAgain(limit: Int) async throws -> [FoodItem]

    func logEvent(_ event: SearchAnalyticsEvent) async

    func invalidateCache() async
}

/// Dual-path campus search repository:
/// - Automatically utilizes `019_advanced_search_engine.sql` RPCs (`get_trending_searches`,
///   `log_search_event`) when deployed on Supabase, caching RPC availability so absent RPCs
///   never produce repeated 404 roundtrips.
/// - Runs full query understanding, typo tolerance, synonym expansion, cross-outlet dish
///   comparison, outlet search, and grouped autocomplete seamlessly against the live
///   Supabase catalog (`food_items`, `outlets`, `categories`, `orders`) with a 120s TTL
///   snapshot cache (single-flight safe).
final class SupabaseSearchRepository: SearchRepository, Sendable {
    private let client: SupabaseClient?
    private let food: FoodRepository
    private let outlets: OutletRepository
    private let orders: OrderRepository
    private let rankingEngine: SearchRankingEngine
    private let cache: SearchSnapshotCache

    init(
        client: SupabaseClient?,
        food: FoodRepository,
        outlets: OutletRepository,
        orders: OrderRepository,
        rankingEngine: SearchRankingEngine = SearchRankingEngine(),
        cacheTTLSeconds: TimeInterval = 120
    ) {
        self.client = client
        self.food = food
        self.outlets = outlets
        self.orders = orders
        self.rankingEngine = rankingEngine
        self.cache = SearchSnapshotCache(ttlSeconds: cacheTTLSeconds)
    }

    func search(
        query: String,
        dishFilter: DishSearchFilterState,
        outletFilter: OutletSearchFilterState,
        dismissedAutoConstraints: Set<String> = [],
        dishPage: Int = 0,
        outletPage: Int = 0,
        pageSize: Int = 20
    ) async throws -> UnifiedSearchResults {
        let start = CFAbsoluteTimeGetCurrent()
        let snapshot = try await cache.snapshot(food: food, outlets: outlets)

        let parsed = SearchQueryParser.parse(
            query,
            outlets: snapshot.outlets,
            categories: snapshot.categories
        )

        let rankedDishes = rankingEngine.rankDishes(
            items: snapshot.items,
            outlets: snapshot.outlets,
            parsed: parsed,
            filter: dishFilter,
            dismissedAutoConstraints: dismissedAutoConstraints,
            page: dishPage,
            pageSize: pageSize
        )

        let rankedOutlets = rankingEngine.rankOutlets(
            outlets: snapshot.outlets,
            items: snapshot.items,
            parsed: parsed,
            filter: outletFilter,
            page: outletPage,
            pageSize: pageSize
        )

        let cleanNorm = parsed.dishSearchTerm.isEmpty ? parsed.normalizedQuery : parsed.dishSearchTerm
        let matchingCategories = snapshot.categories.filter { cat in
            !DishPhotoCatalog.isSyntheticCategory(cat.name) && (
                (!cleanNorm.isEmpty && SearchQueryParser.normalize(cat.name).contains(cleanNorm))
                || parsed.matchedCategoryHints.contains { $0.caseInsensitiveCompare(cat.name) == .orderedSame }
            )
        }

        let recovery: EmptySearchRecovery?
        if rankedDishes.results.isEmpty && rankedOutlets.results.isEmpty {
            recovery = rankingEngine.buildRecovery(
                parsed: parsed,
                items: snapshot.items,
                categories: snapshot.categories
            )
        } else {
            recovery = nil
        }

        let elapsedMs = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))

        return UnifiedSearchResults(
            parsedQuery: parsed,
            dishes: rankedDishes.results,
            outlets: rankedOutlets.results,
            matchingCategories: matchingCategories,
            totalDishCount: rankedDishes.totalCount,
            totalOutletCount: rankedOutlets.totalCount,
            hasMoreDishes: rankedDishes.hasMore,
            hasMoreOutlets: rankedOutlets.hasMore,
            recovery: recovery,
            latencyMs: elapsedMs
        )
    }

    func suggestions(for query: String, limit: Int = 12) async throws -> SearchSuggestionGroup {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }

        let snapshot = try await cache.snapshot(food: food, outlets: outlets)
        let perGroup = max(2, limit / 3)
        return rankingEngine.buildSuggestions(
            query: trimmed,
            items: snapshot.items,
            outlets: snapshot.outlets,
            categories: snapshot.categories,
            limitPerGroup: perGroup
        )
    }

    func trendingSearches(limit: Int = 8) async throws -> [TrendingSearchItem] {
        guard let client else { return [] }
        guard await cache.shouldTryTrendingRpc() else { return [] }

        do {
            let params = TrendingSearchParams(pDays: 7, pLimit: limit)
            let dtos: [TrendingSearchDto] = try await client
                .rpc("get_trending_searches", params: params)
                .execute()
                .value
            await cache.markTrendingRpcAvailable(true)
            return dtos.compactMap { dto in
                let q = dto.query.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !q.isEmpty, dto.searchCount > 0 else { return nil }
                return TrendingSearchItem(
                    query: q.capitalized,
                    searchCount: dto.searchCount,
                    isRealSearchTrend: true
                )
            }
        } catch {
            // Gracefully degrade without spamming 404s if migration 019 is not yet deployed.
            await cache.markTrendingRpcAvailable(false)
            return []
        }
    }

    func personalizedOrderAgain(limit: Int = 8) async throws -> [FoodItem] {
        guard let pastOrders = try? await orders.refreshOrders(), !pastOrders.isEmpty else {
            return []
        }
        let snapshot = try await cache.snapshot(food: food, outlets: outlets)
        let availableById = Dictionary(
            snapshot.items.filter(\.isAvailable).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var seen: Set<String> = []
        var picked: [FoodItem] = []

        for order in pastOrders {
            for orderItem in order.items {
                guard !seen.contains(orderItem.foodItemId),
                      let liveItem = availableById[orderItem.foodItemId] else {
                    continue
                }
                seen.insert(orderItem.foodItemId)
                picked.append(liveItem)
                if picked.count >= limit {
                    return picked
                }
            }
        }
        return picked
    }

    func logEvent(_ event: SearchAnalyticsEvent) async {
        guard let client else { return }
        guard await cache.shouldTryLogRpc() else { return }

        let params = LogSearchEventParams(
            pEventType: event.eventType.rawValue,
            pQuery: event.query,
            pIntentType: event.intent?.rawValue,
            pActiveTab: event.activeTab?.rawValue,
            pResultCount: event.resultCount,
            pSelectedEntityType: event.selectedEntityType,
            pSelectedEntityId: event.selectedEntityId,
            pLatencyMs: event.latencyMs
        )
        do {
            _ = try await client.rpc("log_search_event", params: params).execute()
            await cache.markLogRpcAvailable(true)
        } catch {
            await cache.markLogRpcAvailable(false)
        }
    }

    func invalidateCache() async {
        await cache.invalidate()
    }
}

// MARK: - Snapshot Cache Actor

private actor SearchSnapshotCache {
    struct Snapshot: Sendable {
        let items: [FoodItem]
        let outlets: [Outlet]
        let categories: [FoodCategory]
        let loadedAt: Date
    }

    private let ttlSeconds: TimeInterval
    private var cached: Snapshot?
    private var inFlight: Task<Snapshot, Error>?
    private var trendingRpcSupported: Bool?
    private var logRpcSupported: Bool?

    init(ttlSeconds: TimeInterval) {
        self.ttlSeconds = ttlSeconds
    }

    func snapshot(food: FoodRepository, outlets: OutletRepository) async throws -> Snapshot {
        if let cached, Date().timeIntervalSince(cached.loadedAt) < ttlSeconds {
            return cached
        }
        if let inFlight {
            return try await inFlight.value
        }

        let task = Task<Snapshot, Error> {
            async let fetchedOutlets = outlets.refreshOutlets()
            async let fetchedFood = food.getAllFood()
            async let fetchedCategories = food.getCategories()

            let (o, f, c) = try await (fetchedOutlets, fetchedFood, fetchedCategories)
            let cleanCats = c.filter { !DishPhotoCatalog.isSyntheticCategory($0.name) }
            return Snapshot(
                items: f,
                outlets: o,
                categories: cleanCats,
                loadedAt: Date()
            )
        }
        inFlight = task
        do {
            let fresh = try await task.value
            cached = fresh
            inFlight = nil
            return fresh
        } catch {
            inFlight = nil
            throw error
        }
    }

    func invalidate() {
        cached = nil
        inFlight?.cancel()
        inFlight = nil
    }

    func shouldTryTrendingRpc() -> Bool {
        trendingRpcSupported != false
    }

    func markTrendingRpcAvailable(_ supported: Bool) {
        trendingRpcSupported = supported
    }

    func shouldTryLogRpc() -> Bool {
        logRpcSupported != false
    }

    func markLogRpcAvailable(_ supported: Bool) {
        logRpcSupported = supported
    }
}

// MARK: - RPC Wire DTOs

private nonisolated struct TrendingSearchParams: Encodable, Sendable {
    let pDays: Int
    let pLimit: Int

    enum CodingKeys: String, CodingKey {
        case pDays = "p_days"
        case pLimit = "p_limit"
    }
}

private nonisolated struct TrendingSearchDto: Decodable, Sendable {
    let query: String
    let searchCount: Int

    enum CodingKeys: String, CodingKey {
        case query
        case searchCount = "search_count"
    }
}

private nonisolated struct LogSearchEventParams: Encodable, Sendable {
    let pEventType: String
    let pQuery: String
    let pIntentType: String?
    let pActiveTab: String?
    let pResultCount: Int
    let pSelectedEntityType: String?
    let pSelectedEntityId: String?
    let pLatencyMs: Int?

    enum CodingKeys: String, CodingKey {
        case pEventType = "p_event_type"
        case pQuery = "p_query"
        case pIntentType = "p_intent_type"
        case pActiveTab = "p_active_tab"
        case pResultCount = "p_result_count"
        case pSelectedEntityType = "p_selected_entity_type"
        case pSelectedEntityId = "p_selected_entity_id"
        case pLatencyMs = "p_latency_ms"
    }
}
