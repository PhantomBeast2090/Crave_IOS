import SwiftUI

/// Corner radii, page padding, and shape helpers matching Android `Shape.kt` / `Spacing.kt`.
nonisolated enum GagShapes {
    static let radiusSmall: CGFloat = 4
    static let radiusMedium: CGFloat = 10
    static let radiusControl: CGFloat = 12
    static let radiusLarge: CGFloat = 14
    static let radiusButton: CGFloat = 16
    static let radiusXLarge: CGFloat = 16
    static let radiusBrutal: CGFloat = 18
    static let radiusCard: CGFloat = 20
    static let radiusXXLarge: CGFloat = 24
    static let radiusLargeCard: CGFloat = 24
    static let radiusExtraLarge28: CGFloat = 28
    static let radiusSheet: CGFloat = 28
    static let radiusFloatingNav: CGFloat = 30
    static let radiusPill: CGFloat = 999

    /// Page horizontal gutter (`CravePagePadding = 17.dp` on Android).
    static let pagePadding: CGFloat = 17

    /// Standard spacing scale (Android uses 4pt grid).
    static let spacingXS: CGFloat = 4
    static let spacingS: CGFloat = 8
    static let spacingM: CGFloat = 12
    static let spacingL: CGFloat = 16
    static let spacingContent: CGFloat = 20
    static let spacingXL: CGFloat = 24
    static let spacingXXL: CGFloat = 32

    static func cornerRadius(_ radius: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }
}
