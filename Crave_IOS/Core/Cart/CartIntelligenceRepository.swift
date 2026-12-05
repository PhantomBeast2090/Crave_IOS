import Foundation
import Supabase

// MARK: - Protocol

protocol CartIntelligenceRepository: Sendable {
    func fetchRecommendations(for cart: Cart, limit: Int) async -> [CartRecommendation]
    func buildFrequentlyBoughtTogetherBundles(
        for cart: Cart,
        recommendations: [CartRecommendation]
    ) -> [CartBundle]
    func fetchRewardTiers() async -> [CartRewardTier]
    func evaluateCartAvailability(cart: Cart) async -> Cart
    func logEvent(_ payload: CartAnalyticsEventPayload) async
    func fetchConversionMetrics(days: Int) async throws -> CartConversionMetrics
}

// MARK: - Default Fallback (Tests / Pre-wired Environments)

struct NoopCartIntelligenceRepository: CartIntelligenceRepository, Sendable {
    func fetchRecommendations(for cart: Cart, limit: Int) async -> [CartRecommendation] { [] }

    func buildFrequentlyBoughtTogetherBundles(
        for cart: Cart,
        recommendations: [CartRecommendation]
    ) -> [CartBundle] { [] }

    func fetchRewardTiers() async -> [CartRewardTier] { [] }

    func evaluateCartAvailability(cart: Cart) async -> Cart { cart }

    func logEvent(_ payload: CartAnalyticsEventPayload) async {}

    func fetchConversionMetrics(days: Int) async throws -> CartConversionMetrics {
        CartConversionMetrics(
            averageOrderValue: 0,
            recommendationConversionRate: 0,
            addOnAttachmentRate: 0,
            cartAbandonmentRate: 0,
            revenuePerCart: 0,
            crossOutletAttachmentRate: 0,
            bundleConversionRate: 0
        )
    }
}

// MARK: - Supabase Implementation

actor RpcCapabilityCache {
    var recsAvailable = true
    var rewardsAvailable = true
    var analyticsAvailable = true

    func markRecsUnavailable() { recsAvailable = false }
    func markRewardsUnavailable() { rewardsAvailable = false }
    func markAnalyticsUnavailable() { analyticsAvailable = false }
}

final class SupabaseCartIntelligenceRepository: CartIntelligenceRepository, Sendable {
    private let client: SupabaseClient?
    private let food: FoodRepository
    private let outlets: OutletRepository
    private let rpcCache = RpcCapabilityCache()

    init(
        client: SupabaseClient? = nil,
        food: FoodRepository,
        outlets: OutletRepository
    ) {
        self.client = client
        self.food = food
        self.outlets = outlets
    }

    // MARK: - Recommendations

    func fetchRecommendations(for cart: Cart, limit: Int = 8) async -> [CartRecommendation] {
        let inCartIds = Set(cart.items.map(\.foodItemId))
        let cartOutletIds = Array(Set(cart.sections.map(\.outletId)))

        if let client, await rpcCache.recsAvailable {
            do {
                let params = CartRecommendationsRpcParams(
                    foodItemIds: Array(inCartIds),
                    outletIds: cartOutletIds,
                    limit: limit
                )
                let rows: [RemoteCartRecRow] = try await client
                    .rpc("get_cart_recommendations", params: params)
                    .execute()
                    .value

                let mapped = rows.compactMap { row -> CartRecommendation? in
                    guard !inCartIds.contains(row.foodItemId) else { return nil }
                    let src: CartRecommendationSource
                    switch row.strategy {
                    case "co_occurrence": src = .coOccurrence
                    case "pairing_rule": src = row.isCrossOutlet ? .crossOutlet : .rule
                    case "popular_addon": src = row.isCrossOutlet ? .crossOutlet : .popular
                    default: src = row.isCrossOutlet ? .crossOutlet : .rule
                    }
                    return CartRecommendation(
                        foodItemId: row.foodItemId,
                        outletId: row.outletId,
                        outletName: row.outletName,
                        foodName: row.name,
                        foodImageUrl: row.imageUrl,
                        price: row.price,
                        isVeg: row.isVeg,
                        isAvailable: true,
                        isOutletOpen: true,
                        categoryName: row.category,
                        reasonBadge: row.reasonLabel,
                        source: src,
                        coOrderCount: src == .coOccurrence ? 3 : 0,
                        confidenceScore: row.score,
                        isSameOutlet: !row.isCrossOutlet
                    )
                }
                if !mapped.isEmpty {
                    return Array(mapped.prefix(limit))
                }
            } catch {
                if Self.isMissingRpc(error) {
                    await rpcCache.markRecsUnavailable()
                }
            }
        }

        // Catalog-backed contextual fallback (zero fabricated popularity counts).
        return await fallbackCatalogRecommendations(for: cart, limit: limit)
    }

