import SwiftUI

/// Pickup QR screen (mirrors Android PickupQRCodeScreen): renders the
/// backend `pickup_tokens.token_value` natively. Tokens expire 2h after
/// creation — the expiry is shown when the backend provides it.
struct OrderQRView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @State private var viewModel: OrderQRViewModel?
    let orderId: String

    var body: some View {
        Group {
            if let viewModel {
                content(viewModel: viewModel)
            } else {
                GagLoadingView(message: "Loading QR…")
            }
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Pickup QR Code")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
                    .font(GagTypography.labelLarge)
            }
        }
        .task { await setupViewModel() }
    }

    private func setupViewModel() async {
        guard viewModel == nil else { return }
        let vm = OrderQRViewModel(orderId: orderId, repository: appState.repository.orders)
        self.viewModel = vm
        await vm.load()
    }

    @ViewBuilder
    private func content(viewModel: OrderQRViewModel) -> some View {
        switch viewModel.state {
        case .idle, .loading:
            GagLoadingView(message: "Loading QR…")
        case .error(let message):
            VStack(spacing: GagShapes.spacingM) {
                Image(systemName: "exclamationmark.octagon")
                    .font(.system(size: 64))
                    .foregroundStyle(GagColors.error)
                Text(message)
                    .font(GagTypography.bodyMedium)
                    .foregroundStyle(GagColors.error)
                    .multilineTextAlignment(.center)
                GagButton(title: "Retry", action: { Task { await viewModel.retry() } })
            }
            .padding(GagShapes.spacingXL)
        case .loaded(let token, let expiresAt):
            VStack(spacing: GagShapes.spacingL) {
                Spacer()
                CraveSticker(text: "CAMPUS PICKUP PASS", tint: GagColors.craveChartreuse)
                CraveBrutalCard {
                    VStack(spacing: GagShapes.spacingM) {
                        QRCodeView(content: token)
                        Rectangle()
                            .stroke(style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
                            .foregroundStyle(GagColors.outline)
                            .frame(height: 1)
                        Text("TOKEN • \(String(token.suffix(12)).uppercased())")
                            .font(GagTypography.mono)
                            .foregroundStyle(GagColors.onSurface)
                    }
                }
                Text("Show QR at Stall Counter")
                    .font(GagTypography.titleMedium)
                    .foregroundStyle(GagColors.onSurface)
                if let expiresAt, !expiresAt.isEmpty {
                    Text("Valid until \(Formatters.relativeTime(expiresAt))")
                        .font(GagTypography.bodySmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                } else {
                    Text("This QR code expires automatically after 2 hours")
                        .font(GagTypography.bodySmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                }
                Spacer()
            }
            .padding(GagShapes.spacingL)
        }
    }
}
