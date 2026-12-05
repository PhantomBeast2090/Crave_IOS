import SwiftUI

/// Organic cubic-Bezier liquid wave anchored at a corner edge of the boot screen.
private struct CraveOrganicCornerWave: Shape {
    enum Corner {
        case topLeft, topRight, bottomLeft, bottomRight
    }

    let corner: Corner
    var phase: CGFloat

    var animatableData: CGFloat {
        get { phase }
        set { phase = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let wobble = sin(phase * .pi * 2) * min(w, h) * 0.04

        var p = Path()
        switch corner {
        case .topLeft:
            p.move(to: .zero)
            p.addLine(to: CGPoint(x: w * 0.88, y: 0))
            p.addCurve(
                to: CGPoint(x: w * 0.42 + wobble, y: h * 0.62),
                control1: CGPoint(x: w * 0.72, y: h * 0.28),
                control2: CGPoint(x: w * 0.62 + wobble, y: h * 0.50)
            )
            p.addCurve(
                to: CGPoint(x: 0, y: h * 0.90),
                control1: CGPoint(x: w * 0.24, y: h * 0.74),
                control2: CGPoint(x: w * 0.14, y: h * 0.86)
            )
            p.closeSubpath()

        case .topRight:
            p.move(to: CGPoint(x: w, y: 0))
            p.addLine(to: CGPoint(x: w, y: h * 0.88))
            p.addCurve(
                to: CGPoint(x: w * 0.44 - wobble, y: h * 0.46),
                control1: CGPoint(x: w * 0.74, y: h * 0.78),
                control2: CGPoint(x: w * 0.64, y: h * 0.56 + wobble)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.12, y: 0),
                control1: CGPoint(x: w * 0.28, y: h * 0.36),
                control2: CGPoint(x: w * 0.18, y: h * 0.16)
            )
            p.closeSubpath()

        case .bottomLeft:
            p.move(to: CGPoint(x: 0, y: h))
            p.addLine(to: CGPoint(x: 0, y: h * 0.12))
            p.addCurve(
                to: CGPoint(x: w * 0.50 + wobble, y: h * 0.52),
                control1: CGPoint(x: w * 0.22, y: h * 0.20),
                control2: CGPoint(x: w * 0.34, y: h * 0.44 - wobble)
            )
            p.addCurve(
                to: CGPoint(x: w * 0.90, y: h),
                control1: CGPoint(x: w * 0.68, y: h * 0.62),
                control2: CGPoint(x: w * 0.78, y: h * 0.86)
            )
            p.closeSubpath()

        case .bottomRight:
            p.move(to: CGPoint(x: w, y: h))
            p.addLine(to: CGPoint(x: w * 0.10, y: h))
            p.addCurve(
                to: CGPoint(x: w * 0.54 - wobble, y: h * 0.48),
                control1: CGPoint(x: w * 0.24, y: h * 0.78),
                control2: CGPoint(x: w * 0.40, y: h * 0.66)
            )
            p.addCurve(
                to: CGPoint(x: w, y: h * 0.14),
                control1: CGPoint(x: w * 0.72, y: h * 0.30 + wobble),
                control2: CGPoint(x: w * 0.88, y: h * 0.24)
            )
            p.closeSubpath()
        }
        return p
    }
}

/// Crisp 4-point sparkle shape used in the playful boot burst.
private struct CraveBootSparkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let midX = rect.midX
        let midY = rect.midY
        let pinchX = rect.width * 0.18
        let pinchY = rect.height * 0.18

        var p = Path()
        p.move(to: CGPoint(x: midX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: midY), control: CGPoint(x: midX + pinchX, y: midY - pinchY))
        p.addQuadCurve(to: CGPoint(x: midX, y: rect.maxY), control: CGPoint(x: midX + pinchX, y: midY + pinchY))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: midY), control: CGPoint(x: midX - pinchX, y: midY + pinchY))
        p.addQuadCurve(to: CGPoint(x: midX, y: rect.minY), control: CGPoint(x: midX - pinchX, y: midY - pinchY))
        p.closeSubpath()
        return p
    }
}

