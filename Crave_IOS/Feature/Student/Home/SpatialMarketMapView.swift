import SwiftUI

// =============================================================================
// Campus Street Market — Spatial Quad Map & Layout Solver
// Uses server-provided `mapX`/`mapY` (migration 017) when present, falling back
// cleanly to deterministic quad placement so all live Supabase outlets render
// immediately before migration approval.
// =============================================================================

nonisolated enum SpatialMarketLayout {
    private static let fallbackAnchors: [(x: Double, y: Double)] = [
        (0.24, 0.24), (0.72, 0.22), (0.50, 0.34),
        (0.20, 0.50), (0.78, 0.48), (0.36, 0.64),
        (0.64, 0.66), (0.24, 0.78), (0.74, 0.78),
        (0.50, 0.20), (0.52, 0.52), (0.50, 0.80)
    ]

    static func position(for outlet: Outlet, index: Int, total: Int) -> CGPoint {
        if let x = outlet.mapX, let y = outlet.mapY, x.isFinite, y.isFinite {
            let clampedX = min(max(x, 0.12), 0.88)
            let clampedY = min(max(y, 0.16), 0.82)
            return CGPoint(x: clampedX, y: clampedY)
        }
        let anchor = fallbackAnchors[abs(index) % fallbackAnchors.count]
        return CGPoint(x: anchor.x, y: anchor.y)
    }

    static func shortLabel(for name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "Stall" }
        let primary = trimmed.components(separatedBy: " - ").first ?? trimmed
        let words = primary.split(separator: " ")
        if words.count <= 2 { return String(primary.prefix(16)) }
        return words.prefix(2).joined(separator: " ")
    }
}

