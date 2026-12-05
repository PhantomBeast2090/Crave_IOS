import Foundation
import Observation

/// Cross-outlet dish matcher for category discovery (`CategoryResultsView`).
/// Different campus outlets organize equivalent dishes under distinct category
/// labels (e.g., "Chicken Roll" vs "Non-Veg Roll" vs "Roll - Additional Menu").
/// Matching on normalized tokens + strict dietary guards ensures clicking a
/// category surfaces every outlet serving those dishes, grouped cleanly by outlet.
nonisolated enum CategoryOutletMatcher {
    private static let genericTokens: Set<String> = [
        "signature", "special", "specially", "variety", "additional", "menu",
        "delight", "plate", "combo", "real", "fresh", "s", "the", "and", "or", "with"
    ]
    private static let nonVegMarkers: Set<String> = [
        "chicken", "mutton", "egg", "eggs", "omelette", "fish", "prawn", "prawns", "non"
    ]

    static func groupByOutlet(
        categoryName: String,
        allDishes: [FoodItem],
        preferredOutletOrder: [String] = []
    ) -> [CategoryOutlet] {
        let trimmedCat = categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedCat.isEmpty else { return [] }

        let matchingDishes = allDishes.filter { dish in
            dish.isAvailable && matches(dish: dish, categoryName: trimmedCat)
        }
        guard !matchingDishes.isEmpty else { return [] }

        var byOutlet: [String: (name: String, dishes: [FoodItem])] = [:]
        var insertionOrder: [String] = []

        for dish in matchingDishes {
            if byOutlet[dish.outletId] == nil {
                byOutlet[dish.outletId] = (dish.outletName, [])
                insertionOrder.append(dish.outletId)
            }
            byOutlet[dish.outletId]?.dishes.append(dish)
        }

        let rankByOutletId = Dictionary(
            preferredOutletOrder.enumerated().map { ($1, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var sections = insertionOrder.compactMap { id -> CategoryOutlet? in
            guard let entry = byOutlet[id], !entry.dishes.isEmpty else { return nil }
            let sortedDishes = entry.dishes.sorted { lhs, rhs in
                if lhs.isPopular != rhs.isPopular { return lhs.isPopular && !rhs.isPopular }
                if lhs.isRecommended != rhs.isRecommended { return lhs.isRecommended && !rhs.isRecommended }
                if lhs.price != rhs.price { return lhs.price < rhs.price }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
            return CategoryOutlet(outletId: id, outletName: entry.name, dishes: sortedDishes)
        }

        sections.sort { lhs, rhs in
            if !rankByOutletId.isEmpty {
                let lRank = rankByOutletId[lhs.outletId] ?? Int.max
                let rRank = rankByOutletId[rhs.outletId] ?? Int.max
                if lRank != rRank { return lRank < rRank }
            }
            if lhs.dishCount != rhs.dishCount {
                return lhs.dishCount > rhs.dishCount
            }
            return lhs.outletName.localizedCaseInsensitiveCompare(rhs.outletName) == .orderedAscending
        }

        return sections
    }

    static func matches(dish: FoodItem, categoryName: String) -> Bool {
        let dishCatNorm = SearchQueryParser.normalize(dish.category)
        let targetCatNorm = SearchQueryParser.normalize(categoryName)
        guard !targetCatNorm.isEmpty else { return false }

        // 1. Direct category match (exact or canonicalized).
        if dishCatNorm == targetCatNorm {
            return true
        }

        // Split compound slash names ("Milk Shake" / "Rice / Noodles") cleanly.
        let clauses = categoryName
            .components(separatedBy: "/")
            .map { extractCoreTokens(from: $0) }
            .filter { !$0.isEmpty }
        guard !clauses.isEmpty else { return false }

        // Dietary guard: explicit non-veg categories must never return veg items;
        // explicit veg-only categories must never return non-veg items.
        let allTokens = Set(clauses.flatMap { $0 })
        let demandsNonVeg = !allTokens.isDisjoint(with: nonVegMarkers) || targetCatNorm.contains("non-veg") || targetCatNorm.contains("non veg")
        let demandsVegOnly = allTokens.contains("veg") && !demandsNonVeg
        if demandsNonVeg && dish.isVeg { return false }
        if demandsVegOnly && !dish.isVeg { return false }

        let searchableBlob = buildSearchableBlob(for: dish)
        let searchableCompact = searchableBlob.replacingOccurrences(of: " ", with: "")

        // Match if ANY slash-separated clause has ALL of its core tokens satisfied.
        return clauses.contains { clauseTokens in
            clauseTokens.allSatisfy { token in
                let variants = SearchQueryParser.synonymExpansions[token] ?? [token]
                return variants.contains { variant in
                    searchableBlob.contains(variant)
                        || (variant.count >= 5 && searchableCompact.contains(variant))
                }
            }
        }
    }

    private static func extractCoreTokens(from raw: String) -> [String] {
        let norm = SearchQueryParser.normalize(raw)
        return norm
            .split { $0.isWhitespace || $0 == "-" }
            .map { SearchQueryParser.canonicalToken(String($0)) }
            .filter { token in
                token.count >= 2 && !genericTokens.contains(token)
            }
    }

    private static func buildSearchableBlob(for dish: FoodItem) -> String {
        let raw = "\(dish.name) \(dish.category)"
        let norm = SearchQueryParser.normalize(raw)
        let canonical = norm
            .split { $0.isWhitespace || $0 == "-" }
            .map { SearchQueryParser.canonicalToken(String($0)) }
            .joined(separator: " ")
        return "\(norm) \(canonical)"
    }
}

/// Category food-type discovery: outlets serving the category + their dishes.
/// Never routes to Search; sections only exist for outlets with matching
/// available dishes (guaranteed by the repository).
@MainActor
@Observable
final class CategoryResultsViewModel {
    enum State: Equatable {
        case idle
        case loading
        case loaded([CategoryOutlet])
        case empty
        case error(message: String)

        static func == (lhs: State, rhs: State) -> Bool {
            switch (lhs, rhs) {
            case (.idle, .idle), (.loading, .loading), (.empty, .empty): return true
            case (.loaded(let a), .loaded(let b)): return a == b
            case (.error(let a), .error(let b)): return a == b
            default: return false
            }
        }
    }

    /// Client-side diet filter over loaded dishes (real data only).
    enum DietFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case veg = "Veg"
        case nonVeg = "Non-Veg"
        var id: String { rawValue }
    }

    private(set) var state: State = .idle
    var dietFilter: DietFilter = .all
    var under100Only = false

    let category: FoodCategory
    private let repository: AppRepository
    private var allSections: [CategoryOutlet] = []

    init(category: FoodCategory, repository: AppRepository) {
        self.category = category
        self.repository = repository
    }

    /// Sections after client filters. An outlet section survives only while
    /// it still has visible dishes.
    var visibleSections: [CategoryOutlet] {
        guard case .loaded = state else { return [] }
        return allSections.compactMap { section in
            var dishes = section.dishes
            switch dietFilter {
            case .all: break
            case .veg: dishes = dishes.filter(\.isVeg)
            case .nonVeg: dishes = dishes.filter { !$0.isVeg }
            }
            if under100Only { dishes = dishes.filter { $0.price < 100 } }
            guard !dishes.isEmpty else { return nil }
            var copy = section
            copy.dishes = dishes
            return copy
        }
    }

    var dishCount: Int { allSections.reduce(0) { $0 + $1.dishCount } }

    /// Dish count reflecting currently selected diet / price filters.
    var visibleDishCount: Int { visibleSections.reduce(0) { $0 + $1.dishes.count } }

    /// Correctly pluralized option count label (`1 option` vs `2 options`).
    static func optionCountLabel(_ count: Int) -> String {
        count == 1 ? "1 option" : "\(count) options"
    }

    func load() async {
        guard case .idle = state else { return }
        state = .loading
        do {
            let sections = try await repository.food.getOutletsForCategory(category.id, categoryName: category.name)
            allSections = sections
            state = sections.isEmpty ? .empty : .loaded(sections)
        } catch is CancellationError {
            state = .idle
        } catch {
            state = .error(message: error.localizedDescription)
        }
    }

    func refresh() async {
        state = .idle
        await load()
    }
}
