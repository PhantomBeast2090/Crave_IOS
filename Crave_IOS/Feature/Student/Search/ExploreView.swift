import SwiftUI

/// Explore tab — Android `ExploreScreen` parity.
///
/// One screen serves discovery and search: while idle it shows the category
/// hub and campus favourites; once a query (>= 2 chars) or category is active
/// it shows filtered results. Search, filters and the add-to-cart conflict
/// dialog share `SearchViewModel` / `QuickAddHelper` with every other list.
struct ExploreView: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel: SearchViewModel?
    @State private var quickAdd: QuickAddHelper?
    @State private var query = ""
    @State private var activeSheet: ExploreFilterSheet?

    var body: some View {
        Group {
            if let viewModel {
                content(viewModel: viewModel)
            } else {
                GagLoadingView(message: "Loading…")
            }
        }
        .background(AppTheme.screenBackground)
        // Android's Explore has no app bar: the eyebrow + display title are
        // part of the pinned header below.
        .toolbar(.hidden, for: .navigationBar)
        // `.task` lives on the outer Group so assigning `viewModel` cannot
        // cancel the in-flight discovery load.
        .task { await setup() }
        .onChange(of: query) { _, newValue in
            viewModel?.updateQuery(newValue)
        }
        .sheet(item: $activeSheet) { sheet in
            if let viewModel {
                ExploreFilterSheetView(kind: sheet, viewModel: viewModel)
            }
        }
        .navigationDestination(item: detailBinding) { item in
            FoodDetailView(foodId: item.id, outletId: item.outletId)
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
            let vm = SearchViewModel(repository: appState.repository)
            viewModel = vm
            await vm.loadDiscovery()
        }
    }

    private var detailBinding: Binding<FoodItem?> {
        Binding(
            get: { quickAdd?.detailItem },
            set: { quickAdd?.detailItem = $0 }
        )
    }

    @ViewBuilder
    private func content(viewModel: SearchViewModel) -> some View {
        VStack(spacing: 0) {
            header
            searchField(viewModel)
            filterChips(viewModel)

            Divider()
                .overlay(GagColors.outline)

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
            .refreshable { await viewModel.refreshDiscovery() }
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

    private func searchField(_ viewModel: SearchViewModel) -> some View {
        HStack(spacing: GagShapes.spacingS) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(GagColors.onSurfaceVariant)

            TextField("Biryani, dosa, cold coffee…", text: $query)
                .font(GagTypography.bodyMedium)
                .foregroundStyle(GagColors.onSurface)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit {
                    Task { await viewModel.performSearch() }
                }
                .accessibilityIdentifier("exploreSearchField")

            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(GagColors.onSurfaceDim)
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, GagShapes.spacingM)
        .frame(height: 48)
        .background(GagColors.surface)
        .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
        .overlay(
            GagShapes.cornerRadius(GagShapes.radiusLarge)
                .stroke(GagColors.ink, lineWidth: 1.5)
        )
        .padding(.horizontal, 17)
        .padding(.vertical, GagShapes.spacingM)
    }

    // MARK: - Filter chips

    private func filterChips(_ viewModel: SearchViewModel) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: GagShapes.spacingS) {
                if viewModel.hasActiveFilters {
                    ExploreFilterChip(
                        label: "Clear",
                        isSelected: false,
                        systemImage: "xmark",
                        identifier: "exploreClearFilters"
                    ) {
                        viewModel.clearFilters()
                    }
                }

                ExploreFilterChip(
                    label: viewModel.foodTypeLabel,
                    isSelected: viewModel.filter.isVeg != nil,
                    identifier: "exploreFoodTypeFilter"
                ) {
                    activeSheet = .foodType
                }

                ExploreFilterChip(
                    label: viewModel.priceLabel,
                    isSelected: viewModel.filter.maxPrice != nil,
                    identifier: "explorePriceFilter"
                ) {
                    activeSheet = .price
                }

                ExploreFilterChip(
                    label: viewModel.filter.category ?? "Category",
                    isSelected: viewModel.filter.category != nil,
                    identifier: "exploreCategoryFilter"
                ) {
                    activeSheet = .category
                }

                ExploreFilterChip(
                    label: viewModel.filter.sortBy == .relevance
                        ? "Sort"
                        : viewModel.filter.sortBy.label,
                    isSelected: viewModel.filter.sortBy != .relevance,
                    identifier: "exploreSortFilter"
                ) {
                    activeSheet = .sort
                }
            }
            .padding(.horizontal, 17)
            .padding(.bottom, GagShapes.spacingM)
        }
    }

    // MARK: - Results / discovery

    @ViewBuilder
    private func resultsContent(_ viewModel: SearchViewModel) -> some View {
        switch viewModel.state {
        case .idle:
            discoveryHub(viewModel)

        case .loading:
            GagLoadingView(message: "Searching…")
                .frame(height: 260)
                .padding(.horizontal, 17)

        case .results(let items):
            if items.isEmpty {
                GagEmptyView(
                    icon: "magnifyingglass",
                    title: "No bites found",
                    message: "Try another dish, category, or feeling."
                )
                .padding(.horizontal, 17)
                .padding(.top, GagShapes.spacingXL)
            } else {
                Text(resultsHeader(items, viewModel: viewModel))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(GagColors.onSurfaceVariant)
                    .padding(.horizontal, 17)

                LazyVStack(spacing: GagShapes.spacingM) {
                    ForEach(items) { item in
                        foodLink(item)
                    }
                }
                .padding(.horizontal, 17)
            }

        case .error(let message):
            GagErrorView(message: message) {
                Task { await viewModel.performSearch(force: true) }
            }
            .padding(.horizontal, 17)
            .padding(.top, GagShapes.spacingXL)
        }
    }

    private func resultsHeader(_ items: [FoodItem], viewModel: SearchViewModel) -> String {
        let query = viewModel.trimmedQuery
        if !query.isEmpty, let category = viewModel.filter.category {
            return "Results for \"\(query)\" in \(category)"
        }
        if !query.isEmpty {
            return "Results for \"\(query)\""
        }
        if let category = viewModel.filter.category {
            return "Browsing \(category)"
        }
        return "\(items.count) item\(items.count == 1 ? "" : "s") found"
    }

    private func discoveryHub(_ viewModel: SearchViewModel) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingL) {
            NavigationLink {
                SpatialMarketMapView(outlets: [])
            } label: {
                CraveBrutalCard(background: GagColors.craveAqua.opacity(0.28), padding: GagShapes.spacingM) {
                    HStack(spacing: GagShapes.spacingM) {
                        Image(systemName: "map.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(GagColors.inkFixed)
                            .frame(width: 42, height: 42)
                            .background(GagColors.craveAqua)
                            .clipShape(GagShapes.cornerRadius(GagShapes.radiusMedium))
                            .overlay(GagShapes.cornerRadius(GagShapes.radiusMedium).stroke(GagColors.inkFixed, lineWidth: 1.5))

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

            heading(eyebrow: "Start here", title: "What's the vibe?")
                .padding(.horizontal, 17)

            categoriesSection(viewModel)
                .padding(.horizontal, 17)

            heading(eyebrow: "Campus favourites", title: "Popular right now")
                .padding(.horizontal, 17)
                .padding(.top, GagShapes.spacingS)

            favoritesSection(viewModel)
                .padding(.horizontal, 17)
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
    private func categoriesSection(_ viewModel: SearchViewModel) -> some View {
        switch viewModel.categories {
        case .idle, .loading:
            ProgressView()
                .tint(GagColors.brandOrange)
                .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)

        case .loaded(let categories):
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 104), spacing: GagShapes.spacingS, alignment: .leading)],
                alignment: .leading,
                spacing: GagShapes.spacingS
            ) {
                ForEach(categories) { category in
                    ExploreCategoryChip(
                        category: category,
                        isSelected: viewModel.filter.category == category.name
                    ) {
                        viewModel.selectCategory(category.name)
                    }
                }
            }

        case .empty:
            EmptyView()
        }
    }

    @ViewBuilder
    private func favoritesSection(_ viewModel: SearchViewModel) -> some View {
        switch viewModel.campusFavorites {
        case .idle, .loading:
            GagLoadingView(message: "Loading campus favourites…")
                .frame(height: 180)

        case .loaded(let items):
            LazyVStack(spacing: GagShapes.spacingM) {
                ForEach(items) { item in
                    foodLink(item)
                }
            }

        case .empty:
            Text("No popular picks yet. Try searching for a dish or category.")
                .font(GagTypography.bodyMedium)
                .foregroundStyle(GagColors.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func foodLink(_ item: FoodItem) -> some View {
        NavigationLink {
            FoodDetailView(foodId: item.id, outletId: item.outletId)
        } label: {
            FoodItemCard(item: item, onAddToCart: { quickAdd?.quickAdd(item) })
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Chips

/// Filter pill. Visual capsule stays 34 pt but the tappable frame is 44 pt,
/// matching the app's minimum touch target.
private struct ExploreFilterChip: View {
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
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct ExploreCategoryChip: View {
    let category: FoodCategory
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if !category.emoji.isEmpty {
                    Text(category.emoji)
                        .font(.system(size: 14))
                }
                Text(category.name)
                    .font(GagTypography.labelMedium)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSelected ? Color(hex: 0xFFFDF9) : GagColors.onSurface)
            .padding(.horizontal, GagShapes.spacingM)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(isSelected ? GagColors.brandOrange : GagColors.surface)
            .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
            .overlay(
                GagShapes.cornerRadius(GagShapes.radiusLarge)
                    .stroke(GagColors.ink, lineWidth: isSelected ? 1.75 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(category.name) category")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Filter sheets

private enum ExploreFilterSheet: String, Identifiable {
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

private struct ExploreFilterSheetView: View {
    let kind: ExploreFilterSheet
    let viewModel: SearchViewModel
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
            row("All", isSelected: viewModel.filter.isVeg == nil) {
                viewModel.setVegOnly(nil)
                dismiss()
            }
            row("Vegetarian", isSelected: viewModel.filter.isVeg == true) {
                viewModel.setVegOnly(true)
                dismiss()
            }
            row("Non-Vegetarian", isSelected: viewModel.filter.isVeg == false) {
                viewModel.setVegOnly(false)
                dismiss()
            }

        case .price:
            row("Any price", isSelected: viewModel.filter.maxPrice == nil) {
                viewModel.setMaxPrice(nil)
                dismiss()
            }
            ForEach([50.0, 100.0, 150.0, 200.0], id: \.self) { price in
                row("Under ₹\(Int(price))", isSelected: viewModel.filter.maxPrice == price) {
                    viewModel.setMaxPrice(price)
                    dismiss()
                }
            }

        case .category:
            row("All Categories", isSelected: viewModel.filter.category == nil) {
                viewModel.selectCategory(nil)
                dismiss()
            }
            if case .loaded(let categories) = viewModel.categories {
                ForEach(categories) { category in
                    let label = category.emoji.isEmpty
                        ? category.name
                        : "\(category.emoji) \(category.name)"
                    row(label, isSelected: viewModel.filter.category == category.name) {
                        viewModel.selectCategory(category.name)
                        dismiss()
                    }
                }
            }

        case .sort:
            ForEach(SortOption.allCases) { option in
                row(option.label, isSelected: viewModel.filter.sortBy == option) {
                    viewModel.setSort(option)
                    dismiss()
                }
            }
        }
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
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    NavigationStack { ExploreView() }
        .environment(AppState())
}
