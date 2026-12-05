import SwiftUI

// =============================================================================
// CraveElevation — Centralised Two-Part Soft-Depth Elevation System
// Evolves Crave away from outline-first stickers into a 4-layer marketplace:
//   Level 0 Grounded  -> Backgrounds & static containers (no shadow)
//   Level 1 Surface   -> Food cards, outlet cards, panels (contact + warm ambient)
//   Level 2 Raised    -> Search bar, hero banners, prominent CTAs
//   Level 3 Floating  -> Sticky controls, floating cart tray, jump pills
//   Level 4 Active    -> Tactile pressed / lifted interaction states
// =============================================================================

nonisolated enum CraveElevationLevel: Int, CaseIterable, Sendable {
    case level0 = 0
    case level1 = 1
    case level2 = 2
    case level3 = 3
    case level4 = 4

    var contactRadius: CGFloat {
        switch self {
        case .level0: return 0
        case .level1: return 2.5
        case .level2: return 4
        case .level3: return 6
        case .level4: return 2
        }
    }

    var contactY: CGFloat {
        switch self {
        case .level0: return 0
        case .level1: return 1
        case .level2: return 2
        case .level3: return 3
        case .level4: return 1
        }
    }

    var contactOpacity: Double {
        switch self {
        case .level0: return 0
        case .level1: return 0.055
        case .level2: return 0.07
        case .level3: return 0.095
        case .level4: return 0.08
        }
    }

    var ambientRadius: CGFloat {
        switch self {
        case .level0: return 0
        case .level1: return 12
        case .level2: return 17
        case .level3: return 28
        case .level4: return 8
        }
    }

    var ambientY: CGFloat {
        switch self {
        case .level0: return 0
        case .level1: return 4
        case .level2: return 7
        case .level3: return 11
        case .level4: return 2
        }
    }

    var ambientOpacity: Double {
        switch self {
        case .level0: return 0
        case .level1: return 0.095
        case .level2: return 0.135
        case .level3: return 0.18
        case .level4: return 0.10
        }
    }
}

// MARK: - Elevation & Layered Surface Modifiers

private struct CraveElevationModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let level: CraveElevationLevel
    var shadowTint: Color?

    func body(content: Content) -> some View {
        if level == .level0 {
            content
        } else {
            let base = shadowTint ?? GagColors.shadowWarm
            let factor = colorScheme == .dark ? 1.45 : 1.0
            content
                .shadow(
                    color: base.opacity(min(level.contactOpacity * factor, 0.25)),
                    radius: level.contactRadius,
                    x: 0,
                    y: level.contactY
                )
                .shadow(
                    color: base.opacity(min(level.ambientOpacity * factor, 0.35)),
                    radius: level.ambientRadius,
                    x: 0,
                    y: level.ambientY
                )
        }
    }
}

private struct CraveSurfaceModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let level: CraveElevationLevel
    let radius: CGFloat
    let fill: Color
    let borderColor: Color?
    let borderWidth: CGFloat

    func body(content: Content) -> some View {
        let resolvedBorder = borderColor ?? GagColors.cardBorder
        content
            .background(fill)
            .clipShape(GagShapes.cornerRadius(radius))
            .overlay {
                if borderWidth > 0 {
                    GagShapes.cornerRadius(radius)
                        .strokeBorder(resolvedBorder, lineWidth: borderWidth)
                }
            }
            .craveElevation(level)
    }
}

private struct CraveFloatingMaterialModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let radius: CGFloat

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(GagColors.surfaceElevated.opacity(colorScheme == .dark ? 0.62 : 0.72))
                }
            }
            .clipShape(GagShapes.cornerRadius(radius))
            .overlay(alignment: .top) {
                if radius == 0 {
                    Rectangle()
                        .fill(GagColors.cardBorder)
                        .frame(height: 1.25)
                }
            }
            .overlay(alignment: .bottom) {
                if radius == 0 {
                    Rectangle()
                        .fill(GagColors.cardBorder)
                        .frame(height: 1.25)
                }
            }
            .overlay {
                if radius > 0 {
                    GagShapes.cornerRadius(radius)
                        .strokeBorder(GagColors.cardBorder, lineWidth: 1.5)
                }
            }
            .craveElevation(.level3)
    }
}

/// Reusable crisp-bordered tonal filter pill with Soft-Depth elevation.
struct CraveSoftChip: View {
    let label: String
    let isSelected: Bool
    var systemImage: String? = nil
    var identifier: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11, weight: .bold))
                }
                Text(label)
                    .font(GagTypography.labelMedium)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color(hex: 0xFFFDF9) : GagColors.onSurface)
            .padding(.horizontal, GagShapes.spacingM)
            .frame(height: 36)
            .background(isSelected ? GagColors.brandOrange : GagColors.surfaceElevated)
            .clipShape(Capsule())
            .overlay(
                Capsule().strokeBorder(
                    GagColors.cardBorder,
                    lineWidth: isSelected ? 1.5 : 1.25
                )
            )
            .craveElevation(isSelected ? .level2 : .level1, tint: isSelected ? GagColors.brandOrange : nil)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(CraveTactileButtonStyle())
        .modifier(AccessibilityIdentifierModifier(id: identifier))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension View {
    func craveElevation(_ level: CraveElevationLevel, tint: Color? = nil) -> some View {
        modifier(CraveElevationModifier(level: level, shadowTint: tint))
    }

    func craveSurface(
        level: CraveElevationLevel = .level1,
        radius: CGFloat = GagShapes.radiusCard,
        fill: Color = GagColors.surfacePrimary,
        borderColor: Color? = nil,
        borderWidth: CGFloat = 1.5
    ) -> some View {
        modifier(
            CraveSurfaceModifier(
                level: level,
                radius: radius,
                fill: fill,
                borderColor: borderColor,
                borderWidth: borderWidth
            )
        )
    }

    func craveFloatingMaterial(radius: CGFloat = GagShapes.radiusLargeCard) -> some View {
        modifier(CraveFloatingMaterialModifier(radius: radius))
    }
}
