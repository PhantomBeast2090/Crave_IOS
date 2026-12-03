import SwiftUI

struct ManagementOverviewView: View {
    let viewModel: AdminDashboardViewModel?
    @Binding var selectedTab: Int

    var body: some View {
        Group {
            if let viewModel {
                overviewBody(viewModel: viewModel)
            } else {
                GagLoadingView(message: "Loading management console…")
            }
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Overview")
    }

    @ViewBuilder
    private func overviewBody(viewModel: AdminDashboardViewModel) -> some View {
        switch viewModel.state {
        case .idle, .loading:
            GagLoadingView(message: "Loading campus overview…")
        case .error(let message):
            GagErrorView(message: message) {
                Task { await viewModel.refresh() }
            }
            .padding(.horizontal, GagShapes.pagePadding)
        case .loaded(let analytics, let outlets):
            ScrollView {
                VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                    HStack {
                        CraveBrandMark(scale: 0.9)
                        Spacer()
                        CraveSticker(text: "CAMPUS ADMIN", tint: GagColors.craveLavender)
                    }

                    if viewModel.pendingVendorCount > 0 {
                        NavigationLink {
                            ManagementVendorsView()
                        } label: {
                            CraveBrutalCard(background: GagColors.craveSun.opacity(0.32), padding: GagShapes.spacingM) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("ACTION NEEDED")
                                            .font(GagTypography.eyebrow)
                                            .foregroundStyle(GagColors.onSurfaceVariant)
                                        Text("\(viewModel.pendingVendorCount) Pending Vendor Application\(viewModel.pendingVendorCount == 1 ? "" : "s")")
                                            .font(GagTypography.titleMedium)
                                            .foregroundStyle(GagColors.onSurface)
                                    }
                                    Spacer()
                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundStyle(GagColors.ink)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    CraveHeading(eyebrow: "TODAY · IST", title: "Live Campus Pulse")

                    VStack(spacing: GagShapes.spacingS) {
                        HStack(spacing: GagShapes.spacingM) {
                            GagStatTile(title: "Orders Today", value: "\(analytics.ordersToday)", accent: GagColors.brandOrange)
                            GagStatTile(title: "Revenue Today", value: Formatters.price(analytics.revenueToday), accent: GagColors.success)
                        }
                        HStack(spacing: GagShapes.spacingM) {
                            GagStatTile(title: "Active Orders", value: "\(analytics.activeOrders)", accent: GagColors.info)
                            GagStatTile(title: "Active Outlets", value: "\(analytics.activeOutlets)/\(analytics.totalOutlets)", accent: GagColors.amberDark)
                        }
                        HStack(spacing: GagShapes.spacingM) {
                            GagStatTile(title: "Students", value: "\(analytics.totalStudents)", accent: GagColors.statusAccepted)
                            GagStatTile(title: "Paid Revenue", value: Formatters.price(analytics.paidRevenue), accent: GagColors.success)
                        }
                    }

                    CraveHeading(eyebrow: "SHORTCUTS", title: "Manage Campus")

                    VStack(spacing: GagShapes.spacingS) {
                        Button {
                            selectedTab = 1
                        } label: {
                            shortcutRow("All Campus Orders", subtitle: "\(analytics.totalOrders) total orders", icon: "list.bullet.rectangle")
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            ManagementOutletsView(outlets: outlets, viewModel: viewModel)
                        } label: {
                            shortcutRow("Campus Outlets", subtitle: "\(outlets.filter(\.isOpen).count) open right now", icon: "storefront")
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            ManagementReviewsView()
                        } label: {
                            shortcutRow("Moderate Reviews", subtitle: "Food & outlet review visibility", icon: "star.bubble")
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(GagShapes.pagePadding)
            }
            .refreshable { await viewModel.refresh() }
        }
    }

    private func shortcutRow(_ title: String, subtitle: String, icon: String) -> some View {
        CravePanel(borderColor: GagColors.ink, padding: GagShapes.spacingM) {
            HStack(spacing: GagShapes.spacingM) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(GagColors.brandOrange)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(GagTypography.titleSmall)
                        .foregroundStyle(GagColors.onSurface)
                    Text(subtitle)
                        .font(GagTypography.bodySmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(GagColors.onSurfaceVariant)
            }
        }
    }
}

struct ManagementAnalyticsView: View {
    enum Period: String, CaseIterable, Identifiable {
        case today = "Today"
        case week = "This Week"
        case month = "This Month"
        var id: String { rawValue }
    }

    let viewModel: AdminDashboardViewModel?
    @State private var period: Period = .today

    var body: some View {
        Group {
            if let viewModel {
                analyticsBody(viewModel: viewModel)
            } else {
                GagLoadingView(message: "Loading analytics…")
            }
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Analytics")
    }

    @ViewBuilder
    private func analyticsBody(viewModel: AdminDashboardViewModel) -> some View {
        switch viewModel.state {
        case .idle, .loading:
            GagLoadingView(message: "Loading analytics…")
        case .error(let message):
            GagErrorView(message: message) {
                Task { await viewModel.refresh() }
            }
            .padding(.horizontal, GagShapes.pagePadding)
        case .loaded(let analytics, _):
            ScrollView {
                VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                    Picker("Period", selection: $period) {
                        ForEach(Period.allCases) { p in Text(p.rawValue).tag(p) }
                    }
                    .pickerStyle(.segmented)

                    periodMetrics(analytics)
                    trendSection(analytics)
                    paymentsBreakdown(analytics)
                    orderHealthSection(analytics)
                }
                .padding(GagShapes.pagePadding)
            }
            .refreshable { await viewModel.refresh() }
        }
    }

    private func periodMetrics(_ analytics: ManagementAnalytics) -> some View {
        let pair: (Int, Double) = switch period {
        case .today: (analytics.ordersToday, analytics.revenueToday)
        case .week: (analytics.ordersThisWeek, analytics.revenueThisWeek)
        case .month: (analytics.ordersThisMonth, analytics.revenueThisMonth)
        }
        return HStack(spacing: GagShapes.spacingM) {
            GagStatTile(title: "\(period.rawValue) Orders", value: "\(pair.0)", accent: GagColors.brandOrange)
            GagStatTile(title: "\(period.rawValue) Revenue", value: Formatters.price(pair.1), accent: GagColors.success)
        }
    }

    private func trendSection(_ analytics: ManagementAnalytics) -> some View {
        let points: [ManagementTrendPoint] = switch period {
        case .today: analytics.trendToday.filter { $0.orders > 0 || $0.revenue > 0 }
        case .week: analytics.trendWeek
        case .month: analytics.trendMonth
        }
        let maxRevenue = max(points.map(\.revenue).max() ?? 1, 1)

        return VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            CraveHeading(eyebrow: "TREND", title: "\(period.rawValue) Activity")
            if points.isEmpty {
                CravePanel(borderColor: GagColors.ink) {
                    Text("No revenue recorded in this window yet.")
                        .font(GagTypography.bodyMedium)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                CravePanel(borderColor: GagColors.ink) {
                    VStack(spacing: GagShapes.spacingS) {
                        ForEach(points.prefix(12)) { point in
                            HStack(spacing: GagShapes.spacingS) {
                                Text(point.label)
                                    .font(GagTypography.mono)
                                    .frame(width: 56, alignment: .leading)
                                GeometryReader { geo in
                                    let ratio = CGFloat(point.revenue / maxRevenue)
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(GagColors.brandOrange)
                                        .frame(width: max(4, geo.size.width * ratio), height: 14)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 4)
                                                .stroke(GagColors.ink, lineWidth: 1)
                                        )
                                }
                                .frame(height: 16)
                                Text(Formatters.price(point.revenue))
                                    .font(GagTypography.labelSmall)
                                    .foregroundStyle(GagColors.onSurfaceVariant)
                            }
                        }
                    }
                }
            }
        }
    }

    private func paymentsBreakdown(_ analytics: ManagementAnalytics) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            CraveHeading(eyebrow: "SETTLEMENT", title: "Payments & Catalog")
            VStack(spacing: GagShapes.spacingS) {
                HStack(spacing: GagShapes.spacingM) {
                    GagStatTile(title: "Razorpay", value: Formatters.price(analytics.razorpayRevenue), accent: GagColors.info)
                    GagStatTile(title: "Refunded", value: Formatters.price(analytics.refundedAmount), accent: GagColors.error)
                }
                HStack(spacing: GagShapes.spacingM) {
                    GagStatTile(title: "Cash", value: Formatters.price(analytics.cashRevenue), accent: GagColors.amberDark)
                    GagStatTile(title: "Available Menu", value: "\(analytics.availableFoodItems)/\(analytics.totalFoodItems)", accent: GagColors.success)
                }
            }
        }
    }

    private func orderHealthSection(_ analytics: ManagementAnalytics) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            CraveHeading(eyebrow: "LIFECYCLE", title: "Order Outcomes")
            CravePanel(borderColor: GagColors.ink) {
                VStack(spacing: GagShapes.spacingS) {
                    metricRow("Total Orders", "\(analytics.totalOrders)")
                    metricRow("Completed (Picked Up)", "\(analytics.completedOrders)")
                    metricRow("Cancelled", "\(analytics.cancelledOrders)")
                    metricRow("Rejected", "\(analytics.rejectedOrders)")
                    metricRow("Registered Vendors", "\(analytics.totalVendors)")
                }
            }
        }
    }

    private func metricRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(GagTypography.bodyMedium)
                .foregroundStyle(GagColors.onSurfaceVariant)
            Spacer()
            Text(value)
                .font(GagTypography.mono)
                .foregroundStyle(GagColors.onSurface)
        }
    }
}
