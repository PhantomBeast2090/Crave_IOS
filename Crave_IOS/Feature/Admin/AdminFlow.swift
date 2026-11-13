import SwiftUI

/// Admin console (mirrors Android AdminDashboardScreen): system stats from
/// `get_admin_stats` + outlet open/closed management via
/// `admin_toggle_outlet_status`.
struct AdminFlow: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel: AdminDashboardViewModel?
    @State private var selection = 0

    var body: some View {
        NavigationStack {
            TabView(selection: $selection) {
                Group {
                    if let viewModel {
                        overviewContent(viewModel: viewModel)
                    } else {
                        GagLoadingView(message: "Loading admin console…")
                    }
                }
                .tabItem { Label("Overview", systemImage: "square.grid.2x2") }
                .tag(0)

                Group {
                    if let viewModel {
                        outletsContent(viewModel: viewModel)
                    } else {
                        GagLoadingView(message: "Loading outlets…")
                    }
                }
                .tabItem { Label("Outlets", systemImage: "storefront") }
                .tag(1)
            }
            .background(AppTheme.screenBackground)
            .navigationTitle(selection == 0 ? "Admin Overview" : "Manage Outlets")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await appState.signOut() }
                    } label: {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .foregroundStyle(GagColors.error)
                    }
                }
            }
            .task { await setupViewModel() }
        }
    }

    private func setupViewModel() async {
        guard viewModel == nil else { return }
        let vm = AdminDashboardViewModel(repository: appState.repository)
        self.viewModel = vm
        await vm.load()
    }

    @ViewBuilder
    private func overviewContent(viewModel: AdminDashboardViewModel) -> some View {
        switch viewModel.state {
        case .idle, .loading:
            GagLoadingView(message: "Loading admin console…")
        case .error(let message):
            GagErrorView(message: message) {
                Task { await viewModel.refresh() }
            }
            .padding(.horizontal, GagShapes.spacingL)
        case .loaded(let stats, let outlets):
            ScrollView {
                VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                    statsGrid(stats)
                    if let actionError = viewModel.actionError {
                        Text(actionError)
                            .font(GagTypography.labelMedium)
                            .foregroundStyle(GagColors.error)
                    }
                }
                .padding(GagShapes.spacingL)
            }
            .refreshable { await viewModel.refresh() }
        }
    }

    @ViewBuilder
    private func outletsContent(viewModel: AdminDashboardViewModel) -> some View {
        switch viewModel.state {
        case .idle, .loading:
            GagLoadingView(message: "Loading outlets…")
        case .error(let message):
            GagErrorView(message: message) { Task { await viewModel.refresh() } }
        case .loaded(_, let outlets):
            ScrollView {
                outletsSection(outlets, viewModel: viewModel)
                    .padding(GagShapes.spacingL)
            }
            .refreshable { await viewModel.refresh() }
        }
    }

    private func statsGrid(_ stats: SystemStats) -> some View {
        VStack(spacing: GagShapes.spacingM) {
            HStack(spacing: GagShapes.spacingM) {
                GagStatTile(title: "Total Users", value: "\(stats.totalUsers)")
                GagStatTile(title: "Total Vendors", value: "\(stats.totalVendors)")
                GagStatTile(title: "Total Outlets", value: "\(stats.totalOutlets)")
            }
            HStack(spacing: GagShapes.spacingM) {
                GagStatTile(title: "Total Orders", value: "\(stats.totalOrders)")
                GagStatTile(title: "Active Orders", value: "\(stats.activeOrders)")
                GagStatTile(title: "Completed", value: "\(stats.completedOrders)")
            }
            HStack(spacing: GagShapes.spacingM) {
                GagStatTile(title: "Revenue", value: Formatters.price(stats.revenue))
                GagStatTile(title: "Orders Today", value: "\(stats.ordersToday)")
                GagStatTile(title: "Revenue Today", value: Formatters.price(stats.revenueToday))
            }
        }
    }

    private func outletsSection(_ outlets: [Outlet], viewModel: AdminDashboardViewModel) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            Text("Manage Outlets")
                .font(GagTypography.titleSmall)
                .foregroundStyle(GagColors.onSurface)
            ForEach(outlets) { outlet in
                HStack(spacing: GagShapes.spacingM) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(outlet.name)
                            .font(GagTypography.bodyMedium)
                            .foregroundStyle(GagColors.onSurface)
                        Text(outlet.location.building.isEmpty ? (outlet.isActive ? "Active" : "Inactive") : outlet.location.building)
                            .font(GagTypography.labelSmall)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                    }
                    Spacer()
                    if viewModel.togglingOutletId == outlet.id {
                        ProgressView().tint(GagColors.brandOrange)
                    } else {
                        Toggle("", isOn: Binding(
                            get: { outlet.isOpen },
                            set: { newValue in Task { await viewModel.toggleOutlet(outlet, isOpen: newValue) } }
                        ))
                        .labelsHidden()
                        .tint(GagColors.success)
                    }
                }
                .padding(GagShapes.spacingM)
                .background(GagColors.surface)
                .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
            }
        }
    }
}

#Preview {
    AdminFlow()
        .environment(AppState())
}
