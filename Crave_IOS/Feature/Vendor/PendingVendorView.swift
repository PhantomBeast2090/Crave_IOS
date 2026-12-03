import SwiftUI

/// Gate shown for Android's `PENDING_VENDOR` role. The profile remains
/// authenticated, but no vendor data or privileged actions are exposed until
/// an administrator changes the server-side role to VENDOR.
///
/// Matches Android's `VendorPendingScreen`: no navigation chrome, an
/// hourglass that breathes gently, the review copy, and a one-tap logout.
/// The pulse is disabled when Reduce Motion is on.
struct PendingVendorView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isRefreshing = false
    @State private var isLoggingOut = false
    @State private var isPulsing = false
    @State private var statusFeedback: String?

    var body: some View {
        ScrollView {
            VStack(spacing: GagShapes.spacingXL) {
                HStack {
                    CraveBrandMark(scale: 0.95)
                    Spacer()
                    CraveSticker(text: "PENDING APPROVAL", tint: GagColors.craveSun)
                }
                .padding(.top, GagShapes.spacingL)

                CraveBrutalCard(padding: GagShapes.spacingXL) {
                    VStack(spacing: GagShapes.spacingL) {
                        CraveBlob(systemImage: "hourglass", tint: GagColors.craveSun, size: 92)
                            .scaleEffect(isPulsing ? 1.07 : 1)
                            .animation(
                                reduceMotion
                                    ? nil
                                    : .easeInOut(duration: 1.2).repeatForever(autoreverses: true),
                                value: isPulsing
                            )
                            .onAppear {
                                guard !reduceMotion else { return }
                                isPulsing = true
                            }

                        VStack(spacing: GagShapes.spacingS) {
                            Text("VENDOR APPLICATION")
                                .font(GagTypography.eyebrow)
                                .tracking(1.2)
                                .foregroundStyle(GagColors.onSurfaceVariant)

                            Text("Application Under Review")
                                .font(GagTypography.displaySmall)
                                .foregroundStyle(GagColors.onSurface)
                                .multilineTextAlignment(.center)

                            Text("Your vendor account is pending approval.")
                                .font(GagTypography.bodyLarge)
                                .foregroundStyle(GagColors.onSurfaceVariant)
                                .multilineTextAlignment(.center)
                        }

                        CravePanel(
                            background: GagColors.surfaceVariant,
                            borderColor: GagColors.ink,
                            cornerRadius: GagShapes.radiusLarge,
                            padding: GagShapes.spacingM
                        ) {
                            Text(
                                "Our campus admin team will review your application and grant access once approved. "
                                    + "You'll be able to manage your outlets, menus, and orders after approval."
                            )
                            .font(GagTypography.bodyMedium)
                            .foregroundStyle(GagColors.onSurface)
                            .multilineTextAlignment(.center)
                        }

                        if let statusFeedback {
                            Text(statusFeedback)
                                .font(GagTypography.labelMedium)
                                .foregroundStyle(GagColors.onSurfaceVariant)
                                .multilineTextAlignment(.center)
                        }

                        GagButton(
                            title: "Check Approval Status",
                            style: .primary,
                            isLoading: isRefreshing,
                            isEnabled: !isRefreshing && !isLoggingOut,
                            accessibilityIdentifier: "pendingVendorRefreshStatus",
                            action: { Task { await refreshStatus() } }
                        )
                    }
                    .frame(maxWidth: .infinity)
                }

                GagButton(
                    title: "Log Out",
                    style: .secondary,
                    isLoading: isLoggingOut,
                    isEnabled: !isLoggingOut && !isRefreshing,
                    accessibilityIdentifier: "pendingVendorSignOut",
                    action: {
                        guard !isLoggingOut else { return }
                        isLoggingOut = true
                        Task {
                            await appState.signOut()
                            isLoggingOut = false
                        }
                    }
                )
            }
            .padding(.horizontal, GagShapes.pagePadding)
            .padding(.bottom, GagShapes.spacingXL)
        }
        .background(GagColors.background.ignoresSafeArea())
    }

    @MainActor
    private func refreshStatus() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        statusFeedback = nil
        defer { isRefreshing = false }

        do {
            let role = try await appState.refreshUserRole()
            if role == .pendingVendor {
                statusFeedback = "Still pending admin approval. Please check back later."
            }
        } catch {
            statusFeedback = error.localizedDescription
        }
    }
}

#Preview {
    PendingVendorView()
        .environment(AppState())
}