/// 4-corner organic liquid wave canvas over `#0D080F` matching the Crave brand palette:
/// Orange (top-left), Electric Lime (top-right), Crave Aqua (bottom-left), Lavender/Violet (bottom-right).
struct CraveBootHeroBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var entered = false
    @State private var wavePhase: CGFloat = 0

    var body: some View {
        ZStack {
            Color(hex: 0x0D080F)
                .ignoresSafeArea()

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let cornerW = max(210, w * 0.56)
                let cornerH = max(200, h * 0.26)

                // Top-left: Crave Orange fluid wave
                CraveOrganicCornerWave(corner: .topLeft, phase: wavePhase)
                    .fill(
                        LinearGradient(
                            colors: [GagColors.brandOrange, Color(hex: 0xFF8338)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: cornerW, height: cornerH)
                    .offset(x: entered ? 0 : -46, y: entered ? 0 : -46)

                // Top-right: Electric Lime fluid wave
                CraveOrganicCornerWave(corner: .topRight, phase: wavePhase + 0.35)
                    .fill(
                        LinearGradient(
                            colors: [GagColors.craveChartreuse, Color(hex: 0xB6F024)],
                            startPoint: .topTrailing,
                            endPoint: .bottomLeading
                        )
                    )
                    .frame(width: cornerW * 0.92, height: cornerH * 0.94)
                    .position(x: w - (cornerW * 0.92) / 2, y: (cornerH * 0.94) / 2)
                    .offset(x: entered ? 0 : 46, y: entered ? 0 : -46)

                // Bottom-left: Crave Aqua fluid wave (completing all 4 corners cleanly)
                CraveOrganicCornerWave(corner: .bottomLeft, phase: wavePhase + 0.65)
                    .fill(
                        LinearGradient(
                            colors: [GagColors.craveAqua, Color(hex: 0x35C9B9)],
                            startPoint: .bottomLeading,
                            endPoint: .topTrailing
                        )
                    )
                    .frame(width: cornerW * 0.96, height: cornerH * 0.92)
                    .position(x: (cornerW * 0.96) / 2, y: h - (cornerH * 0.92) / 2)
                    .offset(x: entered ? 0 : -46, y: entered ? 0 : 46)

                // Bottom-right: Lavender → Violet fluid wave
                CraveOrganicCornerWave(corner: .bottomRight, phase: wavePhase + 0.15)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0xA469FF), Color(hex: 0x673DF0)],
                            startPoint: .topTrailing,
                            endPoint: .bottomLeading
                        )
                    )
                    .frame(width: cornerW * 1.02, height: cornerH * 1.02)
                    .position(x: w - (cornerW * 1.02) / 2, y: h - (cornerH * 1.02) / 2)
                    .offset(x: entered ? 0 : 46, y: entered ? 0 : 46)

                // Warm radial aura behind centered wordmark
                RadialGradient(
                    colors: [GagColors.brandOrange.opacity(0.14), Color(hex: 0xA469FF).opacity(0.05), .clear],
                    center: .center,
                    startRadius: 12,
                    endRadius: w * 0.72
                )
            }
            .ignoresSafeArea()
        }
        .onAppear {
            if reduceMotion {
                entered = true
            } else {
                withAnimation(.spring(response: 0.72, dampingFraction: 0.76)) {
                    entered = true
                }
                withAnimation(.easeInOut(duration: 4.0).repeatForever(autoreverses: true)) {
                    wavePhase = 1
                }
            }
        }
    }
}

