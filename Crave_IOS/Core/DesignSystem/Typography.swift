import SwiftUI

/// Typography scale ported from Android (`core/ui/theme/Typography.kt`),
/// backed by `Space Grotesk` and `DM Mono` with Dynamic Type scaling.
nonisolated enum GagTypography {
    // Brand expressive display (Orbit — Campus Street Market headers)
    static let brandDisplay = CraveFonts.orbitScaled(size: 28, relativeTo: .title)
    static let brandCompact = CraveFonts.orbitScaled(size: 20, relativeTo: .title3)

    // Display (Space Grotesk Bold / ExtraBold)
    static let displayLarge = CraveFonts.grotesk(size: 36, weight: .heavy, relativeTo: .largeTitle)
    static let displayMedium = CraveFonts.grotesk(size: 30, weight: .bold, relativeTo: .title)
    static let displaySmall = CraveFonts.grotesk(size: 24, weight: .bold, relativeTo: .title2)

    // Titles (Space Grotesk)
    static let titleLarge = CraveFonts.grotesk(size: 20, weight: .bold, relativeTo: .title2)
    static let titleMedium = CraveFonts.grotesk(size: 16, weight: .semibold, relativeTo: .headline)
    static let titleSmall = CraveFonts.grotesk(size: 14, weight: .semibold, relativeTo: .callout)

    // Body (Space Grotesk)
    static let bodyLarge = CraveFonts.grotesk(size: 16, weight: .regular, relativeTo: .callout)
    static let bodyMedium = CraveFonts.grotesk(size: 14, weight: .regular, relativeTo: .subheadline)
    static let bodySmall = CraveFonts.grotesk(size: 12, weight: .regular, relativeTo: .caption)

    // Labels (Space Grotesk)
    static let labelLarge = CraveFonts.grotesk(size: 13, weight: .semibold, relativeTo: .subheadline)
    static let labelMedium = CraveFonts.grotesk(size: 12, weight: .medium, relativeTo: .caption)
    static let labelSmall = CraveFonts.grotesk(size: 11, weight: .medium, relativeTo: .caption2)

    // Editorial Technical Styles (DM Mono)
    static let eyebrow = CraveFonts.mono(size: 10, medium: true, relativeTo: .caption2)
    static let mono = CraveFonts.mono(size: 13, medium: true, relativeTo: .caption)
}