/// Interactive Spatial Quad Map & Stall Directory for live campus outlets.
struct SpatialMarketMapCanvasView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let outlets: [Outlet]
    @Binding var selectedOutletId: String?

    private var openCount: Int { outlets.filter(\.isOpen).count }

    private var selectedOutlet: Outlet? {
        if let selectedOutletId, let match = outlets.first(where: { $0.id == selectedOutletId }) {
            return match
        }
        return outlets.first(where: \.isOpen) ?? outlets.first
    }

    var body: some View {
        VStack(spacing: GagShapes.spacingM) {
            ZStack(alignment: .topLeading) {
                mapBackgroundCanvas

                HStack {
                    CraveSticker(text: "\(openCount) OPEN", tint: GagColors.craveChartreuse, rotationDegrees: -1.5)
                    Spacer()
                    Text("FESTIVAL GROUNDS · TAP A STALL")
                        .font(GagTypography.eyebrow)
                        .foregroundStyle(colorScheme == .dark ? GagColors.craveSun : GagColors.inkFixed)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(colorScheme == .dark ? GagColors.inkFixed.opacity(0.9) : GagColors.surface.opacity(0.92))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(GagColors.ink, lineWidth: 1))
                }
                .padding(GagShapes.spacingM)

                GeometryReader { geo in
                    // "YOU ARE HERE" student quad marker
                    youAreHerePin
                        .position(x: geo.size.width * 0.50, y: geo.size.height * 0.50)

                    ForEach(Array(outlets.enumerated()), id: \.element.id) { idx, outlet in
                        let norm = SpatialMarketLayout.position(for: outlet, index: idx, total: outlets.count)
                        let isSelected = selectedOutlet?.id == outlet.id
                        stallPin(outlet: outlet, index: idx, isSelected: isSelected)
                            .position(x: geo.size.width * norm.x, y: geo.size.height * norm.y)
                            .zIndex(isSelected ? 10 : 1)
                    }
                }
            }
            .frame(height: 330)
            .clipShape(GagShapes.cornerRadius(GagShapes.radiusBrutal))
            .overlay(
                GagShapes.cornerRadius(GagShapes.radiusBrutal)
                    .stroke(GagColors.ink, lineWidth: 2)
            )
            .background(
                GagShapes.cornerRadius(GagShapes.radiusBrutal)
                    .fill(colorScheme == .dark ? Color.black.opacity(0.65) : GagColors.inkFixed)
                    .offset(x: 4, y: 5)
            )

            if let selected = selectedOutlet {
                selectedStallCard(selected)
            }
        }
    }

    private var mapBackgroundCanvas: some View {
        let isNight = colorScheme == .dark
        return Canvas { ctx, size in
            let bg = isNight ? Color(hex: 0x0B0B0D) : Color(hex: 0xF1E9DB)
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(bg))

            // Subtle quad lawn patches
            let lawn = isNight ? Color(hex: 0x151D17) : Color(hex: 0xDCE7CE)
            let lawnRect1 = CGRect(x: 16, y: 46, width: size.width * 0.34, height: size.height * 0.34)
            let lawnRect2 = CGRect(x: size.width * 0.58, y: size.height * 0.52, width: size.width * 0.34, height: size.height * 0.36)
            ctx.fill(Path(roundedRect: lawnRect1, cornerRadius: 16), with: .color(lawn))
            ctx.fill(Path(roundedRect: lawnRect2, cornerRadius: 16), with: .color(lawn))

            // Campus quad walkways
            let pathStroke = isNight ? Color.white.opacity(0.14) : GagColors.inkFixed.opacity(0.16)
            var paths = Path()
            paths.move(to: CGPoint(x: 0, y: size.height * 0.50))
            paths.addLine(to: CGPoint(x: size.width, y: size.height * 0.50))
            paths.move(to: CGPoint(x: size.width * 0.50, y: 0))
            paths.addLine(to: CGPoint(x: size.width * 0.50, y: size.height))
            ctx.stroke(paths, with: .color(pathStroke), style: StrokeStyle(lineWidth: 16, lineCap: .round))

            // Dashed center market loop
            let loopRect = CGRect(x: size.width * 0.14, y: size.height * 0.16, width: size.width * 0.72, height: size.height * 0.68)
            ctx.stroke(
                Path(roundedRect: loopRect, cornerRadius: 32),
                with: .color(GagColors.brandOrange.opacity(isNight ? 0.45 : 0.35)),
                style: StrokeStyle(lineWidth: 2, dash: [6, 6])
            )
        }
    }

    private var youAreHerePin: some View {
        VStack(spacing: 2) {
            ZStack {
                Circle()
                    .fill(GagColors.brandOrange.opacity(0.22))
                    .frame(width: 26, height: 26)
                Circle()
                    .fill(GagColors.brandOrange)
                    .frame(width: 11, height: 11)
                    .overlay(Circle().stroke(Color.white, lineWidth: 2))
            }
            Text("YOU")
                .font(GagTypography.eyebrow)
                .foregroundStyle(GagColors.onSurface)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(GagColors.surface.opacity(0.9))
                .clipShape(Capsule())
        }
        .accessibilityHidden(true)
    }

    private func stallPin(outlet: Outlet, index: Int, isSelected: Bool) -> some View {
        let accent = GagColors.stallAccent(named: outlet.stallAccent, fallbackIndex: index)
        return Button {
            withAnimation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.72)) {
                selectedOutletId = outlet.id
            }
        } label: {
            VStack(spacing: 3) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(outlet.isOpen ? GagColors.craveChartreuse : GagColors.error)
                        .frame(width: 7, height: 7)
                    Text(SpatialMarketLayout.shortLabel(for: outlet.name))
                        .font(GagTypography.labelSmall)
                        .fontWeight(.bold)
                        .foregroundStyle(GagColors.inkFixed)
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(isSelected ? GagColors.craveSun : accent)
                .clipShape(GagShapes.cornerRadius(GagShapes.radiusMedium))
                .overlay(
                    GagShapes.cornerRadius(GagShapes.radiusMedium)
                        .stroke(GagColors.inkFixed, lineWidth: isSelected ? 2.5 : 1.5)
                )
                .shadow(color: GagColors.inkFixed.opacity(0.45), radius: 0, x: isSelected ? 2 : 1, y: isSelected ? 3 : 2)
                .scaleEffect(isSelected ? 1.08 : 1.0)
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("mapStallPin")
        .accessibilityLabel("\(outlet.name), \(outlet.isOpen ? "Open" : "Pre-order")")
    }

    private func selectedStallCard(_ outlet: Outlet) -> some View {
        CraveBrutalCard(padding: GagShapes.spacingM) {
            VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                HStack(alignment: .top, spacing: GagShapes.spacingS) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(outlet.displayZone.uppercased())
                            .font(GagTypography.eyebrow)
                            .foregroundStyle(GagColors.brandOrange)
                        Text(outlet.name)
                            .font(GagTypography.titleMedium)
                            .foregroundStyle(GagColors.onSurface)
                        let subtitle = outlet.stallTagline ?? outlet.description
                        if !subtitle.isEmpty {
                            Text(subtitle)
                                .font(GagTypography.bodySmall)
                                .foregroundStyle(GagColors.onSurfaceVariant)
                                .lineLimit(2)
                        }
                    }

                    Spacer(minLength: 8)

                    CraveStateBadge(
                        text: outlet.isOpen ? "Open" : "Closed",
                        tint: outlet.isOpen ? GagColors.success : GagColors.error
                    )
                }

                HStack {
                    Label("\(outlet.operatingHours.openTime)–\(outlet.operatingHours.closeTime)", systemImage: "clock")
                        .font(GagTypography.labelSmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)

                    if outlet.estimatedWaitMinutes > 0 {
                        Text("• \(outlet.estimatedWaitMinutes) MIN")
                            .font(GagTypography.eyebrow)
                            .foregroundStyle(GagColors.brandOrange)
                    }

                    Spacer()

                    NavigationLink {
                        OutletDetailView(outletId: outlet.id)
                    } label: {
                        Text("Visit Stall →")
                            .font(GagTypography.labelMedium)
                            .foregroundStyle(Color(hex: 0xFFFDF9))
                            .padding(.horizontal, 12)
                            .frame(minHeight: 34)
                            .background(GagColors.brandOrange)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(GagColors.inkFixed, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("mapVisitStallButton")
                }
            }
        }
    }
}

