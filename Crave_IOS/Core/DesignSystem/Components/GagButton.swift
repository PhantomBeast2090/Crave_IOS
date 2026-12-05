import SwiftUI

/// Primary/secondary/ghost button used across the app.
struct GagButton: View {
    enum Style {
        case primary
        case secondary
        case ghost
        case danger

        var background: Color {
            switch self {
            case .primary: return GagColors.brandOrange
            case .secondary: return GagColors.surfaceElevated
            case .ghost: return .clear
            case .danger: return GagColors.error
            }
        }

        var foreground: Color {
            switch self {
            case .primary: return Color(hex: 0xFFFDF9)
            case .secondary: return GagColors.onSurface
            case .ghost: return GagColors.brandOrange
            case .danger: return Color(hex: 0xFFFDF9)
            }
        }

        var shadowTint: Color? {
            switch self {
            case .primary: return GagColors.brandOrange
            case .danger: return GagColors.error
            case .secondary: return GagColors.shadowWarm
            case .ghost: return nil
            }
        }

        var elevation: CraveElevationLevel {
            switch self {
            case .primary, .danger: return .level2
            case .secondary: return .level1
            case .ghost: return .level0
            }
        }
    }

    let title: String
    var style: Style = .primary
    var isLoading = false
    var isEnabled = true
    /// UI-test hook. Nil by default — never affects production behavior.
    var accessibilityIdentifier: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: GagShapes.spacingS) {
                if isLoading {
                    ProgressView()
                        .tint(style.foreground)
                } else {
                    Text(title)
                        .font(GagTypography.labelLarge)
                }
            }
            .foregroundStyle(style.foreground)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background {
                if style == .primary {
                    LinearGradient(
                        colors: [GagColors.brandOrangeLight.opacity(0.25), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .background(style.background)
                } else {
                    style.background
                }
            }
            .clipShape(GagShapes.cornerRadius(GagShapes.radiusButton))
            .overlay {
                if style == .secondary {
                    GagShapes.cornerRadius(GagShapes.radiusButton)
                        .strokeBorder(GagColors.cardBorder, lineWidth: 1.5)
                } else if style == .primary || style == .danger {
                    GagShapes.cornerRadius(GagShapes.radiusButton)
                        .strokeBorder(GagColors.cardBorder, lineWidth: 1.5)
                }
            }
            .craveElevation(isEnabled ? style.elevation : .level0, tint: style.shadowTint)
        }
        .buttonStyle(CraveTactileButtonStyle(pressedScale: 0.97))
        .modifier(AccessibilityIdentifierModifier(id: accessibilityIdentifier))
        .opacity((isEnabled && !isLoading) ? 1 : 0.62)
        .disabled(!isEnabled || isLoading)
    }
}

/// Applies an accessibility identifier only when one is provided, so default
/// label-derived accessibility is never disturbed.
struct AccessibilityIdentifierModifier: ViewModifier {
    let id: String?
    func body(content: Content) -> some View {
        if let id {
            content.accessibilityIdentifier(id)
        } else {
            content
        }
    }
}

#Preview {
    VStack(spacing: 16) {
        GagButton(title: "Continue", action: {})
        GagButton(title: "Secondary", style: .secondary, action: {})
        GagButton(title: "Loading", isLoading: true, action: {})
        GagButton(title: "Danger", style: .danger, action: {})
    }
    .padding()
}
