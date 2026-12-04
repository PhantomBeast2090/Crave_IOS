import SwiftUI

// =============================================================================
// SearchComponents
// Shared Neo-Brutalist ("Paper + Ink") Search & Discovery UI building blocks.
// Honors Day/Night Market themes, Dynamic Type, VoiceOver, >=44pt touch targets,
// and Accessibility Reduce Motion.
// =============================================================================

// MARK: - Expanding Search Header Bar

struct CraveSearchBarHeader: View {
    @Binding var query: String
    @FocusState.Binding var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var identifier: String = "craveSearchField"
    var placeholders: [String] = UnifiedSearchViewModel.rotatingPlaceholders
    var onSubmit: () -> Void
    var onClear: () -> Void

    @State private var placeholderIndex = 0

    var body: some View {
        HStack(spacing: GagShapes.spacingS) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(isFocused ? GagColors.brandOrange : GagColors.onSurfaceVariant)

            ZStack(alignment: .leading) {
                if query.isEmpty {
                    Text(placeholders[placeholderIndex % placeholders.count])
                        .font(GagTypography.bodyMedium)
                        .foregroundStyle(GagColors.onSurfaceDim)
                        .lineLimit(1)
                        .allowsHitTesting(false)
                        .transition(reduceMotion ? .identity : .opacity)
                }

                TextField("", text: $query)
                    .font(GagTypography.bodyMedium)
                    .foregroundStyle(GagColors.onSurface)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused($isFocused)
                    .onSubmit(onSubmit)
                    .accessibilityLabel("Search dishes, stalls, or cuisines")
                    .accessibilityIdentifier(identifier)
            }

            if !query.isEmpty {
                Button(action: onClear) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(GagColors.onSurfaceDim)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search text")
            }
        }
        .padding(.leading, GagShapes.spacingM)
        .padding(.trailing, query.isEmpty ? GagShapes.spacingM : 4)
        .frame(height: 50)
        .background(GagColors.surface)
        .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
        .overlay(
            GagShapes.cornerRadius(GagShapes.radiusLarge)
                .stroke(
                    isFocused ? GagColors.brandOrange : GagColors.ink,
                    lineWidth: isFocused ? 2.0 : 1.5
                )
        )
        .background(
            GagShapes.cornerRadius(GagShapes.radiusLarge)
                .fill(colorScheme == .dark ? Color.black.opacity(0.65) : GagColors.inkFixed)
                .offset(x: isFocused ? 3 : 2, y: isFocused ? 4 : 2)
        )
        .task(id: placeholders.count) {
            guard !reduceMotion, placeholders.count > 1 else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    placeholderIndex = (placeholderIndex + 1) % placeholders.count
                }
            }
        }
    }
}

// MARK: - 3-Mode Segmented Tab Bar (ALL | DISHES | OUTLETS)

struct SearchSegmentedTabBar: View {
    let activeTab: SearchResultTab
    let dishCount: Int
    let outletCount: Int
    let onSelect: (SearchResultTab) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabNamespace

    var body: some View {
        HStack(spacing: 6) {
            ForEach(SearchResultTab.allCases) { tab in
                let isSelected = activeTab == tab
                let badgeCount = count(for: tab)
                Button {
                    if reduceMotion {
                        onSelect(tab)
                    } else {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            onSelect(tab)
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(tab.title)
                            .font(GagTypography.labelLarge)
                        if badgeCount > 0 {
                            Text("\(badgeCount)")
                                .font(GagTypography.eyebrow)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(isSelected ? GagColors.paper.opacity(0.22) : GagColors.surfaceVariant)
                                .clipShape(Capsule())
                        }
                    }
                    .foregroundStyle(isSelected ? Color(hex: 0xFFFDF9) : GagColors.onSurface)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(GagColors.brandOrange)
                                .matchedGeometryEffect(id: "searchTabPill", in: tabNamespace)
                        } else {
                            Capsule()
                                .fill(GagColors.surface)
                        }
                    }
                    .overlay(
                        Capsule()
                            .stroke(GagColors.ink, lineWidth: isSelected ? 1.5 : 1)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("searchTab_\(tab.rawValue)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private func count(for tab: SearchResultTab) -> Int {
        switch tab {
        case .all: return dishCount + outletCount
        case .dishes: return dishCount
        case .outlets: return outletCount
        }
    }
}

// MARK: - Auto-Parsed Constraint Strip

struct ParsedConstraintStrip: View {
    let pills: [SearchConstraintPill]
    let intent: SearchIntent
    let onDismiss: (SearchConstraintPill) -> Void

    var body: some View {
        if !pills.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: GagShapes.spacingS) {
                    Text(intentLabel)
                        .font(GagTypography.eyebrow)
                        .tracking(1.0)
                        .foregroundStyle(GagColors.brandOrange)

                    ForEach(pills) { pill in
                        Button {
                            onDismiss(pill)
                        } label: {
                            HStack(spacing: 4) {
                                Text(pill.label)
                                    .font(GagTypography.labelSmall)
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .bold))
                            }
                            .foregroundStyle(GagColors.inkFixed)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(GagColors.craveSun)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(GagColors.inkFixed, lineWidth: 1))
                            .frame(minHeight: 36)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Active detected filter \(pill.label), tap to remove")
                    }
                }
                .padding(.horizontal, 17)
            }
        }
    }

    private var intentLabel: String {
        switch intent {
        case .combined: return "SMART MATCH:"
        case .exploratory: return "VIBE:"
        case .cuisine: return "CUISINE:"
        case .outlet: return "STALL:"
        case .attribute: return "FILTERS:"
        default: return "DETECTED:"
        }
    }
}

