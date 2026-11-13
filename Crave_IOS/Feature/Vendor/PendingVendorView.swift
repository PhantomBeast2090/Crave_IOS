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

    @State private var isLoggingOut = false
    @State private var isPulsing = false

    var body: some View {
        VStack(spacing: GagShapes.spacingL) {
            ZStack {
                Circle()
                    .fill(GagColors.brandOrangeContainer)
                    .frame(width: 96, height: 96)

                Image(systemName: "hourglass")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(GagColors.brandOrange)
                    .accessibilityHidden(true)
            }
            .scaleEffect(isPulsing ? 1.08 : 1)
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

            Text("Application Under Review")
                .font(GagTypography.titleLarge)
                .foregroundStyle(GagColors.onBackground)
                .multilineTextAlignment(.center)

            Text("Your vendor account is pending approval.")
                .font(GagTypography.bodyLarge)
                .foregroundStyle(GagColors.onSurfaceVariant)
                .multilineTextAlignment(.center)

            Text(
                "Our team will review your application and grant access once approved. "
                    + "You'll be able to manage your outlets, menus, and orders after approval."
            )
            .font(GagTypography.bodyMedium)
            .foregroundStyle(GagColors.onSurfaceVariant)
            .multilineTextAlignment(.center)
            .padding(GagShapes.spacingL)
            .frame(maxWidth: .infinity)
            .background(GagColors.surfaceVariant)
            .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))

            Button {
                guard !isLoggingOut else { return }
                isLoggingOut = true
                Task {
                    await appState.signOut()
                    isLoggingOut = false
                }
            } label: {
                HStack(spacing: GagShapes.spacingS) {
                    if isLoggingOut {
                        ProgressView()
                    } else {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .font(.system(size: 16, weight: .semibold))
                    }
                    Text("Log Out")
                        .font(GagTypography.labelLarge)
                }
                .foregroundStyle(GagColors.onSurfaceVariant)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 52)
                .overlay(
                    GagShapes.cornerRadius(GagShapes.radiusLarge)
                        .stroke(GagColors.outline, lineWidth: 1)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isLoggingOut)
            .accessibilityIdentifier("pendingVendorSignOut")
            .padding(.top, GagShapes.spacingXL)
        }
        .padding(.horizontal, GagShapes.spacingXXL)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GagColors.background)
    }
}

#Preview {
    PendingVendorView()
        .environment(AppState())
}
