import SwiftUI

/// Vendor main flow — 5-tab bar (no OS "More" overflow) matching Android parity.
struct VendorFlow: View {
    @Environment(AppState.self) private var appState
    @State private var selection = 0
    @State private var showSignOutConfirmation = false

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { VendorDashboardView() }
                .tabItem { Label("Dashboard", systemImage: "square.grid.2x2") }
                .tag(0)

            NavigationStack { VendorOrdersView() }
                .tabItem { Label("Orders", systemImage: "list.bullet.rectangle") }
                .tag(1)

            NavigationStack { VendorMenuView() }
                .tabItem { Label("Menu", systemImage: "menucard") }
                .tag(2)

            NavigationStack { VendorScannerView() }
                .tabItem { Label("Scan", systemImage: "qrcode.viewfinder") }
                .tag(3)

            NavigationStack {
                List {
                    Section("Insights & Feedback") {
                        NavigationLink {
                            VendorAnalyticsView()
                        } label: { Label("Analytics", systemImage: "chart.bar") }
                        NavigationLink {
                            VendorReviewsView()
                        } label: { Label("Reviews", systemImage: "star.bubble") }
                    }
                    Section("Kitchen & Catalog") {
                        NavigationLink {
                            VendorOutletSettingsView(repository: appState.repository.vendorCatalog)
                        } label: { Label("Outlet Settings", systemImage: "storefront") }
                        NavigationLink {
                            VendorPickupSlotsView(repository: appState.repository.vendorCatalog)
                        } label: { Label("Pickup Slots", systemImage: "calendar.badge.clock") }
                        NavigationLink {
                            VendorInventoryView(repository: appState.repository.vendorCatalog)
                        } label: { Label("Inventory", systemImage: "shippingbox") }
                    }
                    Section("Account") {
                        NavigationLink {
                            VendorProfileView()
                        } label: { Label("Profile", systemImage: "person") }
                        NavigationLink {
                            SettingsView()
                        } label: { Label("App Settings", systemImage: "gearshape") }
                    }
                    Section {
                        Button("Sign Out", role: .destructive) { showSignOutConfirmation = true }
                    }
                }
                .scrollContentBackground(.hidden)
                .background(GagColors.background.ignoresSafeArea())
                .navigationTitle("More")
                .confirmationDialog("Sign out of Crave?", isPresented: $showSignOutConfirmation, titleVisibility: .visible) {
                    Button("Sign Out", role: .destructive) {
                        Task { await appState.signOut() }
                    }
                    Button("Cancel", role: .cancel) {}
                }
            }
            .tabItem { Label("More", systemImage: "ellipsis.circle") }
            .tag(4)
        }
        .tint(GagColors.brandOrange)
    }
}

#Preview {
    VendorFlow()
        .environment(AppState())
}