// MARK: - Grouped Live Autocomplete Overlay

struct AutocompleteSuggestionsView: View {
    let query: String
    let group: SearchSuggestionGroup
    let onSelectSuggestion: (SearchSuggestion) -> Void
    let onSubmitFullSearch: () -> Void

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: GagShapes.spacingM) {
                Button(action: onSubmitFullSearch) {
                    HStack(spacing: GagShapes.spacingS) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(GagColors.brandOrange)
                        Text("Search all results for \"\(query)\"")
                            .font(GagTypography.titleSmall)
                            .foregroundStyle(GagColors.onSurface)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(GagColors.brandOrange)
                    }
                    .padding(GagShapes.spacingM)
                    .background(GagColors.surface)
                    .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
                    .overlay(
                        GagShapes.cornerRadius(GagShapes.radiusLarge)
                            .stroke(GagColors.ink, lineWidth: 1.5)
                    )
                }
                .buttonStyle(.plain)

                if !group.dishes.isEmpty {
                    suggestionSection(title: "DISHES", suggestions: group.dishes)
                }
                if !group.outlets.isEmpty {
                    suggestionSection(title: "OUTLETS", suggestions: group.outlets)
                }
                if !group.categories.isEmpty {
                    suggestionSection(title: "CATEGORIES & CUISINES", suggestions: group.categories)
                }
            }
            .padding(.horizontal, 17)
            .padding(.vertical, GagShapes.spacingM)
        }
        .background(AppTheme.screenBackground)
    }

    private func suggestionSection(title: String, suggestions: [SearchSuggestion]) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingS) {
            Text(title)
                .font(GagTypography.eyebrow)
                .tracking(1.2)
                .foregroundStyle(GagColors.onSurfaceVariant)

            VStack(spacing: 0) {
                ForEach(Array(suggestions.enumerated()), id: \.element.id) { index, suggestion in
                    Button {
                        onSelectSuggestion(suggestion)
                    } label: {
                        suggestionRow(suggestion)
                    }
                    .buttonStyle(.plain)

                    if index < suggestions.count - 1 {
                        Divider().overlay(GagColors.outline)
                    }
                }
            }
            .background(GagColors.surface)
            .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
            .overlay(
                GagShapes.cornerRadius(GagShapes.radiusLarge)
                    .stroke(GagColors.outline, lineWidth: 1)
            )
        }
    }

    @ViewBuilder
    private func suggestionRow(_ suggestion: SearchSuggestion) -> some View {
        HStack(spacing: GagShapes.spacingM) {
            switch suggestion.kind {
            case .dish(let item, _):
                CraveDishPhotoView(
                    imageUrl: item.imageUrl,
                    dishName: item.name,
                    category: item.category,
                    isVeg: item.isVeg
                )
                .frame(width: 44, height: 44)
                .clipped()
                .clipShape(GagShapes.cornerRadius(GagShapes.radiusMedium))

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        VegIndicator(isVeg: item.isVeg, size: 12)
                        Text(item.name)
                            .font(GagTypography.titleSmall)
                            .foregroundStyle(GagColors.onSurface)
                            .lineLimit(1)
                    }
                    Text(suggestion.subtitle)
                        .font(GagTypography.bodySmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                        .lineLimit(1)
                }

            case .outlet(let outlet):
                ZStack {
                    RoundedRectangle(cornerRadius: GagShapes.radiusMedium)
                        .fill(outlet.isOpen ? GagColors.craveAqua : GagColors.surfaceVariant)
                        .frame(width: 44, height: 44)
                        .overlay(
                            RoundedRectangle(cornerRadius: GagShapes.radiusMedium)
                                .stroke(GagColors.inkFixed, lineWidth: 1.25)
                        )
                    Image(systemName: "storefront.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(GagColors.inkFixed)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(outlet.name)
                        .font(GagTypography.titleSmall)
                        .foregroundStyle(GagColors.onSurface)
                        .lineLimit(1)
                    Text(suggestion.subtitle)
                        .font(GagTypography.bodySmall)
                        .foregroundStyle(outlet.isOpen ? GagColors.success : GagColors.onSurfaceVariant)
                        .lineLimit(1)
                }

            case .category(let category, _):
                CraveCategoryPhotoView(category: category)
                    .frame(width: 44, height: 44)
                    .clipped()
                    .clipShape(GagShapes.cornerRadius(GagShapes.radiusMedium))

                VStack(alignment: .leading, spacing: 2) {
                    Text(category.name)
                        .font(GagTypography.titleSmall)
                        .foregroundStyle(GagColors.onSurface)
                        .lineLimit(1)
                    Text(suggestion.subtitle)
                        .font(GagTypography.bodySmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)
            Image(systemName: "arrow.up.left")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(GagColors.onSurfaceDim)
        }
        .padding(.horizontal, GagShapes.spacingM)
        .padding(.vertical, 10)
        .frame(minHeight: 58)
        .contentShape(Rectangle())
    }
}

// MARK: - Search Dish Comparison Card (Cross-Outlet Details + Quick Add)

struct SearchDishResultCard: View {
    let result: RankedDishResult
    var onAddToCart: (() -> Void)? = nil

    private var item: FoodItem { result.item }

    var body: some View {
        CravePanel(padding: GagShapes.spacingM) {
            HStack(alignment: .top, spacing: GagShapes.spacingM) {
                CraveDishPhotoView(
                    imageUrl: item.imageUrl,
                    dishName: item.name,
                    category: item.category,
                    isVeg: item.isVeg
                )
                .frame(width: 78, height: 78)
                .clipped()
                .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
                .overlay(
                    GagShapes.cornerRadius(GagShapes.radiusLarge)
                        .stroke(GagColors.outline, lineWidth: 1)
                )

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        VegIndicator(isVeg: item.isVeg)
                        Text(item.name)
                            .font(GagTypography.titleSmall)
                            .foregroundStyle(GagColors.onSurface)
                            .lineLimit(2)
                        Spacer(minLength: 0)
                        if item.isPopular {
                            CraveStateBadge(text: "Popular", tint: GagColors.brandOrange)
                        } else if let reason = result.matchReason {
                            CraveStateBadge(text: reason, tint: GagColors.craveAqua)
                        }
                    }

                    // Cross-outlet attribution & open state
                    HStack(spacing: 6) {
                        Image(systemName: "storefront")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(GagColors.brandOrange)
                        Text(item.outletName)
                            .font(GagTypography.labelSmall)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                            .lineLimit(1)
                        Text(result.isOutletOpen ? "• Open" : "• Closed")
                            .font(GagTypography.labelSmall)
                            .foregroundStyle(result.isOutletOpen ? GagColors.success : GagColors.error)
                    }

                    if !item.customizations.isEmpty {
                        Text("Customizable")
                            .font(GagTypography.labelSmall)
                            .foregroundStyle(GagColors.onSurfaceDim)
                    }

                    HStack(spacing: 8) {
                        Text(Formatters.price(item.price))
                            .font(GagTypography.mono)
                            .foregroundStyle(GagColors.onSurface)

                        if item.rating > 0 {
                            HStack(spacing: 2) {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 10))
                                    .foregroundStyle(GagColors.amber)
                                Text(String(format: "%.1f", item.rating))
                                    .font(GagTypography.labelSmall)
                                    .foregroundStyle(GagColors.onSurfaceVariant)
                            }
                        }

                        if item.prepTimeMinutes > 0 {
                            Text("\(item.prepTimeMinutes) min")
                                .font(GagTypography.labelSmall)
                                .foregroundStyle(GagColors.onSurfaceDim)
                        }

                        Spacer(minLength: 0)

                        if let onAddToCart, item.isAvailable {
                            Button(action: onAddToCart) {
                                HStack(spacing: 4) {
                                    Image(systemName: "plus")
                                        .font(.system(size: 12, weight: .bold))
                                    Text("Add")
                                        .font(GagTypography.labelMedium)
                                }
                                .foregroundStyle(Color(hex: 0xFFFDF9))
                                .padding(.horizontal, 12)
                                .frame(height: 32)
                                .background(GagColors.brandOrange)
                                .clipShape(Capsule())
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Add \(item.name) from \(item.outletName) to cart")
                        } else if !item.isAvailable {
                            Text("Sold out")
                                .font(GagTypography.labelSmall)
                                .foregroundStyle(GagColors.error)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Search Outlet Result Card

struct SearchOutletResultCard: View {
    let result: RankedOutletResult
    var showShadow: Bool = false

    private var outlet: Outlet { result.outlet }

    var body: some View {
        CraveBrutalCard(
            background: GagColors.surface,
            borderColor: outlet.isOpen ? GagColors.ink : GagColors.outline,
            shadowOffset: showShadow ? CGSize(width: 3, height: 4) : .zero,
            padding: GagShapes.spacingM
        ) {
            VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                HStack(alignment: .top, spacing: GagShapes.spacingM) {
                    ZStack {
                        RoundedRectangle(cornerRadius: GagShapes.radiusMedium)
                            .fill(outlet.isOpen ? GagColors.craveSun : GagColors.surfaceVariant)
                            .frame(width: 48, height: 48)
                            .overlay(
                                RoundedRectangle(cornerRadius: GagShapes.radiusMedium)
                                    .stroke(GagColors.inkFixed, lineWidth: 1.5)
                            )
                        Image(systemName: "storefront.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(GagColors.inkFixed)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(outlet.name)
                                .font(GagTypography.titleMedium)
                                .foregroundStyle(GagColors.onSurface)
                                .lineLimit(2)
                            Spacer(minLength: 4)
                            CraveStateBadge(
                                text: outlet.isOpen ? "OPEN" : "CLOSED",
                                tint: outlet.isOpen ? GagColors.success : GagColors.error
                            )
                        }

                        HStack(spacing: 8) {
                            Text(outlet.displayZone)
                                .font(GagTypography.bodySmall)
                                .foregroundStyle(GagColors.onSurfaceVariant)

                            if outlet.rating > 0 {
                                HStack(spacing: 2) {
                                    Image(systemName: "star.fill")
                                        .font(.system(size: 10))
                                        .foregroundStyle(GagColors.amber)
                                    Text(String(format: "%.1f", outlet.rating))
                                        .font(GagTypography.labelSmall)
                                        .foregroundStyle(GagColors.onSurfaceVariant)
                                }
                            }

                            if result.matchingDishCount > 0 {
                                Text("• \(result.matchingDishCount) matching dish\(result.matchingDishCount == 1 ? "" : "es")")
                                    .font(GagTypography.labelSmall)
                                    .foregroundStyle(GagColors.brandOrange)
                            }
                        }
                    }
                }

                if !result.sampleDishes.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(result.sampleDishes) { dish in
                                HStack(spacing: 4) {
                                    VegIndicator(isVeg: dish.isVeg, size: 10)
                                    Text("\(dish.name) • \(Formatters.price(dish.price))")
                                        .font(GagTypography.labelSmall)
                                        .foregroundStyle(GagColors.onSurface)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(GagColors.surfaceVariant)
                                .clipShape(Capsule())
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Empty-Result Recovery View

struct SearchEmptyRecoveryView: View {
    let query: String
    let recovery: EmptySearchRecovery?
    let hasActiveFilters: Bool
    let onTapDidYouMean: (String) -> Void
    let onClearFilters: () -> Void
    let onTapCategory: (FoodCategory) -> Void
    let onAddDish: (FoodItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingL) {
            CraveBrutalCard(background: GagColors.surface, padding: GagShapes.spacingL) {
                VStack(alignment: .leading, spacing: GagShapes.spacingM) {
                    HStack(spacing: GagShapes.spacingS) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(GagColors.brandOrange)
                        Text(query.isEmpty ? "No matching bites" : "Nothing exact for \"\(query)\"")
                            .font(GagTypography.titleLarge)
                            .foregroundStyle(GagColors.onSurface)
                    }

                    Text("Check spelling, try a broader term, or pick one of the suggestions below.")
                        .font(GagTypography.bodyMedium)
                        .foregroundStyle(GagColors.onSurfaceVariant)

                    if let recovery, !recovery.didYouMean.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("DID YOU MEAN?")
                                .font(GagTypography.eyebrow)
                                .tracking(1.1)
                                .foregroundStyle(GagColors.brandOrange)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: GagShapes.spacingS) {
                                    ForEach(recovery.didYouMean, id: \.self) { term in
                                        Button {
                                            onTapDidYouMean(term)
                                        } label: {
                                            Text(term)
                                                .font(GagTypography.labelLarge)
                                                .foregroundStyle(GagColors.inkFixed)
                                                .padding(.horizontal, 12)
                                                .frame(minHeight: 44)
                                                .background(GagColors.craveSun)
                                                .clipShape(Capsule())
                                                .overlay(Capsule().stroke(GagColors.inkFixed, lineWidth: 1.5))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }

                    if hasActiveFilters {
                        Button(action: onClearFilters) {
                            Text("Clear active filters")
                                .font(GagTypography.labelLarge)
                                .foregroundStyle(Color(hex: 0xFFFDF9))
                                .padding(.horizontal, 16)
                                .frame(minHeight: 44)
                                .background(GagColors.brandOrange)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if let recovery, !recovery.relatedCategories.isEmpty {
                VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                    Text("TRY THESE CATEGORIES")
                        .font(GagTypography.eyebrow)
                        .tracking(1.1)
                        .foregroundStyle(GagColors.onSurfaceVariant)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: GagShapes.spacingS) {
                            ForEach(recovery.relatedCategories) { category in
                                Button {
                                    onTapCategory(category)
                                } label: {
                                    HStack(spacing: 6) {
                                        CraveCategoryPhotoView(category: category)
                                            .frame(width: 24, height: 24)
                                            .clipShape(Circle())
                                        Text(category.name)
                                            .font(GagTypography.labelMedium)
                                            .foregroundStyle(GagColors.onSurface)
                                    }
                                    .padding(.leading, 8)
                                    .padding(.trailing, 12)
                                    .frame(minHeight: 44)
                                    .background(GagColors.surface)
                                    .clipShape(Capsule())
                                    .overlay(Capsule().stroke(GagColors.ink, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }

            if let recovery, !recovery.relatedDishes.isEmpty {
                VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                    Text("POPULAR ALTERNATIVES")
                        .font(GagTypography.eyebrow)
                        .tracking(1.1)
                        .foregroundStyle(GagColors.onSurfaceVariant)

                    LazyVStack(spacing: GagShapes.spacingM) {
                        ForEach(recovery.relatedDishes) { dish in
                            NavigationLink {
                                FoodDetailView(foodId: dish.id, outletId: dish.outletId)
                            } label: {
                                FoodItemCard(item: dish, onAddToCart: { onAddDish(dish) })
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Search Loading Skeleton

struct SearchSkeletonView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        VStack(spacing: GagShapes.spacingM) {
            ForEach(0..<5, id: \.self) { _ in
                HStack(spacing: GagShapes.spacingM) {
                    RoundedRectangle(cornerRadius: GagShapes.radiusLarge)
                        .fill(GagColors.surfaceVariant)
                        .frame(width: 76, height: 76)

                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(GagColors.surfaceVariant)
                            .frame(height: 16)
                            .frame(maxWidth: 180)
                        RoundedRectangle(cornerRadius: 6)
                            .fill(GagColors.surfaceVariant)
                            .frame(height: 12)
                            .frame(maxWidth: 130)
                        RoundedRectangle(cornerRadius: 6)
                            .fill(GagColors.surfaceVariant)
                            .frame(height: 14)
                            .frame(maxWidth: 90)
                    }
                    Spacer()
                }
                .padding(GagShapes.spacingM)
                .background(GagColors.surface)
                .clipShape(GagShapes.cornerRadius(GagShapes.radiusXLarge))
                .overlay(
                    GagShapes.cornerRadius(GagShapes.radiusXLarge)
                        .stroke(GagColors.outline, lineWidth: 1)
                )
            }
        }
        .opacity(reduceMotion ? 1.0 : (pulse ? 0.55 : 1.0))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}
