import SwiftUI

// =============================================================================
// Crave Campus Street Market — Cohesive UI & Motion Components
// Honours Reduce Motion, Dynamic Type, 44pt minimum targets, and Paper + Ink
// Day Market / Night Market appearances.
// =============================================================================

/// Continuous campus festival ticker bar rendered above the market stage.
struct FestivalMarqueeBanner: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var openStallCount: Int = 0
    var subtitle: String = "FRESH FROM THE WOK"

    private var isNight: Bool { colorScheme == .dark }

    private var tickerText: String {
        let countLabel = openStallCount > 0 ? "\(openStallCount) STALLS OPEN" : "LIVE STALLS OPEN"
        if isNight {
            return "★ NIGHT MARKET OPEN  •  ILLUMINATED STALLS  ★  10 MIN PICKUP  •  \(countLabel)  •  LATE WOK & GRILL"
        } else {
            return "★ CAMPUS STREET MARKET  •  \(countLabel)  ★  10 MIN PICKUP  •  \(subtitle.uppercased())"
        }
    }

    var body: some View {
        let bg = isNight ? GagColors.marketSunset : GagColors.inkFixed
        let textColor = isNight ? GagColors.craveSun : GagColors.paper

        ZStack {
            bg
            if reduceMotion {
                Text(tickerText)
                    .font(GagTypography.eyebrow)
                    .tracking(1.1)
                    .foregroundStyle(textColor)
                    .lineLimit(1)
                    .padding(.horizontal, GagShapes.spacingM)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                    Canvas { ctx, size in
                        let elapsed = context.date.timeIntervalSinceReferenceDate
                        let singleText = ctx.resolve(
                            Text("\(tickerText)   •   ")
                                .font(GagTypography.eyebrow)
                                .foregroundStyle(textColor)
                        )
                        let measured = singleText.measure(in: CGSize(width: 4000, height: size.height)).width
                        let cycle = max(measured, size.width + 60)
                        let shift = CGFloat(elapsed * 32).truncatingRemainder(dividingBy: cycle)
                        let centerY = size.height / 2
                        ctx.draw(singleText, at: CGPoint(x: cycle * 0.5 - shift, y: centerY), anchor: .center)
                        ctx.draw(singleText, at: CGPoint(x: cycle * 1.5 - shift, y: centerY), anchor: .center)
                        ctx.draw(singleText, at: CGPoint(x: cycle * 2.5 - shift, y: centerY), anchor: .center)
                    }
                }
            }
        }
        .frame(height: 28)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(isNight ? GagColors.brandOrange : GagColors.ink)
                .frame(height: 1.5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isNight ? "Night Market open banner" : "Campus Street Market banner")
    }
}

