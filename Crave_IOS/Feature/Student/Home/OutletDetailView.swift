import SwiftUI

struct OutletDetailView: View {
    let outletId: String
    @Environment(AppState.self) private var appState
    @State private var viewModel: OutletDetailViewModel?
    @State private var quickAdd: QuickAddHelper?
    @State private var showHostelAddressSheet = false
    @State private var selectedCategory: String? = nil

    var body: some View {
        Group {
            if let viewModel {
                content(viewModel: viewModel)
            } else {
                GagLoadingView(message: "Loading outlet…")
            }
        }
        // NOTE: `.task` lives on the outer Group (not the else-branch) so that
        // assigning `viewModel` — which swaps the branch — doesn't cancel the
        // in-flight load with a CancellationError.
        .task { await setupViewModel() }
        .refreshable { await viewModel?.refresh() }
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
        .sheet(isPresented: $showHostelAddressSheet) {
            HostelAddressSheet(address: appState.orderingModeStore.hostelAddress) { address in
                appState.orderingModeStore.setHostelAddress(address)
            }
        }
    }

    private var detailBinding: Binding<FoodItem?> {
        Binding(
            get: { quickAdd?.detailItem },
            set: { quickAdd?.detailItem = $0 }
        )
    }

    private func setupViewModel() async {
        guard viewModel == nil else { return }
        if quickAdd == nil {
            quickAdd = QuickAddHelper(repository: appState.repository.cart)
        }
        let vm = OutletDetailViewModel(outletId: outletId, repository: appState.repository)
        self.viewModel = vm
        await vm.load()
    }
    
