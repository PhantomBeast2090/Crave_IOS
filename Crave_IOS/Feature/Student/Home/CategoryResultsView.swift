import SwiftUI

/// Dedicated food-type discovery for one category: outlets serving it +
/// their matching dishes. Distinct from Search (see SearchView).
struct CategoryResultsView: View {
    let category: FoodCategory
    @Environment(AppState.self) private var appState
    @State private var viewModel: CategoryResultsViewModel?
    @State private var quickAdd: QuickAddHelper?

    var body: some View {
        Group {
            if let viewModel {
                content(viewModel: viewModel)
            } else {
                GagLoadingView(message: "Loading \(category.name)…")
            }
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle(category.name)
        .navigationBarTitleDisplayMode(.large)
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
    }

    private func setup() async {
        if quickAdd == nil {
            quickAdd = QuickAddHelper(repository: appState.repository.cart)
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
            GagLoadingView(message: "Finding \(category.name) around campus…")
        case .empty:
            GagEmptyView(
                icon: "fork.knife",
                title: "No \(category.name) right now",
                message: "No outlet is serving this at the moment. Check back later."
            )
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
        ScrollView {
            VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                HStack(spacing: GagShapes.spacingM) {
                    CategoryArtwork(motif: CategoryMotif.of(category.name), size: 72)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(category.name)
                            .font(CraveFonts.orbitScaled(size: 26))
                            .foregroundStyle(GagColors.craveInk)
                        Text("Find it around campus")
                            .font(GagTypography.titleSmall)
                            .foregroundStyle(GagColors.craveMuted)
                    }
                }
                .padding(.horizontal, GagShapes.spacingL)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(category.name). Find it around campus.")

                let count = viewModel.visibleDishCount
                let outletCount = viewModel.visibleSections.count
                Text("\(count) dish\(count == 1 ? "" : "es") across \(outletCount) outlet\(outletCount == 1 ? "" : "s")")
                    .font(GagTypography.mono)
                    .foregroundStyle(GagColors.onSurfaceVariant)
                    .padding(.horizontal, GagShapes.pagePadding)

                filterRow(viewModel: viewModel)

                if viewModel.visibleSections.isEmpty {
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
                    ForEach(viewModel.visibleSections) { section in
                        outletSection(section)
                    }
                }
            }
            .padding(.vertical, GagShapes.spacingM)
        }
    }

    private func filterRow(viewModel: CategoryResultsViewModel) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: GagShapes.spacingS) {
                ForEach(CategoryResultsViewModel.DietFilter.allCases) { option in
                    Button {
                        viewModel.dietFilter = option
                    } label: {
                        Text(option.rawValue)
                            .font(GagTypography.labelMedium)
                            .foregroundStyle(viewModel.dietFilter == option ? Color(hex: 0xFFFDF9) : GagColors.onSurface)
                            .padding(.horizontal, GagShapes.spacingM)
                            .frame(height: 34)
                            .background(
                                viewModel.dietFilter == option
                                    ? GagColors.brandOrange
                                    : GagColors.surface
                            )
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(GagColors.ink, lineWidth: viewModel.dietFilter == option ? 1.5 : 1))
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    viewModel.under100Only.toggle()
                } label: {
                    Text("Under ₹100")
                        .font(GagTypography.labelMedium)
                        .foregroundStyle(viewModel.under100Only ? Color(hex: 0xFFFDF9) : GagColors.onSurface)
                        .padding(.horizontal, GagShapes.spacingM)
                        .frame(height: 34)
                        .background(
                            viewModel.under100Only
                                ? GagColors.brandOrange
                                : GagColors.surface
                        )
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(GagColors.ink, lineWidth: viewModel.under100Only ? 1.5 : 1))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, GagShapes.pagePadding)
        }
    }

    private func outletSection(_ section: CategoryOutlet) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingS) {
            NavigationLink {
                OutletDetailView(outletId: section.outletId)
            } label: {
                HStack {
                    Text(section.outletName)
                        .font(GagTypography.titleSmall)
                        .foregroundStyle(GagColors.onSurface)
                    Spacer()
                    Text(CategoryResultsViewModel.optionCountLabel(section.dishes.count))
                        .font(GagTypography.labelSmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                    if let from = section.fromPrice {
                        Text("from \(Formatters.price(from))")
                            .font(GagTypography.mono)
                            .foregroundStyle(GagColors.brandOrange)
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(GagColors.onSurfaceDim)
                }
                .padding(.horizontal, GagShapes.spacingL)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("categoryOutletRow")

            ForEach(section.dishes) { dish in
                NavigationLink {
                    FoodDetailView(foodId: dish.id, outletId: dish.outletId)
                } label: {
                    FoodItemCard(item: dish, onAddToCart: { quickAdd?.quickAdd(dish) })
                        .padding(.horizontal, GagShapes.spacingL)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, GagShapes.spacingS)
    }
}
