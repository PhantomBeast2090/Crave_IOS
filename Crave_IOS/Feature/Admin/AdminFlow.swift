import SwiftUI

/// Campus Management shell — 5-tab console mirroring Android `ManagementShell`
/// (`Overview`, `Orders`, `Operations`, `Analytics`, `More`) backed by
/// `get_management_analytics` (017 + 019) and PostgREST admin queries.
struct AdminFlow: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel: AdminDashboardViewModel?
    @State private var selection = 0
    @State private var showSignOutConfirmation = false

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack {
                ManagementOverviewView(viewModel: viewModel, selectedTab: $selection)
                    .toolbar { signOutToolbar }
            }
            .tabItem { Label("Overview", systemImage: "square.grid.2x2") }
            .tag(0)

            NavigationStack {
                ManagementOrdersView()
                    .toolbar { signOutToolbar }
            }
            .tabItem { Label("Orders", systemImage: "list.bullet.rectangle") }
            .tag(1)

            NavigationStack {
                ManagementOperationsHubView()
                    .toolbar { signOutToolbar }
            }
            .tabItem { Label("Operations", systemImage: "wrench.and.screwdriver") }
            .tag(2)

            NavigationStack {
                ManagementAnalyticsView(viewModel: viewModel)
                    .toolbar { signOutToolbar }
            }
            .tabItem { Label("Analytics", systemImage: "chart.bar.xaxis") }
            .tag(3)

            NavigationStack {
                ManagementMoreHubView(dashboardViewModel: viewModel)
                    .toolbar { signOutToolbar }
            }
            .tabItem { Label("More", systemImage: "ellipsis.circle") }
            .tag(4)
        }
        .tint(GagColors.brandOrange)
        .task { await setupViewModel() }
        .confirmationDialog("Sign out of Crave?", isPresented: $showSignOutConfirmation, titleVisibility: .visible) {
            Button("Sign Out", role: .destructive) {
                Task { await appState.signOut() }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    @ToolbarContentBuilder
    private var signOutToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            HStack(spacing: GagShapes.spacingXS) {
                MarketThemeToggleButton()
                Button {
                    showSignOutConfirmation = true
                } label: {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                        .foregroundStyle(GagColors.error)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("Sign Out")
            }
        }
    }

    private func setupViewModel() async {
        guard viewModel == nil else { return }
        let vm = AdminDashboardViewModel(repository: appState.repository)
        self.viewModel = vm
        await vm.load()
    }
}