    @ViewBuilder
    private func content(viewModel: OutletDetailViewModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                switch viewModel.state {
                case .idle, .loading:
                    GagLoadingView(message: "Loading menu…")
                        .frame(height: 300)
                    
                case .loaded(let outlet, let menu):
                    outletHeader(outlet)
                    if !outlet.isOpen {
                        preorderClosedBanner(outlet)
                            .padding(.horizontal, GagShapes.pagePadding)
                    }
                    orderingModeSection
                    menuSection(menu, outletId: outlet.id)
                    ReviewsSectionView(
                        rating: outlet.rating,
                        totalReviews: outlet.totalReviews,
                        state: viewModel.reviewsState
                    )
                    .padding(.horizontal, GagShapes.pagePadding)
                    
                case .error(let message):
                    GagErrorView(message: message) {
                        Task { await viewModel.refresh() }
                    }
                    .frame(height: 300)
                }
            }
            .padding(.bottom, GagShapes.spacingXXL)
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        // Hide the floating tab bar on pushed detail (see FoodDetailView).
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            // Cart must stay reachable from pushed screens (the tab bar is
            // hidden here), otherwise users can only reach it via Home.
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    CartView()
                } label: {
                    Image(systemName: "cart")
                        .font(.system(size: 20))
                        .foregroundStyle(GagColors.onSurface)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("detailCartButton")
            }
        }
    }
    
    /// Delivery / pickup choice below the outlet header. Mirrors Android's
    /// `OutletDetailScreen` placement (section 2.5, before the category nav).
    private var orderingModeSection: some View {
        VStack(spacing: GagShapes.spacingS) {
            DeliveryModeSelector(mode: appState.orderingModeStore.mode) { mode in
                withAnimation(.easeInOut(duration: 0.2)) {
                    appState.orderingModeStore.setMode(mode)
                }
            }

            if appState.orderingModeStore.mode == .delivery {
                HostelAddressBanner(address: appState.orderingModeStore.hostelAddress) {
                    showHostelAddressSheet = true
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, GagShapes.spacingL)
    }

    private func outletHeader(_ outlet: Outlet) -> some View {
        VStack(spacing: 0) {
            StallAwningStripe(primaryColor: GagColors.stallAccent(named: outlet.stallAccent), height: 14)

            ZStack(alignment: .bottomLeading) {
                Group {
                    if let urlString = outlet.imageUrl, let url = URL(string: urlString) {
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .success(let image):
                                image.resizable().scaledToFill()
                            default:
                                headerPlaceholder
                            }
                        }
                    } else {
                        headerPlaceholder
                    }
                }
                .frame(height: 190)
                .clipped()

                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.75)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .frame(height: 190)

                VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                    HStack {
                        Text(outlet.name)
                            .font(GagTypography.titleLarge)
                            .foregroundStyle(.white)
                        Spacer()
                        CraveSticker(
                            text: outlet.isOpen ? "Open" : "Pre-order",
                            tint: outlet.isOpen ? GagColors.craveChartreuse : GagColors.craveSun,
                            rotationDegrees: 2
                        )
                    }

                    let tagline = outlet.stallTagline ?? outlet.description
                    if !tagline.isEmpty {
                        Text(tagline)
                            .font(GagTypography.bodyMedium)
                            .foregroundStyle(.white.opacity(0.9))
                            .lineLimit(2)
                    }

                    HStack(spacing: GagShapes.spacingM) {
                        Label(outlet.displayZone, systemImage: "location.fill")
                        if !outlet.location.floor.isEmpty {
                            Label("Floor \(outlet.location.floor)", systemImage: "building.2.fill")
                        }
                        if outlet.rating > 0 {
                            Label(String(format: "%.1f", outlet.rating), systemImage: "star.fill")
                                .foregroundStyle(GagColors.amber)
                        }
                    }
                    .font(GagTypography.labelMedium)
                    .foregroundStyle(.white.opacity(0.9))
                }
                .padding(GagShapes.spacingL)
            }
        }
        .clipShape(GagShapes.cornerRadius(GagShapes.radiusXXLarge))
        .overlay(
            GagShapes.cornerRadius(GagShapes.radiusXXLarge)
                .stroke(GagColors.ink, lineWidth: 2)
        )
        .padding(.horizontal, GagShapes.pagePadding)
    }

    private func preorderClosedBanner(_ outlet: Outlet) -> some View {
        CravePanel(
            background: GagColors.craveSun.opacity(0.28),
            borderColor: GagColors.ink,
            cornerRadius: GagShapes.radiusLarge,
            padding: GagShapes.spacingM
        ) {
            HStack(spacing: GagShapes.spacingS) {
                Image(systemName: "clock.badge.exclamationmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(GagColors.inkFixed)
                VStack(alignment: .leading, spacing: 2) {
                    Text("CLOSED RIGHT NOW · PRE-ORDER AHEAD")
                        .font(GagTypography.eyebrow)
                        .foregroundStyle(GagColors.onSurface)
                    Text("You can still schedule a pickup slot for tomorrow or upcoming hours (\(outlet.operatingHours.openTime)–\(outlet.operatingHours.closeTime)).")
                        .font(GagTypography.bodySmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                }
            }
        }
    }
    
    private var headerPlaceholder: some View {
        ZStack {
            AppTheme.brandGradient
            Image(systemName: "storefront")
                .font(.system(size: 60))
                .foregroundStyle(.white.opacity(0.3))
        }
    }
    
    private func menuSection(_ menu: [FoodItem], outletId: String) -> some View {
        let categories = Array(Set(menu.map(\.category).filter { !$0.isEmpty })).sorted()
        let filteredMenu = selectedCategory == nil ? menu : menu.filter { $0.category == selectedCategory }
        let popular = selectedCategory == nil ? filteredMenu.filter(\.isPopular) : []
        let showPopularSplit = selectedCategory == nil && !popular.isEmpty

        return VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            if !categories.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: GagShapes.spacingS) {
                        outletCategoryChip(title: "All", isSelected: selectedCategory == nil) {
                            selectedCategory = nil
                        }
                        ForEach(categories, id: \.self) { category in
                            outletCategoryChip(title: category, isSelected: selectedCategory == category) {
                                selectedCategory = category
                            }
                        }
                    }
                    .padding(.horizontal, GagShapes.pagePadding)
                }
            }

            if let addError = quickAdd?.errorMessage {
                Text(addError)
                    .font(GagTypography.labelMedium)
                    .foregroundStyle(GagColors.error)
                    .padding(.horizontal, GagShapes.pagePadding)
            }

            if filteredMenu.isEmpty {
                GagEmptyView(
                    icon: "fork.knife",
                    title: "No items available",
                    message: "This outlet doesn't have any matching items right now."
                )
                .padding(.horizontal, GagShapes.pagePadding)
            } else if showPopularSplit {
                CraveHeading(eyebrow: "MOST ORDERED", title: "Popular choices")
                    .padding(.horizontal, GagShapes.pagePadding)
                menuCardsList(popular, outletId: outletId)

                CraveHeading(eyebrow: "ALL DISHES", title: "Full menu")
                    .padding(.horizontal, GagShapes.pagePadding)
                    .padding(.top, GagShapes.spacingS)
                menuCardsList(filteredMenu, outletId: outletId)
            } else {
                CraveHeading(eyebrow: "MENU", title: selectedCategory ?? "Menu")
                    .padding(.horizontal, GagShapes.pagePadding)
                menuCardsList(filteredMenu, outletId: outletId)
            }
        }
    }

    private func outletCategoryChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(GagTypography.labelMedium)
                .foregroundStyle(isSelected ? Color(hex: 0xFFFDF9) : GagColors.onSurface)
                .padding(.horizontal, GagShapes.spacingM)
                .frame(height: 34)
                .background(isSelected ? GagColors.brandOrange : GagColors.surface)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(GagColors.ink, lineWidth: isSelected ? 1.5 : 1))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func menuCardsList(_ items: [FoodItem], outletId: String) -> some View {
        LazyVStack(spacing: GagShapes.spacingM) {
            ForEach(items) { item in
                NavigationLink {
                    FoodDetailView(foodId: item.id, outletId: outletId)
                } label: {
                    FoodItemCard(item: item, onAddToCart: { quickAdd?.quickAdd(item) })
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("foodCard")
                .padding(.horizontal, GagShapes.pagePadding)
            }
        }
    }
}
