import SwiftUI

// =============================================================================
// SearchResultsBodyView & Shared Filter/Landing Helpers
// Shared between `SearchView` and `ExploreView` so 3-tab (`ALL | DISHES | OUTLETS`)
// rendering, contextual filtering, pagination, and empty recovery stay 100% consistent.
// =============================================================================

enum ExploreFilterSheet: String, Identifiable {
    case foodType
    case price
    case category
    case sort

    var id: String { rawValue }

    var title: String {
        switch self {
        case .foodType: return "Food Type"
        case .price: return "Price"
        case .category: return "Category"
        case .sort: return "Sort By"
        }
    }
}

struct SearchFilterChipRow: View {
    let viewModel: UnifiedSearchViewModel
    let onOpenSheet: (ExploreFilterSheet) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: GagShapes.spacingS) {
                if viewModel.hasActiveFilters {
                    ExplorePillChip(
                        label: "Clear",
                        isSelected: false,
                        systemImage: "xmark",
                        identifier: "exploreClearFilters"
                    ) {
                        viewModel.clearAllFilters()
                    }
                }

                if viewModel.activeTab == .outlets {
                    ExplorePillChip(
                        label: "Open Now",
                        isSelected: viewModel.outletFilter.openOnly,
                        systemImage: "clock.fill"
                    ) {
                        viewModel.toggleOpenOnly()
                    }

                    ExplorePillChip(
                        label: viewModel.outletFilter.minRating != nil ? "4.0+ Rated" : "Rating",
                        isSelected: viewModel.outletFilter.minRating != nil,
                        systemImage: "star.fill"
                    ) {
                        viewModel.setOutletMinRating(viewModel.outletFilter.minRating == nil ? 4.0 : nil)
                    }

                    ExplorePillChip(
                        label: viewModel.outletFilter.sortBy == .relevance
                            ? "Sort"
                            : viewModel.outletFilter.sortBy.label,
                        isSelected: viewModel.outletFilter.sortBy != .relevance,
                        identifier: "exploreSortFilter"
                    ) {
                        onOpenSheet(.sort)
                    }
                } else {
                    ExplorePillChip(
                        label: viewModel.foodTypeLabel,
                        isSelected: viewModel.dishFilter.isVeg != nil,
                        identifier: "exploreFoodTypeFilter"
                    ) {
                        onOpenSheet(.foodType)
                    }

                    ExplorePillChip(
                        label: viewModel.priceLabel,
                        isSelected: viewModel.dishFilter.maxPrice != nil,
                        identifier: "explorePriceFilter"
                    ) {
                        onOpenSheet(.price)
                    }

                    ExplorePillChip(
                        label: "Bestseller",
                        isSelected: viewModel.dishFilter.bestsellerOnly,
                        systemImage: "flame.fill"
                    ) {
                        viewModel.toggleBestseller()
                    }

                    ExplorePillChip(
                        label: viewModel.dishFilter.category ?? "Category",
                        isSelected: viewModel.dishFilter.category != nil,
                        identifier: "exploreCategoryFilter"
                    ) {
                        onOpenSheet(.category)
                    }

                    ExplorePillChip(
                        label: viewModel.dishFilter.sortBy == .relevance
                            ? "Sort"
                            : viewModel.dishFilter.sortBy.label,
                        isSelected: viewModel.dishFilter.sortBy != .relevance,
                        identifier: "exploreSortFilter"
                    ) {
                        onOpenSheet(.sort)
                    }
                }
            }
            .padding(.horizontal, 17)
            .padding(.bottom, GagShapes.spacingS)
        }
    }
}

