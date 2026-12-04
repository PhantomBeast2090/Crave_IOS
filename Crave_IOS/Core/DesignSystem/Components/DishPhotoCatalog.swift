import SwiftUI

// =============================================================================
// Canonical Dish Photo Catalog & Unified Loader
//
// Maps every campus dish (1,397+ rows across outlets) deterministically to 34
// studio/open-licensed canonical photographs in Assets.xcassets/FoodPhotos/.
// Identical dish names across different outlets resolve to the exact same
// asset name, while explicit `imageUrl` from Supabase always takes precedence.
// =============================================================================

nonisolated enum DishPhotoCatalog: Sendable {
    static let allAssetNames: [String] = [
        "food_chicken_biryani",
        "food_veg_biryani",
        "food_egg_biryani",
        "food_chicken_shawarma",
        "food_chicken_roll",
        "food_paneer_roll",
        "food_veg_roll",
        "food_masala_dosa",
        "food_cheese_dosa",
        "food_momos",
        "food_grilled_sandwich",
        "food_burger",
        "food_pav_bhaji",
        "food_masala_maggi",
        "food_bread_omelette",
        "food_chaat_snacks",
        "food_fried_rice",
        "food_hakka_noodles",
        "food_pasta",
        "food_parotta",
        "food_stuffed_paratha",
        "food_garlic_naan",
        "food_tandoori_chicken",
        "food_paneer_tikka",
        "food_chilli_chicken",
        "food_gobi_manchurian",
        "food_butter_chicken",
        "food_paneer_butter_masala",
        "food_dal_tadka",
        "food_egg_curry",
        "food_cold_coffee",
        "food_fruit_shake",
        "food_fresh_juice",
        "food_lime_mojito",
    ]

    /// Assets picturing meat or egg; strictly blocked for `isVeg == true`.
    static let nonVegOnlyAssets: Set<String> = [
        "food_chicken_biryani",
        "food_egg_biryani",
        "food_chicken_shawarma",
        "food_chicken_roll",
        "food_bread_omelette",
        "food_tandoori_chicken",
        "food_chilli_chicken",
        "food_butter_chicken",
        "food_egg_curry",
    ]

    /// Canonical normalized dish key so identical dishes across different
    /// outlets consistently share the same dish photo.
    static func canonicalKey(forDishName name: String) -> String {
        tokenize(name).joined(separator: " ")
    }

    static func assetName(for item: FoodItem) -> String {
        assetName(name: item.name, category: item.category, isVeg: item.isVeg)
    }

    static func assetName(for cartItem: CartItem) -> String {
        assetName(name: cartItem.foodName, category: "", isVeg: cartItem.isVeg)
    }

    static func assetName(for orderItem: OrderItem) -> String {
        assetName(name: orderItem.foodName, category: "", isVeg: orderItem.isVeg)
    }

    // MARK: - Category photos, synthetic filtering & curated Explore spotlight

    static func isSyntheticCategory(_ name: String) -> Bool {
        let low = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return low.isEmpty || low.hasPrefix("zz-") || low.contains("synth") || low == "add-on" || low == "roll add-on"
    }

    static func isGenericCategoryEmoji(_ emoji: String) -> Bool {
        let t = emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty || t == "🍽️" || t == "🍽" || t.lowercased() == "x"
    }

    /// Resolve a signature dish photograph for a category title.
    static func assetName(forCategory categoryName: String) -> String {
        let tokens = Set(tokenize(categoryName))
        let explicitNonVeg = hasAny(tokens, ["non", "chicken", "egg", "shawarma", "kabab", "kebab", "tandoori", "biryani"])
            && !hasAny(tokens, ["veg"])
        return assetName(name: categoryName, category: categoryName, isVeg: !explicitNonVeg)
    }

    /// Short festival sticker micro-tag for an Explore category vibe card.
    static func vibeTag(forCategory categoryName: String) -> String {
        let tokens = Set(tokenize(categoryName))
        if hasAny(tokens, ["biryani", "pulao"]) { return "DUM" }
        if hasAny(tokens, ["shawarma", "kubos"]) { return "GRILL" }
        if hasAny(tokens, ["roll", "wrap", "frankie"]) { return "WRAPS" }
        if hasAny(tokens, ["dosa"]) { return "CRISPY" }
        if hasAny(tokens, ["momo", "momos"]) { return "STEAMED" }
        if hasAny(tokens, ["chat", "chaat", "sandwich", "pav", "maggi", "burger"]) { return "STREET" }
        if hasAny(tokens, ["noodles", "rice", "chinese", "pasta"]) { return "WOK" }
        if hasAny(tokens, ["tandoori", "parotta", "paratha", "roti", "naan"]) { return "TANDOOR" }
        if hasAny(tokens, ["juice", "lime", "mojito", "soda", "abc"]) { return "FRESH" }
        if hasAny(tokens, ["shake", "milkshake", "lassi", "beverage"]) { return "CHILLED" }
        if hasAny(tokens, ["starter"]) { return "BITES" }
        return "POPULAR"
    }

    /// Clean, diverse category partitioning for `ExploreView`: removes
    /// synthetic test categories and selects up to `spotlightLimit` visually
    /// distinct categories so each card maps to a unique hero photograph.
    static func curatedExploreCategories(
        from categories: [FoodCategory],
        spotlightLimit: Int = 8
    ) -> (spotlight: [FoodCategory], more: [FoodCategory], allClean: [FoodCategory]) {
        let clean = categories.filter { !isSyntheticCategory($0.name) }
        guard !clean.isEmpty else { return ([], [], []) }

        let priorityNeedles = [
            "biryani", "shawarma", "signature dosa", "momo", "rice / noodles",
            "chicken roll", "veg roll", "milkshake", "fresh juice", "mojito",
            "tandoori", "pasta", "sandwich", "chat", "parotta", "indian gravy",
            "bread omelette", "starter"
        ]

        let scored = clean.sorted { lhs, rhs in
            let lScore = priorityIndex(lhs.name, needles: priorityNeedles)
            let rScore = priorityIndex(rhs.name, needles: priorityNeedles)
            if lScore != rScore { return lScore < rScore }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }

        var spotlight: [FoodCategory] = []
        var usedAssets: Set<String> = []
        var pickedIds: Set<String> = []

        for category in scored where spotlight.count < spotlightLimit {
            let asset = assetName(forCategory: category.name)
            if !usedAssets.contains(asset) {
                spotlight.append(category)
                usedAssets.insert(asset)
                pickedIds.insert(category.id)
            }
        }

        // Fill remaining spotlight slots if fewer than `spotlightLimit` unique assets exist
        for category in scored where spotlight.count < spotlightLimit && !pickedIds.contains(category.id) {
            spotlight.append(category)
            pickedIds.insert(category.id)
        }

        let more = clean.filter { !pickedIds.contains($0.id) }
        return (spotlight, more, clean)
    }

    private static func priorityIndex(_ name: String, needles: [String]) -> Int {
        let low = name.lowercased()
        if let idx = needles.firstIndex(where: { low.contains($0) }) {
            return idx
        }
        return needles.count + 10
    }

    /// Resolve a canonical asset name using word-boundary tokens on `name`
    /// first, then falling back to `category`, then enforcing `isVeg` safety.
    static func assetName(name: String, category: String, isVeg: Bool) -> String {
        let nameTokens = Set(tokenize(name))
        let rawAsset = match(tokens: nameTokens, isVeg: isVeg)
            ?? match(tokens: Set(tokenize(category)), isVeg: isVeg)
            ?? (isVeg ? "food_paneer_butter_masala" : "food_butter_chicken")

        return enforceDietarySafety(asset: rawAsset, isVeg: isVeg)
    }

    // MARK: - Word-boundary matcher

    private static func match(tokens t: Set<String>, isVeg: Bool) -> String? {
        guard !t.isEmpty else { return nil }

        // 1. Beverages & Coolers (matched early so standalone fruit names in juice/shake categories resolve to drinks)
        if hasAny(t, ["mojito", "curacao"]) {
            return "food_lime_mojito"
        }
        if hasAny(t, ["lime", "lemon", "soda", "sarbath", "nannari", "jaljeera", "mint", "ice"]) && !hasAny(t, ["chicken", "rice", "biryani", "parotta", "noodles"]) {
            return "food_lime_mojito"
        }
        if hasAny(t, ["coffee", "espresso", "cappuccino", "mocha", "cold"]) && hasAny(t, ["coffee", "espresso", "mocha", "oreo", "kitkat", "brownie", "chocolate", "choco", "nutella", "bourbon", "boost", "horlicks", "milo", "belgian"]) {
            return "food_cold_coffee"
        }
        if hasAny(t, ["coffee", "espresso", "cappuccino", "mocha"]) {
            return "food_cold_coffee"
        }
        if hasAny(t, ["oreo", "kitkat", "brownie", "chocolate", "choco", "nutella", "ferrero", "snickers", "bourbon", "boost", "horlicks", "milo", "belgian", "chocolava"]) {
            return "food_cold_coffee"
        }
        if hasAny(t, ["lassi", "buttermilk", "chaas", "milkshake", "shake", "smoothie", "falooda", "jigarthanda", "rose", "badam", "elaneer", "sharjah", "sundae", "vanilla", "butterscotch", "strawberry", "blueberry", "blackcurrant", "pista", "avocado", "fig", "dates", "angeer", "cold"]) {
            return "food_fruit_shake"
        }
        if hasAny(t, ["juice", "abc", "beetroot", "pomegranate", "watermelon", "apple", "grape", "grapes", "carrot", "cranberry", "guava", "orange", "mosambi", "pineapple", "mango", "papaya", "muskmelon", "kiwi", "banana", "booster"]) && !hasAny(t, ["roll", "chicken", "paneer", "masala", "curry"]) {
            return "food_fresh_juice"
        }

        // 2. Rice & Biryani
        if hasAny(t, ["biryani", "biriyani", "pulao", "pulav", "khushka", "kushka"]) {
            if !isVeg && hasAny(t, ["egg"]) && !hasAny(t, ["chicken", "mutton"]) {
                return "food_egg_biryani"
            }
            return isVeg ? "food_veg_biryani" : "food_chicken_biryani"
        }

        // 3. Shawarma & Kubos
        if hasAny(t, ["shawarma", "kubos", "kuboos"]) {
            return isVeg ? "food_paneer_roll" : "food_chicken_shawarma"
        }

        // 4. Rolls, Wraps & Frankie
        if hasAny(t, ["roll", "rolls", "wrap", "wraps", "frankie", "kathi"]) {
            if !isVeg { return "food_chicken_roll" }
            if hasAny(t, ["paneer", "panner", "cheese", "malai"]) {
                return "food_paneer_roll"
            }
            return "food_veg_roll"
        }

        // 5. South Indian (Dosa, Uttapam, Idli, Vada)
        if hasAny(t, ["dosa", "dosai", "uttapam", "uthappam", "idli", "idly", "vada", "pongal", "pesarattu"]) {
            if hasAny(t, ["cheese", "paneer", "panner", "pizza", "schezwan", "ghee", "roast", "mysore", "butter", "podimas"]) {
                return "food_cheese_dosa"
            }
            return "food_masala_dosa"
        }

        // 6. Momos
        if hasAny(t, ["momo", "momos"]) {
            return "food_momos"
        }

        // 7. Snacks, Burgers, Sandwiches, Maggi, Pav Bhaji, Chaat, Bread Omelette
        if hasAny(t, ["burger", "burgers"]) {
            return "food_burger"
        }
        if hasAny(t, ["pav", "bhaji", "vadapav", "dabeli"]) {
            return "food_pav_bhaji"
        }
        if hasAny(t, ["sandwich", "sandwiches", "club", "toast"]) && !hasAny(t, ["omelette", "omelet"]) {
            return "food_grilled_sandwich"
        }
        if hasAny(t, ["maggi", "maggie"]) {
            return "food_masala_maggi"
        }
        if hasAny(t, ["omelette", "omelet", "bhurji", "halfboil", "kalaki", "egg", "boil", "boiled"]) && !hasAny(t, ["biryani", "rice", "noodles", "pasta", "curry", "gravy", "roll"]) {
            if hasAny(t, ["masala", "curry", "gravy"]) && !hasAny(t, ["omelette", "omelet", "bread"]) {
                return "food_egg_curry"
            }
            return isVeg ? "food_grilled_sandwich" : "food_bread_omelette"
        }
        if hasAny(t, ["chaat", "chat", "puri", "bhel", "sev", "papdi", "samosa", "kachori", "tikki", "fries", "nuggets", "smiles"]) {
            return "food_chaat_snacks"
        }

        // 8. Fried Rice, Noodles & Pasta
        if hasAny(t, ["fried"]) && hasAny(t, ["rice"]) {
            return "food_fried_rice"
        }
        if hasAny(t, ["rice", "pulao", "pulav"]) && !hasAny(t, ["biryani", "curry", "gravy"]) {
            return "food_fried_rice"
        }
        if hasAny(t, ["noodle", "noodles", "hakka", "chowmein"]) {
            return "food_hakka_noodles"
        }
        if hasAny(t, ["pasta", "penne", "mac", "spaghetti", "alfredo", "arrabiata", "corn"]) {
            return "food_pasta"
        }

        // 9. Indian Breads
        if hasAny(t, ["parotta", "porotta", "kothu", "ceylon", "veecha"]) {
            return "food_parotta"
        }
        if hasAny(t, ["paratha", "parathas"]) {
            return "food_stuffed_paratha"
        }
        if hasAny(t, ["naan", "roti", "chapati", "chapathi", "chapaathi", "kulcha", "phulka", "pulka"]) {
            return "food_garlic_naan"
        }

        // 10. Tandoori & Grill Starters
        if hasAny(t, ["tandoori", "tikka", "kabab", "kebab", "alfaham", "faham", "grill", "bbq", "barbeque", "haryali", "hariyali"]) {
            return isVeg ? "food_paneer_tikka" : "food_tandoori_chicken"
        }

        // 11. Indo-Chinese & Crispy Starters
        if hasAny(t, ["65", "manchurian", "lollipop", "lolipop", "wings", "popcorn", "drumstick", "pepper", "dragon", "chilli", "chilly", "schezwan", "crispy", "honey", "starter", "chinese", "babycorn"]) {
            return isVeg ? "food_gobi_manchurian" : "food_chilli_chicken"
        }

        // 12. Gravies & Curries
        if hasAny(t, ["dal", "dhal", "tadka"]) {
            return "food_dal_tadka"
        }
        if !isVeg && hasAny(t, ["egg"]) {
            return "food_egg_curry"
        }
        if hasAny(t, ["paneer", "panner", "palak", "mushroom", "gobi", "aloo", "chana", "channa", "rajma", "peas", "mutter", "veg", "korma", "kadai", "bhindi"]) && isVeg {
            return "food_paneer_butter_masala"
        }
        if hasAny(t, ["butter", "masala", "gravy", "curry", "chettinad", "chettinadu", "kadai", "korma", "tikka", "rogan", "varuval", "bhartha", "chicken", "mutton", "fish", "prawn"]) {
            return isVeg ? "food_paneer_butter_masala" : "food_butter_chicken"
        }

        // Fallback category triggers
        if hasAny(t, ["delight", "treats", "variety", "combo"]) {
            return isVeg ? "food_paneer_butter_masala" : "food_butter_chicken"
        }
        if hasAny(t, ["beverage", "tea", "chai"]) {
            return "food_cold_coffee"
        }

        return nil
    }

    private static func enforceDietarySafety(asset: String, isVeg: Bool) -> String {
        guard isVeg, nonVegOnlyAssets.contains(asset) else { return asset }
        switch asset {
        case "food_chicken_biryani", "food_egg_biryani":
            return "food_veg_biryani"
        case "food_chicken_shawarma":
            return "food_paneer_roll"
        case "food_chicken_roll":
            return "food_veg_roll"
        case "food_bread_omelette":
            return "food_grilled_sandwich"
        case "food_tandoori_chicken":
            return "food_paneer_tikka"
        case "food_chilli_chicken":
            return "food_gobi_manchurian"
        case "food_butter_chicken", "food_egg_curry":
            return "food_paneer_butter_masala"
        default:
            return "food_paneer_butter_masala"
        }
    }

    private static func hasAny(_ tokens: Set<String>, _ candidates: [String]) -> Bool {
        candidates.contains { tokens.contains($0) }
    }

    static func tokenize(_ raw: String) -> [String] {
        raw.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }
}

