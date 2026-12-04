import Foundation

// =============================================================================
// SearchRankingEngine
// Configurable weighted multi-signal ranker for Dishes, Outlets, Grouped
// Autocomplete Suggestions, and Empty-Result Recovery.
// =============================================================================

nonisolated struct DishRankingWeights: Sendable, Equatable {
    var exactMatch: Double = 45.0
    var prefixMatch: Double = 28.0
    var tokenAndPartialMatch: Double = 22.0
    var fuzzyMatch: Double = 14.0
    var categoryCuisineMatch: Double = 10.0
    var outletMatch: Double = 12.0
    var popularityBoost: Double = 9.0
    var recommendedBoost: Double = 3.0
    var availabilityOpenBoost: Double = 12.0
    var ratingMaxBoost: Double = 6.0

    static let `default` = DishRankingWeights()
}

nonisolated struct OutletRankingWeights: Sendable, Equatable {
    var exactNameMatch: Double = 48.0
    var prefixNameMatch: Double = 32.0
    var partialNameMatch: Double = 24.0
    var fuzzyNameMatch: Double = 18.0
    var openStatusBoost: Double = 24.0
    var matchingDishCountMaxBoost: Double = 14.0
    var ratingMaxBoost: Double = 8.0
    var descriptionOrZoneMatch: Double = 8.0

    static let `default` = OutletRankingWeights()
}

