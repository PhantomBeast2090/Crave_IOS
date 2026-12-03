import SwiftUI

/// Vendor analytics overview (mirrors Android VendorAnalyticsScreen).
struct VendorAnalyticsView: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel: VendorAnalyticsViewModel?

    var body: some View {
        Group {
            if let viewModel {
                content(viewModel: viewModel)
            } else {
                GagLoadingView(message: "Loading analytics…")
            }
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Analytics")
        .task { await setupViewModel() }
    }

    private func setupViewModel() async {
        guard viewModel == nil else { return }
        let vm = VendorAnalyticsViewModel(repository: appState.repository.orders)
        self.viewModel = vm
        await vm.load()
    }

    @ViewBuilder
    private func content(viewModel: VendorAnalyticsViewModel) -> some View {
        switch viewModel.state {
        case .idle, .loading:
            GagLoadingView(message: "Loading analytics…")
        case .error(let message):
            GagErrorView(message: message) {
                Task { await viewModel.refresh() }
            }
            .padding(.horizontal, GagShapes.spacingL)
        case .loaded(let metrics):
            ScrollView {
                VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                    Picker("Timeframe", selection: Binding(
                        get: { viewModel.timeframe },
                        set: { viewModel.timeframe = $0 }
                    )) {
                        ForEach(VendorAnalyticsViewModel.Timeframe.allCases) { tf in
                            Text(tf.rawValue).tag(tf)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text("Overview")
                        .font(GagTypography.titleMedium)
                        .foregroundStyle(GagColors.onSurface)

                    VStack(spacing: GagShapes.spacingS) {
                        HStack(spacing: GagShapes.spacingM) {
                            GagStatTile(title: "Revenue", value: Formatters.price(metrics.totalRevenue), accent: GagColors.success)
                            GagStatTile(title: "Completed", value: "\(metrics.completedOrders)", accent: GagColors.brandOrange)
                        }
                        HStack(spacing: GagShapes.spacingM) {
                            GagStatTile(title: "Avg Order", value: Formatters.price(metrics.averageOrderValue), accent: GagColors.info)
                            GagStatTile(title: "Cancelled", value: "\(metrics.cancelledOrRejected)", accent: GagColors.error)
                        }
                    }

                    if !metrics.topItems.isEmpty {
                        Text("Top Selling Items")
                            .font(GagTypography.titleSmall)
                            .foregroundStyle(GagColors.onSurface)
                        ForEach(metrics.topItems) { item in
                            CravePanel(borderColor: GagColors.ink, padding: GagShapes.spacingM) {
                                HStack {
                                    Text(item.name)
                                        .font(GagTypography.bodyMedium)
                                        .foregroundStyle(GagColors.onSurface)
                                    Spacer()
                                    Text("\(item.sold) sold")
                                        .font(GagTypography.mono)
                                        .foregroundStyle(GagColors.onSurfaceVariant)
                                }
                            }
                        }
                    }
                }
                .padding(GagShapes.pagePadding)
            }
            .refreshable { await viewModel.refresh() }
        }
    }

}

#Preview {
    NavigationStack { VendorAnalyticsView() }
        .environment(AppState())
}
