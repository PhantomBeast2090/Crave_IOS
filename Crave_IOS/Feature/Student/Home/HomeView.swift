import SwiftUI

struct HomeView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var viewModel: HomeViewModel?
    @State private var liveCart: Cart?
    @State private var cartCount = 0
    @State private var unreadCount = 0

    @State private var showSearch = false
    @State private var showCheckout = false
    @State private var showQuadMap = false
    @State private var showHostelAddressSheet = false
    @State private var showAllCategories = false
    @State private var quickAdd: QuickAddHelper?

    // Premium UI & Discovery state
    @State private var vegOnly = false
    @State private var discoveryFilter: HomeDiscoveryFilter = .all
    @State private var showStickySearch = false
    @State private var hasAppeared = false

    private static let dateEyebrowFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEE, dd MMM"
        f.timeZone = TimeZone(identifier: "Asia/Kolkata")
        return f
    }()

    var body: some View {
        Group {
            if let viewModel {
                content(viewModel: viewModel)
            } else {
                ScrollView {
                    CraveHomeSkeletonView()
                        .padding(GagShapes.pagePadding)
                }
                .background(AppTheme.screenBackground.ignoresSafeArea())
            }
        }
        // NOTE: `.task` lives on the outer Group (not the else-branch) so that
        // assigning `viewModel` — which swaps the branch — doesn't cancel the
        // in-flight load with a CancellationError.
        .task { await setupViewModel() }
        .task {
            for await cart in appState.repository.cart.observeCart() {
                liveCart = cart
                cartCount = cart?.totalItems ?? 0
            }
        }
        .task {
            guard UserDefaults.standard.object(forKey: "notificationsEnabled") as? Bool ?? true else {
                unreadCount = 0
                return
            }
            for await items in appState.repository.notifications.observeNotifications() {
                unreadCount = items.filter { !$0.isRead }.count
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .refreshable {
            await viewModel?.refresh()
            await refreshBadges()
        }
        .navigationDestination(isPresented: $showSearch) {
            SearchView()
        }
        .navigationDestination(item: quickAddDetailBinding) { item in
            FoodDetailView(foodId: item.id, outletId: item.outletId)
        }
        .navigationDestination(isPresented: $showQuadMap) {
            if case .loaded(let outlets, _) = viewModel?.state {
                SpatialMarketMapView(outlets: outlets)
            } else {
                SpatialMarketMapView(outlets: [])
            }
        }
        .navigationDestination(isPresented: $showAllCategories) {
            if case .loaded(_, let categories) = viewModel?.state {
                AllCategoriesView(categories: categories)
            } else {
                AllCategoriesView(categories: [])
            }
        }
        .sheet(isPresented: $showCheckout) {
            if let liveCart {
                CheckoutView(cart: liveCart)
                    .presentationCornerRadius(GagShapes.radiusSheet)
            } else {
                NavigationStack { CartView() }
                    .presentationCornerRadius(GagShapes.radiusSheet)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let liveCart, liveCart.totalItems > 0 {
                FloatingMarketTrayBar(cart: liveCart) {
                    showCheckout = true
                }
                .padding(.horizontal, GagShapes.pagePadding)
                .padding(.bottom, 6)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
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
        .cravePostAddUpsellSheet {
            showCheckout = false
            // Navigate to Checkout/Cart directly after post-add review.
            showCheckout = true
        }
    }

    // MARK: - Badges & Setup

    private func iconBadgeButton(_ systemName: String, count: Int) -> some View {
        ZStack(alignment: .topTrailing) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(GagColors.onSurface)
                .frame(width: 40, height: 40)
                .craveSurface(
                    level: .level1,
                    radius: 20,
                    fill: GagColors.surfaceElevated
                )

            if count > 0 {
                Text(count > 99 ? "99+" : "\(count)")
                    .font(.system(size: 10, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(GagColors.brandOrange)
                    .clipShape(Capsule())
                    .contentTransition(.numericText(value: Double(count)))
                    .offset(x: 4, y: -4)
            }
        }
        .frame(minWidth: 44, minHeight: 44)
    }

    private func refreshBadges() async {
        cartCount = await appState.repository.cart.currentCart()?.totalItems ?? 0
        let enabled = UserDefaults.standard.object(forKey: "notificationsEnabled") as? Bool ?? true
        guard enabled else {
            unreadCount = 0
            return
        }
        unreadCount = (try? await appState.repository.notifications.refreshNotifications())?
            .filter { !$0.isRead }.count ?? 0
    }

    private var quickAddDetailBinding: Binding<FoodItem?> {
        Binding(
            get: { quickAdd?.detailItem },
            set: { quickAdd?.detailItem = $0 }
        )
    }

    private func setupViewModel() async {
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
        let vm: HomeViewModel
        if let existing = viewModel {
            vm = existing
        } else {
            let created = HomeViewModel(repository: appState.repository)
            self.viewModel = created
            vm = created
        }
        await vm.load()
        await refreshBadges()
        withAnimation(CraveMotion.resolveGentle(CraveMotion.heroEntrance, reduceMotion: reduceMotion)) {
            hasAppeared = true
        }
    }

    // MARK: - Main Content

    @ViewBuilder
    private func content(viewModel: HomeViewModel) -> some View {
        let openStalls: Int = {
            if case .loaded(let outlets, _) = viewModel.state {
                return outlets.filter(\.isOpen).count
            }
            return 0
        }()

        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                    topAtmosphereHeader(openStallCount: openStalls)

                    searchAndVegRow
                        .padding(.horizontal, GagShapes.pagePadding)

                    orderingModeSection
                        .padding(.horizontal, GagShapes.pagePadding)

                    if let activeOrder = viewModel.activeOrder {
                        activeOrderCard(activeOrder)
                            .padding(.horizontal, GagShapes.pagePadding)
                    }

                    if !appState.isBackendConfigured {
                        GagNotConfiguredBanner()
                            .padding(.horizontal, GagShapes.pagePadding)
                    }

                    switch viewModel.state {
                    case .idle, .loading:
                        CraveHomeSkeletonView()
                            .padding(.horizontal, GagShapes.pagePadding)

                    case .loaded(let outlets, let categories):
                        let featuredDish = HomeCampaignBuilder.featuredSignatureDish(from: viewModel.popularItems)

                        CraveHomeCampaignCarousel(
                            featuredItem: featuredDish,
                            openStallCount: openStalls,
                            totalOutletCount: outlets.count,
                            onExploreTap: { showSearch = true },
                            onGrabFeatured: { item in quickAdd?.quickAdd(item) },
                            onOpenQuadMap: { showQuadMap = true }
                        )
                        .craveStaggeredEntrance(index: 0, appeared: hasAppeared)

                        categoriesSection(categories)
                            .craveStaggeredEntrance(index: 1, appeared: hasAppeared)

                        outletsSection(outlets)
                            .craveStaggeredEntrance(index: 2, appeared: hasAppeared)

                        let displayedDishes = filteredPopularDishes(viewModel.popularItems)
                        if !viewModel.popularItems.isEmpty {
                            popularGridSection(displayedDishes)
                                .craveStaggeredEntrance(index: 3, appeared: hasAppeared)
                        }

                    case .error(let message):
                        GagErrorView(message: message) {
                            Task { await viewModel.refresh() }
                        }
                        .padding(.horizontal, GagShapes.pagePadding)
                    }
                }
                .padding(.bottom, GagShapes.spacingXXL)
            }
            .onScrollGeometryChange(for: Bool.self) { geo in
                (geo.contentOffset.y + geo.contentInsets.top) > 210
            } action: { _, isScrolledPastHeader in
                withAnimation(CraveMotion.resolveGentle(CraveMotion.press, reduceMotion: reduceMotion)) {
                    showStickySearch = isScrolledPastHeader
                }
            }
            .background(AppTheme.screenBackground.ignoresSafeArea())

            if showStickySearch {
                stickyCompactBar
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
    }

    // MARK: - Top Brand Header & Atmospheric Canvas

    private func topAtmosphereHeader(openStallCount: Int) -> some View {
        let isNight = colorScheme == .dark
        return VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            VStack(spacing: 0) {
                FestivalMarqueeBanner(openStallCount: openStallCount)
                if isNight {
                    StringLightsHeader(height: 20)
                        .padding(.horizontal, GagShapes.spacingS)
                }
            }

            HStack(alignment: .center, spacing: GagShapes.spacingS) {
                CraveBrandMark(scale: 0.90)
                CraveSticker(text: "SRM KTR", tint: GagColors.craveAqua, rotationDegrees: -2)
                Spacer(minLength: 4)
                MarketThemeToggleButton()

                NavigationLink {
                    NotificationsView()
                } label: {
                    iconBadgeButton("bell", count: unreadCount)
                }
                .buttonStyle(CraveTactileButtonStyle())
                .accessibilityIdentifier("notificationsButton")

                NavigationLink {
                    CartView()
                } label: {
                    iconBadgeButton("cart", count: cartCount)
                }
                .buttonStyle(CraveTactileButtonStyle())
                .accessibilityIdentifier("cartButton")
            }
            .padding(.horizontal, GagShapes.pagePadding)

            HStack(alignment: .bottom, spacing: GagShapes.spacingM) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(Self.dateEyebrowFormatter.string(from: Date()).uppercased()) · CAMPUS QUAD")
                        .font(GagTypography.eyebrow)
                        .tracking(1.2)
                        .foregroundStyle(GagColors.onSurfaceVariant)

                    HStack(spacing: 4) {
                        Text(isNight ? "Follow the lights &" : "Wander the quad &")
                        Text(isNight ? "grab a night bite!" : "grab a festival bite!")
                            .foregroundStyle(GagColors.brandOrange)
                    }
                    .font(GagTypography.titleLarge)
                    .foregroundStyle(GagColors.onBackground)
                    .minimumScaleFactor(0.85)
                    .lineLimit(1)
                }

                Spacer(minLength: 6)

                RotatingStarburstBadge(label: isNight ? "NIGHT\nOPEN" : "LIVE\nQUAD", size: 46)
            }
            .padding(.horizontal, GagShapes.pagePadding)
        }
        .padding(.bottom, 6)
        .background(
            LinearGradient(
                colors: isNight
                    ? [GagColors.marketSunset.opacity(0.65), GagColors.background]
                    : [GagColors.brandOrange.opacity(0.08), GagColors.background],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    // MARK: - Search + VEG Quick Toggle Row & Sticky Compact Bar

    private var searchAndVegRow: some View {
        HStack(spacing: GagShapes.spacingS) {
            Button {
                showSearch = true
            } label: {
                HStack(spacing: GagShapes.spacingS) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(GagColors.brandOrange)
                    Text("Search biryani, dosa, coffee…")
                        .font(GagTypography.bodyMedium)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, GagShapes.spacingM)
                .frame(height: 50)
                .craveSurface(
                    level: .level2,
                    radius: GagShapes.radiusButton,
                    fill: GagColors.surfaceElevated
                )
            }
            .buttonStyle(CraveTactileButtonStyle(pressedScale: 0.98))
            .accessibilityIdentifier("homeSearchField")

            vegQuickToggleButton()
        }
    }

    private func vegQuickToggleButton(height: CGFloat = 50) -> some View {
        Button {
            withAnimation(CraveMotion.resolveGentle(CraveMotion.press, reduceMotion: reduceMotion)) {
                vegOnly.toggle()
            }
        } label: {
            HStack(spacing: 5) {
                VegIndicator(isVeg: true, size: 12)
                Text("VEG")
                    .font(GagTypography.eyebrow)
                    .foregroundStyle(vegOnly ? Color(hex: 0xFFFDF9) : GagColors.onSurface)
            }
            .padding(.horizontal, 10)
            .frame(height: height)
            .craveSurface(
                level: vegOnly ? .level2 : .level1,
                radius: GagShapes.radiusButton,
                fill: vegOnly ? GagColors.vegGreen : GagColors.surfaceElevated
            )
        }
        .buttonStyle(CraveTactileButtonStyle())
        .sensoryFeedback(.selection, trigger: vegOnly)
        .accessibilityLabel("Veg only filter")
        .accessibilityValue(vegOnly ? "On" : "Off")
    }

    private var stickyCompactBar: some View {
        HStack(spacing: GagShapes.spacingS) {
            Button {
                showSearch = true
            } label: {
                HStack(spacing: GagShapes.spacingS) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(GagColors.brandOrange)
                    Text("Search stalls & dishes…")
                        .font(GagTypography.bodyMedium)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                    Spacer()
                }
                .padding(.horizontal, GagShapes.spacingM)
                .frame(height: 44)
                .craveSurface(
                    level: .level1,
                    radius: GagShapes.radiusButton,
                    fill: GagColors.surfaceElevated
                )
            }
            .buttonStyle(.plain)

            vegQuickToggleButton(height: 44)

            NavigationLink {
                CartView()
            } label: {
                iconBadgeButton("cart", count: cartCount)
            }
            .buttonStyle(CraveTactileButtonStyle())
        }
        .padding(.horizontal, GagShapes.pagePadding)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .background {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Rectangle().fill(GagColors.background.opacity(colorScheme == .dark ? 0.78 : 0.84))
            }
            .ignoresSafeArea(edges: .top)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(GagColors.cardBorder)
                .frame(height: 1.25)
        }
        .craveElevation(.level2)
    }

    // MARK: - Ordering Mode & Active Order

    private var orderingModeSection: some View {
        VStack(spacing: GagShapes.spacingS) {
            DeliveryModeSelector(mode: appState.orderingModeStore.mode) { mode in
                withAnimation(CraveMotion.resolveGentle(CraveMotion.category, reduceMotion: reduceMotion)) {
                    appState.orderingModeStore.setMode(mode)
                }
            }

            if appState.orderingModeStore.mode == .delivery {
                HostelAddressBanner(address: appState.orderingModeStore.hostelAddress) {
                    showHostelAddressSheet = true
                }
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func activeOrderCard(_ order: Order) -> some View {
        NavigationLink {
            OrderTrackingView(orderId: order.id)
        } label: {
            CraveBrutalCard(background: GagColors.craveChartreuse.opacity(0.28), padding: GagShapes.spacingM) {
                HStack(spacing: GagShapes.spacingM) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("ACTIVE ORDER")
                            .font(GagTypography.eyebrow)
                            .tracking(1.1)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                        Text(order.outletName.isEmpty ? "Order \(order.orderNumber)" : order.outletName)
                            .font(GagTypography.titleMedium)
                            .foregroundStyle(GagColors.onSurface)
                        Text("\(order.orderNumber) · Track live ↗")
                            .font(GagTypography.mono)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                    }
                    Spacer()
                    OrderStatusBadge(status: order.status)
                }
            }
        }
        .buttonStyle(CravePressTiltCardStyle())
        .accessibilityIdentifier("homeActiveOrderCard")
    }

    // MARK: - Pictorial Categories Section

    private func categoriesSection(_ categories: [FoodCategory]) -> some View {
        let curated = DishPhotoCatalog.curatedExploreCategories(from: categories, spotlightLimit: 12)
        return VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            CraveHeading(
                eyebrow: "WHAT'S ON YOUR MIND",
                title: "Categories",
                actionTitle: curated.allClean.count > 1 ? "Show more" : nil,
                onAction: curated.allClean.count > 1 ? {
                    showAllCategories = true
                } : nil
            )
            .padding(.horizontal, GagShapes.pagePadding)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: GagShapes.spacingM) {
                    ForEach(Array(curated.spotlight.enumerated()), id: \.element.id) { index, category in
                        NavigationLink {
                            CategoryResultsView(category: category)
                        } label: {
                            CravePictorialCategoryTile(category: category, index: index)
                        }
                        .buttonStyle(CraveTactileButtonStyle())
                    }
                }
                .padding(.horizontal, GagShapes.pagePadding)
                .padding(.bottom, 4)
            }
        }
    }

    // MARK: - Editorial Open Stalls Carousel

    private func outletsSection(_ outlets: [Outlet]) -> some View {
        let orderedOutlets = outlets.sorted { lhs, rhs in
            if lhs.isOpen != rhs.isOpen { return lhs.isOpen && !rhs.isOpen }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }

        return VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            HStack(alignment: .bottom, spacing: GagShapes.spacingS) {
                CraveHeading(
                    eyebrow: "CAMPUS KITCHENS",
                    title: "Open Stalls"
                )
                Spacer()
                if !outlets.isEmpty {
                    Button("Quad Map") {
                        showQuadMap = true
                    }
                    .font(GagTypography.labelLarge)
                    .foregroundStyle(GagColors.inkFixed)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 36)
                    .background(GagColors.craveAqua)
                    .clipShape(Capsule())
                    .craveElevation(.level1, tint: GagColors.craveAqua)
                    .buttonStyle(CraveTactileButtonStyle())
                    .accessibilityIdentifier("openQuadMapButton")

                    NavigationLink {
                        OutletListView(outlets: outlets)
                    } label: {
                        Text("See all ↗")
                            .font(GagTypography.labelLarge)
                            .foregroundStyle(GagColors.brandOrange)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(CraveTactileButtonStyle())
                    .accessibilityIdentifier("seeAllOutletsButton")
                }
            }
            .padding(.horizontal, GagShapes.pagePadding)

            if orderedOutlets.isEmpty {
                GagEmptyView(
                    icon: "storefront",
                    title: "No outlets yet",
                    message: "Check back later or contact support."
                )
                .padding(.horizontal, GagShapes.pagePadding)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: GagShapes.spacingM) {
                        ForEach(Array(orderedOutlets.enumerated()), id: \.element.id) { index, outlet in
                            NavigationLink {
                                OutletDetailView(outletId: outlet.id)
                            } label: {
                                CraveEditorialOutletCard(outlet: outlet, index: index)
                            }
                            .buttonStyle(CravePressTiltCardStyle())
                            .craveScrollDepthCard(axis: .horizontal)
                            .accessibilityIdentifier("outletCard")
                        }
                    }
                    .padding(.horizontal, GagShapes.pagePadding)
                    .padding(.bottom, 8)
                }
            }
        }
    }

    // MARK: - Popular Dishes Discovery Grid

    private func filteredPopularDishes(_ items: [FoodItem]) -> [FoodItem] {
        items.filter { item in
            if vegOnly && !item.isVeg { return false }
            switch discoveryFilter {
            case .all:
                return true
            case .quick:
                return item.prepTimeMinutes > 0 && item.prepTimeMinutes <= 15
            case .popular:
                return item.isPopular || item.isRecommended
            }
        }
    }

    private func popularGridSection(_ items: [FoodItem]) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            CraveHeading(eyebrow: "FRESH FROM THE WOK", title: "Popular right now")
                .padding(.horizontal, GagShapes.pagePadding)

            CraveHomeDiscoveryFilterBar(selected: $discoveryFilter)
                .padding(.horizontal, GagShapes.pagePadding)

            if items.isEmpty {
                GagEmptyView(
                    icon: "leaf",
                    title: "No matching picks",
                    message: vegOnly
                        ? "Try turning off the Veg filter or switching tabs."
                        : "Try switching back to All to see every campus pick.",
                    actionTitle: "Show All Picks"
                ) {
                    vegOnly = false
                    discoveryFilter = .all
                }
                .padding(.horizontal, GagShapes.pagePadding)
            } else {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: GagShapes.spacingM),
                        GridItem(.flexible(), spacing: GagShapes.spacingM),
                    ],
                    spacing: GagShapes.spacingM
                ) {
                        ForEach(items) { item in
                            NavigationLink {
                                FoodDetailView(foodId: item.id, outletId: item.outletId)
                            } label: {
                                CraveSignatureDishGridCard(
                                    item: item,
                                    cartQuantity: quickAdd?.quantity(for: item.id) ?? 0,
                                    onAdd: { quickAdd?.quickAdd(item) },
                                    onDecrement: { quickAdd?.decrement(item) }
                                )
                            }
                        .buttonStyle(CraveTactileButtonStyle(pressedScale: 0.98))
                        .accessibilityIdentifier("homePopularFoodCard")
                    }
                }
                .padding(.horizontal, GagShapes.pagePadding)
            }
        }
    }
}
