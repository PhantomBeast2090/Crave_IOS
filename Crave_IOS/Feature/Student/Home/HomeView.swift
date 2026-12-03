import SwiftUI

struct HomeView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.colorScheme) private var colorScheme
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
                GagLoadingView(message: "Loading…")
            }
        }
        // NOTE: `.task` lives on the outer Group (not the else-branch) so that
        // assigning `viewModel` — which swaps the branch — doesn't cancel the
        // in-flight load with a CancellationError.
        .task { await setupViewModel() }
        // Live badge streams: the toolbar cart/alerts badges must reflect
        // adds the moment they happen (even while a detail screen is pushed),
        // not just on first appear or pull-to-refresh.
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
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                HStack(spacing: 8) {
                    CraveBrandMark(scale: 0.85)
                    CraveSticker(text: "SRMIST", tint: GagColors.craveAqua)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: GagShapes.spacingS) {
                    if !appState.isBackendConfigured {
                        Image(systemName: "key.slash")
                            .foregroundStyle(GagColors.amber)
                    }
                    MarketThemeToggleButton()
                    NavigationLink {
                        NotificationsView()
                    } label: {
                        badgeIcon("bell", count: unreadCount)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("notificationsButton")
                    NavigationLink {
                        CartView()
                    } label: {
                        badgeIcon("cart", count: cartCount)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("cartButton")
                }
            }
        }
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
        .sheet(isPresented: $showCheckout) {
            if let liveCart {
                CheckoutView(cart: liveCart)
            } else {
                NavigationStack { CartView() }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let liveCart, liveCart.totalItems > 0 {
                FloatingMarketTrayBar(cart: liveCart) {
                    showCheckout = true
                }
                .padding(.horizontal, GagShapes.pagePadding)
                .padding(.bottom, 6)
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
    }

    private func badgeIcon(_ systemName: String, count: Int) -> some View {
        ZStack(alignment: .topTrailing) {
            Image(systemName: systemName)
                .font(.system(size: 20))
                .foregroundStyle(GagColors.onSurface)
            if count > 0 {
                Text(count > 99 ? "99+" : "\(count)")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(GagColors.brandOrange)
                    .clipShape(Capsule())
                    .contentTransition(.numericText())
                    .offset(x: 10, y: -8)
            }
        }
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
        guard viewModel == nil else { return }
        if quickAdd == nil {
            quickAdd = QuickAddHelper(repository: appState.repository.cart)
        }
        let vm = HomeViewModel(repository: appState.repository)
        self.viewModel = vm
        await vm.load()
        await refreshBadges()
    }

    @ViewBuilder
    private func content(viewModel: HomeViewModel) -> some View {
        let openStalls: Int = {
            if case .loaded(let outlets, _) = viewModel.state {
                return outlets.filter(\.isOpen).count
            }
            return 0
        }()

        ScrollView {
            VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                VStack(spacing: 0) {
                    FestivalMarqueeBanner(openStallCount: openStalls)
                    if colorScheme == .dark {
                        StringLightsHeader(height: 22)
                            .padding(.horizontal, GagShapes.spacingS)
                    }
                }

                heroHeader(cartCount: cartCount)

                if let activeOrder = viewModel.activeOrder {
                    activeOrderCard(activeOrder)
                        .padding(.horizontal, GagShapes.pagePadding)
                }

                // Fake search field (Android parity) -> real Search screen.
                Button {
                    showSearch = true
                } label: {
                    HStack(spacing: GagShapes.spacingM) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(GagColors.onSurface)
                        Text("Search biryani, dosa, cold coffee…")
                            .font(GagTypography.bodyMedium)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                        Spacer()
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
                .accessibilityIdentifier("homeSearchField")
                .padding(.horizontal, GagShapes.pagePadding)

                orderingModeSection
                    .padding(.horizontal, GagShapes.pagePadding)

                if !appState.isBackendConfigured {
                    GagNotConfiguredBanner()
                        .padding(.horizontal, GagShapes.pagePadding)
                }

                switch viewModel.state {
                case .idle, .loading:
                    GagLoadingView(message: "Fetching outlets…")
                        .frame(height: 220)
                        .padding(.horizontal, GagShapes.pagePadding)

                case .loaded(let outlets, let categories):
                    if let featured = viewModel.popularItems.first {
                        featuredStageSection(featured)
                            .padding(.horizontal, GagShapes.pagePadding)
                    }
                    categoriesSection(categories)
                    outletsSection(outlets)
                    if !viewModel.popularItems.isEmpty {
                        popularGridSection(viewModel.popularItems)
                    }

                case .error(let message):
                    GagErrorView(message: message) {
                        Task { await viewModel.refresh() }
                    }
                    .frame(height: 220)
                    .padding(.horizontal, GagShapes.pagePadding)
                }
            }
            .padding(.vertical, GagShapes.spacingM)
        }
        .background(GagColors.background.ignoresSafeArea())
    }
    
    /// Delivery / pickup choice plus the hostel address banner. Mirrors
    /// Android's Home placement: directly under the search field.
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
    }

    private func heroHeader(cartCount: Int) -> some View {
        let isNight = colorScheme == .dark
        return HStack(alignment: .bottom, spacing: GagShapes.spacingM) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(Self.dateEyebrowFormatter.string(from: Date()).uppercased()) · SRM KTR")
                    .font(GagTypography.eyebrow)
                    .tracking(1.2)
                    .foregroundStyle(GagColors.onSurfaceVariant)

                VStack(alignment: .leading, spacing: 0) {
                    Text(isNight ? "Follow the lights &" : "Wander the quad &")
                    HStack(spacing: 4) {
                        Text(isNight ? "grab a" : "grab a")
                        Text(isNight ? "night bite!" : "festival bite!")
                            .foregroundStyle(GagColors.brandOrange)
                    }
                }
                .font(GagTypography.displaySmall)
                .foregroundStyle(GagColors.onBackground)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 6) {
                RotatingStarburstBadge(label: isNight ? "NIGHT\nOPEN" : "LIVE\nQUAD", size: 46)

                if cartCount > 0 {
                    NavigationLink {
                        CartView()
                    } label: {
                        Text("Bag \(cartCount) ↗")
                            .font(GagTypography.labelMedium)
                            .foregroundStyle(Color(hex: 0xFFFDF9))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(GagColors.brandOrange)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(GagColors.ink, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("homeBagPill")
                }
            }
        }
        .padding(.horizontal, GagShapes.pagePadding)
        .padding(.top, 4)
    }

    private func featuredStageSection(_ item: FoodItem) -> some View {
        let isNight = colorScheme == .dark
        return NavigationLink {
            FoodDetailView(foodId: item.id, outletId: item.outletId)
        } label: {
            CraveBrutalCard(padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    StallAwningStripe(primaryColor: isNight ? GagColors.craveSun : GagColors.brandOrange, height: 12)

                    HStack(spacing: GagShapes.spacingM) {
                        Group {
                            if let urlString = item.imageUrl, let url = URL(string: urlString) {
                                AsyncImage(url: url) { phase in
                                    switch phase {
                                    case .success(let image): image.resizable().scaledToFill()
                                    default: featuredThumbPlaceholder
                                    }
                                }
                            } else {
                                featuredThumbPlaceholder
                            }
                        }
                        .frame(width: 88, height: 88)
                        .clipped()
                        .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
                        .overlay(
                            GagShapes.cornerRadius(GagShapes.radiusLarge)
                                .stroke(GagColors.ink, lineWidth: 1.5)
                        )

                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                CraveSticker(
                                    text: isNight ? "NIGHT STAGE" : "MAIN STAGE",
                                    tint: isNight ? GagColors.craveSun : GagColors.craveChartreuse,
                                    rotationDegrees: -1.5
                                )
                                Text("\(item.prepTimeMinutes) MIN")
                                    .font(GagTypography.eyebrow)
                                    .foregroundStyle(GagColors.onSurfaceVariant)
                            }

                            Text(item.name)
                                .font(GagTypography.titleMedium)
                                .foregroundStyle(GagColors.onSurface)
                                .lineLimit(2)

                            HStack {
                                Text(item.outletName)
                                    .font(GagTypography.bodySmall)
                                    .foregroundStyle(GagColors.onSurfaceVariant)
                                    .lineLimit(1)
                                Spacer()
                                Button {
                                    quickAdd?.quickAdd(item)
                                } label: {
                                    Text("\(Formatters.price(item.price)) · Grab!")
                                        .font(GagTypography.labelMedium)
                                        .foregroundStyle(GagColors.inkFixed)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(GagColors.craveChartreuse)
                                        .clipShape(Capsule())
                                        .overlay(Capsule().stroke(GagColors.inkFixed, lineWidth: 1.5))
                                }
                                .buttonStyle(.plain)
                                .disabled(!item.isAvailable)
                            }
                        }
                    }
                    .padding(GagShapes.spacingM)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("homeMainStageCard")
    }

    private var featuredThumbPlaceholder: some View {
        ZStack {
            GagColors.surfaceVariant
            Image(systemName: "flame.fill")
                .font(.system(size: 26))
                .foregroundStyle(GagColors.brandOrange)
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
        .buttonStyle(.plain)
        .accessibilityIdentifier("homeActiveOrderCard")
    }

    private func categoriesSection(_ categories: [FoodCategory]) -> some View {
        let visibleCategories = showAllCategories ? categories : Array(categories.prefix(5))
        return VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            CraveHeading(
                eyebrow: "CRAVINGS",
                title: "Categories",
                actionTitle: categories.count > 5 ? (showAllCategories ? "Show less" : "Show more") : nil,
                onAction: categories.count > 5 ? {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showAllCategories.toggle()
                    }
                } : nil
            )
            .padding(.horizontal, GagShapes.pagePadding)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: GagShapes.spacingS) {
                    ForEach(visibleCategories) { category in
                        NavigationLink {
                            CategoryResultsView(category: category)
                        } label: {
                            CategoryChip(category: category)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, GagShapes.pagePadding)
            }
        }
    }

    private func outletsSection(_ outlets: [Outlet]) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            HStack(alignment: .bottom, spacing: GagShapes.spacingS) {
                CraveHeading(
                    eyebrow: "CAMPUS KITCHENS",
                    title: "Open Stalls",
                    actionTitle: nil,
                    onAction: nil
                )
                Spacer()
                if !outlets.isEmpty {
                    Button("Quad Map") {
                        showQuadMap = true
                    }
                    .font(GagTypography.labelLarge)
                    .foregroundStyle(GagColors.onSurface)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 36)
                    .background(GagColors.craveAqua)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(GagColors.inkFixed, lineWidth: 1.5))
                    .buttonStyle(.plain)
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
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("seeAllOutletsButton")
                }
            }
            .padding(.horizontal, GagShapes.pagePadding)

            if outlets.isEmpty {
                GagEmptyView(
                    icon: "shippingbox",
                    title: "No outlets yet",
                    message: "Check back later or contact support."
                )
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: GagShapes.spacingM) {
                        ForEach(outlets) { outlet in
                            NavigationLink {
                                OutletDetailView(outletId: outlet.id)
                            } label: {
                                OutletCard(outlet: outlet)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("outletCard")
                        }
                    }
                    .padding(.horizontal, GagShapes.pagePadding)
                    .padding(.bottom, 6)
                }
            }
        }
    }

    private func popularGridSection(_ items: [FoodItem]) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            CraveHeading(eyebrow: "CAMPUS FAVORITES", title: "Popular right now")
                .padding(.horizontal, GagShapes.pagePadding)

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: GagShapes.spacingM), GridItem(.flexible(), spacing: GagShapes.spacingM)],
                spacing: GagShapes.spacingM
            ) {
                ForEach(items) { item in
                    NavigationLink {
                        FoodDetailView(foodId: item.id, outletId: item.outletId)
                    } label: {
                        HomePopularGridCard(item: item) {
                            quickAdd?.quickAdd(item)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("homePopularFoodCard")
                }
            }
            .padding(.horizontal, GagShapes.pagePadding)
        }
    }
}

