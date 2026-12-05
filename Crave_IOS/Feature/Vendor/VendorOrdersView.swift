import SwiftUI

/// All vendor orders, flat list (mirrors Android VendorOrdersScreen).
struct VendorOrdersView: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel: VendorOrdersViewModel?

    var body: some View {
        Group {
            if let viewModel {
                content(viewModel: viewModel)
            } else {
                GagLoadingView(message: "Loading orders…")
            }
        }
        .background(AppTheme.screenBackground)
        .navigationTitle("All Orders")
        .task { await setupViewModel() }
    }

    private func setupViewModel() async {
        guard viewModel == nil else { return }
        let vm = VendorOrdersViewModel(repository: appState.repository.orders)
        self.viewModel = vm
        await vm.load()
    }

    @ViewBuilder
    private func content(viewModel: VendorOrdersViewModel) -> some View {
        switch viewModel.state {
        case .idle, .loading:
            GagLoadingView(message: "Loading orders…")
        case .error(let message):
            GagErrorView(message: message) {
                Task { await viewModel.refresh() }
            }
            .padding(.horizontal, GagShapes.spacingL)
        case .loaded:
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: GagShapes.spacingS) {
                        ForEach(VendorOrdersViewModel.StatusFilter.allCases) { option in
                            let selected = viewModel.filter == option
                            Button {
                                viewModel.filter = option
                            } label: {
                                Text(option.rawValue)
                                    .font(GagTypography.labelMedium)
                                    .foregroundStyle(selected ? Color(hex: 0xFFFDF9) : GagColors.onSurface)
                                    .padding(.horizontal, GagShapes.spacingM)
                                    .frame(height: 34)
                                    .craveSurface(
                                        level: selected ? .level2 : .level1,
                                        radius: 999,
                                        fill: selected ? GagColors.brandOrange : GagColors.surfaceElevated,
                                        borderColor: GagColors.cardBorder,
                                        borderWidth: selected ? 1.5 : 1.25
                                    )
                                    .frame(minHeight: 44)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, GagShapes.pagePadding)
                    .padding(.vertical, GagShapes.spacingS)
                }

                if viewModel.filteredOrders.isEmpty {
                    GagEmptyView(icon: "shippingbox", title: "No orders found", message: "")
                        .padding(.top, 100)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: GagShapes.spacingM) {
                            if let refreshError = viewModel.refreshError {
                                Text(refreshError)
                                    .font(GagTypography.labelMedium)
                                    .foregroundStyle(GagColors.error)
                            }
                            ForEach(viewModel.filteredOrders) { order in
                                NavigationLink {
                                    VendorOrderDetailView(orderId: order.id)
                                } label: {
                                    CravePanel(borderColor: GagColors.ink, padding: GagShapes.spacingM) {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 4) {
                                                HStack(spacing: 6) {
                                                    Text(order.orderNumber)
                                                        .font(GagTypography.mono)
                                                        .foregroundStyle(GagColors.onSurface)
                                                    if order.checkoutGroupId != nil {
                                                        Text("MULTI-STALL")
                                                            .font(GagTypography.eyebrow)
                                                            .padding(.horizontal, 6)
                                                            .padding(.vertical, 2)
                                                            .background(GagColors.craveChartreuse.opacity(0.3))
                                                            .foregroundStyle(GagColors.inkFixed)
                                                            .clipShape(Capsule())
                                                    }
                                                }
                                                Text("\(order.items.reduce(0) { $0 + $1.quantity }) item(s) · \(Formatters.price(order.total))")
                                                    .font(GagTypography.bodySmall)
                                                    .foregroundStyle(GagColors.onSurfaceVariant)
                                                HStack(spacing: 8) {
                                                    if let slot = order.pickupSlot {
                                                        Text(slot.displayTime)
                                                    }
                                                    Text(order.paymentStatus.rawValue.capitalized)
                                                        .foregroundStyle(order.paymentStatus.isSettled ? GagColors.success : GagColors.amberDark)
                                                }
                                                .font(GagTypography.labelSmall)
                                                .foregroundStyle(GagColors.onSurfaceDim)
                                            }
                                            Spacer()
                                            OrderStatusBadge(status: order.status)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, GagShapes.pagePadding)
                        .padding(.vertical, GagShapes.spacingM)
                    }
                    .refreshable { await viewModel.refresh() }
                }
            }
        }
    }
}

#Preview {
    NavigationStack { VendorOrdersView() }
        .environment(AppState())
}
