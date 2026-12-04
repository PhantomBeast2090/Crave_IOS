import SwiftUI

/// Standard loading / empty / error states + branded Paper+Ink skeletons.

/// Full-screen / inline branded loading state (used at splash + initial fetches).
struct GagLoadingView: View {
    var message: String = "Loading…"

    var body: some View {
        VStack(spacing: GagShapes.spacingM) {
            ZStack {
                Circle()
                    .fill(GagColors.brandOrangeContainer)
                    .frame(width: 56, height: 56)
                    .overlay(Circle().stroke(GagColors.ink, lineWidth: 1.5))
                ProgressView()
                    .tint(GagColors.brandOrange)
                    .scaleEffect(1.15)
            }
            Text(message)
                .font(GagTypography.labelLarge)
                .foregroundStyle(GagColors.onSurfaceVariant)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GagColors.background)
    }
}

/// Editorial Paper+Ink empty state with framed icon medallion + CTA.
struct GagEmptyView: View {
    let icon: String
    let title: String
    var message: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        CravePanel(padding: GagShapes.spacingXL) {
            VStack(spacing: GagShapes.spacingM) {
                ZStack {
                    Circle()
                        .fill(GagColors.surfaceVariant)
                        .frame(width: 68, height: 68)
                        .overlay(Circle().stroke(GagColors.ink, lineWidth: 1.5))
                    Image(systemName: icon)
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(GagColors.brandOrange)
                }

                Text(title)
                    .font(GagTypography.titleLarge)
                    .foregroundStyle(GagColors.onSurface)
                    .multilineTextAlignment(.center)

                if let message {
                    Text(message)
                        .font(GagTypography.bodyMedium)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                }

                if let actionTitle, let action {
                    GagButton(title: actionTitle, style: .primary, action: action)
                        .frame(maxWidth: 220)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

/// Editorial Paper+Ink error state with crisp retry action.
struct GagErrorView: View {
    let message: String
    var retryTitle: String = "Try Again"
    var onRetry: (() -> Void)? = nil

    var body: some View {
        CravePanel(padding: GagShapes.spacingXL) {
            VStack(spacing: GagShapes.spacingM) {
                ZStack {
                    Circle()
                        .fill(GagColors.errorContainer)
                        .frame(width: 68, height: 68)
                        .overlay(Circle().stroke(GagColors.error, lineWidth: 1.5))
                    Image(systemName: "wifi.exclamationmark")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(GagColors.error)
                }

                Text("Something went wrong")
                    .font(GagTypography.titleLarge)
                    .foregroundStyle(GagColors.onSurface)

                Text(message)
                    .font(GagTypography.bodyMedium)
                    .foregroundStyle(GagColors.onSurfaceVariant)
                    .multilineTextAlignment(.center)

                if let onRetry {
                    GagButton(title: retryTitle, style: .primary, action: onRetry)
                        .frame(maxWidth: 200)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

/// Branded Home screen skeleton preserving exact layout geometry without jarring shifts.
struct CraveHomeSkeletonView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingXL) {
            // Hero skeleton
            RoundedRectangle(cornerRadius: GagShapes.radiusXXLarge)
                .fill(GagColors.surfaceVariant)
                .frame(height: 184)
                .overlay(
                    RoundedRectangle(cornerRadius: GagShapes.radiusXXLarge)
                        .stroke(GagColors.outline, lineWidth: 1)
                )
                .craveShimmer()

            // Pictorial categories row skeleton
            HStack(spacing: GagShapes.spacingM) {
                ForEach(0..<4, id: \.self) { _ in
                    VStack(spacing: 8) {
                        Circle()
                            .fill(GagColors.surfaceVariant)
                            .frame(width: 70, height: 70)
                            .craveShimmer()
                        RoundedRectangle(cornerRadius: 6)
                            .fill(GagColors.surfaceVariant)
                            .frame(width: 56, height: 12)
                            .craveShimmer()
                    }
                }
                Spacer(minLength: 0)
            }

            // Outlet carousel skeleton
            HStack(spacing: GagShapes.spacingM) {
                ForEach(0..<2, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: GagShapes.radiusXLarge)
                        .fill(GagColors.surfaceVariant)
                        .frame(width: 210, height: 196)
                        .craveShimmer()
                }
                Spacer(minLength: 0)
            }

            // Dish list skeleton
            CraveDishSkeletonList(count: 3)
        }
    }
}

/// Reusable shimmer skeleton rows for Dish / Menu / Search feeds.
struct CraveDishSkeletonList: View {
    var count: Int = 4

    var body: some View {
        VStack(spacing: GagShapes.spacingM) {
            ForEach(0..<count, id: \.self) { _ in
                HStack(spacing: GagShapes.spacingM) {
                    RoundedRectangle(cornerRadius: GagShapes.radiusLarge)
                        .fill(GagColors.surfaceVariant)
                        .frame(width: 82, height: 82)
                        .craveShimmer()

                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(GagColors.surfaceVariant)
                            .frame(height: 16)
                            .frame(maxWidth: 180)
                            .craveShimmer()
                        RoundedRectangle(cornerRadius: 6)
                            .fill(GagColors.surfaceVariant)
                            .frame(height: 12)
                            .frame(maxWidth: 130)
                            .craveShimmer()
                        RoundedRectangle(cornerRadius: 6)
                            .fill(GagColors.surfaceVariant)
                            .frame(height: 14)
                            .frame(maxWidth: 85)
                            .craveShimmer()
                    }
                    Spacer()
                }
                .padding(GagShapes.spacingM)
                .background(GagColors.surface)
                .clipShape(GagShapes.cornerRadius(GagShapes.radiusXLarge))
                .overlay(
                    GagShapes.cornerRadius(GagShapes.radiusXLarge)
                        .stroke(GagColors.outline, lineWidth: 1)
                )
            }
        }
    }
}

/// Banner shown when the backend anon key hasn't been configured yet.
struct GagNotConfiguredBanner: View {
    var body: some View {
        HStack(alignment: .top, spacing: GagShapes.spacingS) {
            Image(systemName: "key.slash")
                .foregroundStyle(GagColors.amber)
            VStack(alignment: .leading, spacing: 2) {
                Text("Backend not configured")
                    .font(GagTypography.labelLarge)
                    .foregroundStyle(GagColors.onSurface)
                Text("Paste your Supabase anon key into Core/Config/Secrets.swift and rebuild.")
                    .font(GagTypography.labelMedium)
                    .foregroundStyle(GagColors.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(GagShapes.spacingM)
        .background(GagColors.surfaceVariant)
        .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
    }
}