struct ExplorePillChip: View {
    let label: String
    let isSelected: Bool
    var systemImage: String? = nil
    var identifier: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 10, weight: .bold))
                }
                Text(label)
                    .font(GagTypography.labelMedium)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color(hex: 0xFFFDF9) : GagColors.onSurface)
            .padding(.horizontal, GagShapes.spacingM)
            .frame(height: 34)
            .background(isSelected ? GagColors.brandOrange : GagColors.surface)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(GagColors.ink, lineWidth: isSelected ? 1.5 : 1)
            )
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct SearchResultsBodyView: View {
    let results: UnifiedSearchResults
    let viewModel: UnifiedSearchViewModel
    let quickAdd: QuickAddHelper?

    var body: some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            SearchSegmentedTabBar(
                activeTab: viewModel.activeTab,
                dishCount: results.totalDishCount,
                outletCount: results.totalOutletCount
            ) { tab in
                viewModel.selectTab(tab)
            }
            .padding(.horizontal, 17)

            ParsedConstraintStrip(
                pills: viewModel.visibleAutoConstraintPills,
                intent: results.parsedQuery.intent
            ) { pill in
                viewModel.dismissAutoConstraint(pill)
            }

            if isTabEmpty {
                SearchEmptyRecoveryView(
                    query: viewModel.trimmedQuery,
                    recovery: results.recovery,
                    hasActiveFilters: viewModel.hasActiveFilters,
                    onTapDidYouMean: { term in
                        Task { await viewModel.applyDidYouMean(term) }
                    },
                    onClearFilters: {
                        viewModel.clearAllFilters()
                    },
                    onTapCategory: { cat in
                        viewModel.selectCategory(cat.name)
                    },
                    onAddDish: { item in
                        viewModel.trackAddToCart(foodItemId: item.id)
                        quickAdd?.quickAdd(item)
                    }
                )
                .padding(.horizontal, 17)
            } else {
                switch viewModel.activeTab {
                case .all:
                    allTabContent
                case .dishes:
                    dishesTabContent
                case .outlets:
                    outletsTabContent
                }
            }
        }
    }

    private var isTabEmpty: Bool {
        switch viewModel.activeTab {
        case .all:
            return results.dishes.isEmpty && results.outlets.isEmpty && results.matchingCategories.isEmpty
        case .dishes:
            return results.dishes.isEmpty
        case .outlets:
            return results.outlets.isEmpty
        }
    }

    @ViewBuilder
    private var allTabContent: some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingL) {
            if !results.matchingCategories.isEmpty {
                VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                    Text("MATCHING CATEGORIES")
                        .font(GagTypography.eyebrow)
                        .tracking(1.1)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                        .padding(.horizontal, 17)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: GagShapes.spacingS) {
                            ForEach(results.matchingCategories.prefix(8)) { cat in
                                Button {
                                    viewModel.selectCategory(cat.name)
                                } label: {
                                    HStack(spacing: 6) {
                                        CraveCategoryPhotoView(category: cat)
                                            .frame(width: 24, height: 24)
                                            .clipShape(Circle())
                                        Text(cat.name)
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
                        .padding(.horizontal, 17)
                    }
                }
            }

            if !results.outlets.isEmpty {
                VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                    CraveHeading(
                        eyebrow: "CAMPUS STALLS",
                        title: "Matching outlets",
                        actionTitle: results.totalOutletCount > 3 ? "All \(results.totalOutletCount)" : nil,
                        onAction: results.totalOutletCount > 3 ? { viewModel.selectTab(.outlets) } : nil
                    )
                    .padding(.horizontal, 17)

                    LazyVStack(spacing: GagShapes.spacingM) {
                        ForEach(results.outlets.prefix(3)) { rankedOutlet in
                            NavigationLink {
                                OutletDetailView(outletId: rankedOutlet.outlet.id)
                            } label: {
                                SearchOutletResultCard(result: rankedOutlet, showShadow: true)
                            }
                            .buttonStyle(.plain)
                            .simultaneousGesture(TapGesture().onEnded {
                                viewModel.trackResultClick(entityType: "outlet", entityId: rankedOutlet.outlet.id)
                            })
                        }
                    }
                    .padding(.horizontal, 17)
                }
            }

            if !results.dishes.isEmpty {
                VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                    CraveHeading(
                        eyebrow: "COMPARE ACROSS OUTLETS",
                        title: "Matching dishes",
                        actionTitle: results.totalDishCount > 8 ? "All \(results.totalDishCount)" : nil,
                        onAction: results.totalDishCount > 8 ? { viewModel.selectTab(.dishes) } : nil
                    )
                    .padding(.horizontal, 17)

                    LazyVStack(spacing: GagShapes.spacingM) {
                        ForEach(results.dishes.prefix(8)) { rankedDish in
                            dishNavigationCard(rankedDish)
                        }
                    }
                    .padding(.horizontal, 17)
                }
            }
        }
    }

    @ViewBuilder
    private var dishesTabContent: some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            Text("\(results.totalDishCount) dish\(results.totalDishCount == 1 ? "" : "es") found")
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(GagColors.onSurfaceVariant)
                .padding(.horizontal, 17)

            LazyVStack(spacing: GagShapes.spacingM) {
                ForEach(results.dishes) { rankedDish in
                    dishNavigationCard(rankedDish)
                }

                if results.hasMoreDishes {
                    Button {
                        Task { await viewModel.loadMoreDishes() }
                    } label: {
                        HStack(spacing: 8) {
                            if viewModel.isLoadingMoreDishes {
                                ProgressView().tint(GagColors.brandOrange)
                            }
                            Text(viewModel.isLoadingMoreDishes ? "Loading more dishes…" : "Show more dishes")
                                .font(GagTypography.labelLarge)
                                .foregroundStyle(GagColors.inkFixed)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 46)
                        .background(GagColors.craveSun)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(GagColors.inkFixed, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.isLoadingMoreDishes)
                }
            }
            .padding(.horizontal, 17)
        }
    }

    @ViewBuilder
    private var outletsTabContent: some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            Text("\(results.totalOutletCount) outlet\(results.totalOutletCount == 1 ? "" : "s") found")
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(GagColors.onSurfaceVariant)
                .padding(.horizontal, 17)

            LazyVStack(spacing: GagShapes.spacingM) {
                ForEach(results.outlets) { rankedOutlet in
                    NavigationLink {
                        OutletDetailView(outletId: rankedOutlet.outlet.id)
                    } label: {
                        SearchOutletResultCard(result: rankedOutlet, showShadow: true)
                    }
                    .buttonStyle(.plain)
                    .simultaneousGesture(TapGesture().onEnded {
                        viewModel.trackResultClick(entityType: "outlet", entityId: rankedOutlet.outlet.id)
                    })
                }

                if results.hasMoreOutlets {
                    Button {
                        Task { await viewModel.loadMoreOutlets() }
                    } label: {
                        HStack(spacing: 8) {
                            if viewModel.isLoadingMoreOutlets {
                                ProgressView().tint(GagColors.brandOrange)
                            }
                            Text(viewModel.isLoadingMoreOutlets ? "Loading more outlets…" : "Show more outlets")
                                .font(GagTypography.labelLarge)
                                .foregroundStyle(GagColors.inkFixed)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 46)
                        .background(GagColors.craveAqua)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(GagColors.inkFixed, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.isLoadingMoreOutlets)
                }
            }
            .padding(.horizontal, 17)
        }
    }

    private func dishNavigationCard(_ rankedDish: RankedDishResult) -> some View {
        NavigationLink {
            FoodDetailView(foodId: rankedDish.item.id, outletId: rankedDish.item.outletId)
        } label: {
            SearchDishResultCard(result: rankedDish) {
                viewModel.trackAddToCart(foodItemId: rankedDish.item.id)
                quickAdd?.quickAdd(rankedDish.item)
            }
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture().onEnded {
            viewModel.trackResultClick(entityType: "dish", entityId: rankedDish.item.id)
        })
    }
}