/// Dedicated Quad Market Map screen pushed from Home / Explore.
struct SpatialMarketMapView: View {
    @Environment(AppState.self) private var appState
    let initialOutlets: [Outlet]

    @State private var outlets: [Outlet]
    @State private var searchQuery = ""
    @State private var openOnly = false
    @State private var viewMode: Mode = .map
    @State private var selectedOutletId: String?

    enum Mode: String, CaseIterable, Identifiable {
        case map = "MAP"
        case list = "LIST"
        var id: String { rawValue }
    }

    init(outlets: [Outlet]) {
        self.initialOutlets = outlets
        self._outlets = State(initialValue: outlets)
        self._selectedOutletId = State(initialValue: outlets.first(where: \.isOpen)?.id ?? outlets.first?.id)
    }

    private var filteredOutlets: [Outlet] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return outlets.filter { outlet in
            if openOnly && !outlet.isOpen { return false }
            if q.isEmpty { return true }
            return outlet.name.lowercased().contains(q)
                || outlet.displayZone.lowercased().contains(q)
                || outlet.description.lowercased().contains(q)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GagShapes.spacingM) {
                FestivalMarqueeBanner(openStallCount: outlets.filter(\.isOpen).count)
                    .clipShape(GagShapes.cornerRadius(GagShapes.radiusMedium))

                HStack {
                    Text("Quad Market Map")
                        .font(GagTypography.displaySmall)
                        .foregroundStyle(GagColors.onBackground)
                    Spacer()
                    Picker("View Mode", selection: $viewMode) {
                        ForEach(Mode.allCases) { m in
                            Text(m.rawValue).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 132)
                }

                HStack(spacing: GagShapes.spacingS) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(GagColors.onSurfaceVariant)
                    TextField("Search stalls or quad zone…", text: $searchQuery)
                        .font(GagTypography.bodyMedium)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        openOnly.toggle()
                    } label: {
                        Text("OPEN")
                            .font(GagTypography.eyebrow)
                            .foregroundStyle(openOnly ? GagColors.inkFixed : GagColors.onSurface)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 32)
                            .background(openOnly ? GagColors.craveChartreuse : GagColors.surfaceVariant)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(GagColors.ink, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, GagShapes.spacingM)
                .frame(height: 46)
                .background(GagColors.surface)
                .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
                .overlay(GagShapes.cornerRadius(GagShapes.radiusLarge).stroke(GagColors.ink, lineWidth: 1.5))

                if filteredOutlets.isEmpty {
                    GagEmptyView(
                        icon: "map",
                        title: "No stalls match",
                        message: "Clear your filter or search another stall name."
                    )
                } else {
                    if viewMode == .map {
                        SpatialMarketMapCanvasView(
                            outlets: filteredOutlets,
                            selectedOutletId: $selectedOutletId
                        )
                    }

                    Text(viewMode == .map ? "STALLS ON THE QUAD" : "ALL MARKET STALLS")
                        .font(GagTypography.eyebrow)
                        .tracking(1.1)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                        .padding(.top, GagShapes.spacingXS)

                    LazyVStack(spacing: GagShapes.spacingS) {
                        ForEach(filteredOutlets) { outlet in
                            NavigationLink {
                                OutletDetailView(outletId: outlet.id)
                            } label: {
                                compactStallRow(outlet)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(GagShapes.pagePadding)
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Market Stalls")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MarketThemeToggleButton()
            }
        }
        .task {
            if let fresh = try? await appState.repository.outlets.refreshOutlets(), !fresh.isEmpty {
                outlets = fresh
            }
        }
    }

    private func compactStallRow(_ outlet: Outlet) -> some View {
        CravePanel(padding: GagShapes.spacingM) {
            HStack(spacing: GagShapes.spacingM) {
                Image(systemName: "storefront.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(GagColors.brandOrange)
                    .frame(width: 40, height: 40)
                    .background(GagColors.brandOrangeContainer)
                    .clipShape(GagShapes.cornerRadius(GagShapes.radiusMedium))

                VStack(alignment: .leading, spacing: 2) {
                    Text(outlet.name)
                        .font(GagTypography.titleSmall)
                        .foregroundStyle(GagColors.onSurface)
                        .lineLimit(1)
                    Text("\(outlet.displayZone) • \(outlet.operatingHours.openTime)–\(outlet.operatingHours.closeTime)")
                        .font(GagTypography.bodySmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                        .lineLimit(1)
                }

                Spacer()

                CraveStateBadge(
                    text: outlet.isOpen ? "Open" : "Closed",
                    tint: outlet.isOpen ? GagColors.success : GagColors.error
                )
            }
        }
    }
}
