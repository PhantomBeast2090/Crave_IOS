import SwiftUI

/// Student main flow — TabView root with per-tab navigation stacks.
/// Tabs mirror Android's Orbit bottom nav exactly: Discover · Explore ·
/// Orders · Cart · Profile. Favorites and Notifications are secondary
/// destinations (Profile / Home toolbar), as on Android, so iOS never
/// overflows into a "More" tab.
struct StudentFlow: View {
    @Environment(AppState.self) private var appState
    @State private var selection = 0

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
                .tag(3)

            NavigationStack { ProfileView() }
                .tabItem { Label("Profile", systemImage: "person") }
                .tag(4)
        }
        .tint(GagColors.brandOrange)
    }
}

#Preview {
    StudentFlow()
        .environment(AppState())
}