struct UnifiedFilterSheetView: View {
    let kind: ExploreFilterSheet
    let viewModel: UnifiedSearchViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 0) {
                    options
                }
                .padding(.horizontal, GagShapes.spacingL)
                .padding(.vertical, GagShapes.spacingS)
            }
            .background(AppTheme.screenBackground)
            .navigationTitle(kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private var options: some View {
        switch kind {
        case .foodType:
            row("All", isSelected: viewModel.dishFilter.isVeg == nil) {
                viewModel.setVegOnly(nil)
                dismiss()
            }
            row("Vegetarian", isSelected: viewModel.dishFilter.isVeg == true) {
                viewModel.setVegOnly(true)
                dismiss()
            }
            row("Non-Vegetarian", isSelected: viewModel.dishFilter.isVeg == false) {
                viewModel.setVegOnly(false)
                dismiss()
            }

        case .price:
            row("Any price", isSelected: viewModel.dishFilter.maxPrice == nil) {
                viewModel.setMaxPrice(nil)
                dismiss()
            }
            ForEach([50.0, 100.0, 150.0, 200.0], id: \.self) { price in
                row("Under ₹\(Int(price))", isSelected: viewModel.dishFilter.maxPrice == price) {
                    viewModel.setMaxPrice(price)
                    dismiss()
                }
            }

        case .category:
            row("All Categories", isSelected: viewModel.dishFilter.category == nil) {
                viewModel.selectCategory(nil)
                dismiss()
            }
            ForEach(viewModel.categories) { category in
                categoryRow(category, isSelected: viewModel.dishFilter.category == category.name) {
                    viewModel.selectCategory(category.name)
                    dismiss()
                }
            }

        case .sort:
            if viewModel.activeTab == .outlets {
                ForEach(OutletSortOption.allCases) { option in
                    row(option.label, isSelected: viewModel.outletFilter.sortBy == option) {
                        viewModel.setOutletSort(option)
                        dismiss()
                    }
                }
            } else {
                ForEach(DishSortOption.allCases) { option in
                    row(option.label, isSelected: viewModel.dishFilter.sortBy == option) {
                        viewModel.setDishSort(option)
                        dismiss()
                    }
                }
            }
        }
    }

    private func categoryRow(
        _ category: FoodCategory,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: GagShapes.spacingM) {
                CraveCategoryPhotoView(category: category)
                    .frame(width: 34, height: 34)
                    .clipped()
                    .clipShape(GagShapes.cornerRadius(GagShapes.radiusMedium))
                    .overlay(
                        GagShapes.cornerRadius(GagShapes.radiusMedium)
                            .stroke(GagColors.ink, lineWidth: 1)
                    )

                Text(category.name)
                    .font(GagTypography.bodyLarge)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .foregroundStyle(GagColors.onSurface)

                Spacer(minLength: 0)

                if isSelected {
                    checkmarkBadge
                }
            }
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func row(
        _ label: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: GagShapes.spacingM) {
                Text(label)
                    .font(GagTypography.bodyLarge)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .foregroundStyle(GagColors.onSurface)
                Spacer(minLength: 0)
                if isSelected {
                    checkmarkBadge
                }
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var checkmarkBadge: some View {
        ZStack {
            Circle()
                .fill(GagColors.brandOrange)
                .frame(width: 22, height: 22)
            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
        }
        .accessibilityHidden(true)
    }
}