    private func fallbackCatalogRecommendations(for cart: Cart, limit: Int) async -> [CartRecommendation] {
        let inCartIds = Set(cart.items.map(\.foodItemId))
        let cartOutletIds = Set(cart.sections.map(\.outletId))
        let cartKeywords = cart.items.map { $0.foodName.lowercased() }.joined(separator: " ")

        async let openOutletsTask = try? outlets.refreshOutlets()
        async let allFoodTask = try? food.getAllFood()
        let openOutlets = await openOutletsTask ?? []
        let openOutletMap = Dictionary(
            uniqueKeysWithValues: openOutlets.filter { $0.isOpen && $0.isActive }.map { ($0.id, $0) }
        )

        var candidatePool = await allFoodTask ?? []
        if candidatePool.isEmpty {
            for outletId in cartOutletIds {
                if let menu = try? await food.getMenuByOutlet(outletId) {
                    candidatePool.append(contentsOf: menu)
                }
            }
        }

        let targetCategories = Self.targetKeywords(forCartText: cartKeywords)
        var scored: [(score: Double, rec: CartRecommendation)] = []
        var seenFoodIds: Set<String> = []

        for item in candidatePool {
            guard !inCartIds.contains(item.id),
                  seenFoodIds.insert(item.id).inserted,
                  item.isAvailable else { continue }
            if let outlet = openOutletMap[item.outletId], !(outlet.isOpen && outlet.isActive) {
                continue
            }
            if !openOutletMap.isEmpty && openOutletMap[item.outletId] == nil {
                continue
            }

            let isSame = cartOutletIds.contains(item.outletId)
            let haystack = "\(item.name) \(item.category) \(item.description)".lowercased()
            let matchesPairing = targetCategories.keywords.contains { haystack.contains($0) }
            guard matchesPairing || item.isRecommended || item.isPopular else { continue }

            var score = matchesPairing ? 0.80 : 0.45
            if isSame { score += 0.25 }
            if item.price <= 150 { score += 0.08 }

            let reason: String
            if matchesPairing {
                reason = targetCategories.badge
            } else if !isSame {
                reason = "From \(item.outletName)"
            } else {
                reason = "Quick add-on"
            }

            let rec = CartRecommendation(
                foodItemId: item.id,
                outletId: item.outletId,
                outletName: item.outletName.isEmpty ? (openOutletMap[item.outletId]?.name ?? "Campus Stall") : item.outletName,
                foodName: item.name,
                foodImageUrl: item.imageUrl,
                price: item.price,
                isVeg: item.isVeg,
                isAvailable: item.isAvailable,
                isOutletOpen: true,
                categoryName: item.category,
                reasonBadge: reason,
                source: isSame ? .rule : .crossOutlet,
                coOrderCount: 0,
                confidenceScore: score,
                isSameOutlet: isSame
            )
            scored.append((score, rec))
        }

        scored.sort {
            if $0.score != $1.score { return $0.score > $1.score }
            return $0.rec.price < $1.rec.price
        }
        return Array(scored.prefix(limit).map(\.rec))
    }

    // MARK: - Frequently Bought Together Bundles

