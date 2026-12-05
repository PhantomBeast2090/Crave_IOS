import Foundation
import Supabase

// MARK: - Remote DTOs (tolerant)

private struct RemoteCartRow: Decodable, Sendable {
    let id: String
    let userId: String
    let outletId: String?
    let subtotal: Double
    let tax: Double
    let total: Double
    /// Server `updated_at`, used to resolve local-vs-remote conflicts by
    /// freshness. Empty when the column is absent/unparseable (then the
    /// merge falls back to outlet matching).
    let updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case outletId = "outlet_id"
        case subtotal, tax, total
        case updatedAt = "updated_at"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        userId = (try? c.decodeIfPresent(String.self, forKey: .userId)) ?? ""
        outletId = try? c.decodeIfPresent(String.self, forKey: .outletId)
        subtotal = Self.flexDouble(c, key: .subtotal)
        tax = Self.flexDouble(c, key: .tax)
        total = Self.flexDouble(c, key: .total)
        updatedAt = (try? c.decodeIfPresent(String.self, forKey: .updatedAt)) ?? ""
    }

    private static func flexDouble(_ c: KeyedDecodingContainer<CodingKeys>, key: CodingKeys) -> Double {
        let d: Double? = try? c.decodeIfPresent(Double.self, forKey: key)
        if let d { return d }
        let i: Int? = try? c.decodeIfPresent(Int.self, forKey: key)
        if let i { return Double(i) }
        let s: String? = try? c.decodeIfPresent(String.self, forKey: key)
        if let s, let d = Double(s) { return d }
        return 0
    }
}

private struct RemoteCartInsert: Encodable, Sendable {
    let id: String
    let userId: String
    let outletId: String?
    let subtotal: Double
    let tax: Double
    let total: Double

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case outletId = "outlet_id"
        case subtotal, tax, total
    }
}

private struct RemoteCartTotalsUpdate: Encodable, Sendable {
    let outletId: String
    let subtotal: Double
    let tax: Double
    let total: Double

    enum CodingKeys: String, CodingKey {
        case outletId = "outlet_id"
        case subtotal, tax, total
    }
}

private struct RemoteCartItemJoin: Decodable, Sendable {
    let id: String
    let cartId: String
    let foodItemId: String
    let quantity: Int
    let price: Double
    let isVeg: Bool
    let specialInstructions: String?
    let foodName: String
    let foodImageUrl: String?
    let outletName: String

    enum CodingKeys: String, CodingKey {
        case id, quantity, price
        case cartId = "cart_id"
        case foodItemId = "food_item_id"
        case isVeg = "is_veg"
        case specialInstructions = "special_instructions"
        case foodItems = "food_items"
    }

    enum FoodKeys: String, CodingKey {
        case name
        case imageUrl = "image_url"
        case outlets
    }

    enum OutletKeys: String, CodingKey {
        case name
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        cartId = (try? c.decodeIfPresent(String.self, forKey: .cartId)) ?? ""
        foodItemId = (try? c.decodeIfPresent(String.self, forKey: .foodItemId)) ?? ""
        quantity = (try? c.decodeIfPresent(Int.self, forKey: .quantity)) ?? 1
        let d: Double? = try? c.decodeIfPresent(Double.self, forKey: .price)
        let i: Int? = try? c.decodeIfPresent(Int.self, forKey: .price)
        price = d ?? (i.map(Double.init) ?? 0)
        isVeg = (try? c.decodeIfPresent(Bool.self, forKey: .isVeg)) ?? true
        specialInstructions = try? c.decodeIfPresent(String.self, forKey: .specialInstructions)
        if let food = try? c.nestedContainer(keyedBy: FoodKeys.self, forKey: .foodItems) {
            foodName = (try? food.decodeIfPresent(String.self, forKey: .name)) ?? "Unknown"
            foodImageUrl = try? food.decodeIfPresent(String.self, forKey: .imageUrl)
            if let outlet = try? food.nestedContainer(keyedBy: OutletKeys.self, forKey: .outlets) {
                outletName = (try? outlet.decodeIfPresent(String.self, forKey: .name)) ?? "Unknown Outlet"
            } else {
                outletName = "Unknown Outlet"
            }
        } else {
            foodName = "Unknown"
            foodImageUrl = nil
            outletName = "Unknown Outlet"
        }
    }
}

private struct RemoteCartItemInsert: Encodable, Sendable {
    let id: String
    let cartId: String
    let foodItemId: String
    let quantity: Int
    let price: Double
    let isVeg: Bool
    let specialInstructions: String?

