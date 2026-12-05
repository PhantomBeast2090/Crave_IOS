import SwiftUI

// =============================================================================
// Neo-Brutalist "Paper + Ink" Design Primitives
// Direct SwiftUI equivalents of Android `core/ui/component/CraveStyle.kt`.
// =============================================================================

/// Soft-depth elevated card preserving `CraveBrutalCard` call-site compatibility.
struct CraveBrutalCard<Content: View>: View {
    var background: Color = GagColors.surfacePrimary
    var borderColor: Color = GagColors.cardBorder
    var cornerRadius: CGFloat = GagShapes.radiusCard
    var shadowOffset: CGSize = .zero
    var padding: CGFloat = GagShapes.spacingL
    @ViewBuilder let content: () -> Content

    private var resolvedBorder: Color {
        borderColor == GagColors.ink ? GagColors.cardBorder : borderColor
    }

    var body: some View {
        content()
            .padding(padding)
            .craveSurface(
                level: .level1,
                radius: cornerRadius,
                fill: background,
                borderColor: resolvedBorder,
                borderWidth: 1.5
            )
    }
}

/// Crisp-bordered tonal surface panel with Soft-Depth elevation.
struct CravePanel<Content: View>: View {
    var background: Color = GagColors.surfacePrimary
    var borderColor: Color = GagColors.cardBorder
    var cornerRadius: CGFloat = GagShapes.radiusCard
    var padding: CGFloat = GagShapes.spacingL
    @ViewBuilder let content: () -> Content

    private var resolvedBorder: Color {
        borderColor == GagColors.ink ? GagColors.cardBorder : borderColor
    }

    var body: some View {
        content()
            .padding(padding)
            .craveSurface(
                level: .level1,
                radius: cornerRadius,
                fill: background,
                borderColor: resolvedBorder,
                borderWidth: 1.5
            )
    }
}

/// Editorial section heading: DM Mono uppercase eyebrow + Space Grotesk title
/// + optional trailing `"Action ↗"` button with a minimum 44pt hit target.
struct CraveHeading: View {
    let eyebrow: String?
    let title: String
    var actionTitle: String? = nil
    var onAction: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .bottom, spacing: GagShapes.spacingM) {
            VStack(alignment: .leading, spacing: 3) {
                if let eyebrow, !eyebrow.isEmpty {
                    Text(eyebrow.uppercased())
                        .font(GagTypography.eyebrow)
                        .tracking(1.2)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                }
                Text(title)
                    .font(GagTypography.displaySmall)
                    .foregroundStyle(GagColors.onBackground)
            }

            Spacer(minLength: 8)

            if let actionTitle, let onAction {
                Button(action: onAction) {
                    Text("\(actionTitle) ↗")
                        .font(GagTypography.labelLarge)
                        .foregroundStyle(GagColors.brandOrange)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Slightly tilted pill sticker badge with refined contact elevation.
struct CraveSticker: View {
    let text: String
    var tint: Color = GagColors.craveChartreuse
    var foreground: Color = GagColors.inkFixed
    var rotationDegrees: Double = -2

    var body: some View {
        Text(text.uppercased())
            .font(GagTypography.eyebrow)
            .tracking(1.1)
            .foregroundStyle(foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(tint)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(GagColors.inkFixed, lineWidth: 1.25)
            )
            .craveElevation(.level1)
            .rotationEffect(.degrees(rotationDegrees))
    }
}

/// Crisp-bordered, soft-elevated circular icon medallion (`CraveBlob`).
struct CraveBlob: View {
    let systemImage: String
    var tint: Color = GagColors.craveSun
    var foreground: Color = GagColors.inkFixed
    var size: CGFloat = 68

    var body: some View {
        ZStack {
            Circle()
                .fill(tint)
                .frame(width: size, height: size)
                .overlay(
                    Circle().strokeBorder(GagColors.inkFixed, lineWidth: 1.5)
                )
                .craveElevation(.level2, tint: tint)

            Image(systemName: systemImage)
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(foreground)
        }
        .rotationEffect(.degrees(-8))
        .accessibilityHidden(true)
    }
}

/// Glossy Crave wordmark with bitten "C", electric lime sparks, and underline swoop.
/// Automatically adapts between Orange+Lime (Day Market) and Cream+Orange+Lime (Night Market).
struct CraveBrandMark: View {
    var scale: CGFloat = 1.0

    var body: some View {
        Image("CraveWordmark")
            .resizable()
            .scaledToFit()
            .frame(height: 36 * scale)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Crave")
    }
}

/// Compact 5pt-radius status badge matching Android `CraveStateBadge`.
struct CraveStateBadge: View {
    let text: String
    var tint: Color
    var foreground: Color? = nil

    var body: some View {
        let fg = foreground ?? tint
        Text(text.uppercased())
            .font(GagTypography.eyebrow)
            .tracking(0.8)
            .foregroundStyle(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(tint.opacity(0.14))
            .clipShape(GagShapes.cornerRadius(5))
            .overlay(
                GagShapes.cornerRadius(5)
                    .stroke(fg.opacity(0.45), lineWidth: 1)
            )
    }
}
