import SwiftUI

// =============================================================================
// HomeDiscoveryComponents
// Art-directed Campus Street Market discovery components preserving Paper + Ink
// identity, real backend data honesty (zero fabricated discounts/ratings),
// native SwiftUI scroll/depth motion, and Accessibility Reduce Motion.
// =============================================================================

// MARK: - Editorial Campaign & Signature Dish Resolver

nonisolated enum HomeCampaignSlot: String, Equatable, Sendable {
    case morning
    case lunch
    case evening
    case night

    static func current(for date: Date = Date()) -> HomeCampaignSlot {
        var cal = Calendar(identifier: .gregorian)
        if let ist = TimeZone(identifier: "Asia/Kolkata") {
            cal.timeZone = ist
        }
        let hour = cal.component(.hour, from: date)
        switch hour {
        case 6..<11: return .morning
        case 11..<16: return .lunch
        case 16..<20: return .evening
        default: return .night
        }
    }

    var eyebrow: String {
        switch self {
        case .morning: return "MORNING TIFFIN"
        case .lunch: return "LUNCH RUSH LIVE"
        case .evening: return "EVENING CHAAT & CHAI"
        case .night: return "NIGHT MARKET OPEN"
        }
    }

    var headline: String {
        switch self {
        case .morning: return "Crisp dosas & fresh brew"
        case .lunch: return "Hot biryani straight from the quad"
        case .evening: return "Street rolls, momos & cold coffee"
        case .night: return "Late wok noodles & sizzling grills"
        }
    }

    var showcaseDishName: String {
        switch self {
        case .morning: return "Masala Dosa"
        case .lunch: return "Chicken Biryani"
        case .evening: return "Cold Coffee"
        case .night: return "Chicken Hakka Noodles"
        }
    }

    var showcaseCategory: String {
        switch self {
        case .morning: return "Signature Dosa"
        case .lunch: return "Biryani"
        case .evening: return "Cold Beverage"
        case .night: return "Chinese"
        }
    }
}

nonisolated enum HomeCampaignBuilder {
    private static let priorityMealTokens = [
        "biryani", "shawarma", "dosa", "paneer", "momo", "noodles",
        "fried rice", "parotta", "butter", "chicken", "roll", "sandwich"
    ]

    /// Prefer visually rich meal items for hero spotlighting rather than plain drinks
    /// when multiple available items qualify.
    static func featuredSignatureDish(from items: [FoodItem]) -> FoodItem? {
        let available = items.filter(\.isAvailable)
        guard !available.isEmpty else { return items.first }

        return available.max { lhs, rhs in
            spotlightScore(lhs) < spotlightScore(rhs)
        }
    }

    private static func spotlightScore(_ item: FoodItem) -> Int {
        var score = 0
        if item.isPopular { score += 20 }
        if item.isRecommended { score += 10 }
        let low = item.name.lowercased()
        if priorityMealTokens.contains(where: { low.contains($0) }) {
            score += 30
        }
        if item.imageUrl != nil { score += 5 }
        return score
    }
}

// MARK: - Editorial Hero Campaign Carousel

struct CraveHomeCampaignCarousel: View {
    let featuredItem: FoodItem?
    let openStallCount: Int
    let totalOutletCount: Int
    let onExploreTap: () -> Void
    let onGrabFeatured: (FoodItem) -> Void
    let onOpenQuadMap: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedSlide = 0

    private var slideCount: Int { featuredItem == nil ? 2 : 3 }

    var body: some View {
        VStack(spacing: 10) {
            TabView(selection: $selectedSlide) {
                timeOfDayCampaignSlide
                    .tag(0)

                if let featuredItem {
                    featuredSpotlightSlide(featuredItem)
                        .tag(1)
                }

                quadMapCampaignSlide
                    .tag(featuredItem == nil ? 1 : 2)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 204)

            // Crisp Soft-Depth pill dot indicator
            HStack(spacing: 6) {
                ForEach(0..<slideCount, id: \.self) { idx in
                    let isActive = selectedSlide == idx
                    Capsule()
                        .fill(isActive ? GagColors.brandOrange : GagColors.outline)
                        .frame(width: isActive ? 22 : 7, height: 6)
                        .animation(CraveMotion.resolve(CraveMotion.category, reduceMotion: reduceMotion), value: selectedSlide)
                }
            }
        }
    }