    enum CodingKeys: String, CodingKey {
        case id
        case cartId = "cart_id"
        case foodItemId = "food_item_id"
        case quantity, price
        case isVeg = "is_veg"
        case specialInstructions = "special_instructions"
    }
}

private struct RemoteCustomizationRow: Decodable, Sendable {
    let cartItemId: String
    let variantId: String
    let optionId: String
    let extraPrice: Double

    enum CodingKeys: String, CodingKey {
        case cartItemId = "cart_item_id"
        case variantId = "variant_id"
        case optionId = "food_item_id"
    }

    // NOTE: actual column is `option_id`; CodingKeys above intentionally
    // lists the wire name per key — see init for tolerant handling.
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: LooseKeys.self)
        func s(_ keys: String...) -> String {
            for k in keys {
                guard let key = LooseKeys(stringValue: k) else { continue }
                let v: String? = try? c.decodeIfPresent(String.self, forKey: key)
                if let v { return v }
            }
            return ""
        }
        cartItemId = s("cart_item_id")
        variantId = s("variant_id")
        optionId = s("option_id")
        let d: Double? = (try? c.decodeIfPresent(Double.self, forKey: LooseKeys(stringValue: "extra_price")!)) ?? nil
        let i: Int? = (try? c.decodeIfPresent(Int.self, forKey: LooseKeys(stringValue: "extra_price")!)) ?? nil
        extraPrice = d ?? (i.map(Double.init) ?? 0)
    }

    private struct LooseKeys: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }
}

private struct RemoteCustomizationInsert: Encodable, Sendable {
    let cartItemId: String
    let variantId: String
    let optionId: String
    let extraPrice: Double

    enum CodingKeys: String, CodingKey {
        case cartItemId = "cart_item_id"
        case variantId = "variant_id"
        case optionId = "option_id"
        case extraPrice = "extra_price"
    }
}

private struct VariantNameRow: Decodable, Sendable {
    let id: String
    let foodItemId: String
    let name: String
    let options: [VariantOptionNameRow]?

    enum CodingKeys: String, CodingKey {
        case id, name
        case foodItemId = "food_item_id"
        case options = "food_variant_options"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        foodItemId = (try? c.decodeIfPresent(String.self, forKey: .foodItemId)) ?? ""
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        options = try? c.decodeIfPresent([VariantOptionNameRow].self, forKey: .options)
    }
}

private struct VariantOptionNameRow: Decodable, Sendable {
    let id: String
    let name: String
    let extraPrice: Double

    enum CodingKeys: String, CodingKey {
        case id, name
        case extraPrice = "extra_price"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        let d: Double? = try? c.decodeIfPresent(Double.self, forKey: .extraPrice)
        let i: Int? = try? c.decodeIfPresent(Int.self, forKey: .extraPrice)
        extraPrice = d ?? (i.map(Double.init) ?? 0)
    }
}

// MARK: - Repository

/// Cart repository: SwiftData is the UI source of truth; the backend
/// (carts / cart_items / cart_item_customizations) is synced on every
/// mutation (best-effort) and authoritatively before checkout.
@MainActor
final class SupabaseCartRepository: CartRepository, Sendable {
    private let client: SupabaseClient
    private let store: CartLocalStore
    /// Set when a legacy multi-outlet cart is collapsed; consumed once by the
    /// cart screen so the removed lines are never dropped silently.
    private var pendingLegacyNotice: String?

    init(client: SupabaseClient = SupabaseClientProvider.shared, store: CartLocalStore) {
        self.client = client
        self.store = store
    }

    private var userId: String? { client.auth.currentSession?.user.id.uuidString }

    // MARK: - Reads

