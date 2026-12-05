import Foundation
import Observation

@MainActor
@Observable
final class CartViewModel {
    private(set) var cart: Cart?
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    /// One-time notice consumed if present.
    private(set) var legacyNotice: String?

    // Intelligent Cart state
    private(set) var recommendations: [CartRecommendation] = []
    private(set) var bundles: [CartBundle] = []
    private(set) var rewardTiers: [CartRewardTier] = []
    private(set) var rewardProgress: CartRewardProgress?
    private(set) var addingRecommendationIds: Set<String> = []
    private(set) var addingBundleId: String?

    private let repository: CartRepository
    private let intelligence: CartIntelligenceRepository
    private var observeTask: Task<Void, Never>?
    private var intelligenceTask: Task<Void, Never>?
    private var impressedRecommendationIds: Set<String> = []
    private var impressedBundleIds: Set<String> = []
    private var loggedRewardProgress = false
    private var rewardsLoaded = false

    init(
        cart: CartRepository,
        intelligence: CartIntelligenceRepository? = nil
    ) {
        self.repository = cart
        self.intelligence = intelligence ?? NoopCartIntelligenceRepository()
    }

    var isEmpty: Bool { cart?.isEmpty ?? true }
    var itemCount: Int { cart?.totalItems ?? 0 }
    var subtotal: Double { cart?.subtotal ?? 0 }
    var tax: Double { cart?.tax ?? 0 }
    var total: Double { cart?.total ?? 0 }

    var discountAmount: Double { rewardProgress?.unlockedDiscountAmount ?? 0 }
    var payableTotal: Double { max(0, subtotal - discountAmount) + tax }
    var hasBlockingAvailabilityIssue: Bool { cart?.hasUnavailableItems ?? false }

    var blockingReason: String? {
        guard let cart else { return nil }
        let closedOutlets = cart.sections
            .filter { !$0.isOutletOpen }
            .map { $0.outletName.isEmpty ? "A stall" : $0.outletName }
        if !closedOutlets.isEmpty {
            return "\(closedOutlets.joined(separator: ", ")) is currently closed. Remove its items to proceed."
        }
        let unavailableItems = cart.items.filter { !$0.isAvailable }.map(\.foodName)
        if !unavailableItems.isEmpty {
            return "\(unavailableItems.joined(separator: ", ")) just went out of stock. Remove unavailable items to continue."
        }
        return nil
    }

    func start() {
        guard observeTask == nil else { return }
        observeTask = Task { [weak self] in
            guard let self else { return }
            for await updated in self.repository.observeCart() {
                await self.applyCartUpdate(updated)
            }
        }
        Task { [weak self] in
            guard let self else { return }
            self.isLoading = true
            defer { self.isLoading = false }
            await self.sync()
            self.legacyNotice = await self.repository.takeLegacyCartNotice()
        }
    }

    /// Pull-to-refresh entry point (also used by `start`).
    func sync() async {
        do {
            try await repository.syncFromBackend()
        } catch is CancellationError {
            // Ignore — view went away.
        } catch {
            print("⚠️ [CartViewModel] backend sync failed: \(error)")
            if isEmpty {
                errorMessage = error.localizedDescription
            }
        }
        if let latest = await repository.currentCart() {
            await applyCartUpdate(latest)
        }
    }

    func stop() {
        observeTask?.cancel()
        observeTask = nil
        intelligenceTask?.cancel()
        intelligenceTask = nil
    }

    // MARK: - Mutations

