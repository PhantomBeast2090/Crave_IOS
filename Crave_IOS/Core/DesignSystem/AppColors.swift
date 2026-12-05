import SwiftUI
import UIKit

// =============================================================================
// Color palette ported 1:1 from the Android app (core/ui/theme/Color.kt).
// Static colors are fixed hex values; adaptive colors switch with dark/light.
// =============================================================================

nonisolated extension Color {
    /// Initialize from a 0xRRGGBB hex value.
    init(hex: UInt, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }

    /// Initialize with separate light/dark hex values that adapt to the trait collection.
    init(light: UInt, dark: UInt) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
    }
}

nonisolated extension UIColor {
    convenience init(hex: UInt, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

/// Central colour catalogue for Crave (Paper + Ink Neo-Brutalist palette).
nonisolated enum GagColors {
    // ─── Brand & Accents ──────────────────────────────────────────
    static let brandOrange = Color(hex: 0xFF5C35)
    static let brandOrangeLight = Color(hex: 0xFF7D5C)
    static let brandOrangeDark = Color(hex: 0xD94120)
    static let brandOrangeContainer = Color(light: 0xFFE3DC, dark: 0x3D1C14)
    static let onBrandOrangeContainer = Color(light: 0x1C1B1A, dark: 0xFFFDF9)

    static let amber = Color(hex: 0xF5A400)
    static let amberLight = Color(hex: 0xFFD44F)
    static let amberDark = Color(hex: 0xD98A00)

    // ─── Paper + Ink Neo-Brutalist Core ───────────────────────────
    static let paper = Color(hex: 0xF5F1EA)
    static let paperDeep = Color(hex: 0xE9E1D5)
    static let ink = Color(light: 0x1C1B1A, dark: 0xF5F1EA)
    static let inkFixed = Color(hex: 0x1C1B1A)
    static let craveChartreuse = Color(hex: 0xD8FF44)
    static let craveLavender = Color(hex: 0xC5B5FF)
    static let craveAqua = Color(hex: 0x8FE8DD)
    static let craveSun = Color(hex: 0xFFD44F)
    static let craveRedSoft = Color(hex: 0xFFE3E0)
    static let marketSunset = Color(hex: 0x2D1622)
    static let nightLanternGlow = Color(hex: 0xFF9F1C)
    static let craveTones: [Color] = [
        brandOrange,
        craveChartreuse,
        craveLavender,
        craveAqua,
        craveSun
    ]

    /// Maps an optional backend `stall_accent` key to a Stitch Paper+Ink market tint.
    static func stallAccent(named name: String?, fallbackIndex: Int = 0) -> Color {
        switch name?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "orange": return brandOrange
        case "chartreuse": return craveChartreuse
        case "lavender": return craveLavender
        case "aqua": return craveAqua
        case "sun": return craveSun
        default:
            let safeIndex = abs(fallbackIndex) % craveTones.count
            return craveTones[safeIndex]
        }
    }

    // ─── Adaptive surfaces (Day Market Paper vs Night Market Espresso) ───
    static let background = Color(light: 0xE9E1D5, dark: 0x000000)
    static let surface = Color(light: 0xFFFDF9, dark: 0x141416)
    static let surfacePrimary = surface
    static let surfaceElevated = Color(light: 0xFFFFFF, dark: 0x1D1D20)
    static let surfaceSubtle = Color(light: 0xDFD5C5, dark: 0x19191C)
    static let surfaceVariant = Color(light: 0xDFD5C5, dark: 0x1C1C1E)
    static let surfaceHighest = Color(light: 0xD4C8B6, dark: 0x262629)
    static let outline = Color(light: 0xC9BEB0, dark: 0x2C2C2E)
    static let outlineVariant = Color(light: 0xDFD5C5, dark: 0x1F1F22)

    /// Subtle translucent rim used for hairline dividers.
    static let hairline = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 1.0, alpha: 0.11)
            : UIColor(hex: 0x1C1B1A, alpha: 0.08)
    })

    /// Crisp Paper + Ink border paired with Soft-Depth elevation shadows.
    static let cardBorder = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: 0xF5F1EA, alpha: 0.48)
            : UIColor(hex: 0x1C1B1A, alpha: 1.0)
    })

    /// Warm espresso ambient shadow base (light) / deep black shadow (dark).
    static let shadowWarm = Color(light: 0x261B12, dark: 0x000000)

    // ─── Adaptive text ────────────────────────────────────────────
    static let onBackground = Color(light: 0x1C1B1A, dark: 0xF5F1EA)
    static let onSurface = Color(light: 0x1C1B1A, dark: 0xF5F1EA)
    static let onSurfaceVariant = Color(light: 0x57534E, dark: 0xA1A1AA)
    static let onSurfaceDim = Color(light: 0x78716C, dark: 0x71717A)

    // ─── Semantic ─────────────────────────────────────────────────
    static let success = Color(light: 0x4E8A1E, dark: 0x7BD13A)
    static let successContainer = Color(light: 0xE8F7B8, dark: 0x1B2B10)
    static let error = Color(light: 0xC92A2A, dark: 0xFF6B6B)
    static let errorContainer = Color(light: 0xFFE3E0, dark: 0x331414)
    static let warning = Color(light: 0xD98A00, dark: 0xFFB020)
    static let warningContainer = Color(light: 0xFFF2CC, dark: 0x332408)
    static let info = Color(light: 0x6C5CE7, dark: 0x9A8CFF)

    // ─── Order status (Android CraveStateBadge parity) ──────────
    static let statusCreated = Color(hex: 0x8A8580)
    static let statusPlaced = Color(light: 0x6C5CE7, dark: 0x9A8CFF)
    static let statusAccepted = Color(light: 0x8E7BE8, dark: 0xB4A4FF)
    static let statusPreparing = Color(light: 0xE09A00, dark: 0xFFB627)
    static let statusReady = Color(light: 0x4E8A1E, dark: 0x7BD13A)
    static let statusPickedUp = Color(hex: 0x77716B)
    static let statusCancelled = Color(light: 0xC92A2A, dark: 0xFF6B6B)
    static let statusRejected = Color(light: 0xC92A2A, dark: 0xFF6B6B)
    static let statusExpired = Color(hex: 0x8A8580)
    static let statusRefunded = Color(light: 0x0E7490, dark: 0x38BDF8)

    // ─── Pickup slots (adaptive) ────────────────────────────────
    static let slotAvailable = Color(light: 0x4E8A1E, dark: 0x7BD13A)
    static let slotLimited = Color(light: 0xD98A00, dark: 0xFFB020)
    static let slotFull = Color(light: 0xC92A2A, dark: 0xFF6B6B)

    // ─── Food categories ──────────────────────────────────────────
    static let categoryMeals = Color(hex: 0xFF5C35)
    static let categoryFastFood = Color(hex: 0xFFD44F)
    static let categoryBeverages = Color(hex: 0x8FE8DD)
    static let categoryPizza = Color(hex: 0xC5B5FF)
    static let categorySnacks = Color(hex: 0xD8FF44)
    static let categoryChinese = Color(hex: 0x6C5CE7)
    static let categoryDesserts = Color(hex: 0xFF7D5C)

    // ─── Veg / non-veg (adaptive; always paired with shape/label) ─
    static let vegGreen = Color(light: 0x3F9B2B, dark: 0x5CC944)
    static let nonVegRed = Color(light: 0xC92A2A, dark: 0xFF6B6B)

    // ─── Gradients ────────────────────────────────────────────────
    static let gradientStart = Color(hex: 0xFF5C35)
    static let gradientEnd = Color(hex: 0xD94120)
    static let gradientDarkStart = Color(hex: 0x141312)
    static let gradientDarkEnd = Color(hex: 0x241B17)

    // ─── Unified legacy Crave aliases (now Paper + Ink) ───────────
    static var craveBackground: Color { background }
    static var craveSurface: Color { surface }
    static var craveSurfaceVariant: Color { surfaceVariant }
    static var craveInk: Color { ink }
    static var craveMuted: Color { onSurfaceVariant }
    static var cravePrimary: Color { brandOrange }
    static var cravePrimaryContainer: Color { brandOrangeContainer }
    static let craveOnPrimary = Color(hex: 0xFFFDF9)
    static var craveAccent: Color { brandOrange }
    static var craveDeepRed: Color { brandOrangeDark }

    // ─── Overlays & chrome ────────────────────────────────────────
    static let cardOverlayDark = Color(hex: 0x000000, opacity: 0.78)
    static let cardOverlayLight = Color(hex: 0xFFFFFF, opacity: 0.1)
    static var bottomNavBackground: Color { surface }
    static var bottomNavBorder: Color { ink }
}
