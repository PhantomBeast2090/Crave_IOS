import SwiftUI

/// Explore tab — Campus Street Market Discovery & Unified Search Engine.
///
/// Combines the editorial `"EXPLORE MARKET / Find your bite."` hub (Quad Map hero,
/// `"What's the vibe?"` curated photo cards, Recent Searches, Popular Outlets & Dishes)
/// with live debounced autocomplete, query understanding, 3-mode `ALL | DISHES | OUTLETS`
/// tabs, cross-outlet comparison cards, pagination, and empty-result recovery.
struct ExploreView: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel: UnifiedSearchViewModel?
    @State private var quickAdd: QuickAddHelper?
    @State private var query = ""
    @State private var activeSheet: ExploreFilterSheet?
    @State private var selectedOutletId: String?
    @State private var showCartSheet = false
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        Group {
            if let viewModel {
                content(viewModel: viewModel)
            } else {
                GagLoadingView(message: "Loading…")
            }
        }
        .background(AppTheme.screenBackground)
        .toolbar(.hidden, for: .navigationBar)
        .task { await setup() }
        .onChange(of: query) { _, newValue in
            viewModel?.updateQuery(newValue)
        }
        .onChange(of: isSearchFocused) { _, focused in
            viewModel?.isEditingSearch = focused
        }
        .sheet(item: $activeSheet) { sheet in
            if let viewModel {
                UnifiedFilterSheetView(kind: sheet, viewModel: viewModel)
            }
        }
        .navigationDestination(item: detailBinding) { item in
            FoodDetailView(foodId: item.id, outletId: item.outletId)
        }
        .navigationDestination(item: $selectedOutletId) { outletId in
            OutletDetailView(outletId: outletId)
        }
        .overlay(alignment: .bottom) {
            if let message = quickAdd?.toastMessage {
                GagToast(message: message)
                    .padding(.bottom, 90)
            }
        }
        .quickAddConflictAlert(quickAdd)
        .sheet(isPresented: $showCartSheet) {
            NavigationStack { CartView() }
        }
        .cravePostAddUpsellSheet { showCartSheet = true }
    }

    private func setup() async {
        if quickAdd == nil {
            quickAdd = QuickAddHelper(
                repository: appState.repository.cart,
                intelligence: appState.repository.cartIntelligence,
                onItemAdded: { item, cart in
                    Task {
                        await appState.postAddUpsell.triggerIfEligible(
                            addedItem: item,
                            cart: cart,
                            intelligence: appState.repository.cartIntelligence
                        )
                    }
                }
            )
        }
        if viewModel == nil {
            let vm = UnifiedSearchViewModel(repository: appState.repository)
            viewModel = vm
            await vm.loadLandingData()
        }
    }

    private var detailBinding: Binding<FoodItem?> {
        Binding(
            get: { quickAdd?.detailItem },
            set: { quickAdd?.detailItem = $0 }
        )
    }

    @ViewBuilder
    private func content(viewModel: UnifiedSearchViewModel) -> some View {
        VStack(spacing: 0) {
            header

            CraveSearchBarHeader(
                query: $query,
                isFocused: $isSearchFocused,
                identifier: "exploreSearchField",
                onSubmit: {
                    isSearchFocused = false
                    Task { await viewModel.submitSearch() }
                },
                onClear: {
                    query = ""
                    viewModel.resetToLanding()
                }
            )
            .padding(.horizontal, 17)
            .padding(.vertical, GagShapes.spacingM)

            SearchFilterChipRow(viewModel: viewModel) { sheet in
                activeSheet = sheet
            }

            Divider()
                .overlay(GagColors.outline)

            if viewModel.shouldShowAutocomplete {
                AutocompleteSuggestionsView(
                    query: viewModel.trimmedQuery,
                    group: viewModel.suggestions,
                    onSelectSuggestion: { suggestion in
                        handleSuggestionTap(suggestion, viewModel: viewModel)
                    },
                    onSubmitFullSearch: {
                        isSearchFocused = false
                        Task { await viewModel.submitSearch() }
                    }
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: GagShapes.spacingL) {
                        if let addError = quickAdd?.errorMessage {
                            Text(addError)
                                .font(GagTypography.labelMedium)
                                .foregroundStyle(GagColors.error)
                                .padding(.horizontal, 17)
                        }
                        resultsContent(viewModel)
                    }
                    .padding(.top, GagShapes.spacingL)
                    .padding(.bottom, GagShapes.spacingXXL)
                }
                .scrollDismissesKeyboard(.immediately)
                .refreshable {
                    await viewModel.loadLandingData(forceRefresh: true)
                }
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .bottom, spacing: GagShapes.spacingM) {
            VStack(alignment: .leading, spacing: 4) {
                Text("EXPLORE MARKET")
                    .font(GagTypography.eyebrow)
                    .tracking(1.6)
                    .foregroundStyle(GagColors.onSurfaceVariant)

                HStack(spacing: 0) {
                    Text("Find your ")
                    Text("bite.")
                        .foregroundStyle(GagColors.brandOrange)
                }
                .font(GagTypography.displayLarge)
                .foregroundStyle(GagColors.onSurface)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Find your bite.")
            }

            Spacer()

            MarketThemeToggleButton()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 17)
        .padding(.top, 12)
    }

    // MARK: - Results / Discovery

    @ViewBuilder
    private func resultsContent(_ viewModel: UnifiedSearchViewModel) -> some View {
        switch viewModel.phase {
        case .landing:
            discoveryHub(viewModel)

        case .loading:
            SearchSkeletonView()
                .padding(.horizontal, 17)

        case .results(let results):
            SearchResultsBodyView(
                results: results,
                viewModel: viewModel,
                quickAdd: quickAdd
            )

        case .error(let message):
            GagErrorView(message: message) {
                Task { await viewModel.performSearch(force: true) }
            }
            .padding(.horizontal, 17)
            .padding(.top, GagShapes.spacingXL)
        }
    }

    // MARK: - Discovery Hub

    private func discoveryHub(_ viewModel: UnifiedSearchViewModel) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingL) {
            NavigationLink {
                SpatialMarketMapView(outlets: viewModel.popularOutlets)
            } label: {
                CraveBrutalCard(background: GagColors.craveAqua.opacity(0.28), padding: GagShapes.spacingM) {
                    HStack(spacing: GagShapes.spacingM) {
                        Image(systemName: "map.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(GagColors.inkFixed)
                            .frame(width: 44, height: 44)
                            .background(GagColors.craveAqua)
                            .clipShape(GagShapes.cornerRadius(GagShapes.radiusControl))
                            .craveElevation(.level1, tint: GagColors.craveAqua)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("QUAD MARKET MAP")
                                .font(GagTypography.eyebrow)
                                .foregroundStyle(GagColors.brandOrange)
                            Text("Browse all campus stalls spatially")
                                .font(GagTypography.titleSmall)
                                .foregroundStyle(GagColors.onSurface)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(GagColors.onSurface)
                    }
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 17)

            if !viewModel.recentSearches.isEmpty {
                recentSection(viewModel)
            }

            if !viewModel.trendingSearches.isEmpty {
                trendingSection(viewModel)
            }

            categoriesSection(viewModel)

            if !viewModel.orderAgainDishes.isEmpty {
                orderAgainSection(viewModel)
            }

            if !viewModel.popularOutlets.isEmpty {
                outletsStrip(viewModel)
            }

            heading(eyebrow: "Campus favourites", title: "Popular right now")
                .padding(.horizontal, 17)
                .padding(.top, GagShapes.spacingS)

            favoritesSection(viewModel)
                .padding(.horizontal, 17)
        }
    }

    private func recentSection(_ viewModel: UnifiedSearchViewModel) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingS) {
            CraveHeading(
                eyebrow: "RECENT",
                title: "Jump back in",
                actionTitle: "Clear",
                onAction: { viewModel.clearRecentSearches() }
            )
            .padding(.horizontal, 17)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: GagShapes.spacingS) {
                    ForEach(viewModel.recentSearches, id: \.self) { term in
                        Button {
                            query = term
                            isSearchFocused = false
                            Task { await viewModel.selectRecentSearch(term) }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "clock.arrow.circlepath")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(GagColors.brandOrange)
                                Text(term)
                                    .font(GagTypography.labelMedium)
                                    .foregroundStyle(GagColors.onSurface)
                            }
                            .padding(.horizontal, 12)
                            .frame(minHeight: 40)
                            .craveSurface(
                                level: .level1,
                                radius: 999,
                                fill: GagColors.surfaceElevated
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 17)
            }
        }
    }

    private func trendingSection(_ viewModel: UnifiedSearchViewModel) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingS) {
            heading(eyebrow: "Live campus volume", title: "Trending searches")
                .padding(.horizontal, 17)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: GagShapes.spacingS) {
                    ForEach(viewModel.trendingSearches) { trend in
                        Button {
                            query = trend.query
                            isSearchFocused = false
                            Task { await viewModel.submitSearch(trend.query) }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(GagColors.brandOrange)
                                Text(trend.query)
                                    .font(GagTypography.labelMedium)
                                    .foregroundStyle(GagColors.inkFixed)
                            }
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .background(GagColors.craveSun)
                            .clipShape(Capsule())
                            .craveElevation(.level1, tint: GagColors.craveSun)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 17)
            }
        }
    }

    private func orderAgainSection(_ viewModel: UnifiedSearchViewModel) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingS) {
            heading(eyebrow: "Your favourites", title: "Order again")
                .padding(.horizontal, 17)

            LazyVStack(spacing: GagShapes.spacingM) {
                ForEach(viewModel.orderAgainDishes.prefix(4)) { dish in
                    foodLink(dish)
                }
            }
            .padding(.horizontal, 17)
        }
    }

    private func outletsStrip(_ viewModel: UnifiedSearchViewModel) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingS) {
            heading(eyebrow: "Campus stalls", title: "Browse by outlet")
                .padding(.horizontal, 17)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: GagShapes.spacingM) {
                    ForEach(viewModel.popularOutlets.prefix(6)) { outlet in
                        NavigationLink {
                            OutletDetailView(outletId: outlet.id)
                        } label: {
                            SearchOutletResultCard(
                                result: RankedOutletResult(
                                    outlet: outlet,
                                    score: 0,
                                    matchingDishCount: 0,
                                    sampleDishes: [],
                                    matchReason: nil
                                ),
                                showShadow: true
                            )
                            .frame(width: 268)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 17)
                .padding(.vertical, 2)
            }
        }
    }

    private func heading(eyebrow: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(eyebrow.uppercased())
                .font(GagTypography.labelSmall)
                .tracking(1.4)
                .foregroundStyle(GagColors.onSurfaceVariant)
            Text(title)
                .font(GagTypography.titleLarge)
                .foregroundStyle(GagColors.onSurface)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func categoriesSection(_ viewModel: UnifiedSearchViewModel) -> some View {
        if viewModel.categories.isEmpty && viewModel.isLoadingLanding {
            VStack(alignment: .leading, spacing: GagShapes.spacingM) {
                heading(eyebrow: "Start here", title: "What's the vibe?")
                    .padding(.horizontal, 17)
                ProgressView()
                    .tint(GagColors.brandOrange)
                    .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
                    .padding(.horizontal, 17)
            }
        } else {
            let curated = DishPhotoCatalog.curatedExploreCategories(from: viewModel.categories, spotlightLimit: 8)
            if !curated.allClean.isEmpty {
                VStack(alignment: .leading, spacing: GagShapes.spacingM) {
                    CraveHeading(
                        eyebrow: "START HERE",
                        title: "What's the vibe?",
                        actionTitle: curated.allClean.count > curated.spotlight.count ? "All \(curated.allClean.count)" : nil,
                        onAction: curated.allClean.count > curated.spotlight.count ? { activeSheet = .category } : nil
                    )
                    .padding(.horizontal, 17)

                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: GagShapes.spacingM),
                            GridItem(.flexible(), spacing: GagShapes.spacingM),
                        ],
                        spacing: GagShapes.spacingM
                    ) {
                        ForEach(Array(curated.spotlight.enumerated()), id: \.element.id) { index, category in
                            ExploreVibePhotoCard(
                                category: category,
                                index: index,
                                isSelected: viewModel.dishFilter.category == category.name
                            ) {
                                viewModel.selectCategory(category.name)
                            }
                        }
                    }
                    .padding(.horizontal, 17)

                    if !curated.more.isEmpty {
                        VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                            Text("MORE CRAVINGS")
                                .font(GagTypography.eyebrow)
                                .tracking(1.2)
                                .foregroundStyle(GagColors.onSurfaceVariant)
                                .padding(.horizontal, 17)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: GagShapes.spacingS) {
                                    ForEach(curated.more.prefix(14)) { category in
                                        ExploreCategoryChip(
                                            category: category,
                                            isSelected: viewModel.dishFilter.category == category.name
                                        ) {
                                            viewModel.selectCategory(category.name)
                                        }
                                    }

                                    if curated.more.count > 14 {
                                        Button {
                                            activeSheet = .category
                                        } label: {
                                            Text("Browse all \(curated.allClean.count) →")
                                                .font(GagTypography.labelMedium)
                                                .foregroundStyle(GagColors.inkFixed)
                                                .padding(.horizontal, 14)
                                                .frame(height: 44)
                                                .background(GagColors.craveSun)
                                                .clipShape(Capsule())
                                                .craveElevation(.level1, tint: GagColors.craveSun)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 17)
                                .padding(.vertical, 2)
                            }
                        }
                        .padding(.top, 2)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func favoritesSection(_ viewModel: UnifiedSearchViewModel) -> some View {
        if viewModel.isLoadingLanding && viewModel.popularDishes.isEmpty {
            GagLoadingView(message: "Loading campus favourites…")
                .frame(height: 180)
        } else if !viewModel.popularDishes.isEmpty {
            LazyVStack(spacing: GagShapes.spacingM) {
                ForEach(viewModel.popularDishes) { item in
                    foodLink(item)
                }
            }
        } else {
            Text("No popular picks yet. Try searching for a dish, outlet, or category.")
                .font(GagTypography.bodyMedium)
                .foregroundStyle(GagColors.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func foodLink(_ item: FoodItem) -> some View {
        NavigationLink {
            FoodDetailView(foodId: item.id, outletId: item.outletId)
        } label: {
            FoodItemCard(
                item: item,
                cartQuantity: quickAdd?.quantity(for: item.id) ?? 0,
                onAddToCart: { quickAdd?.quickAdd(item) },
                onDecrementFromCart: { quickAdd?.decrement(item) }
            )
        }
        .buttonStyle(.plain)
    }

    private func handleSuggestionTap(_ suggestion: SearchSuggestion, viewModel: UnifiedSearchViewModel) {
        viewModel.trackSuggestionSelected(suggestion)
        isSearchFocused = false
        switch suggestion.kind {
        case .dish(let item, _):
            quickAdd?.detailItem = item
        case .outlet(let outlet):
            selectedOutletId = outlet.id
        case .category(let category, _):
            query = ""
            viewModel.selectCategory(category.name)
        }
    }
}

// MARK: - Explore Photo Cards & Chips

private struct ExploreVibePhotoCard: View {
    let category: FoodCategory
    let index: Int
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        let tag = DishPhotoCatalog.vibeTag(forCategory: category.name)
        let pillTint = isSelected
            ? GagColors.craveChartreuse
            : GagColors.craveTones[index % GagColors.craveTones.count]

        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                Color.clear
                    .frame(height: 120)
                    .frame(maxWidth: .infinity)
                    .overlay {
                        CraveCategoryPhotoView(category: category)
                    }
                    .clipped()

                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.28), Color.black.opacity(0.84)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(alignment: .leading) {
                    HStack {
                        Text(tag)
                            .font(GagTypography.eyebrow)
                            .tracking(1.0)
                            .foregroundStyle(GagColors.inkFixed)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(pillTint)
                            .clipShape(Capsule())
                        Spacer()
                    }

                    Spacer()

                    HStack(alignment: .bottom, spacing: 6) {
                        Text(category.name)
                            .font(GagTypography.titleSmall)
                            .foregroundStyle(Color(hex: 0xFFFDF9))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        Spacer(minLength: 4)

                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(GagColors.inkFixed)
                            .frame(width: 24, height: 24)
                            .background(isSelected ? GagColors.craveChartreuse : GagColors.paper)
                            .clipShape(Circle())
                    }
                }
                .padding(10)
            }
            .frame(height: 120)
            .clipShape(GagShapes.cornerRadius(GagShapes.radiusCard))
            .overlay(
                GagShapes.cornerRadius(GagShapes.radiusCard)
                    .strokeBorder(
                        isSelected ? GagColors.brandOrange : Color.white.opacity(0.18),
                        lineWidth: isSelected ? 2.5 : 0.75
                    )
            )
            .craveElevation(isSelected ? .level2 : .level1)
            .contentShape(Rectangle())
        }
        .buttonStyle(CravePressTiltCardStyle())
        .accessibilityLabel("\(category.name) category")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct ExploreCategoryChip: View {
    let category: FoodCategory
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                CraveCategoryPhotoView(category: category)
                    .frame(width: 28, height: 28)
                    .clipped()
                    .clipShape(Circle())

                Text(category.name)
                    .font(GagTypography.labelMedium)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color(hex: 0xFFFDF9) : GagColors.onSurface)
            .padding(.leading, 8)
            .padding(.trailing, 13)
            .frame(minHeight: 44)
            .craveSurface(
                level: isSelected ? .level2 : .level1,
                radius: 999,
                fill: isSelected ? GagColors.brandOrange : GagColors.surfaceElevated
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(CraveTactileButtonStyle())
        .accessibilityLabel("\(category.name) category")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    NavigationStack { ExploreView() }
        .environment(AppState())
}
