import Foundation

nonisolated enum CartRecommendationSource: String, Sendable, Hashable, Codable {
    case coOccurrence = "co_occurrence"
    case rule = "rule"
    case popular = "popular"
    case crossOutlet = "cross_outlet"
}

nonisolated struct CartRecommendation: Sendable, Hashable, Identifiable {
    let foodItemId: String
    let outletId: String
    let outletName: String
    let foodName: String
    let foodImageUrl: String?
    let price: Double
    let isVeg: Bool
    let isAvailable: Bool
    let isOutletOpen: Bool
    let categoryName: String
    let reasonBadge: String
    let source: CartRecommendationSource
    let coOrderCount: Int
    let confidenceScore: Double
    let isSameOutlet: Bool

    var id: String { foodItemId }

    /// Only cite quantitative co-order social proof when >= 3 real co-orders exist.
    var displayReason: String {
        if source == .coOccurrence && coOrderCount >= 3 {
            return "Ordered together \(coOrderCount)×"
        }
        return reasonBadge
    }

    func toFoodItem() -> FoodItem {
        FoodItem(
            id: foodItemId,
            name: foodName,
            description: reasonBadge,
            imageUrl: foodImageUrl,
            price: price,
            outletId: outletId,
            outletName: outletName,
            category: categoryName,
            isVeg: isVeg,
            isAvailable: isAvailable && isOutletOpen,
            prepTimeMinutes: 10,
            rating: 0,
            totalReviews: 0,
            ingredients: [],
            customizations: [],
            tags: [],
            calories: nil,
            isPopular: source == .popular,
            isRecommended: true,
            isFavorite: false
        )
    }
}

nonisolated struct CartBundle: Sendable, Hashable, Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let items: [CartRecommendation]
    let sourceLabel: String
    let isRuleBased: Bool

    var totalPrice: Double {
        items.reduce(0) { $0 + $1.price }
    }
}

nonisolated struct CartRewardTier: Sendable, Hashable, Identifiable {
    let id: String
    let code: String
    let title: String
    let description: String
    let minSubtotal: Double
    let rewardType: String
    let discountValue: Double
    let isStackable: Bool
    let priority: Int

    func discountAmount(for subtotal: Double) -> Double {
        guard subtotal >= minSubtotal else { return 0 }
        switch rewardType.uppercased() {
        case "FIXED_AMOUNT", "FLAT_DISCOUNT":
            return max(0, min(discountValue, subtotal))
        case "PERCENTAGE", "PERCENT_DISCOUNT":
            return max(0, min((subtotal * discountValue) / 100.0, subtotal))
        default:
            return max(0, min(discountValue, subtotal))
        }
    }
}