/// Unified dish photograph renderer. Uses remote Supabase `imageUrl` whenever
/// available, while displaying the matching bundled canonical dish photo
/// instantaneously as both placeholder and fallback across all outlets.
struct CraveDishPhotoView: View {
    let imageUrl: String?
    let dishName: String
    let category: String
    let isVeg: Bool

    init(imageUrl: String?, dishName: String, category: String = "", isVeg: Bool = true) {
        self.imageUrl = imageUrl
        self.dishName = dishName
        self.category = category
        self.isVeg = isVeg
    }

    init(item: FoodItem) {
        self.imageUrl = item.imageUrl
        self.dishName = item.name
        self.category = item.category
        self.isVeg = item.isVeg
    }

    init(cartItem: CartItem) {
        self.imageUrl = cartItem.foodImageUrl
        self.dishName = cartItem.foodName
        self.category = ""
        self.isVeg = cartItem.isVeg
    }

    init(orderItem: OrderItem) {
        self.imageUrl = orderItem.foodImageUrl
        self.dishName = orderItem.foodName
        self.category = ""
        self.isVeg = orderItem.isVeg
    }

    private var canonicalAsset: String {
        DishPhotoCatalog.assetName(name: dishName, category: category, isVeg: isVeg)
    }

    private var remoteURL: URL? {
        guard let raw = imageUrl?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return nil
        }
        return url
    }

    var body: some View {
        if let remoteURL {
            AsyncImage(url: remoteURL) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                default:
                    canonicalImage
                }
            }
        } else {
            canonicalImage
        }
    }

    private var canonicalImage: some View {
        Image(canonicalAsset)
            .resizable()
            .scaledToFill()
    }
}

/// Unified category photo renderer: loads `category.imageUrl` when provided by
/// Supabase, falling back immediately to the canonical dish photo for the
/// category (never showing a blank placeholder or raw `🍽️` emoji).
struct CraveCategoryPhotoView: View {
    let category: FoodCategory

    private var remoteURL: URL? {
        guard let raw = category.imageUrl?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return nil
        }
        return url
    }

    private var canonicalAsset: String {
        DishPhotoCatalog.assetName(forCategory: category.name)
    }

    var body: some View {
        if let remoteURL {
            AsyncImage(url: remoteURL) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                default:
                    canonicalImage
                }
            }
        } else {
            canonicalImage
        }
    }

    private var canonicalImage: some View {
        Image(canonicalAsset)
            .resizable()
            .scaledToFill()
    }
}
