import SwiftUI

/// Student main flow — TabView root with per-tab navigation stacks.
/// Tabs mirror Android's Orbit bottom nav exactly: Discover · Explore ·
/// Orders · Cart · Profile. Favorites and Notifications are secondary
/// destinations (Profile / Home toolbar), as on Android, so iOS never
/// overflows into a "More" tab.
struct StudentFlow: View {
    @Environment(AppState.self) private var appState
    @State private var selection = 0
    @State private var cartBadgeCount = 0
    @State private var deepLinkSheet: DeepLinkRoute?

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { HomeView() }
                .tabItem { Label("Discover", systemImage: "house") }
                .tag(0)

            NavigationStack { ExploreView() }
                .tabItem { Label("Explore", systemImage: "safari") }
                .tag(1)

            NavigationStack { OrderHistoryView() }
                .tabItem { Label("Orders", systemImage: "receipt") }
                .tag(2)

            NavigationStack { CartView() }
                .tabItem { Label("Cart", systemImage: "cart") }
                .badge(cartBadgeCount)
                .tag(3)

            NavigationStack { ProfileView() }
                .tabItem { Label("Profile", systemImage: "person") }
                .tag(4)
        }
        .tint(GagColors.brandOrange)
        .sensoryFeedback(.selection, trigger: selection)
        .task {
            for await cart in appState.repository.cart.observeCart() {
                cartBadgeCount = cart?.totalItems ?? 0
            }
        }
        .onAppear { routePendingDeepLink() }
        .onChange(of: appState.pendingDeepLink) { _, _ in
            routePendingDeepLink()
        }
        .sheet(item: $deepLinkSheet) { route in
            NavigationStack {
                switch route {
                case .order(let orderId):
                    OrderDetailView(orderId: orderId)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button("Close") { deepLinkSheet = nil }
                            }
                        }
                case .ticket(let ticketId):
                    StudentTicketDetailView(ticketId: ticketId)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button("Close") { deepLinkSheet = nil }
                            }
                        }
                }
            }
        }
    }

    private func routePendingDeepLink() {
        guard let route = appState.consumeDeepLink() else { return }
        if case .order = route {
            selection = 2
        }
        deepLinkSheet = route
    }
}

#Preview {
    StudentFlow()
        .environment(AppState())
}