    private var timeOfDayCampaignSlide: some View {
        let slot = HomeCampaignSlot.current()
        let isNight = colorScheme == .dark
        let accent = isNight ? GagColors.craveSun : GagColors.craveChartreuse

        return Button(action: onExploreTap) {
            // Part 7 Spatial Layering: circular signature food plate rises above
            // the top boundary of the campaign panel without clipping.
            ZStack(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: GagShapes.radiusLargeCard, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: isNight
                                ? [Color(hex: 0x2F1723), Color(hex: 0x161114)]
                                : [Color(hex: 0x241E1A), Color(hex: 0x151210)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(height: 178)
                    .overlay(alignment: .trailing) {
                        Circle()
                            .fill(accent.opacity(0.18))
                            .frame(width: 148, height: 148)
                            .offset(x: 20, y: 12)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: GagShapes.radiusLargeCard, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: GagShapes.radiusLargeCard, style: .continuous)
                            .strokeBorder(GagColors.cardBorder, lineWidth: 1.5)
                    )
                    .craveElevation(.level2)

                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            CraveSticker(text: slot.eyebrow, tint: accent, rotationDegrees: -1.5)
                            if openStallCount > 0 {
                                Text("\(openStallCount)/\(max(openStallCount, totalOutletCount)) OPEN")
                                    .font(GagTypography.eyebrow)
                                    .foregroundStyle(Color(hex: 0xFFFDF9).opacity(0.84))
                            }
                        }

                        Text(slot.headline)
                            .font(GagTypography.titleLarge)
                            .foregroundStyle(Color(hex: 0xFFFDF9))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        Spacer(minLength: 0)

                        HStack(spacing: 6) {
                            Text("Browse live menu")
                                .font(GagTypography.labelMedium)
                            Image(systemName: "arrow.right")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundStyle(Color(hex: 0xFFFDF9))
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .background(GagColors.brandOrange)
                        .clipShape(Capsule())
                        .craveElevation(.level2, tint: GagColors.brandOrange)
                    }
                    .frame(maxWidth: 208, alignment: .leading)
                    .frame(height: 146)
                    .padding(.leading, GagShapes.spacingL)
                    .padding(.bottom, GagShapes.spacingM)

                    Spacer(minLength: 0)
                }

                // Overlapping boundary-breaking circular plate
                HStack {
                    Spacer(minLength: 0)
                    ZStack {
                        Circle()
                            .fill(accent.opacity(0.32))
                            .frame(width: 144, height: 144)

                        CraveDishPhotoView(
                            imageUrl: nil,
                            dishName: slot.showcaseDishName,
                            category: slot.showcaseCategory,
                            isVeg: slot != .lunch && slot != .night
                        )
                        .frame(width: 132, height: 132)
                        .clipShape(Circle())
                        .overlay(Circle().strokeBorder(accent, lineWidth: 2.5))
                        .shadow(color: .black.opacity(0.38), radius: 14, x: 0, y: 8)
                    }
                    .padding(.trailing, 14)
                    .padding(.bottom, 34)
                }
            }
            .frame(height: 196, alignment: .bottom)
            .padding(.horizontal, GagShapes.pagePadding)
        }
        .buttonStyle(CravePressTiltCardStyle())
        .accessibilityLabel("\(slot.eyebrow): \(slot.headline). Browse live menu.")
    }

    private func featuredSpotlightSlide(_ item: FoodItem) -> some View {
        let isNight = colorScheme == .dark
        return NavigationLink {
            FoodDetailView(foodId: item.id, outletId: item.outletId)
        } label: {
            ZStack(alignment: .bottomLeading) {
                Color.clear
                    .frame(height: 186)
                    .frame(maxWidth: .infinity)
                    .overlay {
                        CraveDishPhotoView(item: item)
                            .craveScrollParallax(magnitude: 14)
                    }
                    .clipped()

                LinearGradient(
                    colors: [
                        Color.black.opacity(0.14),
                        Color.black.opacity(0.50),
                        Color.black.opacity(0.88),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 6) {
                    StallAwningStripe(primaryColor: isNight ? GagColors.craveSun : GagColors.brandOrange, height: 7)
                    Spacer()

                    HStack(spacing: 6) {
                        CraveSticker(
                            text: isNight ? "NIGHT STAGE" : "CAMPUS PICK",
                            tint: isNight ? GagColors.craveSun : GagColors.craveChartreuse,
                            rotationDegrees: -1.5
                        )
                        if item.prepTimeMinutes > 0 {
                            Text("\(item.prepTimeMinutes) MIN")
                                .font(GagTypography.eyebrow)
                                .foregroundStyle(Color(hex: 0xFFFDF9).opacity(0.92))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(.ultraThinMaterial, in: Capsule())
                        }
                    }
                    .padding(.horizontal, GagShapes.spacingL)

                    HStack(alignment: .bottom, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                VegIndicator(isVeg: item.isVeg, size: 12)
                                Text(item.name)
                                    .font(GagTypography.titleLarge)
                                    .foregroundStyle(Color(hex: 0xFFFDF9))
                                    .lineLimit(1)
                            }
                            Text(item.outletName)
                                .font(GagTypography.bodySmall)
                                .foregroundStyle(Color(hex: 0xFFFDF9).opacity(0.84))
                                .lineLimit(1)
                        }

                        Spacer(minLength: 8)

                        Button {
                            onGrabFeatured(item)
                        } label: {
                            Text("\(Formatters.price(item.price)) · Grab!")
                                .font(GagTypography.labelMedium)
                                .foregroundStyle(GagColors.inkFixed)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 8)
                                .background(GagColors.craveChartreuse)
                                .clipShape(Capsule())
                                .craveElevation(.level2, tint: GagColors.craveChartreuse)
                        }
                        .buttonStyle(CraveTactileButtonStyle())
                        .disabled(!item.isAvailable)
                    }
                    .padding(.horizontal, GagShapes.spacingL)
                    .padding(.bottom, GagShapes.spacingM)
                }
            }
            .frame(height: 186)
            .clipShape(GagShapes.cornerRadius(GagShapes.radiusLargeCard))
            .overlay(
                GagShapes.cornerRadius(GagShapes.radiusLargeCard)
                    .strokeBorder(GagColors.cardBorder, lineWidth: 1.5)
            )
            .craveElevation(.level2)
            .padding(.top, 10)
            .padding(.horizontal, GagShapes.pagePadding)
        }
        .buttonStyle(CravePressTiltCardStyle())
        .accessibilityIdentifier("homeMainStageCard")
    }

    private var quadMapCampaignSlide: some View {
        Button(action: onOpenQuadMap) {
            ZStack(alignment: .trailing) {
                RoundedRectangle(cornerRadius: GagShapes.radiusLargeCard, style: .continuous)
                    .fill(GagColors.craveAqua.opacity(colorScheme == .dark ? 0.22 : 0.42))

                Image(systemName: "map.fill")
                    .font(.system(size: 86, weight: .bold))
                    .foregroundStyle(GagColors.brandOrange.opacity(0.22))
                    .padding(.trailing, 18)

                VStack(alignment: .leading, spacing: 6) {
                    CraveSticker(text: "QUAD MARKET MAP", tint: GagColors.craveSun, rotationDegrees: 1.5)

                    Text("Explore SRM KTR stalls spatially")
                        .font(GagTypography.titleLarge)
                        .foregroundStyle(GagColors.onSurface)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    Text("See live stall queues & hours across Java Green, Evergreen, and Main Block.")
                        .font(GagTypography.bodySmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    Spacer(minLength: 0)

                    Text("Open Campus Map ↗")
                        .font(GagTypography.labelMedium)
                        .foregroundStyle(Color(hex: 0xFFFDF9))
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .background(GagColors.inkFixed)
                        .clipShape(Capsule())
                        .craveElevation(.level2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(GagShapes.spacingL)
            }
            .frame(height: 186)
            .clipShape(GagShapes.cornerRadius(GagShapes.radiusLargeCard))
            .overlay(
                GagShapes.cornerRadius(GagShapes.radiusLargeCard)
                    .strokeBorder(GagColors.cardBorder, lineWidth: 1.5)
            )
            .craveElevation(.level2)
            .padding(.top, 10)
            .padding(.horizontal, GagShapes.pagePadding)
        }
        .buttonStyle(CravePressTiltCardStyle())
    }
}

// MARK: - Frameless Pictorial Category Tile (Food-First, Zomato-Inspired)

struct CravePictorialCategoryTile: View {
    let category: FoodCategory
    let index: Int

    private var auraTint: Color {
        GagColors.craveTones[index % GagColors.craveTones.count].opacity(0.22)
    }

    var body: some View {
        VStack(spacing: 7) {
            ZStack {
                Circle()
                    .fill(auraTint)
                    .frame(width: 78, height: 78)

                CraveCategoryPhotoView(category: category)
                    .frame(width: 72, height: 72)
                    .clipped()
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(GagColors.cardBorder, lineWidth: 1.5))
                    .craveElevation(.level1)
            }

            Text(category.name)
                .font(GagTypography.labelMedium)
                .fontWeight(.semibold)
                .foregroundStyle(GagColors.onSurface)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 82, height: 34, alignment: .top)
        }
        .frame(width: 84)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(category.name) category")
    }
}

