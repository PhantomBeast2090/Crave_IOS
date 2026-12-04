import Foundation
import Observation

/// Dietary filter pills shown inside every outlet menu screen.
nonisolated enum OutletDietFilter: String, CaseIterable, Identifiable, Sendable {
    case veg = "VEG"
    case egg = "EGG"
    case nonVeg = "NON_VEG"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .veg: return "Veg"
        case .egg: return "Egg"
        case .nonVeg: return "Non-Veg"
        }
    }
}

/// One collapsible accordion section on the outlet menu screen.
nonisolated struct OutletMenuSection: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let items: [FoodItem]
    let isRecommended: Bool

    var count: Int { items.count }
}

/// Pure, deterministic outlet menu categorizer matching Zomato/Swiggy's
/// collapsible section grouping, dietary filtering, and add-on ordering.
nonisolated enum OutletMenuCategorizer {
    private static let addOnMarkers = ["add-on", "addon", "extra", "additional"]

    static func sections(
        from menu: [FoodItem],
        searchQuery: String = "",
        dietFilter: OutletDietFilter? = nil
    ) -> [OutletMenuSection] {
        let filtered = filterItems(menu, searchQuery: searchQuery, dietFilter: dietFilter)
        guard !filtered.isEmpty else { return [] }

        var result: [OutletMenuSection] = []

        // 1. Optional "Recommended" top section — ONLY when real data flags items.
        let recommendedItems = sortSectionItems(filtered.filter { $0.isRecommended || $0.isPopular })
        if !recommendedItems.isEmpty {
            result.append(OutletMenuSection(
                id: "section_recommended",
                title: "Recommended for you",
                items: recommendedItems,
                isRecommended: true
            ))
        }

        // 2. Group all filtered dishes by their real category name.
        let grouped = Dictionary(grouping: filtered) { normalizedCategoryTitle($0.category) }
        let sortedTitles = grouped.keys.sorted { lhs, rhs in
            let lhsAddOn = isAddOnCategory(lhs)
            let rhsAddOn = isAddOnCategory(rhs)
            if lhsAddOn != rhsAddOn {
                return !lhsAddOn && rhsAddOn
            }
            let lhsCount = grouped[lhs]?.count ?? 0
            let rhsCount = grouped[rhs]?.count ?? 0
            if lhsCount != rhsCount {
                return lhsCount > rhsCount
            }
            return lhs.localizedCaseInsensitiveCompare(rhs) == .orderedAscending
        }

        for title in sortedTitles {
            guard let items = grouped[title], !items.isEmpty else { continue }
            let slug = SearchQueryParser.normalize(title).replacingOccurrences(of: " ", with: "_")
            result.append(OutletMenuSection(
                id: "cat_\(slug)",
                title: title,
                items: sortSectionItems(items),
                isRecommended: false
            ))
        }

        return result
    }

    static func hasEggItems(in menu: [FoodItem]) -> Bool {
        menu.contains(where: isEggItem)
    }

    static func samplePlaceholderTerm(from menu: [FoodItem]) -> String {
        let cleanCandidates = menu
            .compactMap { normalizedCategoryTitle($0.category) }
            .filter { $0 != "More Dishes" && !isAddOnCategory($0) }
        if let first = cleanCandidates.first {
            let short = first.components(separatedBy: "/").first?.trimmingCharacters(in: .whitespaces) ?? first
            return "Search \"\(short.lowercased())\"…"
        }
        return "Search in menu…"
    }

    // MARK: - Helpers

    private static func filterItems(
        _ menu: [FoodItem],
        searchQuery: String,
        dietFilter: OutletDietFilter?
    ) -> [FoodItem] {
        let normQuery = SearchQueryParser.normalize(searchQuery)
        let queryTokens = normQuery
            .split(separator: " ")
            .map { SearchQueryParser.canonicalToken(String($0)) }

        return menu.filter { item in
            switch dietFilter {
            case .veg:
                if !item.isVeg { return false }
            case .nonVeg:
                if item.isVeg { return false }
            case .egg:
                if !isEggItem(item) { return false }
            case .none:
                break
            }

            guard !queryTokens.isEmpty else { return true }
            let nameNorm = SearchQueryParser.normalize(item.name)
            let catNorm = SearchQueryParser.normalize(item.category)
            let descNorm = SearchQueryParser.normalize(item.description)
            let blobWords = (nameNorm + " " + catNorm + " " + descNorm)
                .split(separator: " ")
                .map { SearchQueryParser.canonicalToken(String($0)) }
            let canonicalBlob = blobWords.joined(separator: " ")

            return queryTokens.allSatisfy { token in
                let variants = SearchQueryParser.synonymExpansions[token] ?? [token]
                if variants.contains(where: { canonicalBlob.contains($0) || nameNorm.contains($0) || catNorm.contains($0) }) {
                    return true
                }
                return SearchQueryParser.isFuzzyTokenMatch(token, againstWords: blobWords)
            }
        }
    }

    private static func isEggItem(_ item: FoodItem) -> Bool {
        let text = "\(SearchQueryParser.normalize(item.name)) \(SearchQueryParser.normalize(item.category))"
        return text.range(of: #"(?:^|\b)(?:egg|eggs|omelette|omelet|omlet|omlette)(?:$|\b)"#, options: .regularExpression) != nil
    }

    private static func normalizedCategoryTitle(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let low = trimmed.lowercased()
        // Keep real outlet sections like "Add-on" / "Roll Add-on" intact inside the
        // outlet menu; only route blank or ZZ-SYNTH QA records into "More Dishes".
        if low.isEmpty || low.hasPrefix("zz-") || low.contains("synth") {
            return "More Dishes"
        }
        return trimmed
    }

    private static func isAddOnCategory(_ title: String) -> Bool {
        let lower = title.lowercased()
        return addOnMarkers.contains { lower.contains($0) }
    }

    private static func sortSectionItems(_ items: [FoodItem]) -> [FoodItem] {
        items.sorted { lhs, rhs in
            if lhs.isAvailable != rhs.isAvailable { return lhs.isAvailable && !rhs.isAvailable }
            if lhs.isPopular != rhs.isPopular { return lhs.isPopular && !rhs.isPopular }
            if lhs.isRecommended != rhs.isRecommended { return lhs.isRecommended && !rhs.isRecommended }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }
}

@MainActor
@Observable
final class OutletDetailViewModel {
    enum State: Equatable {
        case idle
        case loading
        case loaded(outlet: Outlet, menu: [FoodItem])
        case error(message: String)
    }
    
    private(set) var state: State = .idle
    /// Inline reviews section (Android loads the first 5 on outlet detail).
    private(set) var reviewsState: ReviewsState = .idle
    private let repository: AppRepository
    let outletId: String

    static let reviewLimit = 5

    init(outletId: String, repository: AppRepository) {
        self.outletId = outletId
        self.repository = repository
    }
    
    func load() async {
        guard case .idle = state else { return }
        state = .loading
        
        do {
            async let outlet = repository.outlets.getOutletById(outletId)
            async let menu = repository.food.getMenuByOutlet(outletId)
            
            let (outletResult, menuResult) = try await (outlet, menu)
            state = .loaded(outlet: outletResult, menu: menuResult)
            // Non-fatal: the menu is already visible while reviews load.
            await loadReviews()
        } catch is CancellationError {
            // Task was cancelled (e.g. view re-rendered mid-load).
            // Reset so a retry can run; never surface this as an error.
            state = .idle
        } catch {
            state = .error(message: error.localizedDescription)
        }
    }

    /// Visible reviews only — the RPC filters `is_visible` server-side.
    func loadReviews() async {
        reviewsState = .loading
        do {
            let page = try await repository.reviews.getOutletReviews(
                outletId: outletId,
                limit: Self.reviewLimit,
                offset: 0
            )
            reviewsState = .loaded(page.reviews.map(\.display))
        } catch is CancellationError {
            reviewsState = .idle
        } catch {
            reviewsState = .error(message: "Failed to load reviews.")
        }
    }
    
    func refresh() async {
        state = .idle
        await load()
    }
}
