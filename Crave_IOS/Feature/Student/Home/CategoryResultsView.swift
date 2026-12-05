import SwiftUI

/// Dedicated food-type discovery for one category: surfaces EVERY outlet
/// serving dishes in that category, organized into clear collapsible accordions
/// categorized by outlet name (all expanded by default).
struct CategoryResultsView: View {
    let category: FoodCategory
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    @State private var viewModel: CategoryResultsViewModel?
    @State private var quickAdd: QuickAddHelper?
    /// Starts empty so ALL outlet sections are EXPANDED by default.
    @State private var collapsedOutletIds: Set<String> = []
    @State private var showOutletJumpSheet = false
    @State private var accordionHapticToken = 0
    @State private var showCartSheet = false

    var body: some View {
        Group {
            if let viewModel {
                content(viewModel: viewModel)
            } else {
                ScrollView {
                    CraveDishSkeletonList(count: 4)
                        .padding(GagShapes.pagePadding)
                }
                .background(AppTheme.screenBackground.ignoresSafeArea())
            }
        }
        .background(AppTheme.screenBackground.ignoresSafeArea())
        .navigationTitle(category.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task { await setup() }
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
            let vm = CategoryResultsViewModel(category: category, repository: appState.repository)
            viewModel = vm
            await vm.load()
        }
    }

    private var detailBinding: Binding<FoodItem?> {
        Binding(
            get: { quickAdd?.detailItem },
            set: { quickAdd?.detailItem = $0 }
        )
    }

    @ViewBuilder
    private func content(viewModel: CategoryResultsViewModel) -> some View {
        switch viewModel.state {
        case .idle, .loading:
            ScrollView {
                CraveDishSkeletonList(count: 5)
                    .padding(GagShapes.pagePadding)
            }

        case .empty:
            GagEmptyView(
                icon: "fork.knife",
                title: "No \(category.name) right now",
                message: "No outlet is serving this at the moment. Check back later."
            )
            .padding(.horizontal, GagShapes.pagePadding)

        case .error(let message):
            GagErrorView(message: message) {
                Task { await viewModel.refresh() }
            }
            .padding(.horizontal, GagShapes.spacingL)

        case .loaded:
            resultsList(viewModel: viewModel)
        }
    }