    func updateQuantity(_ item: CartItem, quantity: Int) async {
        errorMessage = nil
        let previousQty = item.quantity
        do {
            let updated = try await repository.updateQuantity(cartItemId: item.id, quantity: quantity)
            let eventType: CartAnalyticsEventType = quantity < previousQty
                ? .productRemovedFromCart
                : .productAddedToCart
            await intelligence.logEvent(
                CartAnalyticsEventPayload(
                    eventType: eventType,
                    foodItemId: item.foodItemId,
                    outletId: item.outletId,
                    cartSubtotal: updated.subtotal,
                    cartItemCount: updated.totalItems,
                    outletCount: updated.outletCount
                )
            )
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func removeItem(_ item: CartItem) async {
        errorMessage = nil
        do {
            let updated = try await repository.removeItem(cartItemId: item.id)
            await intelligence.logEvent(
                CartAnalyticsEventPayload(
                    eventType: .productRemovedFromCart,
                    foodItemId: item.foodItemId,
                    outletId: item.outletId,
                    cartSubtotal: updated.subtotal,
                    cartItemCount: updated.totalItems,
                    outletCount: updated.outletCount
                )
            )
        } catch CartError.emptyCart {
            await intelligence.logEvent(
                CartAnalyticsEventPayload(
                    eventType: .productRemovedFromCart,
                    foodItemId: item.foodItemId,
                    outletId: item.outletId,
                    cartSubtotal: 0,
                    cartItemCount: 0,
                    outletCount: 0
                )
            )
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func clearCart() async {
        errorMessage = nil
        do {
            try await repository.clearCart()
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func addRecommendation(_ rec: CartRecommendation) async {
        guard !addingRecommendationIds.contains(rec.foodItemId) else { return }
        errorMessage = nil
        addingRecommendationIds.insert(rec.foodItemId)
        defer { addingRecommendationIds.remove(rec.foodItemId) }

        await intelligence.logEvent(
            CartAnalyticsEventPayload(
                eventType: .recommendationClicked,
                foodItemId: rec.foodItemId,
                outletId: rec.outletId,
                recommendationSource: rec.source.rawValue,
                isRecommended: true,
                cartSubtotal: subtotal,
                cartItemCount: itemCount,
                outletCount: cart?.outletCount
            )
        )

        do {
            let updated = try await repository.addItem(
                CartAddRequest(
                    foodItem: rec.toFoodItem(),
                    outletName: rec.outletName
                )
            )
            await intelligence.logEvent(
                CartAnalyticsEventPayload(
                    eventType: .recommendationAdded,
                    foodItemId: rec.foodItemId,
                    outletId: rec.outletId,
                    recommendationSource: rec.source.rawValue,
                    isRecommended: true,
                    cartSubtotal: updated.subtotal,
                    cartItemCount: updated.totalItems,
                    outletCount: updated.outletCount
                )
            )
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func addBundle(_ bundle: CartBundle) async {
        guard addingBundleId == nil else { return }
        errorMessage = nil
        addingBundleId = bundle.id
        defer { addingBundleId = nil }

        let existingFoodIds = Set(cart?.items.map(\.foodItemId) ?? [])
        var latestCart: Cart? = cart
        var addedAny = false

        for item in bundle.items where !existingFoodIds.contains(item.foodItemId) && item.isAvailable && item.isOutletOpen {
            do {
                let updated = try await repository.addItem(
                    CartAddRequest(
                        foodItem: item.toFoodItem(),
                        outletName: item.outletName
                    )
                )
                latestCart = updated
                addedAny = true
                await intelligence.logEvent(
                    CartAnalyticsEventPayload(
                        eventType: .recommendationAdded,
                        foodItemId: item.foodItemId,
                        outletId: item.outletId,
                        recommendationSource: "bundle:\(bundle.id)",
                        isRecommended: true,
                        cartSubtotal: updated.subtotal,
                        cartItemCount: updated.totalItems,
                        outletCount: updated.outletCount
                    )
                )
            } catch {
                errorMessage = error.localizedDescription
            }
        }

        if addedAny {
            await intelligence.logEvent(
                CartAnalyticsEventPayload(
                    eventType: .bundlePurchased,
                    recommendationSource: bundle.sourceLabel,
                    isRecommended: true,
                    cartSubtotal: latestCart?.subtotal,
                    cartItemCount: latestCart?.totalItems,
                    outletCount: latestCart?.outletCount,
                    metadata: ["bundle_id": bundle.id]
                )
            )
        }
    }

    func logCheckoutStarted() async {
        guard let cart, !cart.isEmpty else { return }
        await intelligence.logEvent(
            CartAnalyticsEventPayload(
                eventType: .checkoutStarted,
                cartSubtotal: cart.subtotal,
                cartItemCount: cart.totalItems,
                outletCount: cart.outletCount
            )
        )
    }

    func dismissLegacyNotice() {
        legacyNotice = nil
    }

    // MARK: - Intelligence Refresh

    private func applyCartUpdate(_ raw: Cart?) async {
        guard let raw, !raw.isEmpty else {
            cart = raw
            recommendations = []
            bundles = []
            rewardProgress = nil
            return
        }

        cart = raw
        if !rewardsLoaded {
            rewardsLoaded = true
            rewardTiers = await intelligence.fetchRewardTiers()
        }
        rewardProgress = CartRewardProgress.compute(subtotal: raw.subtotal, tiers: rewardTiers)

        intelligenceTask?.cancel()
        intelligenceTask = Task { [weak self] in
            guard let self else { return }
            let evaluated = await self.intelligence.evaluateCartAvailability(cart: raw)
            guard !Task.isCancelled else { return }
            self.cart = evaluated
            self.rewardProgress = CartRewardProgress.compute(
                subtotal: evaluated.subtotal,
                tiers: self.rewardTiers
            )

            if let progress = self.rewardProgress, !self.loggedRewardProgress {
                self.loggedRewardProgress = true
                await self.intelligence.logEvent(
                    CartAnalyticsEventPayload(
                        eventType: .rewardProgressViewed,
                        cartSubtotal: evaluated.subtotal,
                        cartItemCount: evaluated.totalItems,
                        outletCount: evaluated.outletCount,
                        metadata: ["tier_code": progress.activeTier?.code ?? progress.nextTier?.code ?? ""]
                    )
                )
            }

            let recs = await self.intelligence.fetchRecommendations(for: evaluated, limit: 8)
            guard !Task.isCancelled else { return }
            self.recommendations = recs
            let builtBundles = self.intelligence.buildFrequentlyBoughtTogetherBundles(
                for: evaluated,
                recommendations: recs
            )
            self.bundles = builtBundles

            for rec in recs where self.impressedRecommendationIds.insert(rec.foodItemId).inserted {
                await self.intelligence.logEvent(
                    CartAnalyticsEventPayload(
                        eventType: .recommendationImpression,
                        foodItemId: rec.foodItemId,
                        outletId: rec.outletId,
                        recommendationSource: rec.source.rawValue,
                        isRecommended: true,
                        cartSubtotal: evaluated.subtotal,
                        cartItemCount: evaluated.totalItems,
                        outletCount: evaluated.outletCount
                    )
                )
            }

            for bundle in builtBundles where self.impressedBundleIds.insert(bundle.id).inserted {
                await self.intelligence.logEvent(
                    CartAnalyticsEventPayload(
                        eventType: .bundleViewed,
                        recommendationSource: bundle.sourceLabel,
                        isRecommended: true,
                        cartSubtotal: evaluated.subtotal,
                        cartItemCount: evaluated.totalItems,
                        outletCount: evaluated.outletCount,
                        metadata: ["bundle_id": bundle.id]
                    )
                )
            }
        }
    }
}