nonisolated struct CartRewardProgress: Sendable, Hashable {
    let activeTier: CartRewardTier?
    let nextTier: CartRewardTier?
    let currentSubtotal: Double
    let amountRemaining: Double
    let progressFraction: Double
    let unlockedDiscountAmount: Double
    let headline: String
    let subheadline: String

    /// Computes dynamic non-stackable reward progress against server-configured tiers.
    static func compute(subtotal: Double, tiers: [CartRewardTier]) -> CartRewardProgress? {
        let sorted = tiers.sorted {
            if $0.minSubtotal != $1.minSubtotal { return $0.minSubtotal < $1.minSubtotal }
            return $0.priority > $1.priority
        }
        guard !sorted.isEmpty else { return nil }

        let unlocked = sorted.filter { subtotal >= $0.minSubtotal }
        // Never accidentally stack incompatible offers: select the single highest-value unlocked tier.
        let active = unlocked.max {
            let lhsDisc = $0.discountAmount(for: subtotal)
            let rhsDisc = $1.discountAmount(for: subtotal)
            if lhsDisc != rhsDisc { return lhsDisc < rhsDisc }
            return $0.priority < $1.priority
        }
        let next = sorted.first { $0.minSubtotal > subtotal }
        let unlockedDiscount = active?.discountAmount(for: subtotal) ?? 0

        if let next {
            let remaining = max(0, next.minSubtotal - subtotal)
            let fraction = next.minSubtotal > 0 ? min(1.0, max(0.0, subtotal / next.minSubtotal)) : 0
            let roundedRemaining = Int(ceil(remaining))
            let headline: String
            let subheadline: String
            if let active {
                let saved = Int(round(unlockedDiscount))
                headline = "\(active.code) unlocked (₹\(saved) off) · Add ₹\(roundedRemaining) more for \(next.title)"
                subheadline = "Upgrades non-stackable reward at ₹\(Int(ceil(next.minSubtotal)))"
            } else {
                headline = "Add ₹\(roundedRemaining) more to unlock \(next.title)"
                subheadline = next.description
            }
            return CartRewardProgress(
                activeTier: active,
                nextTier: next,
                currentSubtotal: subtotal,
                amountRemaining: remaining,
                progressFraction: fraction,
                unlockedDiscountAmount: unlockedDiscount,
                headline: headline,
                subheadline: subheadline
            )
        } else if let active {
            let saved = Int(round(unlockedDiscount))
            return CartRewardProgress(
                activeTier: active,
                nextTier: nil,
                currentSubtotal: subtotal,
                amountRemaining: 0,
                progressFraction: 1.0,
                unlockedDiscountAmount: unlockedDiscount,
                headline: "\(active.title) unlocked — saving ₹\(saved)!",
                subheadline: "Applied at checkout · verified server-side"
            )
        }
        return nil
    }
}

nonisolated enum CartAnalyticsEventType: String, Sendable, CaseIterable, Codable {
    case productAddedToCart = "product_added_to_cart"
    case productRemovedFromCart = "product_removed_from_cart"
    case recommendationImpression = "recommendation_impression"
    case recommendationClicked = "recommendation_clicked"
    case recommendationAdded = "recommendation_added"
    case bundleViewed = "bundle_viewed"
    case bundlePurchased = "bundle_purchased"
    case rewardProgressViewed = "reward_progress_viewed"
    case checkoutStarted = "checkout_started"
    case checkoutCompleted = "checkout_completed"
    case checkoutAbandoned = "checkout_abandoned"
}

nonisolated struct CartAnalyticsEventPayload: Sendable, Hashable {
    let eventType: CartAnalyticsEventType
    let foodItemId: String?
    let outletId: String?
    let checkoutGroupId: String?
    let recommendationSource: String?
    let isRecommended: Bool
    let cartSubtotal: Double?
    let cartItemCount: Int?
    let outletCount: Int?
    let sessionId: String?
    let metadata: [String: String]

    init(
        eventType: CartAnalyticsEventType,
        foodItemId: String? = nil,
        outletId: String? = nil,
        checkoutGroupId: String? = nil,
        recommendationSource: String? = nil,
        isRecommended: Bool = false,
        cartSubtotal: Double? = nil,
        cartItemCount: Int? = nil,
        outletCount: Int? = nil,
        sessionId: String? = nil,
        metadata: [String: String] = [:]
    ) {
        self.eventType = eventType
        self.foodItemId = foodItemId
        self.outletId = outletId
        self.checkoutGroupId = checkoutGroupId
        self.recommendationSource = recommendationSource
        self.isRecommended = isRecommended
        self.cartSubtotal = cartSubtotal
        self.cartItemCount = cartItemCount
        self.outletCount = outletCount
        self.sessionId = sessionId
        self.metadata = metadata
    }
}

nonisolated struct CartConversionMetrics: Sendable, Hashable {
    let averageOrderValue: Double
    let recommendationConversionRate: Double
    let addOnAttachmentRate: Double
    let cartAbandonmentRate: Double
    let revenuePerCart: Double
    let crossOutletAttachmentRate: Double
    let bundleConversionRate: Double
}