    private func resultsList(viewModel: CategoryResultsViewModel) -> some View {
        let sections = viewModel.visibleSections

        return ScrollViewReader { proxy in
            ZStack(alignment: .bottomTrailing) {
                ScrollView {
                    VStack(alignment: .leading, spacing: GagShapes.spacingM) {
                        categoryHeroBanner(viewModel: viewModel, sectionCount: sections.count)

                        filterRow(viewModel: viewModel, sections: sections)

                        if sections.isEmpty {
                            GagEmptyView(
                                icon: "line.3.horizontal.decrease.circle",
                                title: "No matching dishes",
                                message: "Try clearing a filter to see all \(category.name) options.",
                                actionTitle: "Clear filters",
                                action: {
                                    viewModel.dietFilter = .all
                                    viewModel.under100Only = false
                                }
                            )
                            .padding(.horizontal, GagShapes.pagePadding)
                            .padding(.top, GagShapes.spacingL)
                        } else {
                            LazyVStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                                    outletAccordionSection(section, index: index)
                                        .id(section.outletId)
                                }
                            }
                        }
                    }
                    .padding(.vertical, GagShapes.spacingM)
                    .padding(.bottom, 96)
                }

                if sections.count >= 2 {
                    floatingOutletsJumpButton(sections: sections, proxy: proxy)
                        .padding(.trailing, GagShapes.pagePadding)
                        .padding(.bottom, 16)
                }
            }
        }
    }

    private func categoryHeroBanner(viewModel: CategoryResultsViewModel, sectionCount: Int) -> some View {
        let count = viewModel.visibleDishCount
        return CravePanel(padding: GagShapes.spacingM) {
            HStack(spacing: GagShapes.spacingM) {
                CraveCategoryPhotoView(category: category)
                    .frame(width: 68, height: 68)
                    .clipped()
                    .clipShape(Circle())
                    .overlay(Circle().stroke(GagColors.cardBorder, lineWidth: 1.5))
                    .craveElevation(.level1)

                VStack(alignment: .leading, spacing: 4) {
                    Text(category.name)
                        .font(GagTypography.titleLarge)
                        .foregroundStyle(GagColors.onSurface)

                    Text("\(count) dish\(count == 1 ? "" : "es") across \(sectionCount) outlet\(sectionCount == 1 ? "" : "s")")
                        .font(GagTypography.mono)
                        .foregroundStyle(GagColors.brandOrange)

                    Text("Grouped by campus stall · tap any outlet header to collapse")
                        .font(GagTypography.labelSmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, GagShapes.pagePadding)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(category.name). \(count) dishes across \(sectionCount) outlets.")
    }

    private func filterRow(viewModel: CategoryResultsViewModel, sections: [CategoryOutlet]) -> some View {
        let allCollapsed = !sections.isEmpty && sections.allSatisfy { collapsedOutletIds.contains($0.outletId) }

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: GagShapes.spacingS) {
                ForEach(CategoryResultsViewModel.DietFilter.allCases) { option in
                    let selected = viewModel.dietFilter == option
                    Button {
                        viewModel.dietFilter = option
                    } label: {
                        Text(option.rawValue)
                            .font(GagTypography.labelMedium)
                            .foregroundStyle(selected ? Color(hex: 0xFFFDF9) : GagColors.onSurface)
                            .padding(.horizontal, GagShapes.spacingM)
                            .frame(height: 34)
                            .craveSurface(
                                level: selected ? .level2 : .level1,
                                radius: 999,
                                fill: selected ? GagColors.brandOrange : GagColors.surfaceElevated,
                                borderColor: GagColors.cardBorder,
                                borderWidth: selected ? 1.5 : 1.25
                            )
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(CraveTactileButtonStyle())
                    .sensoryFeedback(.selection, trigger: viewModel.dietFilter)
                }

                Button {
                    viewModel.under100Only.toggle()
                } label: {
                    Text("Under ₹100")
                        .font(GagTypography.labelMedium)
                        .foregroundStyle(viewModel.under100Only ? Color(hex: 0xFFFDF9) : GagColors.onSurface)
                        .padding(.horizontal, GagShapes.spacingM)
                        .frame(height: 34)
                        .craveSurface(
                            level: viewModel.under100Only ? .level2 : .level1,
                            radius: 999,
                            fill: viewModel.under100Only ? GagColors.brandOrange : GagColors.surfaceElevated,
                            borderColor: GagColors.cardBorder,
                            borderWidth: viewModel.under100Only ? 1.5 : 1.25
                        )
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(CraveTactileButtonStyle())
                .sensoryFeedback(.selection, trigger: viewModel.under100Only)

                if sections.count >= 2 {
                    Button {
                        toggleAllOutlets(sections, collapse: !allCollapsed)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: allCollapsed ? "chevron.down.circle" : "chevron.up.circle")
                                .font(.system(size: 11, weight: .bold))
                            Text(allCollapsed ? "Expand all" : "Collapse all")
                                .font(GagTypography.labelMedium)
                        }
                        .foregroundStyle(GagColors.onSurface)
                        .padding(.horizontal, GagShapes.spacingM)
                        .frame(height: 34)
                        .craveSurface(
                            level: .level1,
                            radius: 999,
                            fill: GagColors.surfaceElevated
                        )
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(CraveTactileButtonStyle())
                }
            }
            .padding(.horizontal, GagShapes.pagePadding)
        }
    }

    // MARK: - Outlet-Name Accordion Section

    private func outletAccordionSection(_ section: CategoryOutlet, index: Int) -> some View {
        let isExpanded = !collapsedOutletIds.contains(section.outletId)

        return VStack(alignment: .leading, spacing: 0) {
            if index > 0 {
                Rectangle()
                    .fill(colorScheme == .dark ? GagColors.surfaceVariant.opacity(0.6) : GagColors.surfaceVariant)
                    .frame(height: 8)
                    .overlay(alignment: .top) { Rectangle().fill(GagColors.outline).frame(height: 1) }
                    .overlay(alignment: .bottom) { Rectangle().fill(GagColors.outline).frame(height: 1) }
            } else {
                Divider().overlay(GagColors.outline)
            }

            // Accordion Header categorized clearly by Outlet Name
            Button {
                toggleOutlet(section.outletId)
            } label: {
                HStack(spacing: GagShapes.spacingM) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(isExpanded ? GagColors.brandOrange : GagColors.outline)
                        .frame(width: 4, height: 32)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(section.outletName)
                                .font(GagTypography.titleLarge)
                                .foregroundStyle(GagColors.onSurface)
                                .multilineTextAlignment(.leading)
                                .lineLimit(2)

                            Text("\(section.dishes.count)")
                                .font(GagTypography.eyebrow)
                                .foregroundStyle(isExpanded ? GagColors.inkFixed : GagColors.onSurfaceVariant)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(isExpanded ? GagColors.craveSun : GagColors.surfaceSubtle)
                                .clipShape(Capsule())
                        }

                        HStack(spacing: 8) {
                            Text(CategoryResultsViewModel.optionCountLabel(section.dishes.count))
                                .font(GagTypography.labelSmall)
                                .foregroundStyle(GagColors.onSurfaceVariant)

                            if let from = section.fromPrice {
                                Text("· from \(Formatters.price(from))")
                                    .font(GagTypography.mono)
                                    .foregroundStyle(GagColors.brandOrange)
                            }
                        }
                    }

                    Spacer(minLength: 8)

                    NavigationLink {
                        OutletDetailView(outletId: section.outletId)
                    } label: {
                        Text("Stall ↗")
                            .font(GagTypography.labelSmall)
                            .foregroundStyle(GagColors.brandOrange)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 32)
                            .background(GagColors.brandOrangeContainer.opacity(0.65))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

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
                .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
                .background(GagColors.surface.opacity(isExpanded ? 0.55 : 0.92))
                .contentShape(Rectangle())
            }
            .buttonStyle(CraveTactileButtonStyle(pressedScale: 0.99))
            .sensoryFeedback(.selection, trigger: accordionHapticToken)
            .accessibilityIdentifier("categoryOutletRow")
            .accessibilityLabel("\(section.outletName), \(CategoryResultsViewModel.optionCountLabel(section.dishes.count))")
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")

            if isExpanded {
                LazyVStack(spacing: GagShapes.spacingM) {
                    ForEach(section.dishes) { dish in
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
                        .buttonStyle(CraveTactileButtonStyle(pressedScale: 0.99))
                        .padding(.horizontal, GagShapes.pagePadding)
                    }
                }
                .padding(.top, 6)
                .padding(.bottom, GagShapes.spacingL)
            }
        }
    }

    private func toggleOutlet(_ outletId: String) {
        accordionHapticToken += 1
        let update = {
            if collapsedOutletIds.contains(outletId) {
                collapsedOutletIds.remove(outletId)
            } else {
                collapsedOutletIds.insert(outletId)
            }
        }
        if reduceMotion {
            update()
        } else {
            withAnimation(CraveMotion.category) { update() }
        }
    }

    private func toggleAllOutlets(_ sections: [CategoryOutlet], collapse: Bool) {
        accordionHapticToken += 1
        let update = {
            if collapse {
                collapsedOutletIds = Set(sections.map(\.outletId))
            } else {
                collapsedOutletIds.removeAll()
            }
        }
        if reduceMotion {
            update()
        } else {
            withAnimation(CraveMotion.category) { update() }
        }
    }

    private func floatingOutletsJumpButton(sections: [CategoryOutlet], proxy: ScrollViewProxy) -> some View {
        Button {
            showOutletJumpSheet = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "storefront.fill")
                    .font(.system(size: 13, weight: .bold))
                Text("Outlets (\(sections.count))")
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
        .buttonStyle(CraveTactileButtonStyle())
        .sheet(isPresented: $showOutletJumpSheet) {
            CategoryOutletIndexSheet(sections: sections) { section in
                collapsedOutletIds.remove(section.outletId)
                showOutletJumpSheet = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    if reduceMotion {
                        proxy.scrollTo(section.outletId, anchor: .top)
                    } else {
                        withAnimation(.easeInOut(duration: 0.28)) {
                            proxy.scrollTo(section.outletId, anchor: .top)
                        }
                    }
                }
            }
        }
    }
}

private struct CategoryOutletIndexSheet: View {
    let sections: [CategoryOutlet]
    let onSelect: (CategoryOutlet) -> Void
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
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(section.outletName)
                                        .font(GagTypography.bodyLarge)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(GagColors.onSurface)
                                        .multilineTextAlignment(.leading)

                                    if let from = section.fromPrice {
                                        Text("from \(Formatters.price(from))")
                                            .font(GagTypography.labelSmall)
                                            .foregroundStyle(GagColors.brandOrange)
                                    }
                                }

                                Spacer(minLength: 8)

                                Text("\(section.dishes.count)")
                                    .font(GagTypography.mono)
                                    .foregroundStyle(GagColors.brandOrange)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(GagColors.surfaceVariant)
                                    .clipShape(Capsule())
                            }
                            .padding(.vertical, 14)
                            .frame(minHeight: 54)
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
            .navigationTitle("Serving Outlets")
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