struct SplashView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var logoScale: CGFloat = 0.56
    @State private var logoRotation: Double = -7
    @State private var logoOpacity: Double = 0
    @State private var rippleScale: CGFloat = 0.35
    @State private var rippleOpacity: Double = 0
    @State private var sheenOffset: CGFloat = -240
    @State private var sparkBurst = false
    @State private var dotWave = false

    private struct FloatingSpark: Identifiable {
        let id: Int
        let x: CGFloat
        let y: CGFloat
        let size: CGFloat
        let color: Color
        let isStar: Bool
    }

    private let sparks: [FloatingSpark] = [
        FloatingSpark(id: 0, x: -136, y: -74, size: 16, color: GagColors.craveChartreuse, isStar: true),
        FloatingSpark(id: 1, x: 142, y: -62, size: 12, color: GagColors.brandOrange, isStar: false),
        FloatingSpark(id: 2, x: -152, y: 28, size: 10, color: GagColors.craveAqua, isStar: false),
        FloatingSpark(id: 3, x: 150, y: 42, size: 15, color: GagColors.craveLavender, isStar: true),
        FloatingSpark(id: 4, x: -64, y: -102, size: 9, color: GagColors.craveSun, isStar: false),
        FloatingSpark(id: 5, x: 88, y: 92, size: 11, color: GagColors.craveChartreuse, isStar: false),
    ]

    var body: some View {
        ZStack {
            CraveBootHeroBackdrop()

            VStack(spacing: GagShapes.spacingL) {
                ZStack {
                    // Expanding energy ripple on logo landing
                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                colors: [GagColors.craveChartreuse.opacity(0.65), GagColors.brandOrange.opacity(0.45)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 2
                        )
                        .frame(width: 220, height: 220)
                        .scaleEffect(rippleScale)
                        .opacity(rippleOpacity)

                    // Radial confetti sparkles & micro shapes
                    ForEach(sparks) { spark in
                        Group {
                            if spark.isStar {
                                CraveBootSparkShape()
                                    .fill(spark.color)
                                    .rotationEffect(.degrees(sparkBurst ? 18 : -12))
                            } else {
                                Circle()
                                    .fill(spark.color)
                            }
                        }
                        .frame(width: spark.size, height: spark.size)
                        .offset(
                            x: sparkBurst ? spark.x : spark.x * 0.25,
                            y: sparkBurst ? spark.y : spark.y * 0.25
                        )
                        .scaleEffect(sparkBurst ? 1.0 : 0.2)
                        .opacity(sparkBurst ? 0.92 : 0)
                    }

                    // Glossy Crave wordmark with diagonal light sweep
                    Image("CraveBootLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 316)
                        .padding(.horizontal, GagShapes.spacingXL)
                        .overlay {
                            if !reduceMotion {
                                LinearGradient(
                                    colors: [.clear, Color.white.opacity(0.55), .clear],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                .frame(width: 90, height: 220)
                                .rotationEffect(.degrees(22))
                                .offset(x: sheenOffset)
                                .blendMode(.screen)
                                .mask {
                                    Image("CraveBootLogo")
                                        .resizable()
                                        .scaledToFit()
                                        .frame(maxWidth: 316)
                                        .padding(.horizontal, GagShapes.spacingXL)
                                }
                            }
                        }
                        .shadow(color: Color.black.opacity(0.48), radius: 20, x: 0, y: 12)
                        .scaleEffect(logoScale)
                        .rotationEffect(.degrees(logoRotation))
                        .opacity(logoOpacity)
                        .accessibilityLabel("Crave")
                }

                VStack(spacing: 14) {
                    Text(AppConfig.appTagline.uppercased())
                        .font(GagTypography.eyebrow)
                        .tracking(1.8)
                        .foregroundStyle(GagColors.paper.opacity(0.78))
                        .opacity(logoOpacity)
                        .offset(y: logoOpacity > 0.5 ? 0 : 12)

                    // Playful bouncing 3-dot loader wave
                    HStack(spacing: 8) {
                        bootDot(color: GagColors.brandOrange, delay: 0.0)
                        bootDot(color: GagColors.craveChartreuse, delay: 0.14)
                        bootDot(color: GagColors.craveAqua, delay: 0.28)
                    }
                    .opacity(logoOpacity)
                }
            }

            VStack {
                Spacer()
                if !appState.isBackendConfigured {
                    GagNotConfiguredBanner()
                        .padding(.horizontal, GagShapes.spacingL)
                        .padding(.bottom, GagShapes.spacingXL)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if reduceMotion {
                logoScale = 1.0
                logoRotation = 0
                logoOpacity = 1.0
                sparkBurst = true
            } else {
                withAnimation(.spring(response: 0.62, dampingFraction: 0.60)) {
                    logoScale = 1.0
                    logoRotation = 0
                    logoOpacity = 1.0
                }
                withAnimation(.spring(response: 0.72, dampingFraction: 0.65).delay(0.10)) {
                    sparkBurst = true
                }
                rippleOpacity = 0.65
                withAnimation(.easeOut(duration: 0.95).delay(0.12)) {
                    rippleScale = 1.55
                    rippleOpacity = 0
                }
                withAnimation(.easeInOut(duration: 0.75).delay(0.35)) {
                    sheenOffset = 250
                }
                dotWave = true
            }

            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_800_000_000)
                await appState.launchWithRepository()
            }
        }
    }

    private func bootDot(color: Color, delay: Double) -> some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .offset(y: (!reduceMotion && dotWave) ? -6 : 0)
            .animation(
                reduceMotion ? nil : .easeInOut(duration: 0.45).repeatForever(autoreverses: true).delay(delay),
                value: dotWave
            )
    }
}