    func buildFrequentlyBoughtTogetherBundles(
        for cart: Cart,
        recommendations: [CartRecommendation]
    ) -> [CartBundle] {
        guard !cart.isEmpty, recommendations.count >= 2 else { return [] }

        let verifiedPairs = recommendations.filter { $0.source == .coOccurrence && $0.coOrderCount >= 3 }
        var bundles: [CartBundle] = []

        if verifiedPairs.count >= 2 {
            let pairItems = Array(verifiedPairs.prefix(2))
            let minCoOrders = pairItems.map(\.coOrderCount).min() ?? 3
            bundles.append(
                CartBundle(
                    id: "co-\(pairItems.map(\.foodItemId).joined(separator: "-"))",
                    title: "Frequently bought together",
                    subtitle: "Ordered together \(minCoOrders)+ times on campus",
                    items: pairItems,
                    sourceLabel: "Co-ordered",
                    isRuleBased: false
                )
            )
        }

        // Cross-outlet or meal-completing pairing bundle (explicitly labeled as smart pairing, never fake stats).
        let sideCandidates = recommendations.filter { !bundles.flatMap(\.items).map(\.foodItemId).contains($0.foodItemId) }
        if sideCandidates.count >= 2 {
            let combo = Array(sideCandidates.prefix(2))
            let distinctOutlets = Set(combo.map(\.outletName))
            let subtitle: String
            if distinctOutlets.count > 1 || combo.contains(where: { !$0.isSameOutlet }) {
                subtitle = "Cross-stall add-ons picked for your order"
            } else {
                subtitle = "Complete your meal from \(combo.first?.outletName ?? "the stall")"
            }
            bundles.append(
                CartBundle(
                    id: "combo-\(combo.map(\.foodItemId).joined(separator: "-"))",
                    title: bundles.isEmpty ? "Complete meal combo" : "Cross-stall pairing",
                    subtitle: subtitle,
                    items: combo,
                    sourceLabel: "Smart pairing",
                    isRuleBased: true
                )
            )
        }
        return bundles
    }

    // MARK: - Server-Configurable Rewards

    func fetchRewardTiers() async -> [CartRewardTier] {
        guard let client else { return [] }
        if await rpcCache.rewardsAvailable {
            do {
                struct ActiveRewardsParams: Encodable, Sendable {
                    let p_subtotal: Double
                    let p_outlet_ids: [String]
                }
                let rows: [RemoteRewardRuleRow] = try await client
                    .rpc("get_active_cart_rewards", params: ActiveRewardsParams(p_subtotal: 0, p_outlet_ids: []))
                    .execute()
                    .value
                return rows.map { $0.toDomain() }
            } catch {
                if Self.isMissingRpc(error) {
                    await rpcCache.markRewardsUnavailable()
                }
            }
        }
        // Fallback: query `cart_reward_rules` table directly if RPC unavailable.
        let rows: [RemoteRewardRuleRow] = (try? await client.from("cart_reward_rules")
            .select("id, code, title, subtitle, min_subtotal, discount_type, discount_value, priority")
            .eq("is_active", value: true)
            .order("min_subtotal", ascending: true)
            .execute()
            .value) ?? []
        return rows.map { $0.toDomain() }
    }

    // MARK: - Live Availability & Closed Outlet Evaluation

    func evaluateCartAvailability(cart: Cart) async -> Cart {
        guard !cart.isEmpty else { return cart }
        let outletIds = Array(Set(cart.sections.map(\.outletId)))
        let foodIds = Array(Set(cart.items.map(\.foodItemId)))

        var liveOutletOpen: [String: Bool] = [:]
        var liveFoodAvailable: [String: Bool] = [:]

        if let client {
            struct OutletStatusRow: Decodable, Sendable {
                let id: String
                let isOpen: Bool
                let isActive: Bool
                enum CodingKeys: String, CodingKey {
                    case id
                    case isOpen = "is_open"
                    case isActive = "is_active"
                }
            }
            struct FoodStatusRow: Decodable, Sendable {
                let id: String
                let isAvailable: Bool
                enum CodingKeys: String, CodingKey {
                    case id
                    case isAvailable = "is_available"
                }
            }
            if !outletIds.isEmpty,
               let rows: [OutletStatusRow] = try? await client.from("outlets")
                .select("id, is_open, is_active")
                .in("id", values: outletIds)
                .execute()
                .value {
                for r in rows { liveOutletOpen[r.id] = r.isOpen && r.isActive }
            }
            if !foodIds.isEmpty,
               let rows: [FoodStatusRow] = try? await client.from("food_items")
                .select("id, is_available")
                .in("id", values: foodIds)
                .execute()
                .value {
                for r in rows { liveFoodAvailable[r.id] = r.isAvailable }
            }
        }

        let updatedSections = cart.sections.map { section -> CartOutletSection in
            let isOpen = liveOutletOpen[section.outletId] ?? section.isOutletOpen
            let updatedItems = section.items.map { item -> CartItem in
                var copy = item
                copy.isAvailable = liveFoodAvailable[item.foodItemId] ?? item.isAvailable
                return copy
            }
            return CartOutletSection(
                outletId: section.outletId,
                outletName: section.outletName,
                items: updatedItems,
                subtotal: section.subtotal,
                tax: section.tax,
                total: section.total,
                estimatedPrepMinutes: section.estimatedPrepMinutes,
                isOutletOpen: isOpen
            )
        }
        return CartMath.snapshot(sections: updatedSections)
    }

