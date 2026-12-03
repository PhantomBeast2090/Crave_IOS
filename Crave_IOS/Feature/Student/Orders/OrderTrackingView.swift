import SwiftUI

/// Live order tracking with Realtime status updates (mirrors Android
/// LiveOrderTrackingScreen).
struct OrderTrackingView: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel: OrderTrackingViewModel?
    @State private var showQR = false
    let orderId: String

    var body: some View {
        Group {
            if let viewModel {
                content(viewModel: viewModel)
            } else {
                GagLoadingView(message: "Loading tracking…")
            }
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Order Tracking")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task { await setupViewModel() }
        .onDisappear { viewModel?.stop() }
        .sheet(isPresented: $showQR) {
            NavigationStack { OrderQRView(orderId: orderId) }
        }
    }

    private func setupViewModel() async {
        if viewModel == nil {
            viewModel = OrderTrackingViewModel(orderId: orderId, repository: appState.repository.orders)
        }
        // .task re-runs on reappear: resubscribe (refetch-then-subscribe).
        viewModel?.start()
    }

    @ViewBuilder
    private func content(viewModel: OrderTrackingViewModel) -> some View {
        switch viewModel.state {
        case .idle, .loading:
            GagLoadingView(message: "Loading tracking…")
        case .error(let message):
            GagErrorView(message: message) {
                Task { await viewModel.retry() }
            }
            .padding(.horizontal, GagShapes.spacingL)
        case .loaded(let order):
            trackingContent(order)
        }
    }

    private func trackingContent(_ order: Order) -> some View {
        ScrollView {
            VStack(spacing: GagShapes.spacingL) {
                VStack(spacing: GagShapes.spacingS) {
                    HStack {
                        Text(order.orderNumber)
                            .font(GagTypography.titleMedium)
                            .foregroundStyle(GagColors.onSurface)
                        Spacer()
                        Text(Formatters.price(order.total))
                            .font(GagTypography.titleMedium)
                            .foregroundStyle(GagColors.brandOrange)
                    }
                    if !order.outletName.isEmpty {
                        Text(order.outletName)
                            .font(GagTypography.bodyMedium)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    HStack {
                        if let slot = order.pickupSlot {
                            Label("Pickup: \(slot.displayTime)", systemImage: "clock")
                                .foregroundStyle(GagColors.info)
                        }
                        Text("\(order.items.reduce(0) { $0 + $1.quantity }) item(s)")
                            .foregroundStyle(GagColors.onSurfaceVariant)
                    }
                    .font(GagTypography.labelMedium)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .gagCard()

                statusHero(order.status)
                OrderTimelineView(status: order.status)

                if order.status == .ready {
                    GagButton(title: "Show Pickup QR", action: { showQR = true })
                }
            }
            .padding(GagShapes.spacingL)
        }
        .refreshable {
            await viewModel?.retry()
        }
    }

    private func statusHero(_ status: OrderStatus) -> some View {
        let hero = Self.heroCopy(for: status)
        return CraveBrutalCard(padding: GagShapes.spacingL) {
            VStack(spacing: GagShapes.spacingS) {
                WokCookingIllustration(status: status)
                Text(hero.title)
                    .font(GagTypography.titleMedium)
                    .foregroundStyle(GagColors.onSurface)
                    .multilineTextAlignment(.center)
                OrderStatusBadge(status: status)
            }
            .frame(maxWidth: .infinity)
        }
    }

    static func heroCopy(for status: OrderStatus) -> (icon: String, title: String, tint: Color) {
        switch status {
        case .created, .placed:
            return ("clock.fill", "Order placed — waiting for outlet", GagColors.craveLavender)
        case .accepted:
            return ("hand.thumbsup.fill", "Accepted! Kitchen will start soon", GagColors.craveAqua)
        case .preparing:
            return ("flame.fill", "Preparing your order…", GagColors.craveSun)
        case .ready:
            return ("checkmark", "Your order is ready! 🎉", GagColors.craveChartreuse)
        case .pickedUp:
            return ("bag.fill", "Order picked up", GagColors.successContainer)
        case .cancelled:
            return ("xmark", "Order cancelled", GagColors.craveRedSoft)
        case .rejected:
            return ("xmark.octagon.fill", "Order rejected by outlet", GagColors.craveRedSoft)
        case .expired:
            return ("hourglass", "Order expired", GagColors.surfaceVariant)
        case .refunded:
            return ("arrow.uturn.left", "Order refunded", GagColors.craveAqua)
        }
    }
}
