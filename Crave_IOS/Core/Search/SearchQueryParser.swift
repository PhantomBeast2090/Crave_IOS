import Foundation

// =============================================================================
// SearchQueryParser
// Deterministic rule-based + metadata-driven query understanding layer.
// Handles Indian culinary transliterations, typo tolerance, combined
// dish+outlet queries, price/diet/availability constraints, and exploratory tags.
// =============================================================================

nonisolated struct SearchQueryParser: Sendable {
    // MARK: - Canonical Indian & Campus Food Synonyms / Transliterations

    /// Canonical map normalizing alternate Indian spellings & common phonetic typos.
    static let canonicalSynonyms: [String: String] = [
        "biriyani": "biryani",
        "briyani": "biryani",
        "biryani": "biryani",
        "biriani": "biryani",
        "panner": "paneer",
        "panir": "paneer",
        "paneer": "paneer",
        "chilly": "chilli",
        "chili": "chilli",
        "chilli": "chilli",
        "omelet": "omelette",
        "omlette": "omelette",
        "omlet": "omelette",
        "omelette": "omelette",
        "parota": "parotta",
        "porotta": "parotta",
        "barotta": "parotta",
        "parotta": "parotta",
        "paratha": "paratha",
        "parata": "paratha",
        "chaat": "chat",
        "chat": "chat",
        "dhal": "dal",
        "daal": "dal",
        "kabab": "kebab",
        "kebab": "kebab",
        "shawrma": "shawarma",
        "shwarma": "shawarma",
        "shawarma": "shawarma",
        "momos": "momo",
        "momo": "momo",
        "dossa": "dosa",
        "dosai": "dosa",
        "dosa": "dosa",
        "idly": "idli",
        "idli": "idli",
        "chapathi": "chapati",
        "chappathi": "chapati",
        "chapati": "chapati",
        "rotti": "roti",
        "chiken": "chicken",
        "chikken": "chicken",
        "chkn": "chicken",
        "noodels": "noodles",
        "noodle": "noodles",
        "sandwitch": "sandwich",
        "sandwhich": "sandwich",
        "burgr": "burger",
        "burgir": "burger",
        "maggi": "maggi",
        "maggie": "maggi",
        "coffe": "coffee",
        "cofee": "coffee",
        "lassy": "lassi",
        "manchuria": "manchurian",
        "shezwan": "schezwan",
        "sezwan": "schezwan",
        "kulchaa": "kulcha",
        "pulao": "pulav",
        "pilau": "pulav",
        "tandori": "tandoori",
        "tandoor": "tandoori",
    ]

    /// Bidirectional equivalence groups used during text matching so querying
    /// "chat" also matches "chaat", "parotta" also matches "paratha", etc.
    static let synonymExpansions: [String: [String]] = [
        "biryani": ["biryani", "biriyani", "briyani"],
        "paneer": ["paneer", "panner", "panir"],
        "chilli": ["chilli", "chilly", "chili"],
        "omelette": ["omelette", "omelet", "omlette", "omlet"],
        "parotta": ["parotta", "porotta", "parota", "paratha"],
        "paratha": ["paratha", "parotta", "parata"],
        "chat": ["chat", "chaat"],
        "dal": ["dal", "dhal", "daal"],
        "kebab": ["kebab", "kabab"],
        "shawarma": ["shawarma", "shawrma", "shwarma"],
        "momo": ["momo", "momos", "momo's"],
        "dosa": ["dosa", "dossa", "dosai"],
        "idli": ["idli", "idly"],
        "chapati": ["chapati", "chapathi", "chappathi"],
        "roti": ["roti", "rotti"],
        "chicken": ["chicken", "chiken", "chikken"],
        "noodles": ["noodles", "noodle", "noodels"],
        "maggi": ["maggi", "maggie"],
        "maggie": ["maggie", "maggi"],
        "schezwan": ["schezwan", "shezwan", "sezwan"],
        "tandoori": ["tandoori", "tandoor", "tandori"],
        "pulav": ["pulav", "pulao", "pilau"],
    ]

    // MARK: - Cuisine & Exploratory Taxonomies

    private static let cuisineTaxonomies: [(name: String, triggers: [String], keywords: [String])] = [
        (
            name: "South Indian",
            triggers: ["south indian", "southindian", "tiffins", "tiffin"],
            keywords: ["dosa", "idli", "vada", "uttapam", "parotta", "chettinad", "pongal", "kothu"]
        ),
        (
            name: "North Indian",
            triggers: ["north indian", "northindian", "punjabi", "mughlai"],
            keywords: ["paneer", "naan", "roti", "chapati", "dal", "butter", "masala", "tikka", "tandoori", "kulcha", "biryani"]
        ),
        (
            name: "Chinese",
            triggers: ["chinese", "indo chinese", "indo-chinese", "asian", "wok"],
            keywords: ["noodles", "fried rice", "manchurian", "chilli", "schezwan", "hakka", "momo", "spring roll"]
        ),
        (
            name: "Street Food",
            triggers: ["street food", "streetfood", "chaat", "chat", "fast food"],
            keywords: ["chat", "chaat", "pav bhaji", "roll", "sandwich", "maggi", "omelette", "shawarma", "pani puri", "bhel"]
        ),
        (
            name: "Beverages",
            triggers: ["beverages", "beverage", "drinks", "drink", "juices", "shakes", "coolers"],
            keywords: ["coffee", "tea", "chai", "juice", "shake", "milkshake", "lassi", "mojito", "soda", "lime"]
        ),
    ]

    private static let exploratoryTaxonomies: [(tag: String, label: String, triggers: [String], keywords: [String])] = [
        (
            tag: "spicy",
            label: "Spicy",
            triggers: ["something spicy", "spicy", "hot", "fiery", "masaledar", "tangy"],
            keywords: ["chilli", "schezwan", "pepper", "65", "masala", "peri", "tikka", "chettinad", "manchurian", "dragon", "crispy"]
        ),
        (
            tag: "sweet",
            label: "Sweet",
            triggers: ["something sweet", "sweet", "dessert", "desserts", "sugar", "craving sweet"],
            keywords: ["ice cream", "brownie", "gulab", "falooda", "shake", "milkshake", "lassi", "chocolate", "oreo", "kitkat", "sweet", "cake", "waffle"]
        ),
        (
            tag: "quick",
            label: "Quick Bites",
            triggers: ["quick snacks", "quick snack", "quick bite", "quick", "snacks", "snack", "fast"],
            keywords: ["roll", "sandwich", "momo", "puff", "samosa", "maggi", "maggie", "fries", "omelette", "chat", "burger", "shawarma", "toast"]
        ),
        (
            tag: "healthy",
            label: "Light & Healthy",
            triggers: ["healthy lunch", "healthy", "light", "light meal", "diet", "protein"],
            keywords: ["juice", "abc", "salad", "idli", "dosa", "dal", "roti", "chapati", "fruit", "boiled", "grilled", "sprout", "corn"]
        ),
        (
            tag: "cold",
            label: "Chilled Drinks",
            triggers: ["cold drink", "chilled", "refreshing", "cold", "thirsty"],
            keywords: ["cold coffee", "juice", "mojito", "soda", "lime", "lassi", "milkshake", "ice tea", "cool"]
        ),
        (
            tag: "latenight",
            label: "Late Night",
            triggers: ["late night", "midnight", "night cravings", "dinner"],
            keywords: ["maggi", "maggie", "omelette", "roll", "shawarma", "coffee", "tea", "parotta", "biryani", "fried rice"]
        ),
    ]

    private static let fillerWords: Set<String> = [
        "something", "craving", "cravings", "want", "need", "find", "me", "for",
        "in", "at", "from", "near", "by", "on", "the", "a", "an", "to", "with",
        "food", "dish", "dishes", "eat", "best", "good", "nice"
    ]

    // MARK: - Public API

    /// Normalize raw input text while preserving alphanumeric food tokens.
    static func normalize(_ raw: String) -> String {
        let lower = raw
            .lowercased()
            .replacingOccurrences(of: "'s", with: "s")
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "₹", with: " ")

        let allowed = CharacterSet.alphanumerics.union(.whitespaces).union(CharacterSet(charactersIn: "-&"))
        let cleanedScalars = lower.unicodeScalars.map { scalar -> Character in
            allowed.contains(scalar) ? Character(scalar) : " "
        }
        let collapsed = String(cleanedScalars)
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
            .joined(separator: " ")
        return collapsed
    }

    /// Canonicalize a single normalized token using `canonicalSynonyms`.
    static func canonicalToken(_ token: String) -> String {
        canonicalSynonyms[token] ?? token
    }

    /// Parse raw search query against known campus outlets and categories.
    static func parse(
        _ rawQuery: String,
        outlets: [Outlet],
        categories: [FoodCategory]
    ) -> ParsedSearchQuery {
        let normalized = normalize(rawQuery)
        guard !normalized.isEmpty else {
            return .empty
        }

        var working = normalized
        var pills: [SearchConstraintPill] = []

        // 1. Extract price constraints (`under 150`, `below 100`, `<= 120`, `upto 80`, `budget`)
        var extractedMaxPrice: Double?
        let pricePatterns = [
            #"(?:under|below|less than|upto|up to|within|max|<=|<)\s*(\d{2,4})"#,
            #"(\d{2,4})\s*(?:or less|or below)"#
        ]
        for pattern in pricePatterns {
            if let match = firstRegexMatch(pattern: pattern, in: working),
               let priceText = match.capture,
               let price = Double(priceText),
               price > 0 {
                extractedMaxPrice = price
                working = removingRange(match.fullRange, from: working)
                pills.append(SearchConstraintPill(
                    key: "price",
                    kind: .maxPrice,
                    label: "Under ₹\(Int(price))"
                ))
                break
            }
        }
        if extractedMaxPrice == nil,
           containsWholeWord("cheap", in: working) || containsWholeWord("budget", in: working) {
            extractedMaxPrice = 100
            working = removingWholeWord("cheap", from: working)
            working = removingWholeWord("budget", from: working)
            pills.append(SearchConstraintPill(key: "price", kind: .maxPrice, label: "Under ₹100"))
        }

        // 2. Extract dietary constraints — ALWAYS inspect non-veg BEFORE veg!
        var extractedVeg: Bool?
        let nonVegPatterns = [#"non[\s\-]+veg(?:etarian)?"#, #"\bnonveg\b"#]
        for pattern in nonVegPatterns {
            if let match = firstRegexMatch(pattern: pattern, in: working) {
                extractedVeg = false
                working = removingRange(match.fullRange, from: working)
                pills.append(SearchConstraintPill(key: "veg", kind: .veg, label: "Non-Veg"))
                break
            }
        }
        if extractedVeg == nil {
            let vegPatterns = [#"\bpure[\s\-]+veg\b"#, #"\bvegetarian\b"#, #"\bveg\b"#]
            for pattern in vegPatterns {
                if let match = firstRegexMatch(pattern: pattern, in: working) {
                    extractedVeg = true
                    working = removingRange(match.fullRange, from: working)
                    pills.append(SearchConstraintPill(key: "veg", kind: .veg, label: "Veg"))
                    break
                }
            }
        }

        // 3. Extract availability & bestseller flags
        var extractedAvailableNow = false
        for phrase in ["available now", "open now"] {
            if working.contains(phrase) {
                extractedAvailableNow = true
                working = working.replacingOccurrences(of: phrase, with: " ")
                pills.append(SearchConstraintPill(key: "availableNow", kind: .availableNow, label: "Available now"))
                break
            }
        }

        var extractedBestseller = false
        for phrase in ["bestseller", "best seller", "top rated", "most popular", "popular", "famous"] {
            if containsWholePhrase(phrase, in: working) {
                extractedBestseller = true
                working = removingWholePhrase(phrase, from: working)
                pills.append(SearchConstraintPill(key: "bestseller", kind: .bestseller, label: "Popular"))
                break
            }
        }

        // 4. Match campus outlets (e.g. "Java Green", "Evergreen", "Google Food Park", "Butty")
        var matchedOutletIds: [String] = []
        var matchedOutletNames: [String] = []
        for outlet in outlets {
            let candidates = outletMatchAliases(for: outlet)
            // Sort longest-first so "java green food court" beats "java green" beats "java"
            for alias in candidates.sorted(by: { $0.count > $1.count }) {
                if containsWholePhrase(alias, in: working) {
                    if !matchedOutletIds.contains(outlet.id) {
                        matchedOutletIds.append(outlet.id)
                        matchedOutletNames.append(outlet.name)
                    }
                    working = removingWholePhrase(alias, from: working)
                }
            }
        }
        if let firstOutlet = matchedOutletNames.first {
            let shortName = firstOutlet.components(separatedBy: " - ").first ?? firstOutlet
            pills.append(SearchConstraintPill(key: "outlet", kind: .outlet, label: "At \(shortName)"))
        }

        // 5. Match cuisines & exploratory intent
        var cuisineKeywords: [String] = []
        var matchedCuisineNames: [String] = []
        for cuisine in cuisineTaxonomies {
            for trigger in cuisine.triggers.sorted(by: { $0.count > $1.count }) {
                if containsWholePhrase(trigger, in: working) {
                    matchedCuisineNames.append(cuisine.name)
                    cuisineKeywords.append(contentsOf: cuisine.keywords)
                    working = removingWholePhrase(trigger, from: working)
                    pills.append(SearchConstraintPill(key: "cuisine_\(cuisine.name)", kind: .cuisine, label: cuisine.name))
                    break
                }
            }
        }

        var exploratoryTags: [String] = []
        var exploratoryKeywords: [String] = []
        for exp in exploratoryTaxonomies {
            for trigger in exp.triggers.sorted(by: { $0.count > $1.count }) {
                if containsWholePhrase(trigger, in: working) {
                    exploratoryTags.append(exp.tag)
                    exploratoryKeywords.append(contentsOf: exp.keywords)
                    working = removingWholePhrase(trigger, from: working)
                    pills.append(SearchConstraintPill(key: "exp_\(exp.tag)", kind: .exploratory, label: exp.label))
                    break
                }
            }
        }

        // 6. Strip conversational filler words (`something`, `from`, `at`, `in`, `for`...)
        let remainingTokens = normalize(working)
            .split(separator: " ")
            .map(String.init)
            .filter { !$0.isEmpty && !fillerWords.contains($0) }

        let canonicalTokens = remainingTokens.map(canonicalToken)
        let dishSearchTerm = canonicalTokens.joined(separator: " ")
        let canonicalQuery = normalize(normalized)
            .split(separator: " ")
            .map { canonicalToken(String($0)) }
            .joined(separator: " ")

        var expanded: [String] = []
        for tok in canonicalTokens {
            expanded.append(tok)
            if let group = synonymExpansions[tok] {
                expanded.append(contentsOf: group)
            }
        }
        let uniqueExpanded = Array(Set(expanded)).sorted()

        // 7. Category matches against live categories (excluding synthetic ZZ-SYNTH)
        let matchedCategories = categories
            .filter { cat in
                !DishPhotoCatalog.isSyntheticCategory(cat.name) && (
                    containsWholePhrase(normalize(cat.name), in: canonicalQuery)
                    || (!dishSearchTerm.isEmpty && normalize(cat.name).contains(dishSearchTerm))
                    || matchedCuisineNames.contains { $0.caseInsensitiveCompare(cat.name) == .orderedSame }
                )
            }
            .map(\.name)

        // 8. Determine primary search intent
        let intent: SearchIntent
        if !dishSearchTerm.isEmpty && (!matchedOutletIds.isEmpty || extractedVeg != nil || extractedMaxPrice != nil || extractedAvailableNow || extractedBestseller) {
            intent = .combined
        } else if !matchedOutletIds.isEmpty && dishSearchTerm.isEmpty {
            intent = .outlet
        } else if !exploratoryTags.isEmpty && dishSearchTerm.isEmpty {
            intent = .exploratory
        } else if !cuisineKeywords.isEmpty && dishSearchTerm.isEmpty {
            intent = .cuisine
        } else if !matchedCategories.isEmpty && dishSearchTerm.count >= 3 && matchedCategories.contains(where: { normalize($0) == dishSearchTerm }) {
            intent = .category
        } else if dishSearchTerm.isEmpty && (extractedVeg != nil || extractedMaxPrice != nil || extractedAvailableNow || extractedBestseller) {
            intent = .attribute
        } else {
            intent = .dish
        }

        return ParsedSearchQuery(
            rawQuery: rawQuery,
            normalizedQuery: normalized,
            canonicalQuery: canonicalQuery,
            dishSearchTerm: dishSearchTerm,
            tokens: remainingTokens,
            expandedTokens: uniqueExpanded,
            intent: intent,
            extractedVeg: extractedVeg,
            extractedMaxPrice: extractedMaxPrice,
            extractedAvailableNow: extractedAvailableNow,
            extractedBestseller: extractedBestseller,
            matchedOutletIds: matchedOutletIds,
            matchedOutletNames: matchedOutletNames,
            matchedCategoryHints: Array(Set(matchedCategories + matchedCuisineNames)).sorted(),
            cuisineKeywords: Array(Set(cuisineKeywords)).sorted(),
            exploratoryTags: Array(Set(exploratoryTags)).sorted(),
            exploratoryKeywords: Array(Set(exploratoryKeywords)).sorted(),
            activeConstraintPills: pills
        )
    }

    // MARK: - Fuzzy & Typo Distance Primitives

    /// Optimal string alignment (restricted Damerau-Levenshtein) handling transpositions
    /// such as `biryani` <-> `briyani` cleanly in 1 edit.
    static func damerauLevenshteinDistance(_ lhs: String, _ rhs: String) -> Int {
        let a = Array(lhs.lowercased())
        let b = Array(rhs.lowercased())
        let n = a.count
        let m = b.count
        if n == 0 { return m }
        if m == 0 { return n }

        var d = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in 0...n { d[i][0] = i }
        for j in 0...m { d[0][j] = j }

        for i in 1...n {
            for j in 1...m {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                var best = min(
                    d[i - 1][j] + 1,
                    d[i][j - 1] + 1,
                    d[i - 1][j - 1] + cost
                )
                if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] {
                    best = min(best, d[i - 2][j - 2] + 1)
                }
                d[i][j] = best
            }
        }
        return d[n][m]
    }

    /// PostgreSQL `pg_trgm`-compatible trigram Jaccard similarity in [0, 1].
    static func trigramSimilarity(_ lhs: String, _ rhs: String) -> Double {
        let s1 = trigrams(of: lhs)
        let s2 = trigrams(of: rhs)
        guard !s1.isEmpty && !s2.isEmpty else { return 0 }
        let intersection = s1.intersection(s2).count
        let union = s1.union(s2).count
        guard union > 0 else { return 0 }
        return Double(intersection) / Double(union)
    }

    private static func trigrams(of text: String) -> Set<String> {
        let clean = "  \(normalize(text)) "
        let chars = Array(clean)
        guard chars.count >= 3 else { return [] }
        var set = Set<String>()
        set.reserveCapacity(chars.count)
        for i in 0...(chars.count - 3) {
            set.insert(String(chars[i..<(i + 3)]))
        }
        return set
    }

    /// True if `queryToken` fuzzy-matches any word in `targetText`.
    static func isFuzzyTokenMatch(_ queryToken: String, againstWords targetWords: [String]) -> Bool {
        guard queryToken.count >= 3 else { return false }
        let maxDist = queryToken.count <= 5 ? 1 : 2
        for word in targetWords where word.count >= 3 {
            if abs(word.count - queryToken.count) > maxDist { continue }
            if damerauLevenshteinDistance(queryToken, word) <= maxDist {
                return true
            }
        }
        return false
    }

    // MARK: - Helpers

    private static func outletMatchAliases(for outlet: Outlet) -> [String] {
        var aliases: Set<String> = []
        let full = normalize(outlet.name)
        if full.count >= 3 { aliases.insert(full) }

        // Split on `-` (e.g. "Evergreen - Java Green Food Court" -> ["evergreen", "java green food court"])
        for segment in outlet.name.components(separatedBy: " - ") {
            let normSeg = normalize(segment)
            if normSeg.count >= 3 { aliases.insert(normSeg) }
            let withoutGeneric = normSeg
                .replacingOccurrences(of: "food court", with: "")
                .replacingOccurrences(of: "the food paradise", with: "")
                .trimmingCharacters(in: .whitespaces)
            if withoutGeneric.count >= 4 { aliases.insert(withoutGeneric) }
        }

        let zone = normalize(outlet.displayZone)
        if zone.count >= 4 && zone != "srm ktr campus" && zone != "campus" {
            aliases.insert(zone)
        }
        return Array(aliases)
    }

    private static func firstRegexMatch(pattern: String, in text: String) -> (fullRange: Range<String.Index>, capture: String?)? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return nil
        }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: nsRange),
              let fullRange = Range(match.range, in: text) else {
            return nil
        }
        var capture: String?
        if match.numberOfRanges > 1, let capRange = Range(match.range(at: 1), in: text) {
            capture = String(text[capRange])
        }
        return (fullRange, capture)
    }

    private static func removingRange(_ range: Range<String.Index>, from text: String) -> String {
        var copy = text
        copy.replaceSubrange(range, with: " ")
        return normalize(copy)
    }

    private static func containsWholeWord(_ word: String, in text: String) -> Bool {
        containsWholePhrase(word, in: text)
    }

    private static func removingWholeWord(_ word: String, from text: String) -> String {
        removingWholePhrase(word, from: text)
    }

    private static func containsWholePhrase(_ phrase: String, in text: String) -> Bool {
        guard !phrase.isEmpty, !text.isEmpty else { return false }
        let escaped = NSRegularExpression.escapedPattern(for: phrase)
        let pattern = "(?:^|\\b)\(escaped)(?:$|\\b)"
        return text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func removingWholePhrase(_ phrase: String, from text: String) -> String {
        guard !phrase.isEmpty else { return text }
        let escaped = NSRegularExpression.escapedPattern(for: phrase)
        let pattern = "(?:^|\\b)\(escaped)(?:$|\\b)"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return text
        }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        let replaced = regex.stringByReplacingMatches(in: text, options: [], range: nsRange, withTemplate: " ")
        return normalize(replaced)
    }
}
