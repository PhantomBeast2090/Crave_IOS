import SwiftUI

// =============================================================================
// Neo-Brutalist "Paper + Ink" Design Primitives
// Direct SwiftUI equivalents of Android `core/ui/component/CraveStyle.kt`.
// =============================================================================

/// Elevated Neo-Brutalist card with a 2pt ink border and hard offset shadow.
struct CraveBrutalCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme

    var background: Color = GagColors.surface
    var borderColor: Color = GagColors.ink
    var cornerRadius: CGFloat = GagShapes.radiusBrutal
    var shadowOffset: CGSize = CGSize(width: 4, height: 5)
    var padding: CGFloat = GagShapes.spacingL
    @ViewBuilder let content: () -> Content

    private var hardShadowColor: Color {
        colorScheme == .dark ? Color.black.opacity(0.65) : GagColors.inkFixed
    }

    var body: some View {
        content()
            .padding(padding)
            .background(background)
            .clipShape(GagShapes.cornerRadius(cornerRadius))
            .overlay(
                GagShapes.cornerRadius(cornerRadius)
                    .stroke(borderColor, lineWidth: 2)
            )
            .background(
                GagShapes.cornerRadius(cornerRadius)
                    .fill(hardShadowColor)
                    .offset(shadowOffset)
            )
    }
}

/// Flat Paper+Ink surface panel with a 1pt outline stroke.
struct CravePanel<Content: View>: View {
    var background: Color = GagColors.surface
    var borderColor: Color = GagColors.outline
    var cornerRadius: CGFloat = GagShapes.radiusXLarge
    var padding: CGFloat = GagShapes.spacingL
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .background(background)
            .clipShape(GagShapes.cornerRadius(cornerRadius))
            .overlay(
                GagShapes.cornerRadius(cornerRadius)
                    .stroke(borderColor, lineWidth: 1)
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

/// Slightly tilted pill sticker tag matching Android `CraveSticker`.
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
                    .stroke(GagColors.inkFixed, lineWidth: 1.5)
            )
            .rotationEffect(.degrees(rotationDegrees))
    }
}

/// Tilted circular icon badge with 2pt ink border and hard shadow (`CraveBlob`).
struct CraveBlob: View {
    @Environment(\.colorScheme) private var colorScheme

    let systemImage: String
    var tint: Color = GagColors.craveSun
    var foreground: Color = GagColors.inkFixed
    var size: CGFloat = 68

    private var hardShadowColor: Color {
        colorScheme == .dark ? Color.black.opacity(0.65) : GagColors.inkFixed
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(hardShadowColor)
                .frame(width: size, height: size)
                .offset(x: 2, y: 3)

            Circle()
                .fill(tint)
                .frame(width: size, height: size)
                .overlay(
                    Circle().stroke(GagColors.inkFixed, lineWidth: 2)
                )

            Image(systemName: systemImage)
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(foreground)
        }
        .rotationEffect(.degrees(-10))
        .accessibilityHidden(true)
    }
}

/// Tilted orange square `"C"` + `"RAVE"` + orange `"✦"` matching `CraveBrandMark`.
struct CraveBrandMark: View {
    @Environment(\.colorScheme) private var colorScheme
    var scale: CGFloat = 1.0

    private var squareSize: CGFloat { 32 * scale }

    var body: some View {
        HStack(spacing: 6 * scale) {
            ZStack {
                RoundedRectangle(cornerRadius: 8 * scale, style: .continuous)
                    .fill(colorScheme == .dark ? Color.black.opacity(0.65) : GagColors.inkFixed)
                    .frame(width: squareSize, height: squareSize)
                    .offset(x: 2 * scale, y: 2.5 * scale)

                RoundedRectangle(cornerRadius: 8 * scale, style: .continuous)
                    .fill(GagColors.brandOrange)
                    .frame(width: squareSize, height: squareSize)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8 * scale, style: .continuous)
                            .stroke(GagColors.ink, lineWidth: 1.75)
                    )

                Text("C")
                    .font(CraveFonts.grotesk(size: 19 * scale, weight: .heavy, relativeTo: .title3))
                    .foregroundStyle(Color(hex: 0xFFFDF9))
            }
            .rotationEffect(.degrees(-8))

            HStack(spacing: 1.5 * scale) {
                Text("RAVE")
                    .font(CraveFonts.grotesk(size: 22 * scale, weight: .heavy, relativeTo: .title2))
                    .tracking(-0.8)
                    .foregroundStyle(GagColors.onBackground)

                Text("✦")
                    .font(.system(size: 13 * scale, weight: .bold))
                    .foregroundStyle(GagColors.brandOrange)
                    .baselineOffset(6 * scale)
            }
        }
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