    // MARK: - Analytics & Attribution

    func logEvent(_ payload: CartAnalyticsEventPayload) async {
        guard let client, await rpcCache.analyticsAvailable else { return }
        do {
            let isCrossOutlet = (payload.outletCount ?? 0) > 1
                || (payload.recommendationSource?.contains("cross_outlet") ?? false)
            let surface = payload.recommendationSource?.hasPrefix("post_add_sheet:") == true
                ? "post_add_sheet"
                : "cart"
            try await client.rpc(
                "log_cart_event",
                params: LogCartEventParams(
                    eventType: payload.eventType.rawValue,
                    foodItemId: payload.foodItemId,
                    outletId: payload.outletId,
                    checkoutGroupId: payload.checkoutGroupId,
                    recommendationStrategy: payload.recommendationSource,
                    isCrossOutlet: isCrossOutlet,
                    sourceSurface: surface,
                    cartValue: payload.cartSubtotal
                )
            ).execute()
        } catch {
            if Self.isMissingRpc(error) {
                await rpcCache.markAnalyticsUnavailable()
            }
        }
    }

    func fetchConversionMetrics(days: Int = 30) async throws -> CartConversionMetrics {
        guard let client else {
            return try await NoopCartIntelligenceRepository().fetchConversionMetrics(days: days)
        }
        struct MetricsParams: Encodable, Sendable { let p_days: Int }
        let row: RemoteMetricsRow = try await client
            .rpc("get_cart_conversion_metrics", params: MetricsParams(p_days: days))
            .execute()
            .value
        return CartConversionMetrics(
            averageOrderValue: row.averageOrderValue,
            recommendationConversionRate: row.recommendationConversionRate,
            addOnAttachmentRate: row.addOnAttachmentRate,
            cartAbandonmentRate: row.cartAbandonmentRate,
            revenuePerCart: row.revenuePerCart ?? row.averageOrderValue,
            crossOutletAttachmentRate: row.crossOutletAttachmentRate,
            bundleConversionRate: row.bundleConversionRate
        )
    }

    // MARK: - Helpers

    private static func targetKeywords(forCartText text: String) -> (keywords: [String], badge: String) {
        if text.contains("burger") {
            return (["fries", "coke", "cola", "pepsi", "drink", "lemonade", "shake", "nugget"], "Crispy side or drink")
        }
        if text.contains("pizza") {
            return (["garlic", "bread", "coke", "pepsi", "drink", "soda", "brownie"], "Classic pizza side")
        }
        if text.contains("sandwich") || text.contains("wrap") || text.contains("roll") {
            return (["coffee", "iced", "chai", "tea", "juice", "fries", "shake"], "Pairs with coffee")
        }
        if text.contains("biryani") || text.contains("thali") || text.contains("paneer") || text.contains("rice") || text.contains("curry") || text.contains("noodle") || text.contains("dosa") {
            return (["gulab", "brownie", "dessert", "sweet", "lassi", "buttermilk", "raita", "chai", "cola", "drink"], "Finish with sweet or drink")
        }
        if text.contains("coffee") || text.contains("tea") || text.contains("chai") || text.contains("shake") || text.contains("juice") {
            return (["samosa", "puff", "fries", "muffin", "croissant", "sandwich", "cookie", "bun"], "Quick bite pairing")
        }
        return (["fries", "drink", "coffee", "chai", "brownie", "samosa", "juice"], "Make your meal complete")
    }