    func observeCart() -> AsyncStream<Cart?> {
        // The store yields Sendable snapshots; this fan-out captures only
        // Sendable values (no `self`), so no actor boundary is crossed.
        let carts = store.observe()
        return AsyncStream { continuation in
            let task = Task { @MainActor in
                for await cart in carts {
                    continuation.yield(cart)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func currentCart() async -> Cart? {
        CartSnapshot.make(from: await store.loadAll())
    }

    func cartOutletId() async -> String? {
        CartSnapshot.make(from: await store.loadAll())?.outletId
    }

    static func snapshot(from entities: [CartItemEntity]) -> Cart? {
        CartSnapshot.make(from: entities)
    }

    // MARK: - Sync helpers

    /// Clock-skew tolerance for local-vs-remote freshness comparisons. Ties
    /// and close calls resolve to the server (authoritative posture).
    private static let syncSkewTolerance: TimeInterval = 60

    private static let syncFractionalFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let syncPlainFormatter = ISO8601DateFormatter()

    /// Parse a Supabase timestamp (`updated_at`). Nil when absent/unparseable —
    /// callers fall back to outlet matching in that case.
    private static func serverDate(_ string: String) -> Date? {
        guard !string.isEmpty else { return nil }
        return syncFractionalFormatter.date(from: string) ?? syncPlainFormatter.date(from: string)
    }

    // MARK: - Mutations

    @discardableResult
    func addItem(_ request: CartAddRequest) async throws -> Cart {
        guard request.foodItem.isAvailable else { throw CartError.unavailable }
        guard request.quantity >= 1 else { throw CartError.invalidQuantity }
        let qty = min(request.quantity, CartMath.maxQuantity)

        let existing = await store.loadAll()

        let key = CartMath.customizationKey(request.customizations)
        if let match = existing.first(where: {
            $0.foodItemId == request.foodItem.id
                && $0.customizationKey == key
                && $0.outletId == request.foodItem.outletId
        }) {
            match.quantity = min(match.quantity + qty, CartMath.maxQuantity)
            try await store.upsert(match)
        } else {
            let entity = CartItemEntity(
                foodItemId: request.foodItem.id,
                foodName: request.foodItem.name,
                foodImageUrl: request.foodItem.imageUrl,
                outletId: request.foodItem.outletId,
                outletName: request.outletName,
                price: request.foodItem.price,
                quantity: qty,
                isVeg: request.foodItem.isVeg,
                specialInstructions: request.specialInstructions,
                customizations: request.customizations
            )
            try await store.upsert(entity)
        }
        await store.notifyChanged()

        // Best-effort sync; checkout re-syncs authoritatively.
        do { try await pushToBackend() } catch {
            print("⚠️ [Cart] background sync failed: \(describeDecodingError(error))")
        }
        return await currentCart() ?? CartMath.snapshot(
            outletId: request.foodItem.outletId,
            outletName: request.outletName,
            items: []
        )
    }

    @discardableResult
    func replaceCart(with request: CartAddRequest) async throws -> Cart {
        // Validate before clearing so a bad request never destroys the cart.
        guard request.foodItem.isAvailable else { throw CartError.unavailable }
        guard request.quantity >= 1 else { throw CartError.invalidQuantity }
        let qty = min(request.quantity, CartMath.maxQuantity)

        try await store.clear()
        let entity = CartItemEntity(
            foodItemId: request.foodItem.id,
            foodName: request.foodItem.name,
            foodImageUrl: request.foodItem.imageUrl,
            outletId: request.foodItem.outletId,
            outletName: request.outletName,
            price: request.foodItem.price,
            quantity: qty,
            isVeg: request.foodItem.isVeg,
            specialInstructions: request.specialInstructions,
            customizations: request.customizations
        )
        try await store.upsert(entity)
        await store.notifyChanged()

        do { try await pushToBackend() } catch {
            print("⚠️ [Cart] background sync failed: \(describeDecodingError(error))")
        }
        return await currentCart() ?? CartMath.snapshot(
            outletId: request.foodItem.outletId,
            outletName: request.outletName,
            items: [entity.toCartItem()]
        )
    }

    @discardableResult
    func updateQuantity(cartItemId: String, quantity: Int) async throws -> Cart {
        let items = await store.loadAll()
        guard let match = items.first(where: { $0.id == cartItemId }) else { throw CartError.emptyCart }
        if quantity <= 0 {
            try await store.delete(id: cartItemId)
        } else {
            match.quantity = min(quantity, CartMath.maxQuantity)
            try await store.upsert(match)
        }
        await store.notifyChanged()
        do { try await pushToBackend() } catch {
            print("⚠️ [Cart] background sync failed: \(describeDecodingError(error))")
        }
        guard let cart = await currentCart() else { throw CartError.emptyCart }
        return cart
    }

    @discardableResult
    func removeItem(cartItemId: String) async throws -> Cart {
        try await store.delete(id: cartItemId)
        await store.notifyChanged()
        do { try await pushToBackend() } catch {
            print("⚠️ [Cart] background sync failed: \(describeDecodingError(error))")
        }
        guard let cart = await currentCart() else { throw CartError.emptyCart }
        return cart
    }

    func clearCart() async throws {
        try await store.clear()
        await store.notifyChanged()
        // Best-effort backend delete (mirrors Android: failures swallowed).
        if let uid = userId {
            do {
                try await client.from("carts").delete().eq("user_id", value: uid).execute()
            } catch {
                print("⚠️ [Cart] backend clear failed: \(describeDecodingError(error))")
            }
        }
    }

    func clearLocal() async throws {
        try await store.clear()
        await store.notifyChanged()
    }

    // MARK: - Backend sync

    /// Pull backend cart → local (call after login).
    ///
    /// Merge policy — a local cart must never vanish silently:
    /// - No remote cart row → keep local; it is pushed on next mutation.
    /// - Any fetch *failure* → keep local untouched and throw so callers can
    ///   surface it. A failed fetch is never treated as an empty remote cart.
    /// - Remote cart with zero items → adopt it only if the server row is
    ///   fresher than local lines (e.g. post-payment server clear); a stale
    ///   residue row must not wipe just-added items.
    /// - Different outlet → freshest side wins (60s clock-skew tolerance,
    ///   ties go to the server); same outlet → merge local-only lines in.
    func syncFromBackend() async throws {
        guard let uid = userId else { return }

        // Multi-outlet carts: one remote `carts` row per (user_id, outlet_id).
        let remote: [RemoteCartRow]
        do {
            remote = try await client.from("carts")
                .select()
                .eq("user_id", value: uid)
                .order("updated_at", ascending: false)
                .execute()
                .value
        } catch {
            throw AppError.message("Couldn't sync cart: \(describeDecodingError(error))")
        }
        guard !remote.isEmpty else { return } // keep local

        // Deduplicate only if multiple server rows share the exact same outlet.
        var keptCarts: [RemoteCartRow] = []
        var seenOutlets: Set<String> = []
        for row in remote {
            let key = row.outletId ?? ""
            if seenOutlets.insert(key).inserted {
                keptCarts.append(row)
            } else {
                _ = try? await client.from("carts").delete().eq("id", value: row.id).execute()
            }
        }

        let cartIds = keptCarts.map(\.id)
        let outletByCartId = Dictionary(uniqueKeysWithValues: keptCarts.map { ($0.id, $0.outletId ?? "") })

        let itemRows: [RemoteCartItemJoin]
        do {
            itemRows = try await client.from("cart_items")
                .select("id, cart_id, food_item_id, quantity, price, is_veg, special_instructions, food_items(name, image_url, outlets(name))")
                .in("cart_id", values: cartIds)
                .execute()
                .value
        } catch {
            throw AppError.message("Couldn't sync cart: \(describeDecodingError(error))")
        }

        var customsByItem: [String: [RemoteCustomizationRow]] = [:]
        let ids = itemRows.map { $0.id }
        if !ids.isEmpty {
            do {
                let rows: [RemoteCustomizationRow] = try await client.from("cart_item_customizations")
                    .select()
                    .in("cart_item_id", values: ids)
                    .execute()
                    .value
                for r in rows { customsByItem[r.cartItemId, default: []].append(r) }
            } catch {
                throw AppError.message("Couldn't sync cart: \(describeDecodingError(error))")
            }
        }

        // Resolve variant/option display names in one query.
        var variantNames: [String: String] = [:] // "variantId/optionId" -> "Variant: Option"
        var optionExtras: [String: Double] = [:]
        let foodIds = Array(Set(itemRows.map { $0.foodItemId })).filter { !$0.isEmpty }
        if !foodIds.isEmpty {
            do {
                let variants: [VariantNameRow] = try await client.from("food_variants")
                    .select("id, food_item_id, name, food_variant_options(id, name, extra_price)")
                    .in("food_item_id", values: foodIds)
                    .execute()
                    .value
                for v in variants {
                    for o in v.options ?? [] {
                        variantNames["\(v.id)/\(o.id)"] = "\(v.name): \(o.name)"
                        optionExtras[o.id] = o.extraPrice
                    }
                }
            } catch {
                throw AppError.message("Couldn't sync cart: \(describeDecodingError(error))")
            }
        }

        let remoteItems = itemRows.map { item in
            buildEntity(
                item: item,
                outletId: outletByCartId[item.cartId] ?? "",
                customsByItem: customsByItem,
                variantNames: variantNames,
                optionExtras: optionExtras
            )
        }
        let latestRemoteUpdated = keptCarts.compactMap { Self.serverDate($0.updatedAt) }.max()

        switch Self.resolveMultiOutletSync(
            local: await store.loadAll(),
            remote: remoteItems,
            remoteUpdated: latestRemoteUpdated
        ) {
        case .keepLocal:
            break
        case .adopt(let lines):
            try await store.clear()
            for e in lines { try await store.upsert(e) }
            await store.notifyChanged()
        }
    }

    func takeLegacyCartNotice() async -> String? {
        defer { pendingLegacyNotice = nil }
        return pendingLegacyNotice
    }

    private func buildEntity(
        item: RemoteCartItemJoin,
        outletId: String,
        customsByItem: [String: [RemoteCustomizationRow]],
        variantNames: [String: String],
        optionExtras: [String: Double]
    ) -> CartItemEntity {
        let customs = (customsByItem[item.id] ?? []).map { rc -> SelectedCustomization in
            let label = variantNames["\(rc.variantId)/\(rc.optionId)"] ?? ""
            let parts = label.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            return SelectedCustomization(
                customizationId: rc.variantId,
                customizationName: parts.first ?? "",
                optionId: rc.optionId,
                optionName: parts.count > 1 ? parts[1] : label,
                extraPrice: optionExtras[rc.optionId] ?? rc.extraPrice
            )
        }
        return CartItemEntity(
            id: item.id,
            foodItemId: item.foodItemId,
            foodName: item.foodName,
            foodImageUrl: item.foodImageUrl,
            outletId: outletId,
            outletName: item.outletName,
            price: item.price,
            quantity: max(item.quantity, 1),
            isVeg: item.isVeg,
            specialInstructions: item.specialInstructions,
            customizations: customs
        )
    }

    // MARK: - Sync decision (pure, unit-tested)

    enum CartSyncDecision {
        /// Keep the local store untouched (pushed on next mutation/checkout).
        case keepLocal
        /// Replace the local store with these entities.
        case adopt([CartItemEntity])
    }

    /// Resolve a local-vs-remote cart conflict without I/O.
    /// - Remote with zero items is authoritative only when fresher (e.g.
    ///   cleared server-side after payment); stale residue must not wipe
    ///   just-added local lines.
    /// - Different outlets: freshest side wins (ties → server).
    /// - Same outlet (or empty remote outlet): merge local-only lines in.
    static func resolveSync(
        local: [CartItemEntity],
        remote: [CartItemEntity],
        remoteUpdated: Date?
    ) -> CartSyncDecision {
        guard local.first != nil else { return .adopt(remote) }

        let localNewest = local.map(\.createdAt).max()
        func localIsFresher() -> Bool {
            guard let remoteUpdated, let localNewest else { return false }
            return localNewest.addingTimeInterval(syncSkewTolerance) > remoteUpdated
        }

        if remote.isEmpty {
            return localIsFresher() ? .keepLocal : .adopt(remote)
        }

        if let localOutlet = local.first?.outletId,
           let remoteOutlet = remote.first?.outletId,
           !remoteOutlet.isEmpty, localOutlet != remoteOutlet {
            return localIsFresher() ? .keepLocal : .adopt(remote)
        }

        var merged = remote
        let remoteKeys = Set(remote.map { "\($0.foodItemId)|\($0.customizationKey)" })
        for l in local where !remoteKeys.contains("\(l.foodItemId)|\(l.customizationKey)") {
            merged.append(l)
        }
        return .adopt(merged)
    }

    /// Resolve local-vs-remote multi-outlet sync without wiping items added
    /// across multiple outlets while offline or on another session.
    static func resolveMultiOutletSync(
        local: [CartItemEntity],
        remote: [CartItemEntity],
        remoteUpdated: Date?
    ) -> CartSyncDecision {
        guard !local.isEmpty else { return .adopt(remote) }
        let localNewest = local.map(\.createdAt).max()
        func localIsFresher(than reference: [CartItemEntity]) -> Bool {
            guard let remoteUpdated else { return false }
            let newest = reference.map(\.createdAt).max()
            guard let newest else { return false }
            return newest.addingTimeInterval(syncSkewTolerance) > remoteUpdated
        }

        if remote.isEmpty {
            return localIsFresher(than: local) ? .keepLocal : .adopt(remote)
        }

        var merged = remote
        let remoteKeys = Set(remote.map { "\($0.outletId)|\($0.foodItemId)|\($0.customizationKey)" })
        let remoteOutlets = Set(remote.map(\.outletId))
        let localByOutlet = Dictionary(grouping: local, by: \.outletId)

        for (outletId, lines) in localByOutlet {
            if remoteOutlets.contains(outletId) {
                for l in lines where !remoteKeys.contains("\(l.outletId)|\(l.foodItemId)|\(l.customizationKey)") {
                    merged.append(l)
                }
            } else {
                // Keep local-only outlet if it was just added locally (or server date unavailable).
                if remoteUpdated == nil || localIsFresher(than: lines) {
                    merged.append(contentsOf: lines)
                }
            }
        }
        return merged.isEmpty && localNewest != nil ? .keepLocal : .adopt(merged)
    }

    /// Push all local outlet sections → backend `carts` rows (one per outlet).
    /// Throws on primary failure (checkout calls this authoritatively).
    func pushToBackend() async throws {
        guard let uid = userId else { return } // offline/anonymous: local only
        let all = await store.loadAll()

        let existing: [RemoteCartRow] = (try? await client.from("carts")
            .select()
            .eq("user_id", value: uid)
            .order("updated_at", ascending: false)
            .execute()
            .value) ?? []

        guard !all.isEmpty else {
            if !existing.isEmpty {
                try await client.from("carts").delete().eq("user_id", value: uid).execute()
            }
            return
        }

        let grouped = Dictionary(grouping: all, by: \.outletId)
        let orderedOutletIds = grouped.keys.sorted { lhs, rhs in
            let lDate = grouped[lhs]?.map(\.createdAt).min() ?? .distantFuture
            let rDate = grouped[rhs]?.map(\.createdAt).min() ?? .distantFuture
            return lDate < rDate
        }

        // Remove remote carts whose outlet is no longer in the local cart.
        var existingByOutlet: [String: RemoteCartRow] = [:]
        var unclaimedRows: [RemoteCartRow] = []
        for row in existing {
            if let oid = row.outletId, grouped[oid] != nil, existingByOutlet[oid] == nil {
                existingByOutlet[oid] = row
            } else {
                unclaimedRows.append(row)
            }
        }
        for stale in unclaimedRows where grouped.count <= existingByOutlet.count || existingByOutlet.values.count >= grouped.count {
            _ = try? await client.from("carts").delete().eq("id", value: stale.id).execute()
        }

        for outletId in orderedOutletIds {
            guard let lines = grouped[outletId], !lines.isEmpty else { continue }
            let items = lines.map { $0.toCartItem() }
            let t = CartMath.totals(for: items)
            let cartId: String
            if let matched = existingByOutlet[outletId] {
                cartId = matched.id
                try await client.from("carts")
                    .update(RemoteCartTotalsUpdate(outletId: outletId, subtotal: t.subtotal, tax: t.tax, total: t.total))
                    .eq("id", value: cartId)
                    .execute()
            } else if !unclaimedRows.isEmpty {
                let reusable = unclaimedRows.removeFirst()
                cartId = reusable.id
                try await client.from("carts")
                    .update(RemoteCartTotalsUpdate(outletId: outletId, subtotal: t.subtotal, tax: t.tax, total: t.total))
                    .eq("id", value: cartId)
                    .execute()
            } else {
                let newId = UUID().uuidString
                do {
                    try await client.from("carts")
                        .insert(RemoteCartInsert(id: newId, userId: uid, outletId: outletId, subtotal: t.subtotal, tax: t.tax, total: t.total))
                        .execute()
                    cartId = newId
                } catch {
                    // If live DB still has pre-020 unique(user_id) constraint,
                    // preserve local multi-outlet state cleanly and warn.
                    print("⚠️ [Cart] secondary remote cart insert skipped: \(describeDecodingError(error))")
                    continue
                }
            }

            try await client.from("cart_items").delete().eq("cart_id", value: cartId).execute()

            let itemInserts = lines.map { e in
                RemoteCartItemInsert(
                    id: e.id, cartId: cartId, foodItemId: e.foodItemId,
                    quantity: e.quantity, price: e.price, isVeg: e.isVeg,
                    specialInstructions: e.specialInstructions
                )
            }
            try await client.from("cart_items").insert(itemInserts).execute()

            let customInserts = lines.flatMap { e in
                e.customizations.map { c in
                    RemoteCustomizationInsert(cartItemId: e.id, variantId: c.customizationId, optionId: c.optionId, extraPrice: c.extraPrice)
                }
            }
            if !customInserts.isEmpty {
                try await client.from("cart_item_customizations").insert(customInserts).execute()
            }
        }

        // Delete remaining unused remote rows if any were left behind.
        for leftover in unclaimedRows {
            _ = try? await client.from("carts").delete().eq("id", value: leftover.id).execute()
        }
    }
}