private struct HomePopularGridCard: View {
    let item: FoodItem
    let onAdd: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Group {
                if let urlString = item.imageUrl, let url = URL(string: urlString) {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image): image.resizable().scaledToFill()
                        default: placeholder
                        }
                    }
                } else {
                    placeholder
                }
            }
            .frame(height: 100)
            .frame(maxWidth: .infinity)
            .clipped()
            .clipShape(GagShapes.cornerRadius(GagShapes.radiusMedium))
            .overlay(
                GagShapes.cornerRadius(GagShapes.radiusMedium)
                    .stroke(GagColors.ink, lineWidth: 1)
            )

            HStack(spacing: 4) {
                VegIndicator(isVeg: item.isVeg, size: 12)
                Text(item.name)
                    .font(GagTypography.titleSmall)
                    .foregroundStyle(GagColors.onSurface)
                    .lineLimit(1)
            }

            Text(item.outletName)
                .font(GagTypography.labelSmall)
                .foregroundStyle(GagColors.onSurfaceVariant)
                .lineLimit(1)

            HStack {
                Text(Formatters.price(item.price))
                    .font(GagTypography.mono)
                    .foregroundStyle(GagColors.onSurface)

                Spacer()

                Button(action: onAdd) {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color(hex: 0xFFFDF9))
                        .frame(width: 28, height: 28)
                        .background(GagColors.brandOrange)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(GagColors.ink, lineWidth: 1.5))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!item.isAvailable)
            }
        }
        .padding(10)
        .background(GagColors.surface)
        .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
        .overlay(
            GagShapes.cornerRadius(GagShapes.radiusLarge)
                .stroke(GagColors.ink, lineWidth: 1.5)
        )
    }

    private var placeholder: some View {
        ZStack {
            GagColors.surfaceVariant
            Image(systemName: "fork.knife")
                .font(.system(size: 22))
                .foregroundStyle(GagColors.onSurfaceDim)
        }
    }
}

