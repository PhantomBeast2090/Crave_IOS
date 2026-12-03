import CoreText
import SwiftUI

/// Brand typeface wiring.
///
/// Bundles Android's editorial Neo-Brutalist fonts (`space_grotesk.ttf`,
/// `dm_mono_regular.ttf`, `dm_mono_medium.ttf`) alongside `Orbit-Regular.ttf`
/// (SIL OFL 1.1; `OFL.txt` ships in bundle and Settings -> About attributes it).
nonisolated enum CraveFonts {
    static let orbitName = "Orbit-Regular"
    static let spaceGroteskFamily = "Space Grotesk"
    static let dmMonoRegularName = "DMMono-Regular"
    static let dmMonoMediumName = "DMMono-Medium"

    private static let bundledFonts: [(name: String, ext: String)] = [
        ("Orbit-Regular", "ttf"),
        ("space_grotesk", "ttf"),
        ("dm_mono_regular", "ttf"),
        ("dm_mono_medium", "ttf")
    ]

    static func register() {
        for font in bundledFonts {
            guard let url = Bundle.main.url(forResource: font.name, withExtension: font.ext) else {
                print("⚠️ [Fonts] \(font.name).\(font.ext) missing from bundle")
                continue
            }
            var error: Unmanaged<CFError>?
            if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
                let cfError = error?.takeRetainedValue()
                // Ignore "already registered" errors (code 105 / kCTFontManagerErrorAlreadyRegistered).
                if let cfError, CFErrorGetCode(cfError) != 105 {
                    print("⚠️ [Fonts] \(font.name) registration failed: \(cfError)")
                }
            }
        }
    }

    /// Space Grotesk display/UI font honoring Dynamic Type.
    static func grotesk(
        size: CGFloat,
        weight: Font.Weight = .regular,
        relativeTo style: Font.TextStyle = .body
    ) -> Font {
        Font.custom(spaceGroteskFamily, size: size, relativeTo: style).weight(weight)
    }

    /// DM Mono technical/eyebrow font honoring Dynamic Type.
    static func mono(
        size: CGFloat,
        medium: Bool = false,
        relativeTo style: Font.TextStyle = .caption
    ) -> Font {
        Font.custom(medium ? dmMonoMediumName : dmMonoRegularName, size: size, relativeTo: style)
    }

    /// Display font at an explicit size. Sizes here are design sizes; prefer
    /// `orbitScaled` where the text must grow with Dynamic Type.
    static func orbit(size: CGFloat) -> Font {
        Font.custom(orbitName, size: size)
    }

    /// Display font honoring Dynamic Type via a scaled metric.
    static func orbitScaled(size: CGFloat, relativeTo style: Font.TextStyle = .title2) -> Font {
        Font.custom(orbitName, size: size, relativeTo: style)
    }
}
