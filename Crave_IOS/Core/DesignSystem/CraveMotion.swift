import SwiftUI

// =============================================================================
// CraveMotion
// Centralized native SwiftUI motion design system, tactile button styles,
// scroll-linked depth/parallax effects, shimmer skeletons, and Reduce Motion
// fallbacks tailored for Crave's Paper + Ink identity.
// =============================================================================

nonisolated enum CraveMotion {
    // MARK: - Timing & Spring Curves

    /// Fast tactile press feedback (120–180 ms perceived settle).
    static let press = Animation.spring(response: 0.22, dampingFraction: 0.72)

    /// Card hover/press and micro-expansion (180–260 ms perceived settle).
    static let card = Animation.spring(response: 0.30, dampingFraction: 0.78)

    /// Category / segmented tab indicator slide (250–350 ms).
    static let category = Animation.spring(response: 0.34, dampingFraction: 0.80)

    /// Screen and structural panel transitions (300–450 ms).
    static let screen = Animation.easeInOut(duration: 0.36)

    /// Hero artwork entrance (500–800 ms).
    static let heroEntrance = Animation.spring(response: 0.58, dampingFraction: 0.82)

    /// Add-to-cart feedback bounce (250–400 ms).
    static let addToCart = Animation.spring(response: 0.32, dampingFraction: 0.65)

    /// Restrained ambient float loop (2–5 s).
    static let ambient = Animation.easeInOut(duration: 3.2).repeatForever(autoreverses: true)

    /// Quick state cross-fade fallback when Accessibility Reduce Motion is enabled.
    static let reducedFallback = Animation.easeInOut(duration: 0.15)

    /// Resolve an animation curve while honoring `accessibilityReduceMotion`.
    static func resolve(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }

    /// Resolve transitions cleanly (cross-fade/snap when Reduce Motion is enabled).
    static func resolveGentle(_ animation: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? reducedFallback : animation
    }
}

// MARK: - Tactile Button & Card Styles

/// Responsive spring press button style (0.96 scale + subtle dim) honoring Reduce Motion.
struct CraveTactileButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var pressedScale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? pressedScale : 1.0))
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(CraveMotion.resolve(CraveMotion.press, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

/// Touch-responsive subtle 3D depth tilt card style for editorial cards & hero promos.
struct CravePressTiltCardStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.975 : 1.0))
            .rotation3DEffect(
                .degrees(reduceMotion ? 0 : (configuration.isPressed ? 2.2 : 0)),
                axis: (x: 1, y: 0, z: 0),
                perspective: 0.55
            )
            .brightness(configuration.isPressed ? -0.02 : 0)
            .animation(CraveMotion.resolve(CraveMotion.card, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

// MARK: - Scroll-Linked Depth & Parallax Modifiers

private struct CraveScrollDepthModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let axis: Axis

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.scrollTransition(.interactive, axis: axis) { effect, phase in
                effect
                    .scaleEffect(phase.isIdentity ? 1.0 : 0.94)
                    .opacity(phase.isIdentity ? 1.0 : 0.84)
                    .rotation3DEffect(
                        .degrees(phase.value * (axis == .horizontal ? -4.5 : 2.5)),
                        axis: axis == .horizontal ? (x: 0, y: 1, z: 0) : (x: 1, y: 0, z: 0),
                        perspective: 0.7
                    )
            }
        }
    }
}

private struct CraveScrollParallaxModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let magnitude: CGFloat

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.visualEffect { view, proxy in
                let minY = proxy.frame(in: .scrollView).minY
                // Stretch & gently counter-translate hero photography without layout churn.
                let offset = max(-magnitude, min(magnitude, -minY * 0.22))
                let pullScale: CGFloat = minY > 0 ? 1.0 + min(minY / 600.0, 0.12) : 1.0
                return view
                    .offset(y: offset)
                    .scaleEffect(pullScale)
            }
        }
    }
}

private struct CraveStaggeredEntranceModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let index: Int
    let appeared: Bool

    func body(content: Content) -> some View {
        let clamped = min(max(index, 0), 6)
        let delay = Double(clamped) * 0.045
        content
            .opacity(appeared ? 1.0 : 0.0)
            .offset(y: reduceMotion ? 0 : (appeared ? 0 : 14))
            .animation(
                reduceMotion
                    ? CraveMotion.reducedFallback
                    : CraveMotion.heroEntrance.delay(delay),
                value: appeared
            )
    }
}

// MARK: - Branded Paper+Ink Shimmer Skeleton Modifier

struct CraveShimmerModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var phase: CGFloat = -0.8

    func body(content: Content) -> some View {
        if reduceMotion {
            content.opacity(0.65)
        } else {
            content
                .overlay {
                    GeometryReader { geo in
                        let highlight = colorScheme == .dark
                            ? Color.white.opacity(0.10)
                            : Color(hex: 0xFFFDF9).opacity(0.58)
                        LinearGradient(
                            colors: [.clear, highlight, .clear],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .frame(width: max(geo.size.width * 0.55, 60))
                        .offset(x: phase * (geo.size.width + 120))
                    }
                    .clipped()
                }
                .onAppear {
                    withAnimation(.linear(duration: 1.25).repeatForever(autoreverses: false)) {
                        phase = 1.4
                    }
                }
        }
    }
}

// MARK: - Tactile Add-to-Cart Animated Pill Button

/// Immediately responsive `+ Add` pill with bouncy spring press, check flash
/// confirmation, numeric count morph, and hardware haptics.
struct CraveAnimatedAddButton: View {
    let isAvailable: Bool
    var compact: Bool = false
    let onAdd: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var justAdded = false
    @State private var hapticTrigger = 0

    var body: some View {
        Button {
            hapticTrigger += 1
            onAdd()
            withAnimation(CraveMotion.resolveGentle(CraveMotion.addToCart, reduceMotion: reduceMotion)) {
                justAdded = true
            }
            Task {
                try? await Task.sleep(for: .milliseconds(700))
                withAnimation(CraveMotion.resolveGentle(CraveMotion.press, reduceMotion: reduceMotion)) {
                    justAdded = false
                }
            }
        } label: {
            Group {
                if compact {
                    Image(systemName: justAdded ? "checkmark" : "plus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(justAdded ? GagColors.inkFixed : Color(hex: 0xFFFDF9))
                        .frame(width: 32, height: 32)
                        .background(justAdded ? GagColors.craveChartreuse : GagColors.brandOrange)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(GagColors.ink, lineWidth: 1.5))
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: justAdded ? "checkmark" : "plus")
                            .font(.system(size: 12, weight: .bold))
                        Text(justAdded ? "Added" : "Add")
                            .font(GagTypography.labelMedium)
                    }
                    .foregroundStyle(justAdded ? GagColors.inkFixed : Color(hex: 0xFFFDF9))
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(justAdded ? GagColors.craveChartreuse : GagColors.brandOrange)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(GagColors.inkFixed, lineWidth: 1.25))
                }
            }
            .contentTransition(.symbolEffect(.replace))
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(CraveTactileButtonStyle(pressedScale: 0.90))
        .disabled(!isAvailable)
        .opacity(isAvailable ? 1 : 0.4)
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.85), trigger: hapticTrigger)
    }
}

// MARK: - View Extension Ergonomics

extension View {
    func craveScrollDepthCard(axis: Axis = .horizontal) -> some View {
        modifier(CraveScrollDepthModifier(axis: axis))
    }

    func craveScrollParallax(magnitude: CGFloat = 24) -> some View {
        modifier(CraveScrollParallaxModifier(magnitude: magnitude))
    }

    func craveStaggeredEntrance(index: Int, appeared: Bool) -> some View {
        modifier(CraveStaggeredEntranceModifier(index: index, appeared: appeared))
    }

    func craveShimmer() -> some View {
        modifier(CraveShimmerModifier())
    }
}
