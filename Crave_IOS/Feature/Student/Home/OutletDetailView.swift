import SwiftUI

struct OutletDetailView: View {
    let outletId: String
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var viewModel: OutletDetailViewModel?
    @State private var quickAdd: QuickAddHelper?
    @State private var showHostelAddressSheet = false
    @State private var showCartSheet = false

    // In-menu categorization, search, dietary filters, and accordion state.
    // `collapsedSectionIds` starts empty so ALL categories are OPEN by default.
    @State private var menuQuery = ""
    @State private var selectedDiet: OutletDietFilter? = nil
    @State private var collapsedSectionIds: Set<String> = []
    @State private var showMenuSheet = false
    @State private var accordionHapticToken = 0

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
        .sheet(isPresented: $showCartSheet) {
            NavigationStack { CartView() }
        }
        .cravePostAddUpsellSheet { showCartSheet = true }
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
        let vm = OutletDetailViewModel(outletId: outletId, repository: appState.repository)
        self.viewModel = vm
        await vm.load()
    }

    @ViewBuilder
    private func content(viewModel: OutletDetailViewModel) -> some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .bottomTrailing) {
                ScrollView {
                    VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                        switch viewModel.state {
                        case .idle, .loading:
                            CraveDishSkeletonList(count: 4)
                                .padding(.horizontal, GagShapes.pagePadding)

                        case .loaded(let outlet, let menu):
                            let sections = OutletMenuCategorizer.sections(
                                from: menu,
                                searchQuery: menuQuery,
                                dietFilter: selectedDiet
                            )
                            outletHeader(outlet)
                            if !outlet.isOpen {
                                preorderClosedBanner(outlet)
                                    .padding(.horizontal, GagShapes.pagePadding)
                            }
                            orderingModeSection
                            menuControlsSection(menu: menu, sections: sections)
                            categorizedMenuSections(sections, allMenuEmpty: menu.isEmpty, outletId: outlet.id)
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
                    .padding(.bottom, 108)
                }
                .scrollDismissesKeyboard(.immediately)

                if case .loaded(_, let menu) = viewModel.state {
                    let sections = OutletMenuCategorizer.sections(
                        from: menu,
                        searchQuery: menuQuery,
                        dietFilter: selectedDiet
                    )
                    if sections.count >= 2 {
                        floatingMenuJumpButton(sections: sections, proxy: proxy)
                            .padding(.trailing, GagShapes.pagePadding)
                            .padding(.bottom, 18)
                    }
                }
            }
        }
        .background(AppTheme.screenBackground.ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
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

    // MARK: - Floating Menu Jump Button & Sheet

    private func floatingMenuJumpButton(sections: [OutletMenuSection], proxy: ScrollViewProxy) -> some View {
        Button {
            showMenuSheet = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "fork.knife")
                    .font(.system(size: 13, weight: .bold))
                Text("Menu")
                    .font(GagTypography.labelLarge)
            }
            .foregroundStyle(Color(hex: 0xFFFDF9))
            .padding(.horizontal, 18)
            .frame(minHeight: 46)
            .background(
                LinearGradient(
                    colors: [Color(hex: 0x24201E), Color(hex: 0x161412)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .clipShape(Capsule())
            .overlay(Capsule().stroke(GagColors.brandOrange.opacity(0.6), lineWidth: 1))
            .craveElevation(.level3, tint: GagColors.brandOrange.opacity(0.28))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Jump to menu category")
        .accessibilityIdentifier("outletMenuJumpButton")
        .sheet(isPresented: $showMenuSheet) {
            OutletMenuIndexSheet(sections: sections) { section in
                collapsedSectionIds.remove(section.id)
                showMenuSheet = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    if reduceMotion {
                        proxy.scrollTo(section.id, anchor: .top)
                    } else {
                        withAnimation(.easeInOut(duration: 0.28)) {
                            proxy.scrollTo(section.id, anchor: .top)
                        }
                    }
                }
            }
        }
    }

    // MARK: - In-Menu Search & Dietary Controls

    private func menuControlsSection(menu: [FoodItem], sections: [OutletMenuSection]) -> some View {
        let showEgg = OutletMenuCategorizer.hasEggItems(in: menu)
        let placeholder = OutletMenuCategorizer.samplePlaceholderTerm(from: menu)
        let hasActiveFilters = !menuQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedDiet != nil
        let allCollapsed = !sections.isEmpty && sections.allSatisfy { collapsedSectionIds.contains($0.id) }

        return VStack(alignment: .leading, spacing: GagShapes.spacingS) {
            // In-outlet dish search bar
            HStack(spacing: GagShapes.spacingS) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(GagColors.onSurfaceVariant)

                TextField(placeholder, text: $menuQuery)
                    .font(GagTypography.bodyMedium)
                    .foregroundStyle(GagColors.onSurface)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .accessibilityIdentifier("outletMenuSearchField")

                if !menuQuery.isEmpty {
                    Button {
                        menuQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(GagColors.onSurfaceDim)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear menu search")
                }
            }
            .padding(.leading, GagShapes.spacingM)
            .padding(.trailing, menuQuery.isEmpty ? GagShapes.spacingM : 2)
            .frame(height: 46)
            .craveSurface(
                level: .level2,
                radius: GagShapes.radiusButton,
                fill: GagColors.surfaceElevated
            )
            .padding(.horizontal, GagShapes.pagePadding)

            // Diet pills (Veg / Egg / Non-Veg) + Clear + Expand/Collapse All
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: GagShapes.spacingS) {
                    if hasActiveFilters {
                        dietControlChip(
                            label: "Clear",
                            isSelected: false,
                            systemImage: "xmark"
                        ) {
                            menuQuery = ""
                            selectedDiet = nil
                        }
                    }

                    dietPill(.veg)
                    if showEgg {
                        dietPill(.egg)
                    }
                    dietPill(.nonVeg)

                    if sections.count >= 2 {
                        dietControlChip(
                            label: allCollapsed ? "Expand all" : "Collapse all",
                            isSelected: false,
                            systemImage: allCollapsed ? "chevron.down.circle" : "chevron.up.circle"
                        ) {
                            toggleAllSections(sections, collapse: !allCollapsed)
                        }
                    }
                }
                .padding(.horizontal, GagShapes.pagePadding)
            }
        }
    }

    private func dietPill(_ filter: OutletDietFilter) -> some View {
        let isSelected = selectedDiet == filter
        return Button {
            selectedDiet = isSelected ? nil : filter
        } label: {
            HStack(spacing: 6) {
                switch filter {
                case .veg:
                    VegIndicator(isVeg: true, size: 12)
                case .nonVeg:
                    VegIndicator(isVeg: false, size: 12)
                case .egg:
                    Image(systemName: "oval.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(GagColors.amber)
                }
                Text(filter.label)
                    .font(GagTypography.labelMedium)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color(hex: 0xFFFDF9) : GagColors.onSurface)
            .padding(.horizontal, GagShapes.spacingM)
            .frame(height: 34)
            .craveSurface(
                level: isSelected ? .level2 : .level1,
                radius: 999,
                fill: isSelected ? GagColors.brandOrange : GagColors.surfaceElevated,
                borderColor: GagColors.cardBorder,
                borderWidth: isSelected ? 1.5 : 1.25
            )
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func dietControlChip(
        label: String,
        isSelected: Bool,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .bold))
                Text(label)
                    .font(GagTypography.labelMedium)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color(hex: 0xFFFDF9) : GagColors.onSurface)
            .padding(.horizontal, GagShapes.spacingM)
            .frame(height: 34)
            .craveSurface(
                level: .level1,
                radius: 999,
                fill: isSelected ? GagColors.brandOrange : GagColors.surfaceElevated,
                borderColor: GagColors.cardBorder,
                borderWidth: 1.25
            )
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Collapsible Categorized Menu Sections

    @ViewBuilder
    private func categorizedMenuSections(
        _ sections: [OutletMenuSection],
        allMenuEmpty: Bool,
        outletId: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let addError = quickAdd?.errorMessage {
                Text(addError)
                    .font(GagTypography.labelMedium)
                    .foregroundStyle(GagColors.error)
                    .padding(.horizontal, GagShapes.pagePadding)
                    .padding(.bottom, GagShapes.spacingS)
            }

            if sections.isEmpty {
                VStack(spacing: GagShapes.spacingM) {
                    GagEmptyView(
                        icon: "fork.knife",
                        title: allMenuEmpty ? "No items available" : "No matching dishes",
                        message: allMenuEmpty
                            ? "This outlet doesn't have any active dishes right now."
                            : "Try clearing your dietary filter or search query."
                    )
                    if !allMenuEmpty {
                        Button("Reset menu filters") {
                            menuQuery = ""
                            selectedDiet = nil
                        }
                        .font(GagTypography.labelLarge)
                        .foregroundStyle(Color(hex: 0xFFFDF9))
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(GagColors.brandOrange)
                        .clipShape(Capsule())
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, GagShapes.pagePadding)
                .padding(.vertical, GagShapes.spacingL)
            } else {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                        let isExpanded = !collapsedSectionIds.contains(section.id)

                        VStack(alignment: .leading, spacing: 0) {
                            // Unmistakable Swiggy/Zomato-style section divider gutter
                            if index > 0 {
                                Rectangle()
                                    .fill(colorScheme == .dark ? GagColors.surfaceVariant.opacity(0.6) : GagColors.surfaceVariant)
                                    .frame(height: 8)
                                    .overlay(alignment: .top) {
                                        Rectangle().fill(GagColors.outline).frame(height: 1)
                                    }
                                    .overlay(alignment: .bottom) {
                                        Rectangle().fill(GagColors.outline).frame(height: 1)
                                    }
                            } else {
                                Divider().overlay(GagColors.outline)
                            }

                            accordionHeader(section: section, isExpanded: isExpanded)

                            if isExpanded {
                                LazyVStack(spacing: GagShapes.spacingM) {
                                    ForEach(section.items) { item in
                                        NavigationLink {
                                            FoodDetailView(foodId: item.id, outletId: outletId)
                                        } label: {
                                            FoodItemCard(
                                                item: item,
                                                cartQuantity: quickAdd?.quantity(for: item.id) ?? 0,
                                                onAddToCart: { quickAdd?.quickAdd(item) },
                                                onDecrementFromCart: { quickAdd?.decrement(item) }
                                            )
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityIdentifier("foodCard")
                                        .padding(.horizontal, GagShapes.pagePadding)
                                    }
                                }
                                .padding(.top, 4)
                                .padding(.bottom, GagShapes.spacingL)
                            }
                        }
                        .id(section.id)
                    }
                }
            }
        }
    }

    private func accordionHeader(section: OutletMenuSection, isExpanded: Bool) -> some View {
        Button {
            toggleSection(section.id)
        } label: {
            HStack(spacing: GagShapes.spacingM) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(isExpanded ? GagColors.brandOrange : GagColors.outline)
                    .frame(width: 4, height: 24)

                HStack(spacing: 8) {
                    Text(section.title)
                        .font(GagTypography.titleLarge)
                        .foregroundStyle(GagColors.onSurface)
                        .multilineTextAlignment(.leading)

                    Text("\(section.count)")
                        .font(GagTypography.eyebrow)
                        .foregroundStyle(isExpanded ? GagColors.inkFixed : GagColors.onSurfaceVariant)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(isExpanded ? GagColors.craveSun : GagColors.surfaceSubtle)
                        .clipShape(Capsule())
                }

                Spacer(minLength: 8)

                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(GagColors.onSurface)
                    .frame(width: 30, height: 30)
                    .craveSurface(
                        level: .level1,
                        radius: 15,
                        fill: GagColors.surfaceElevated
                    )
            }
            .padding(.horizontal, GagShapes.pagePadding)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
            .background(GagColors.surface.opacity(isExpanded ? 0.55 : 0.92))
            .contentShape(Rectangle())
        }
        .buttonStyle(CraveTactileButtonStyle(pressedScale: 0.99))
        .sensoryFeedback(.selection, trigger: accordionHapticToken)
        .accessibilityLabel("\(section.title), \(section.count) items")
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
        .accessibilityHint("Double-tap to \(isExpanded ? "collapse" : "expand") category")
        .accessibilityIdentifier("outletCategoryHeader_\(section.id)")
    }

    private func toggleSection(_ sectionId: String) {
        accordionHapticToken += 1
        let update = {
            if collapsedSectionIds.contains(sectionId) {
                collapsedSectionIds.remove(sectionId)
            } else {
                collapsedSectionIds.insert(sectionId)
            }
        }
        if reduceMotion {
            update()
        } else {
            withAnimation(.easeInOut(duration: 0.22)) {
                update()
            }
        }
    }

    private func toggleAllSections(_ sections: [OutletMenuSection], collapse: Bool) {
        let update = {
            if collapse {
                collapsedSectionIds = Set(sections.map(\.id))
            } else {
                collapsedSectionIds.removeAll()
            }
        }
        if reduceMotion {
            update()
        } else {
            withAnimation(.easeInOut(duration: 0.22)) {
                update()
            }
        }
    }

    // MARK: - Outlet Header & Ordering Mode

    /// Delivery / pickup choice below the outlet header.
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
                                headerFallbackPhoto(for: outlet)
                            }
                        }
                    } else {
                        headerFallbackPhoto(for: outlet)
                    }
                }
                .craveScrollParallax(magnitude: 18)
                .frame(height: 204)
                .clipped()

                LinearGradient(
                    colors: [Color.black.opacity(0.15), Color.black.opacity(0.45), Color.black.opacity(0.84)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 204)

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
        .craveSurface(
            level: .level2,
            radius: GagShapes.radiusLargeCard,
            fill: GagColors.surfacePrimary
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

    private func headerFallbackPhoto(for outlet: Outlet) -> some View {
        let fallbackCat = outlet.categories.first ?? outlet.name
        return Image(DishPhotoCatalog.assetName(forCategory: fallbackCat))
            .resizable()
            .scaledToFill()
    }
}

// MARK: - Bottom-Sheet Menu Category Index

private struct OutletMenuIndexSheet: View {
    let sections: [OutletMenuSection]
    let onSelect: (OutletMenuSection) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                        Button {
                            onSelect(section)
                        } label: {
                            HStack(spacing: GagShapes.spacingM) {
                                Text(section.title)
                                    .font(GagTypography.bodyLarge)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(GagColors.onSurface)
                                    .multilineTextAlignment(.leading)

                                Spacer(minLength: 8)

                                Text("\(section.count)")
                                    .font(GagTypography.mono)
                                    .foregroundStyle(GagColors.brandOrange)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(GagColors.surfaceVariant)
                                    .clipShape(Capsule())
                            }
                            .padding(.vertical, 14)
                            .frame(minHeight: 50)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if index < sections.count - 1 {
                            Divider().overlay(GagColors.outline)
                        }
                    }
                }
                .padding(.horizontal, GagShapes.spacingL)
            }
            .background(AppTheme.screenBackground)
            .navigationTitle("Menu Categories")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(GagShapes.radiusSheet)
    }
}