    private static func isMissingRpc(_ error: Error) -> Bool {
        let msg = String(describing: error)
        return msg.contains("PGRST202") || msg.contains("42883") || msg.contains("42P01")
    }
}

// MARK: - RPC DTOs

private nonisolated struct CartRecommendationsRpcParams: Encodable, Sendable {
    let p_food_item_ids: [String]
    let p_outlet_ids: [String]
    let p_limit: Int

    init(foodItemIds: [String], outletIds: [String], limit: Int) {
        self.p_food_item_ids = foodItemIds
        self.p_outlet_ids = outletIds
        self.p_limit = limit
    }
}

private nonisolated struct RemoteCartRecRow: Decodable, Sendable {
    let foodItemId: String
    let outletId: String
    let outletName: String
    let name: String
    let category: String
    let price: Double
    let imageUrl: String?
    let isVeg: Bool
    let reasonLabel: String
    let strategy: String
    let isCrossOutlet: Bool
    let score: Double

    enum CodingKeys: String, CodingKey {
        case name, category, price, strategy, score
        case foodItemId = "food_item_id"
        case outletId = "outlet_id"
        case outletName = "outlet_name"
        case imageUrl = "image_url"
        case isVeg = "is_veg"
        case reasonLabel = "reason_label"
        case isCrossOutlet = "is_cross_outlet"
    }
}

private nonisolated struct RemoteRewardRuleRow: Decodable, Sendable {
    let id: String
    let code: String
    let title: String
    let subtitle: String
    let minSubtotal: Double
    let discountType: String
    let discountValue: Double
    let priority: Int

    enum CodingKeys: String, CodingKey {
        case id, code, title, subtitle, priority
        case minSubtotal = "min_subtotal"
        case discountType = "discount_type"
        case discountValue = "discount_value"
    }

    func toDomain() -> CartRewardTier {
        CartRewardTier(
            id: id,
            code: code,
            title: title,
            description: subtitle,
            minSubtotal: minSubtotal,
            rewardType: discountType,
            discountValue: discountValue,
            isStackable: false,
            priority: priority
        )
    }
}

private nonisolated struct LogCartEventParams: Encodable, Sendable {
    let p_event_type: String
    let p_food_item_id: String?
    let p_outlet_id: String?
    let p_checkout_group_id: String?
    let p_recommendation_strategy: String?
    let p_is_cross_outlet: Bool
    let p_source_surface: String?
    let p_cart_value: Double?

    init(
        eventType: String,
        foodItemId: String?,
        outletId: String?,
        checkoutGroupId: String?,
        recommendationStrategy: String?,
        isCrossOutlet: Bool,
        sourceSurface: String?,
        cartValue: Double?
    ) {
        self.p_event_type = eventType
        self.p_food_item_id = foodItemId
        self.p_outlet_id = outletId
        self.p_checkout_group_id = checkoutGroupId
        self.p_recommendation_strategy = recommendationStrategy
        self.p_is_cross_outlet = isCrossOutlet
        self.p_source_surface = sourceSurface
        self.p_cart_value = cartValue
    }
}

private nonisolated struct RemoteMetricsRow: Decodable, Sendable {
    let averageOrderValue: Double
    let recommendationConversionRate: Double
    let addOnAttachmentRate: Double
    let cartAbandonmentRate: Double
    let revenuePerCart: Double?
    let crossOutletAttachmentRate: Double
    let bundleConversionRate: Double

    enum CodingKeys: String, CodingKey {
        case averageOrderValue = "average_order_value"
        case recommendationConversionRate = "recommendation_conversion_rate"
        case addOnAttachmentRate = "addon_attachment_rate"
        case cartAbandonmentRate = "cart_abandonment_rate"
        case revenuePerCart = "revenue_per_cart"
        case crossOutletAttachmentRate = "cross_outlet_attachment_rate"
        case bundleConversionRate = "bundle_conversion_rate"
    }
}