/// Decorative draped festival festoon string lights header.
/// Soft paper garland in Day Market; glowing amber/chartreuse/aqua bulbs in Night Market.
struct StringLightsHeader: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var height: CGFloat = 24

    private static let bulbColors: [Color] = [
        GagColors.craveSun,
        GagColors.brandOrange,
        GagColors.craveChartreuse,
        GagColors.craveAqua,
        GagColors.craveLavender
    ]

    var body: some View {
        let isNight = colorScheme == .dark
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: reduceMotion || !isNight)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let cableY: CGFloat = 4
                let sag: CGFloat = min(10, size.height * 0.42)
                var wire = Path()
                wire.move(to: CGPoint(x: 0, y: cableY))
                let swags = 4
                let segment = size.width / CGFloat(swags)
                for i in 0..<swags {
                    let startX = CGFloat(i) * segment
                    let endX = startX + segment
                    let midX = (startX + endX) / 2
                    wire.addQuadCurve(
                        to: CGPoint(x: endX, y: cableY),
                        control: CGPoint(x: midX, y: cableY + sag * 2)
                    )
                }
                ctx.stroke(
                    wire,
                    with: .color(isNight ? GagColors.paper.opacity(0.45) : GagColors.inkFixed.opacity(0.65)),
                    lineWidth: 1.5
                )

                let bulbCount = 12
                for idx in 0..<bulbCount {
                    let progress = (CGFloat(idx) + 0.5) / CGFloat(bulbCount)
                    let x = progress * size.width
                    let localT = (progress * CGFloat(swags)).truncatingRemainder(dividingBy: 1.0)
                    let y = cableY + 4 * sag * localT * (1 - localT)
                    let bulbColor = Self.bulbColors[idx % Self.bulbColors.count]
                    let pulse = isNight && !reduceMotion ? (0.72 + 0.28 * sin(t * 2.4 + Double(idx))) : 0.85

                    if isNight {
                        let glowRect = CGRect(x: x - 11, y: y - 4, width: 22, height: 22)
                        ctx.fill(
                            Path(ellipseIn: glowRect),
                            with: .color(bulbColor.opacity(0.28 * pulse))
                        )
                    }

                    let bulbRect = CGRect(x: x - 3.5, y: y + 2, width: 7, height: 9)
                    let bulbPath = Path(roundedRect: bulbRect, cornerRadius: 3.5)
                    ctx.fill(bulbPath, with: .color(bulbColor.opacity(isNight ? pulse : 0.92)))
                    ctx.stroke(bulbPath, with: .color(GagColors.inkFixed), lineWidth: 1)
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Twelve-point festival starburst shape in Sun Yellow with Ink stroke.
nonisolated struct StarburstShape: Shape {
    var points: Int = 12
    var innerRatio: CGFloat = 0.62

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outerRadius = min(rect.width, rect.height) / 2
        let innerRadius = outerRadius * innerRatio
        let totalVertices = max(6, points * 2)
        var path = Path()

        for i in 0..<totalVertices {
            let angle = (Double(i) / Double(totalVertices)) * (.pi * 2) - (.pi / 2)
            let radius = i.isMultiple(of: 2) ? outerRadius : innerRadius
            let pt = CGPoint(
                x: center.x + CGFloat(cos(angle)) * radius,
                y: center.y + CGFloat(sin(angle)) * radius
            )
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }
}

struct RotatingStarburstBadge: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let label: String
    var size: CGFloat = 52
    var tint: Color = GagColors.craveSun

    @State private var spinning = false

    var body: some View {
        ZStack {
                StarburstShape(points: 12, innerRatio: 0.72)
                    .fill(tint)
                    .frame(width: size, height: size)
                    .overlay(
                        StarburstShape(points: 12, innerRatio: 0.72)
                            .stroke(GagColors.inkFixed, lineWidth: 1.25)
                    )
                .craveElevation(.level1, tint: tint)
                .rotationEffect(.degrees(spinning ? 360 : 0))
                .animation(
                    reduceMotion ? nil : .linear(duration: 18).repeatForever(autoreverses: false),
                    value: spinning
                )

            Text(label.uppercased())
                .font(.system(size: 7.5, weight: .black, design: .monospaced))
                .lineSpacing(-1)
                .foregroundStyle(GagColors.inkFixed)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 6)
        }
        .onAppear {
            if !reduceMotion { spinning = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}

/// Striped street-market canopy roof rendered atop featured stall cards.
struct StallAwningStripe: View {
    var primaryColor: Color = GagColors.brandOrange
    var secondaryColor: Color = Color(hex: 0xFFFDF9)
    var height: CGFloat = 14

    var body: some View {
        Canvas { ctx, size in
            let stripeWidth: CGFloat = 14
            let count = Int(ceil(size.width / stripeWidth)) + 1
            for i in 0..<count {
                let rect = CGRect(x: CGFloat(i) * stripeWidth, y: 0, width: stripeWidth, height: size.height)
                let color = i.isMultiple(of: 2) ? primaryColor : secondaryColor
                ctx.fill(Path(rect), with: .color(color))
            }
            var bottomBorder = Path()
            bottomBorder.move(to: CGPoint(x: 0, y: size.height - 0.75))
            bottomBorder.addLine(to: CGPoint(x: size.width, y: size.height - 0.75))
            ctx.stroke(bottomBorder, with: .color(GagColors.inkFixed), lineWidth: 1.5)
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// 44x44pt tactile Day Market ↔ Night Market switcher button.
struct MarketThemeToggleButton: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var themeManager = ThemeManager.shared
    @State private var pulse = 0

    var body: some View {
        let isNight = themeManager.isNightMarket(for: colorScheme)
        Button {
            pulse &+= 1
            if reduceMotion {
                themeManager.toggleDayNight(currentScheme: colorScheme)
            } else {
                withAnimation(.easeInOut(duration: 0.35)) {
                    themeManager.toggleDayNight(currentScheme: colorScheme)
                }
            }
        } label: {
            ZStack {
                Circle()
                    .fill(isNight ? GagColors.surfaceElevated : GagColors.craveSun.opacity(0.92))
                    .frame(width: 36, height: 36)
                    .overlay(
                        Circle().strokeBorder(
                            GagColors.cardBorder,
                            lineWidth: 1.25
                        )
                    )
                    .craveElevation(.level1)

                Image(systemName: isNight ? "sun.max.fill" : "moon.stars.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(isNight ? GagColors.craveSun : GagColors.inkFixed)
                    .symbolEffect(.bounce, value: pulse)
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: pulse)
        .accessibilityIdentifier("marketThemeToggleButton")
        .accessibilityLabel(isNight ? "Switch to Day Market" : "Switch to Night Market")
    }
}

/// Brief non-blocking radial atmospheric flash when toggling Day Market ↔ Night Market.
struct MarketThemeTransitionOverlay: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let transitionID: Int
    let toNight: Bool

    @State private var opacity: Double = 0
    @State private var scale: CGFloat = 0.6

    var body: some View {
        Group {
            if opacity > 0.001 && !reduceMotion {
                ZStack {
                    RadialGradient(
                        colors: toNight
                            ? [GagColors.nightLanternGlow.opacity(0.45), GagColors.marketSunset.opacity(0.35), .clear]
                            : [GagColors.craveSun.opacity(0.55), GagColors.brandOrangeLight.opacity(0.25), .clear],
                        center: .topTrailing,
                        startRadius: 10,
                        endRadius: 680
                    )
                    .scaleEffect(scale)
                    .opacity(opacity)
                }
                .ignoresSafeArea()
            }
        }
        .allowsHitTesting(false)
        .onChange(of: transitionID) { _, newValue in
            guard newValue > 0, !reduceMotion else { return }
            scale = 0.6
            opacity = 1
            withAnimation(.easeOut(duration: 0.42)) {
                scale = 1.45
                opacity = 0
            }
        }
    }
}

/// Persistent single-stall floating tray bar surfaced while cart has items.
struct FloatingMarketTrayBar: View {
    let cart: Cart
    let onCheckout: () -> Void

    var body: some View {
        Button(action: onCheckout) {
            HStack(spacing: GagShapes.spacingM) {
                Text("\(cart.totalItems)")
                    .font(GagTypography.titleSmall)
                    .foregroundStyle(GagColors.inkFixed)
                    .frame(minWidth: 32, minHeight: 32)
                    .background(GagColors.craveChartreuse)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(GagColors.inkFixed, lineWidth: 1))
                    .contentTransition(.numericText())

                VStack(alignment: .leading, spacing: 1) {
                    Text(
                        cart.isMultiOutlet
                            ? "\(cart.outletCount) Stalls · \(cart.totalItems) items"
                            : (cart.outletName.isEmpty ? "Single Stall Tray" : cart.outletName)
                    )
                        .font(GagTypography.labelLarge)
                        .foregroundStyle(Color(hex: 0xFFFDF9))
                        .lineLimit(1)
                    Text("\(Formatters.price(cart.subtotal)) + 5% tax")
                        .font(GagTypography.eyebrow)
                        .monospacedDigit()
                        .foregroundStyle(GagColors.craveSun)
                        .contentTransition(.numericText(value: cart.subtotal))
                }

                Spacer(minLength: 8)

                Text("Checkout →")
                    .font(GagTypography.labelLarge)
                    .foregroundStyle(GagColors.inkFixed)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(GagColors.craveChartreuse)
                    .clipShape(Capsule())
                    .overlay(Capsule().strokeBorder(GagColors.inkFixed, lineWidth: 1))
            }
            .padding(.horizontal, GagShapes.spacingM)
            .padding(.vertical, 11)
            .background(
                LinearGradient(
                    colors: [Color(hex: 0x241F1C), Color(hex: 0x161412)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(GagShapes.cornerRadius(GagShapes.radiusCard))
            .overlay(
                GagShapes.cornerRadius(GagShapes.radiusCard)
                    .strokeBorder(GagColors.brandOrange, lineWidth: 1.5)
            )
            .craveElevation(.level3)
        }
        .buttonStyle(CraveTactileButtonStyle(pressedScale: 0.98))
        .sensoryFeedback(.impact(weight: .light), trigger: cart.totalItems)
        .accessibilityIdentifier("floatingMarketTrayButton")
        .accessibilityLabel("Market tray for \(cart.outletName), \(cart.totalItems) items, subtotal \(Formatters.price(cart.subtotal)). Open checkout.")
    }
}

/// Custom animated street-market wok & festival illustration for live order tracking.
struct WokCookingIllustration: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let status: OrderStatus

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: reduceMotion || status == .pickedUp)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let bob: CGFloat = reduceMotion ? 0 : CGFloat(sin(t * 2.8) * 3.5)
            let steamShift: CGFloat = reduceMotion ? 0 : CGFloat((t * 18).truncatingRemainder(dividingBy: 26))

            ZStack {
                Circle()
                    .fill(backdropTint)
                    .frame(width: 112, height: 112)
                    .overlay(Circle().stroke(GagColors.inkFixed, lineWidth: 2))
                    .background(
                        Circle()
                            .fill(GagColors.inkFixed)
                            .frame(width: 112, height: 112)
                            .offset(x: 3, y: 4)
                    )

                if status == .preparing {
                    Canvas { ctx, size in
                        let midX = size.width / 2
                        let baseY = size.height * 0.62 + bob * 0.5

                        // Rising aromatic steam wisps
                        for i in 0..<3 {
                            let offsetX = CGFloat(i - 1) * 14
                            let progress = ((steamShift + CGFloat(i) * 9).truncatingRemainder(dividingBy: 26)) / 26
                            let y = baseY - 22 - progress * 24
                            let alpha = max(0, 1 - Double(progress))
                            var steam = Path()
                            steam.move(to: CGPoint(x: midX + offsetX, y: y + 8))
                            steam.addQuadCurve(
                                to: CGPoint(x: midX + offsetX + (i.isMultiple(of: 2) ? 4 : -4), y: y - 4),
                                control: CGPoint(x: midX + offsetX - 4, y: y + 2)
                            )
                            ctx.stroke(steam, with: .color(GagColors.paper.opacity(alpha * 0.9)), lineWidth: 2.2)
                        }

                        // Wok pan arc
                        var wok = Path()
                        wok.addArc(
                            center: CGPoint(x: midX, y: baseY - 12),
                            radius: 26,
                            startAngle: .degrees(15),
                            endAngle: .degrees(165),
                            clockwise: false
                        )
                        wok.closeSubpath()
                        ctx.fill(wok, with: .color(GagColors.inkFixed))
                        ctx.stroke(wok, with: .color(GagColors.paper), lineWidth: 1.5)

                        // Wok handle
                        var handle = Path()
                        handle.move(to: CGPoint(x: midX + 24, y: baseY - 8))
                        handle.addLine(to: CGPoint(x: midX + 38, y: baseY - 16))
                        ctx.stroke(handle, with: .color(GagColors.brandOrange), style: StrokeStyle(lineWidth: 4, lineCap: .round))

                        // Glowing embers underneath
                        let flameRect = CGRect(x: midX - 16, y: baseY + 14, width: 32, height: 6)
                        ctx.fill(Path(roundedRect: flameRect, cornerRadius: 3), with: .color(GagColors.brandOrange))
                    }
                    .frame(width: 112, height: 112)
                } else {
                    Image(systemName: iconName)
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(GagColors.inkFixed)
                        .offset(y: bob * 0.5)
                }
            }
        }
        .frame(width: 118, height: 118)
        .accessibilityHidden(true)
    }

    private var backdropTint: Color {
        switch status {
        case .created, .placed: return GagColors.craveLavender
        case .accepted: return GagColors.craveAqua
        case .preparing: return GagColors.craveSun
        case .ready: return GagColors.craveChartreuse
        case .pickedUp: return GagColors.successContainer
        case .cancelled, .rejected: return GagColors.craveRedSoft
        case .expired: return GagColors.surfaceVariant
        case .refunded: return GagColors.craveAqua
        }
    }

    private var iconName: String {
        switch status {
        case .created, .placed: return "ticket.fill"
        case .accepted: return "flame.fill"
        case .preparing: return "flame.fill"
        case .ready: return "bell.and.waves.left.and.right.fill"
        case .pickedUp: return "bag.fill.badge.checkmark"
        case .cancelled, .rejected: return "xmark.octagon.fill"
        case .expired: return "hourglass"
        case .refunded: return "arrow.uturn.left.circle.fill"
        }
    }
}

/// Replayable Campus Street Market animated brand intro modal (triggered from Profile).
struct BrandIntroSplashOverlay: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stamped = false

    var body: some View {
        ZStack {
            CraveBootHeroBackdrop()

            VStack(spacing: GagShapes.spacingXL) {
                FestivalMarqueeBanner(openStallCount: 9, subtitle: "FRESH STALLS • ZERO QUEUES")

                Spacer()

                VStack(spacing: GagShapes.spacingL) {
                    RotatingStarburstBadge(label: "SRM KTR", size: 64)

                    Image("CraveBootLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 300)
                        .padding(.horizontal, GagShapes.spacingL)
                        .scaleEffect(stamped ? 1.0 : 0.72)
                        .opacity(stamped ? 1.0 : 0.2)
                        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.68), value: stamped)

                    CraveSticker(text: "CAMPUS STREET MARKET", tint: GagColors.craveChartreuse, rotationDegrees: -2.5)

                    Text("Fresh stalls, scheduled slots & zero lunchtime queues.")
                        .font(GagTypography.bodyLarge)
                        .foregroundStyle(GagColors.paper.opacity(0.82))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, GagShapes.spacingXL)
                }

                Spacer()

                GagButton(title: "Enter the Market →", action: { dismiss() })
                    .padding(.horizontal, GagShapes.pagePadding)
                    .padding(.bottom, GagShapes.spacingXL)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { stamped = true }
    }
}

/// Interactive Day Market ↔ Sunset ↔ Night Market atmosphere explorer.
struct MarketAtmospherePreviewView: View {
    enum Stage: String, CaseIterable, Identifiable {
        case day = "DAY"
        case sunset = "SUNSET"
        case night = "NIGHT"
        var id: String { rawValue }
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var themeManager = ThemeManager.shared
    @State private var stage: Stage = .day
    @State private var isSequencing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                FestivalMarqueeBanner(
                    openStallCount: 9,
                    subtitle: stage == .night ? "ILLUMINATED STALLS" : "DAYLIGHT TO NIGHTFALL"
                )
                .clipShape(GagShapes.cornerRadius(GagShapes.radiusMedium))

                pickerBar

                stagePreviewCard

                HStack(spacing: GagShapes.spacingM) {
                    GagButton(
                        title: isSequencing ? "Cycling…" : "Animate Day → Night",
                        style: .secondary,
                        isEnabled: !isSequencing
                    ) {
                        Task { await runCycleAnimation() }
                    }

                    GagButton(
                        title: stage == .night ? "Use Night Market" : "Use Day Market",
                        style: .primary
                    ) {
                        let target: AppThemeMode = stage == .night ? .dark : .light
                        themeManager.setMode(target, currentScheme: colorScheme)
                    }
                }
            }
            .padding(GagShapes.pagePadding)
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Market Atmosphere")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            stage = themeManager.isNightMarket(for: colorScheme) ? .night : .day
        }
    }

    private var pickerBar: some View {
        HStack(spacing: GagShapes.spacingS) {
            ForEach(Stage.allCases) { item in
                let selected = stage == item
                Button {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8)) {
                        stage = item
                    }
                } label: {
                    Text(item.rawValue)
                        .font(GagTypography.labelLarge)
                        .foregroundStyle(selected ? Color(hex: 0xFFFDF9) : GagColors.onSurface)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(selected ? GagColors.brandOrange : GagColors.surface)
                        .clipShape(GagShapes.cornerRadius(GagShapes.radiusMedium))
                        .overlay(
                            GagShapes.cornerRadius(GagShapes.radiusMedium)
                                .stroke(GagColors.ink, lineWidth: selected ? 2 : 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var stagePreviewCard: some View {
        let canvasBg: Color = {
            switch stage {
            case .day: return Color(hex: 0xE9E1D5)
            case .sunset: return GagColors.marketSunset
            case .night: return Color(hex: 0x050505)
            }
        }()
        let fg: Color = stage == .day ? GagColors.inkFixed : Color(hex: 0xF5F1EA)
        let cardBg: Color = {
            switch stage {
            case .day: return Color(hex: 0xFFFDF9)
            case .sunset: return Color(hex: 0x3C202E)
            case .night: return Color(hex: 0x111111)
            }
        }()

        return VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            StallAwningStripe(primaryColor: stage == .night ? GagColors.craveSun : GagColors.brandOrange)

            VStack(alignment: .leading, spacing: GagShapes.spacingM) {
                if stage != .day {
                    StringLightsHeader(height: 20)
                }

                HStack {
                    CraveSticker(
                        text: "\(stage.rawValue) MARKET",
                        tint: stage == .night ? GagColors.craveSun : GagColors.craveChartreuse
                    )
                    Spacer()
                    Image(systemName: stage == .day ? "sun.max.fill" : (stage == .sunset ? "sun.horizon.fill" : "moon.stars.fill"))
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(stage == .day ? GagColors.brandOrange : GagColors.craveSun)
                }

                Text(stage == .day ? "Warm Daylight Festival" : (stage == .sunset ? "Golden Hour Dusk" : "Lit Night Market"))
                    .font(GagTypography.displaySmall)
                    .foregroundStyle(fg)

                HStack(spacing: GagShapes.spacingM) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("MAIN STAGE WOK")
                            .font(GagTypography.eyebrow)
                            .foregroundStyle(GagColors.brandOrange)
                        Text("Evergreen & Java Green Stalls")
                            .font(GagTypography.titleMedium)
                            .foregroundStyle(fg)
                        Text("5% GST • Scheduled pickup")
                            .font(GagTypography.bodySmall)
                            .foregroundStyle(fg.opacity(0.75))
                    }
                    Spacer()
                    CraveSticker(text: "OPEN", tint: GagColors.craveChartreuse, rotationDegrees: 2)
                }
                .padding(GagShapes.spacingM)
                .background(cardBg)
                .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
                .overlay(
                    GagShapes.cornerRadius(GagShapes.radiusLarge)
                        .stroke(GagColors.inkFixed, lineWidth: 1.5)
                )
            }
            .padding(GagShapes.spacingL)
        }
        .background(canvasBg)
        .clipShape(GagShapes.cornerRadius(GagShapes.radiusBrutal))
        .overlay(
            GagShapes.cornerRadius(GagShapes.radiusBrutal)
                .stroke(GagColors.ink, lineWidth: 2)
        )
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: stage)
    }

    private func runCycleAnimation() async {
        isSequencing = true
        defer { isSequencing = false }
        for target in Stage.allCases {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.45)) {
                stage = target
            }
            try? await Task.sleep(for: .milliseconds(750))
            if Task.isCancelled { return }
        }
    }
}