struct CategoryChip: View {
    let category: FoodCategory

    var body: some View {
        VStack(spacing: GagShapes.spacingXS) {
            // Backend emojis are empty upstream: the vector motif IS the
            // category identity (falls back to the emoji when present).
            if category.emoji.isEmpty {
                CategoryArtwork(motif: CategoryMotif.of(category.name), size: 52)
            } else {
                Text(category.emoji)
                    .font(.system(size: 28))
                    .frame(height: 52)
            }
            Text(category.name)
                .font(GagTypography.labelMedium)
                .foregroundStyle(GagColors.onSurface)
                .lineLimit(1)
        }
        .frame(width: 92)
        .padding(.vertical, GagShapes.spacingM)
        .background(GagColors.surface)
        .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
        .overlay(
            GagShapes.cornerRadius(GagShapes.radiusLarge)
                .stroke(GagColors.ink, lineWidth: 1.5)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(category.name) category")
    }
}

struct OutletCard: View {
    let outlet: Outlet

    var body: some View {
        CraveBrutalCard(padding: 0) {
            VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                StallAwningStripe(primaryColor: GagColors.stallAccent(named: outlet.stallAccent), height: 10)

                ZStack(alignment: .topTrailing) {
                    Group {
                        if let urlString = outlet.imageUrl, let url = URL(string: urlString) {
                            AsyncImage(url: url) { phase in
                                switch phase {
                                case .success(let image):
                                    image.resizable().scaledToFill()
                                default:
                                    placeholder
                                }
                            }
                        } else {
                            placeholder
                        }
                    }
                    .frame(width: 162, height: 104)
                    .clipShape(GagShapes.cornerRadius(GagShapes.radiusMedium))
                    .overlay(
                        GagShapes.cornerRadius(GagShapes.radiusMedium)
                            .stroke(GagColors.ink, lineWidth: 1)
                    )

                    CraveSticker(
                        text: outlet.isOpen ? "Open" : "Closed",
                        tint: outlet.isOpen ? GagColors.craveChartreuse : GagColors.craveRedSoft,
                        rotationDegrees: 2
                    )
                    .padding(6)
                }
                .padding(.horizontal, 10)

                Text(outlet.name)
                    .font(GagTypography.titleSmall)
                    .foregroundStyle(GagColors.onSurface)
                    .lineLimit(1)
                    .frame(width: 162, alignment: .leading)
                    .padding(.horizontal, 10)

                HStack(spacing: 4) {
                    Image(systemName: "location.fill")
                        .font(.system(size: 10))
                    Text(outlet.displayZone)
                        .font(GagTypography.labelSmall)
                    Spacer(minLength: 4)
                    if outlet.rating > 0 {
                        Image(systemName: "star.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(GagColors.amber)
                        Text(String(format: "%.1f", outlet.rating))
                            .font(GagTypography.mono)
                            .foregroundStyle(GagColors.onSurface)
                    }
                }
                .foregroundStyle(GagColors.onSurfaceVariant)
                .frame(width: 162, alignment: .leading)
                .padding([.horizontal, .bottom], 10)
            }
        }
    }
    
    private var placeholder: some View {
        ZStack {
            GagColors.surfaceVariant
            Image(systemName: "storefront")
                .font(.system(size: 32))
                .foregroundStyle(GagColors.onSurfaceDim)
        }
    }
}