// MARK: - Editorial Food-First Outlet Card

struct CraveEditorialOutletCard: View {
    let outlet: Outlet
    var index: Int = 0

    private var fallbackCategory: String {
        outlet.categories.first ?? outlet.name
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StallAwningStripe(
                primaryColor: GagColors.stallAccent(named: outlet.stallAccent, fallbackIndex: index),
                height: 6
            )

            ZStack(alignment: .bottomLeading) {
                Group {
                    if let urlString = outlet.imageUrl, let url = URL(string: urlString) {
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .success(let image):
                                image.resizable().scaledToFill()
                            default:
                                fallbackPhoto
                            }
                        }
                    } else {
                        fallbackPhoto
                    }
                }
                .frame(width: 218, height: 126)
                .clipped()

                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.24), Color.black.opacity(0.82)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                HStack {
                    CraveSticker(
                        text: outlet.isOpen ? "OPEN" : "PRE-ORDER",
                        tint: outlet.isOpen ? GagColors.craveChartreuse : GagColors.craveSun,
                        rotationDegrees: 1.5
                    )
                    Spacer()
                    if outlet.rating > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(GagColors.craveChartreuse)
                            Text(String(format: "%.1f", outlet.rating))
                                .font(GagTypography.eyebrow)
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: Capsule())
                    }
                }
                .padding(10)
            }
            .frame(width: 218, height: 126)

            VStack(alignment: .leading, spacing: 3) {
                Text(outlet.name)
                    .font(GagTypography.titleSmall)
                    .foregroundStyle(GagColors.onSurface)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Image(systemName: "location.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(GagColors.brandOrange)
                    Text(outlet.displayZone)
                        .font(GagTypography.labelSmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    if let firstCat = outlet.categories.first, !DishPhotoCatalog.isSyntheticCategory(firstCat) {
                        Text(firstCat)
                            .font(GagTypography.labelSmall)
                            .foregroundStyle(GagColors.onSurfaceDim)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .frame(width: 218)
        .craveSurface(
            level: .level1,
            radius: GagShapes.radiusLargeCard,
            fill: GagColors.surfacePrimary
        )
    }

    private var fallbackPhoto: some View {
        let asset = DishPhotoCatalog.assetName(forCategory: fallbackCategory)
        return Image(asset)
            .resizable()
            .scaledToFill()
    }
}

// MARK: - Discovery Mode Filter Pills (Matched Geometry)

enum HomeDiscoveryFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case quick = "Quick ≤15m"
    case popular = "Bestsellers"

    var id: String { rawValue }
}

struct CraveHomeDiscoveryFilterBar: View {
    @Binding var selected: HomeDiscoveryFilter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var pillNamespace

    var body: some View {
        HStack(spacing: 8) {
            ForEach(HomeDiscoveryFilter.allCases) { mode in
                let isSelected = selected == mode
                Button {
                    withAnimation(CraveMotion.resolveGentle(CraveMotion.category, reduceMotion: reduceMotion)) {
                        selected = mode
                    }
                } label: {
                    Text(mode.rawValue)
                        .font(GagTypography.labelMedium)
                        .foregroundStyle(isSelected ? Color(hex: 0xFFFDF9) : GagColors.onSurface)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 36)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(GagColors.brandOrange)
                                    .overlay(Capsule().strokeBorder(GagColors.cardBorder, lineWidth: 1.5))
                                    .craveElevation(.level2, tint: GagColors.brandOrange)
                                    .matchedGeometryEffect(id: "homeDiscoveryPill", in: pillNamespace)
                            } else {
                                Capsule()
                                    .fill(GagColors.surfaceElevated)
                                    .overlay(Capsule().strokeBorder(GagColors.cardBorder, lineWidth: 1.25))
                                    .craveElevation(.level1)
                            }
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.selection, trigger: selected)
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Food-First 2-Column Signature Dish Card

struct CraveSignatureDishGridCard: View {
    let item: FoodItem
    var cartQuantity: Int = 0
    let onAdd: () -> Void
    var onDecrement: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                Color.clear
                    .frame(height: 118)
                    .frame(maxWidth: .infinity)
                    .overlay {
                        CraveDishPhotoView(item: item)
                    }
                    .clipped()

                LinearGradient(
                    colors: [.clear, .clear, Color.black.opacity(0.65)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                HStack {
                    ZStack {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(GagColors.surface.opacity(0.95))
                            .frame(width: 22, height: 22)
                        VegIndicator(isVeg: item.isVeg, size: 13)
                    }
                    Spacer()
                    if item.prepTimeMinutes > 0 {
                        Text("\(item.prepTimeMinutes)m")
                            .font(GagTypography.eyebrow)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                }
                .padding(8)
            }
            .frame(height: 122)
            .clipShape(GagShapes.cornerRadius(GagShapes.radiusButton))
            .overlay(
                GagShapes.cornerRadius(GagShapes.radiusButton)
                    .strokeBorder(GagColors.cardBorder, lineWidth: 1)
            )

            Text(item.name)
                .font(GagTypography.titleSmall)
                .foregroundStyle(GagColors.onSurface)
                .lineLimit(1)

            Text(item.outletName)
                .font(GagTypography.labelSmall)
                .foregroundStyle(GagColors.onSurfaceVariant)
                .lineLimit(1)

            HStack(spacing: 4) {
                Text(Formatters.price(item.price))
                    .font(GagTypography.mono)
                    .monospacedDigit()
                    .foregroundStyle(GagColors.onSurface)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Spacer(minLength: 4)

                CraveAnimatedAddButton(
                    isAvailable: item.isAvailable,
                    compact: true,
                    quantity: cartQuantity,
                    itemName: item.name,
                    onAdd: onAdd,
                    onDecrement: onDecrement
                )
            }
        }
        .padding(10)
        .craveSurface(
            level: .level1,
            radius: GagShapes.radiusCard,
            fill: GagColors.surfacePrimary
        )
    }
}