nonisolated struct SearchRankingEngine: Sendable {
    let dishWeights: DishRankingWeights
    let outletWeights: OutletRankingWeights

    init(
        dishWeights: DishRankingWeights = .default,
        outletWeights: OutletRankingWeights = .default
    ) {
        self.dishWeights = dishWeights
        self.outletWeights = outletWeights
    }

    // MARK: - Rank Dishes

    func rankDishes(
        items: [FoodItem],
        outlets: [Outlet],
        parsed: ParsedSearchQuery,
        filter: DishSearchFilterState,
        dismissedAutoConstraints: Set<String> = [],
        page: Int = 0,
        pageSize: Int = 20
    ) -> (results: [RankedDishResult], totalCount: Int, hasMore: Bool) {
        let outletById = Dictionary(uniqueKeysWithValues: outlets.map { ($0.id, $0) })

        // Effective constraints: explicit UI filter wins; otherwise honor parsed constraints unless dismissed.
        let effectiveVeg: Bool? = filter.isVeg ?? (dismissedAutoConstraints.contains("veg") ? nil : parsed.extractedVeg)
        let effectiveMaxPrice: Double? = filter.maxPrice ?? (dismissedAutoConstraints.contains("price") ? nil : parsed.extractedMaxPrice)
        let effectiveBestsellerOnly = filter.bestsellerOnly || (!dismissedAutoConstraints.contains("bestseller") && parsed.extractedBestseller)
        let effectiveAvailableOnly = filter.availableOnly || (!dismissedAutoConstraints.contains("availableNow") && parsed.extractedAvailableNow)
        let effectiveOutletIds: Set<String> = {
            if let explicit = filter.outletId { return [explicit] }
            if !dismissedAutoConstraints.contains("outlet"), !parsed.matchedOutletIds.isEmpty {
                return Set(parsed.matchedOutletIds)
            }
            return []
        }()

        let dishQuery = parsed.dishSearchTerm
        let canonicalTokens = dishQuery.split(separator: " ").map(String.init)
        let hasKeywords = !canonicalTokens.isEmpty || !parsed.cuisineKeywords.isEmpty || !parsed.exploratoryKeywords.isEmpty

        var scored: [RankedDishResult] = []
        scored.reserveCapacity(min(items.count, 128))

        for item in items {
            // Hard filters
            if effectiveAvailableOnly && !item.isAvailable { continue }
            if let effectiveVeg, item.isVeg != effectiveVeg { continue }
            if let effectiveMaxPrice, item.price > effectiveMaxPrice { continue }
            if effectiveBestsellerOnly && !item.isPopular { continue }
            if let category = filter.category, !item.category.caseInsensitiveEquals(category) { continue }

            let outlet = outletById[item.outletId]
            if let outlet, !outlet.isActive { continue }
            if !effectiveOutletIds.isEmpty && !effectiveOutletIds.contains(item.outletId) {
                continue
            }

            let isOutletOpen = outlet?.isOpen ?? true
            if parsed.extractedAvailableNow && !dismissedAutoConstraints.contains("availableNow") && !isOutletOpen {
                continue
            }

            // Text / semantic / exploratory scoring
            let matchEval = scoreDishMatch(
                item: item,
                outlet: outlet,
                parsed: parsed,
                dishQuery: dishQuery,
                canonicalTokens: canonicalTokens
            )

            if hasKeywords && !matchEval.matched {
                continue
            }

            var totalScore = matchEval.textScore
            if item.isPopular { totalScore += dishWeights.popularityBoost }
            if item.isRecommended { totalScore += dishWeights.recommendedBoost }
            if item.isAvailable && isOutletOpen {
                totalScore += dishWeights.availabilityOpenBoost
            } else if item.isAvailable {
                totalScore += dishWeights.availabilityOpenBoost * 0.35
            }
            if item.rating > 0 {
                totalScore += min(item.rating * 1.2, dishWeights.ratingMaxBoost)
            }
            // Prefer quick prep items gently during "quick" exploratory searches
            if parsed.exploratoryTags.contains("quick") && item.prepTimeMinutes > 0 && item.prepTimeMinutes <= 12 {
                totalScore += 6.0
            }

            scored.append(RankedDishResult(
                item: item,
                score: totalScore,
                matchReason: matchEval.reason,
                isOutletOpen: isOutletOpen
            ))
        }

        // Apply selected sort order
        scored.sort { a, b in
            switch filter.sortBy {
            case .relevance:
                if a.score != b.score { return a.score > b.score }
                if a.item.isPopular != b.item.isPopular { return a.item.isPopular && !b.item.isPopular }
                return a.item.name.localizedCaseInsensitiveCompare(b.item.name) == .orderedAscending
            case .popularity:
                if a.item.isPopular != b.item.isPopular { return a.item.isPopular && !b.item.isPopular }
                if a.item.totalReviews != b.item.totalReviews { return a.item.totalReviews > b.item.totalReviews }
                return a.score > b.score
            case .priceLowToHigh:
                if a.item.price != b.item.price { return a.item.price < b.item.price }
                return a.score > b.score
            case .priceHighToLow:
                if a.item.price != b.item.price { return a.item.price > b.item.price }
                return a.score > b.score
            case .rating:
                if a.item.rating != b.item.rating { return a.item.rating > b.item.rating }
                if a.item.totalReviews != b.item.totalReviews { return a.item.totalReviews > b.item.totalReviews }
                return a.score > b.score
            }
        }

        let safePage = max(0, page)
        let safeSize = max(1, pageSize)
        let start = safePage * safeSize
        guard start < scored.count else {
            return ([], scored.count, false)
        }
        let end = min(scored.count, start + safeSize)
        return (Array(scored[start..<end]), scored.count, end < scored.count)
    }

    private func scoreDishMatch(
        item: FoodItem,
        outlet: Outlet?,
        parsed: ParsedSearchQuery,
        dishQuery: String,
        canonicalTokens: [String]
    ) -> (matched: Bool, textScore: Double, reason: String?) {
        let normName = SearchQueryParser.normalize(item.name)
        let nameWords = normName.split(separator: " ").map { SearchQueryParser.canonicalToken(String($0)) }
        let canonicalName = nameWords.joined(separator: " ")

        let normDesc = SearchQueryParser.normalize(item.description)
        let normCat = SearchQueryParser.normalize(item.category)
        let normOutlet = SearchQueryParser.normalize(outlet?.name ?? item.outletName)
        let normTags = item.tags.map { SearchQueryParser.normalize($0) }.joined(separator: " ")
        let searchableBlob = "\(canonicalName) \(normDesc) \(normCat) \(normTags)"

        var score: Double = 0
        var matched = false
        var reason: String?

        // 1. Direct / synonymous dish text matching
        if !dishQuery.isEmpty {
            if canonicalName == dishQuery || normName == parsed.normalizedQuery {
                score += dishWeights.exactMatch
                matched = true
                reason = "Exact match"
            } else if canonicalName.hasPrefix(dishQuery) {
                score += dishWeights.prefixMatch
                matched = true
                reason = "Top match"
            } else if canonicalName.contains(dishQuery) {
                score += dishWeights.tokenAndPartialMatch
                matched = true
            } else {
                // Multi-token AND match (e.g. "chicken biryani" matches "Hyderabadi Chicken Dum Biryani")
                var matchedCount = 0
                var fuzzyMatchedCount = 0
                for tok in canonicalTokens {
                    let variants = SearchQueryParser.synonymExpansions[tok] ?? [tok]
                    let directHit = variants.contains { variant in
                        canonicalName.contains(variant) || normDesc.contains(variant) || normCat.contains(variant) || normTags.contains(variant)
                    }
                    if directHit {
                        matchedCount += 1
                    } else if SearchQueryParser.isFuzzyTokenMatch(tok, againstWords: nameWords) {
                        fuzzyMatchedCount += 1
                    }
                }

                if matchedCount + fuzzyMatchedCount == canonicalTokens.count && !canonicalTokens.isEmpty {
                    matched = true
                    if fuzzyMatchedCount == 0 {
                        score += dishWeights.tokenAndPartialMatch * 0.9
                    } else {
                        score += dishWeights.fuzzyMatch
                        reason = "Close spelling match"
                    }
                } else {
                    let trigram = max(
                        SearchQueryParser.trigramSimilarity(dishQuery, canonicalName),
                        SearchQueryParser.trigramSimilarity(parsed.normalizedQuery, normName)
                    )
                    if trigram >= 0.34 {
                        score += trigram * dishWeights.fuzzyMatch
                        matched = true
                        reason = "Similar dish"
                    }
                }
            }

            // Category / outlet context bonus
            if !matched && normCat.contains(dishQuery) {
                score += dishWeights.categoryCuisineMatch
                matched = true
                reason = item.category
            } else if normCat.contains(dishQuery) {
                score += dishWeights.categoryCuisineMatch * 0.5
            }

            if !parsed.matchedOutletIds.isEmpty && parsed.matchedOutletIds.contains(item.outletId) {
                score += dishWeights.outletMatch
            } else if normOutlet.contains(dishQuery) {
                score += dishWeights.outletMatch * 0.6
                if !matched {
                    matched = true
                    reason = "From \(item.outletName)"
                }
            }
        }

        // 2. Exploratory & Cuisine keyword matching
        if !parsed.exploratoryKeywords.isEmpty {
            let hits = parsed.exploratoryKeywords.filter { searchableBlob.contains($0) }.count
            if hits > 0 {
                score += min(Double(hits) * 8.0, 20.0)
                matched = true
                if reason == nil, let firstPill = parsed.activeConstraintPills.first(where: { $0.kind == .exploratory }) {
                    reason = firstPill.label
                }
            }
        }

        if !parsed.cuisineKeywords.isEmpty {
            let hits = parsed.cuisineKeywords.filter { searchableBlob.contains($0) }.count
            if hits > 0 {
                score += min(Double(hits) * 8.0, 18.0)
                matched = true
                if reason == nil, let firstCuisine = parsed.matchedCategoryHints.first {
                    reason = firstCuisine
                }
            }
        }

        if dishQuery.isEmpty && parsed.exploratoryKeywords.isEmpty && parsed.cuisineKeywords.isEmpty {
            // Pure outlet or attribute query (e.g. "veg under 150", "Evergreen")
            matched = true
        }

        return (matched, score, reason)
    }

    // MARK: - Rank Outlets

    func rankOutlets(
        outlets: [Outlet],
        items: [FoodItem],
        parsed: ParsedSearchQuery,
        filter: OutletSearchFilterState,
        page: Int = 0,
        pageSize: Int = 20
    ) -> (results: [RankedOutletResult], totalCount: Int, hasMore: Bool) {
        let availableItemsByOutlet = Dictionary(grouping: items.filter(\.isAvailable), by: \.outletId)
        let dishQuery = parsed.dishSearchTerm
        let queryNorm = parsed.normalizedQuery

        var results: [RankedOutletResult] = []
        results.reserveCapacity(outlets.count)

        for outlet in outlets where outlet.isActive {
            if filter.openOnly && !outlet.isOpen { continue }
            if let minRating = filter.minRating, outlet.rating < minRating { continue }
            if let catFilter = filter.category {
                let outletDishes = availableItemsByOutlet[outlet.id] ?? []
                let hasCat = outlet.categories.contains { $0.caseInsensitiveEquals(catFilter) }
                    || outletDishes.contains { $0.category.caseInsensitiveEquals(catFilter) }
                if !hasCat { continue }
            }

            let normName = SearchQueryParser.normalize(outlet.name)
            let normDesc = SearchQueryParser.normalize(outlet.description)
            let normZone = SearchQueryParser.normalize(outlet.displayZone)
            let nameWords = normName.split(separator: " ").map(String.init)

            var nameScore: Double = 0
            var reason: String?
            let explicitOutletMatch = parsed.matchedOutletIds.contains(outlet.id)

            if !queryNorm.isEmpty {
                if normName == queryNorm || explicitOutletMatch {
                    nameScore += outletWeights.exactNameMatch
                    reason = "Matched stall"
                } else if normName.hasPrefix(queryNorm) {
                    nameScore += outletWeights.prefixNameMatch
                    reason = "Matched stall"
                } else if normName.contains(queryNorm) || normZone.contains(queryNorm) {
                    nameScore += outletWeights.partialNameMatch
                    reason = "Matched stall"
                } else if !dishQuery.isEmpty && normName.contains(dishQuery) {
                    nameScore += outletWeights.partialNameMatch
                    reason = "Matched stall"
                } else {
                    let tokens = queryNorm.split(separator: " ").map(String.init)
                    if tokens.contains(where: { SearchQueryParser.isFuzzyTokenMatch($0, againstWords: nameWords) })
                        || SearchQueryParser.trigramSimilarity(queryNorm, normName) >= 0.34 {
                        nameScore += outletWeights.fuzzyNameMatch
                        reason = "Similar stall name"
                    } else if normDesc.contains(queryNorm) {
                        nameScore += outletWeights.descriptionOrZoneMatch
                    }
                }
            }

            // Compute matching available dishes inside this outlet
            let outletItems = availableItemsByOutlet[outlet.id] ?? []
            var matchingDishes: [FoodItem] = []
            if queryNorm.isEmpty && filter.category == nil {
                matchingDishes = Array(outletItems.sorted { $0.isPopular && !$1.isPopular }.prefix(4))
            } else {
                let subFilter = DishSearchFilterState(
                    isVeg: parsed.extractedVeg,
                    maxPrice: parsed.extractedMaxPrice,
                    bestsellerOnly: parsed.extractedBestseller,
                    availableOnly: true,
                    category: filter.category,
                    outletId: outlet.id,
                    sortBy: .relevance
                )
                let rankedDishes = rankDishes(
                    items: outletItems,
                    outlets: [outlet],
                    parsed: parsed,
                    filter: subFilter,
                    page: 0,
                    pageSize: 50
                )
                matchingDishes = rankedDishes.results.map(\.item)
            }

            let matchingCount = matchingDishes.count
            if !queryNorm.isEmpty && nameScore == 0 && matchingCount == 0 {
                continue
            }
            if filter.popularOnly && !outlet.isOpen && outlet.rating < 4.0 && matchingCount < 5 {
                continue
            }

            var totalScore = nameScore
            if outlet.isOpen { totalScore += outletWeights.openStatusBoost }
            totalScore += min(Double(matchingCount) * 2.5, outletWeights.matchingDishCountMaxBoost)
            if outlet.rating > 0 {
                totalScore += min(outlet.rating * 1.6, outletWeights.ratingMaxBoost)
            }

            if reason == nil && matchingCount > 0 && !dishQuery.isEmpty {
                reason = "Serves \(matchingDishes.first?.name ?? dishQuery)"
            }

            results.append(RankedOutletResult(
                outlet: outlet,
                score: totalScore,
                matchingDishCount: matchingCount,
                sampleDishes: Array(matchingDishes.prefix(3)),
                matchReason: reason
            ))
        }

        results.sort { a, b in
            switch filter.sortBy {
            case .relevance:
                if a.score != b.score { return a.score > b.score }
                if a.outlet.isOpen != b.outlet.isOpen { return a.outlet.isOpen && !b.outlet.isOpen }
                return a.outlet.name.localizedCaseInsensitiveCompare(b.outlet.name) == .orderedAscending
            case .popularity:
                if a.matchingDishCount != b.matchingDishCount { return a.matchingDishCount > b.matchingDishCount }
                return a.score > b.score
            case .rating:
                if a.outlet.rating != b.outlet.rating { return a.outlet.rating > b.outlet.rating }
                return a.score > b.score
            case .availability:
                if a.outlet.isOpen != b.outlet.isOpen { return a.outlet.isOpen && !b.outlet.isOpen }
                return a.score > b.score
            }
        }

        let safePage = max(0, page)
        let safeSize = max(1, pageSize)
        let start = safePage * safeSize
        guard start < results.count else {
            return ([], results.count, false)
        }
        let end = min(results.count, start + safeSize)
        return (Array(results[start..<end]), results.count, end < results.count)
    }

    // MARK: - Grouped Live Autocomplete Suggestions

    func buildSuggestions(
        query: String,
        items: [FoodItem],
        outlets: [Outlet],
        categories: [FoodCategory],
        limitPerGroup: Int = 5
    ) -> SearchSuggestionGroup {
        let parsed = SearchQueryParser.parse(query, outlets: outlets, categories: categories)
        let cleanQuery = parsed.dishSearchTerm.isEmpty ? parsed.normalizedQuery : parsed.dishSearchTerm
        guard !cleanQuery.isEmpty else { return .empty }

        // 1. Unique grouped Dish suggestions with outlet counts
        let ranked = rankDishes(
            items: items,
            outlets: outlets,
            parsed: parsed,
            filter: DishSearchFilterState(),
            page: 0,
            pageSize: 60
        ).results

        var groupedByName: [String: (best: RankedDishResult, outletIds: Set<String>)] = [:]
        var orderedNames: [String] = []
        for entry in ranked {
            let key = SearchQueryParser.normalize(entry.item.name)
            if var existing = groupedByName[key] {
                existing.outletIds.insert(entry.item.outletId)
                if entry.score > existing.best.score { existing.best = entry }
                groupedByName[key] = existing
            } else {
                groupedByName[key] = (entry, [entry.item.outletId])
                orderedNames.append(key)
            }
        }

        let dishSuggestions: [SearchSuggestion] = orderedNames.prefix(limitPerGroup).compactMap { key in
            guard let group = groupedByName[key] else { return nil }
            let item = group.best.item
            let outletCount = group.outletIds.count
            let subtitle = outletCount > 1
                ? "\(outletCount) outlets • from \(Formatters.price(item.price))"
                : "\(item.outletName) • \(Formatters.price(item.price))"
            return SearchSuggestion(
                id: "dish_\(item.id)",
                title: item.name,
                subtitle: subtitle,
                kind: .dish(foodItem: item, outletCount: outletCount)
            )
        }

        // 2. Outlet suggestions
        let rankedOutlets = rankOutlets(
            outlets: outlets,
            items: items,
            parsed: parsed,
            filter: OutletSearchFilterState(),
            page: 0,
            pageSize: limitPerGroup
        ).results

        let outletSuggestions: [SearchSuggestion] = rankedOutlets.map { res in
            let status = res.outlet.isOpen ? "Open now" : "Closed"
            let countPart = res.matchingDishCount > 0 ? " • \(res.matchingDishCount) dishes" : ""
            return SearchSuggestion(
                id: "outlet_\(res.outlet.id)",
                title: res.outlet.name,
                subtitle: "\(status) • \(res.outlet.displayZone)\(countPart)",
                kind: .outlet(outlet: res.outlet)
            )
        }

        // 3. Category & Cuisine suggestions (never synthetic ZZ-SYNTH)
        let countsByCategory = Dictionary(grouping: items.filter(\.isAvailable), by: { $0.category.lowercased() })
        let categoryMatches = categories
            .filter { cat in
                !DishPhotoCatalog.isSyntheticCategory(cat.name) && (
                    SearchQueryParser.normalize(cat.name).contains(cleanQuery)
                    || SearchQueryParser.trigramSimilarity(cleanQuery, cat.name) >= 0.34
                )
            }
            .prefix(limitPerGroup)

        let categorySuggestions: [SearchSuggestion] = categoryMatches.map { cat in
            let count = countsByCategory[cat.name.lowercased()]?.count ?? 0
            let subtitle = count > 0 ? "\(count) available dishes" : "Browse category"
            return SearchSuggestion(
                id: "cat_\(cat.id)",
                title: cat.name,
                subtitle: subtitle,
                kind: .category(category: cat, dishCount: count)
            )
        }

        return SearchSuggestionGroup(
            dishes: dishSuggestions,
            outlets: outletSuggestions,
            categories: categorySuggestions
        )
    }

    // MARK: - Empty-Result Recovery ("Did you mean?" + Related)

    func buildRecovery(
        parsed: ParsedSearchQuery,
        items: [FoodItem],
        categories: [FoodCategory]
    ) -> EmptySearchRecovery {
        let query = parsed.dishSearchTerm.isEmpty ? parsed.normalizedQuery : parsed.dishSearchTerm
        let availableItems = items.filter(\.isAvailable)

        // Build vocabulary of unique normalized dish names for spelling recovery
        var bestByNormalizedName: [String: (name: String, score: Double)] = [:]
        if !query.isEmpty {
            for item in availableItems {
                let norm = SearchQueryParser.normalize(item.name)
                if bestByNormalizedName[norm] != nil { continue }

                let sim = SearchQueryParser.trigramSimilarity(query, norm)
                let minTokenDist = norm.split(separator: " ").map {
                    SearchQueryParser.damerauLevenshteinDistance(query, String($0))
                }.min() ?? 99

                if sim >= 0.22 || minTokenDist <= 2 {
                    let score = sim + (minTokenDist <= 2 ? 0.35 : 0.0)
                    bestByNormalizedName[norm] = (item.name, score)
                }
            }
        }

        let didYouMean = bestByNormalizedName.values
            .sorted { $0.score > $1.score }
            .prefix(3)
            .map(\.name)

        // Related available dishes (prefer same diet if user asked for veg/non-veg, else popular)
        let dietMatches = availableItems.filter { item in
            if let veg = parsed.extractedVeg, item.isVeg != veg { return false }
            return item.isPopular || item.isRecommended
        }
        let fallbackDishes = dietMatches.isEmpty ? availableItems.filter(\.isPopular) : dietMatches
        let relatedDishes = Array((fallbackDishes.isEmpty ? availableItems : fallbackDishes).prefix(6))

        let cleanCats = categories.filter { !DishPhotoCatalog.isSyntheticCategory($0.name) }
        let relatedCategories = Array(cleanCats.prefix(6))

        return EmptySearchRecovery(
            didYouMean: Array(didYouMean),
            relatedDishes: relatedDishes,
            relatedCategories: relatedCategories
        )
    }
}

private nonisolated extension String {
    func caseInsensitiveEquals(_ other: String) -> Bool {
        compare(other, options: .caseInsensitive) == .orderedSame
    }
}
