import SwiftUI

/// Dedicated pushed Food & Outlet Search screen (opened from Home search bar).
/// Delivers live debounced autocomplete, rich landing discovery, query understanding,
/// cross-outlet dish comparison, outlet search, and empty-result recovery.
struct SearchView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: UnifiedSearchViewModel?
    @State private var quickAdd: QuickAddHelper?
    @State private var query = ""
    @State private var activeSheet: ExploreFilterSheet?
    @State private var selectedOutletId: String?
    @State private var showAllCategories = false
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        Group {
            if let viewModel {
                content(viewModel: viewModel)
            } else {
                GagLoadingView(message: "Loading search…")
            }
        }
        .background(AppTheme.screenBackground.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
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
        .navigationDestination(isPresented: $showAllCategories) {
            AllCategoriesView(categories: viewModel?.categories ?? [])
        }
        .overlay(alignment: .bottom) {
            if let message = quickAdd?.toastMessage {
                GagToast(message: message)
                    .padding(.bottom, 90)
            }
        }
        .quickAddConflictAlert(quickAdd)
    }

    private func setup() async {
        if quickAdd == nil {
            quickAdd = QuickAddHelper(repository: appState.repository.cart)
        }
        if viewModel == nil {
            let vm = UnifiedSearchViewModel(repository: appState.repository)
            viewModel = vm
            await vm.loadLandingData()
            isSearchFocused = true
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
            topSearchBar(viewModel)
            SearchFilterChipRow(viewModel: viewModel) { sheet in
                activeSheet = sheet
            }

            Divider().overlay(GagColors.outline)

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

                        switch viewModel.phase {
                        case .landing:
                            landingContent(viewModel)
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
                        }
                    }
                    .padding(.top, GagShapes.spacingM)
                    .padding(.bottom, GagShapes.spacingXXL)
                }
                .scrollDismissesKeyboard(.immediately)
                .refreshable {
                    await viewModel.loadLandingData(forceRefresh: true)
                }
            }
        }
    }

    private func topSearchBar(_ viewModel: UnifiedSearchViewModel) -> some View {
        HStack(spacing: GagShapes.spacingS) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "arrow.left")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(GagColors.onSurface)
                    .frame(width: 44, height: 44)
                    .craveSurface(
                        level: .level1,
                        radius: 22,
                        fill: GagColors.surfaceElevated
                    )
            }
            .buttonStyle(CraveTactileButtonStyle())
            .accessibilityLabel("Back")

            CraveSearchBarHeader(
                query: $query,
                isFocused: $isSearchFocused,
                identifier: "searchScreenField",
                onSubmit: {
                    isSearchFocused = false
                    Task { await viewModel.submitSearch() }
                },
                onClear: {
                    query = ""
                    viewModel.resetToLanding()
                }
            )
        }
        .padding(.horizontal, 17)
        .padding(.top, 10)
        .padding(.bottom, GagShapes.spacingS)
    }

    @ViewBuilder
    private func landingContent(_ viewModel: UnifiedSearchViewModel) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingXL) {
            // 1. Recent searches
            if !viewModel.recentSearches.isEmpty {
                VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                    CraveHeading(
                        eyebrow: "PICK UP WHERE YOU LEFT OFF",
                        title: "Recent searches",
                        actionTitle: "Clear",
                        onAction: { viewModel.clearRecentSearches() }
                    )
                    .padding(.horizontal, 17)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: GagShapes.spacingS) {
                            ForEach(viewModel.recentSearches, id: \.self) { term in
                                HStack(spacing: 4) {
                                    Button {
                                        query = term
                                        isSearchFocused = false
                                        Task { await viewModel.selectRecentSearch(term) }
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "clock.arrow.circlepath")
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundStyle(GagColors.brandOrange)
                                            Text(term)
                                                .font(GagTypography.labelMedium)
                                                .foregroundStyle(GagColors.onSurface)
                                        }
                                        .padding(.leading, 12)
                                        .frame(minHeight: 40)
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        viewModel.removeRecentSearch(term)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(GagColors.onSurfaceDim)
                                            .frame(width: 28, height: 40)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Remove \(term) from recent searches")
                                }
                                .padding(.trailing, 4)
                                .craveSurface(
                                    level: .level1,
                                    radius: 999,
                                    fill: GagColors.surfaceElevated
                                )
                            }
                        }
                        .padding(.horizontal, 17)
                    }
                }
            }

            // 2. Real aggregated trending searches (only when backend returns real search trends)
            if !viewModel.trendingSearches.isEmpty {
                VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                    CraveHeading(eyebrow: "LIVE CAMPUS VOLUME", title: "Trending searches")
                        .padding(.horizontal, 17)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: GagShapes.spacingS) {
                            ForEach(viewModel.trendingSearches) { item in
                                Button {
                                    query = item.query
                                    isSearchFocused = false
                                    Task { await viewModel.submitSearch(item.query) }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "flame.fill")
                                            .font(.system(size: 12))
                                            .foregroundStyle(GagColors.brandOrange)
                                        Text(item.query)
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

            // 3. Personalized "Order again" (only when user has real order history)
            if !viewModel.orderAgainDishes.isEmpty {
                VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                    CraveHeading(eyebrow: "YOUR REGULARS", title: "Order again")
                        .padding(.horizontal, 17)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: GagShapes.spacingM) {
                            ForEach(viewModel.orderAgainDishes) { dish in
                                NavigationLink {
                                    FoodDetailView(foodId: dish.id, outletId: dish.outletId)
                                } label: {
                                    compactDishCard(dish)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 17)
                    }
                }
            }

            // 4. Campus Cuisines & Categories
            if !viewModel.categories.isEmpty {
                VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                    CraveHeading(
                        eyebrow: "CRAVINGS BY CUISINE",
                        title: "Browse categories",
                        actionTitle: viewModel.categories.count > 10 ? "All \(viewModel.categories.count)" : nil,
                        onAction: viewModel.categories.count > 10 ? { showAllCategories = true } : nil
                    )
                    .padding(.horizontal, 17)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: GagShapes.spacingS) {
                            ForEach(viewModel.categories.prefix(14)) { category in
                                Button {
                                    isSearchFocused = false
                                    viewModel.selectCategory(category.name)
                                } label: {
                                    HStack(spacing: 8) {
                                        CraveCategoryPhotoView(category: category)
                                            .frame(width: 28, height: 28)
                                            .clipShape(Circle())
                                        Text(category.name)
                                            .font(GagTypography.labelMedium)
                                            .foregroundStyle(GagColors.onSurface)
                                    }
                                    .padding(.leading, 8)
                                    .padding(.trailing, 14)
                                    .frame(minHeight: 44)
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

            // 5. Popular Campus Outlets
            if !viewModel.popularOutlets.isEmpty {
                VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                    CraveHeading(eyebrow: "STALLS AROUND QUAD", title: "Popular outlets")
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

            // 6. Popular Dishes
            if !viewModel.popularDishes.isEmpty {
                VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                    CraveHeading(eyebrow: "CAMPUS FAVOURITES", title: "Popular dishes")
                        .padding(.horizontal, 17)

                    LazyVStack(spacing: GagShapes.spacingM) {
                        ForEach(viewModel.popularDishes) { dish in
                            NavigationLink {
                                FoodDetailView(foodId: dish.id, outletId: dish.outletId)
                            } label: {
                                FoodItemCard(
                                    item: dish,
                                    cartQuantity: quickAdd?.quantity(for: dish.id) ?? 0,
                                    onAddToCart: { quickAdd?.quickAdd(dish) },
                                    onDecrementFromCart: { quickAdd?.decrement(dish) }
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 17)
                }
            } else if viewModel.isLoadingLanding {
                SearchSkeletonView()
                    .padding(.horizontal, 17)
            }
        }
    }

    private func compactDishCard(_ dish: FoodItem) -> some View {
        CravePanel(padding: GagShapes.spacingS) {
            VStack(alignment: .leading, spacing: 6) {
                CraveDishPhotoView(
                    imageUrl: dish.imageUrl,
                    dishName: dish.name,
                    category: dish.category,
                    isVeg: dish.isVeg
                )
                .frame(width: 144, height: 96)
                .clipped()
                .clipShape(GagShapes.cornerRadius(GagShapes.radiusMedium))

                HStack(spacing: 4) {
                    VegIndicator(isVeg: dish.isVeg, size: 11)
                    Text(dish.name)
                        .font(GagTypography.labelLarge)
                        .foregroundStyle(GagColors.onSurface)
                        .lineLimit(1)
                }

                Text(Formatters.price(dish.price))
                    .font(GagTypography.mono)
                    .foregroundStyle(GagColors.brandOrange)
            }
            .frame(width: 144)
        }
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

#Preview {
    NavigationStack { SearchView() }
        .environment(AppState())
}
