import SwiftUI

/// Gate shown for Android's PENDING_VENDOR role. The profile remains
/// authenticated, but no vendor data or privileged actions are exposed until
/// an administrator changes the server-side role to VENDOR.
struct PendingVendorView: View {
    @Environment(AppState.self) private var appState
    @State private var showingSignOut = false

    var body: some View {
        NavigationStack {
            VStack(spacing: GagShapes.spacingL) {
                Image(systemName: "clock.badge.checkmark")
                    .font(.system(size: 54, weight: .semibold))
                    .foregroundStyle(GagColors.brandOrange)
                    .accessibilityHidden(true)

                Text("Vendor application pending")
                    .font(GagTypography.titleLarge)
                    .foregroundStyle(GagColors.onBackground)
                    .multilineTextAlignment(.center)

                Text("Your vendor account is waiting for administrator approval. You can sign in again after your application is approved.")
                    .font(GagTypography.bodyMedium)
                    .foregroundStyle(GagColors.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, GagShapes.spacingL)

                GagButton(
                    title: "Sign Out",
                    isEnabled: true,
                    accessibilityIdentifier: "pendingVendorSignOut",
                    action: { showingSignOut = true }
                )
                .padding(.horizontal, GagShapes.spacingL)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppTheme.screenBackground)
            .navigationTitle("Application Status")
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog(
                "Sign out of Crave?",
                isPresented: $showingSignOut,
                titleVisibility: .visible
            ) {
                Button("Sign Out", role: .destructive) {
                    Task { await appState.signOut() }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }
}

#Preview {
    PendingVendorView()
        .environment(AppState())
}
