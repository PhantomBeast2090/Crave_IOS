import SwiftUI

struct CartView: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel: CartViewModel?
    @State private var showCheckout = false

    var body: some View {
        Group {
            if let viewModel {
                content(viewModel: viewModel)
            } else {
                GagLoadingView(message: "Loading cart…")
            }
        }
        // `.task` on the outer Group so branch swaps can't cancel the load.
        .task { await setupViewModel() }
        .onDisappear { viewModel?.stop() }
        .navigationTitle("Cart")
        .sheet(isPresented: $showCheckout) {
            if let viewModel, let cart = viewModel.cart {
                CheckoutView(cart: cart)
            } else {
                // Narrow race (cart cleared between tap and sheet build):
                // loading fallback instead of a blank sheet.
                GagLoadingView(message: "Loading cart…")
            }
        }
        .alert("Cart updated", isPresented: legacyNoticeBinding) {
            Button("OK") { viewModel?.dismissLegacyNotice() }
        } message: {
            Text(viewModel?.legacyNotice ?? "")
        }
    }

    private var legacyNoticeBinding: Binding<Bool> {
        Binding(
            get: { viewModel?.legacyNotice != nil },
            set: { if !$0 { viewModel?.dismissLegacyNotice() } }
        )
    }

    private func setupViewModel() async {
        if viewModel == nil {
            viewModel = CartViewModel(cart: appState.repository.cart)
        }
        // .task re-runs on reappear: resubscribe (start is idempotent).
        viewModel?.start()
    }

    @ViewBuilder
    private func content(viewModel: CartViewModel) -> some View {
        if viewModel.isEmpty {
            GagEmptyView(
                icon: "cart",
                title: "Your cart is empty",
                message: "Browse our outlets and add something delicious!"
            )
        } else if let cart = viewModel.cart {
            List {
                Section {
                    CravePanel(
                        background: GagColors.craveChartreuse.opacity(0.22),
                        borderColor: GagColors.ink,
                        cornerRadius: GagShapes.radiusLarge,
                        padding: GagShapes.spacingM
                    ) {
                        HStack(spacing: GagShapes.spacingS) {
                            Image(systemName: "storefront.fill")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(GagColors.brandOrange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("YOUR MARKET TRAY · SINGLE STALL")
                                    .font(GagTypography.eyebrow)
                                    .foregroundStyle(GagColors.onSurfaceVariant)
                                Text("Ordering from \(cart.outletName.isEmpty ? "Stall" : cart.outletName). One stall per pickup ticket.")
                                    .font(GagTypography.bodySmall)
                                    .foregroundStyle(GagColors.onSurface)
                            }
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                    outletHeader(cart)
                    ForEach(cart.items) { item in
                        CartItemRow(item: item, viewModel: viewModel)
                    }
                }

                Section {
                    CraveBrutalCard(padding: GagShapes.spacingL) {
                        VStack(spacing: GagShapes.spacingM) {
                            SummaryRow(label: "Item Subtotal", value: viewModel.subtotal)
                            SummaryRow(label: "Campus Tax (5%)", value: viewModel.tax)
                            Divider()
                            SummaryRow(label: "Total Payable", value: viewModel.total, isTotal: true)
                            Text("Estimated prep time ~\(cart.estimatedPrepMinutes) minutes")
                                .font(GagTypography.mono)
                                .foregroundStyle(GagColors.amberDark)
                        }
                    }
                    .padding(.vertical, GagShapes.spacingS)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(GagColors.background.ignoresSafeArea())
            .refreshable {
                await viewModel.sync()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Clear") {
                        Task { await viewModel.clearCart() }
                    }
                    .font(GagTypography.labelLarge)
                    .foregroundStyle(GagColors.error)
                }
            }
            .safeAreaInset(edge: .bottom) {
                bottomBar(viewModel: viewModel)
            }
        }
    }

    private func outletHeader(_ cart: Cart) -> some View {
        HStack {
            Image(systemName: "storefront")
                .font(.system(size: 14))
                .foregroundStyle(GagColors.brandOrange)
            Text(cart.outletName.isEmpty ? "Outlet" : cart.outletName)
                .font(GagTypography.titleSmall)
                .foregroundStyle(GagColors.brandOrange)
            Spacer()
            Text("\(cart.totalItems) item" + (cart.totalItems == 1 ? "" : "s"))
                .font(GagTypography.labelSmall)
                .foregroundStyle(GagColors.onSurfaceVariant)
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    @ViewBuilder
    private func bottomBar(viewModel: CartViewModel) -> some View {
        VStack(spacing: GagShapes.spacingS) {
            if let message = viewModel.errorMessage {
                Text(message)
                    .font(GagTypography.labelMedium)
                    .foregroundStyle(GagColors.error)
            }
            GagButton(
                title: "Proceed to Checkout (\(Formatters.price(viewModel.total)))",
                accessibilityIdentifier: "proceedToCheckoutButton",
                action: { showCheckout = true }
            )
        }
        .padding(GagShapes.spacingL)
        .background(GagColors.surface)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(GagColors.ink)
                .frame(height: 1.5)
        }
    }
}

struct CartItemRow: View {
    let item: CartItem
    let viewModel: CartViewModel

    var body: some View {
        HStack(spacing: GagShapes.spacingM) {
            Group {
                if let urlString = item.foodImageUrl, let url = URL(string: urlString) {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFill()
                        default:
                            itemPlaceholder
                        }
                    }
                } else {
                    itemPlaceholder
                }
            }
            .frame(width: 60, height: 60)
            .clipShape(GagShapes.cornerRadius(GagShapes.radiusMedium))
            .overlay(
                GagShapes.cornerRadius(GagShapes.radiusMedium)
                    .stroke(GagColors.ink, lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    VegIndicator(isVeg: item.isVeg)
                    Text(item.foodName)
                        .font(GagTypography.bodyMedium)
                        .foregroundStyle(GagColors.onSurface)
                        .lineLimit(1)
                }

                ForEach(item.selectedCustomizations) { custom in
                    Text(customizationLabel(custom))
                        .font(GagTypography.bodySmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                }

                HStack(spacing: 4) {
                    Text("\(Formatters.price(item.price)) × \(item.quantity)")
                        .font(GagTypography.labelMedium)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                    Text(Formatters.price(item.itemTotal))
                        .font(GagTypography.labelLarge)
                        .foregroundStyle(GagColors.brandOrange)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 6) {
                Button {
                    Task { await viewModel.removeItem(item) }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 15))
                        .foregroundStyle(GagColors.error)
                        .frame(minWidth: 44, minHeight: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove \(item.foodName) from cart")

                QuantitySelector(quantity: item.quantity, min: 1, max: CartMath.maxQuantity) { newValue in
                    Task { await viewModel.updateQuantity(item, quantity: newValue) }
                }
            }
        }
        .padding(GagShapes.spacingM)
        .background(GagColors.surface)
        .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
        .overlay(
            GagShapes.cornerRadius(GagShapes.radiusLarge)
                .stroke(GagColors.ink, lineWidth: 1.5)
        )
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private func customizationLabel(_ custom: SelectedCustomization) -> String {
        if custom.extraPrice > 0 {
            return "\(custom.optionName) (+\(Formatters.price(custom.extraPrice)))"
        }
        return custom.optionName
    }

    private var itemPlaceholder: some View {
        ZStack {
            GagColors.surfaceVariant
            Image(systemName: "fork.knife")
                .foregroundStyle(GagColors.onSurfaceDim)
        }
    }
}

struct SummaryRow: View {
    let label: String
    let value: Double
    var isTotal: Bool = false

    var body: some View {
        HStack {
            Text(label)
                .font(isTotal ? GagTypography.titleMedium : GagTypography.bodyMedium)
                .foregroundStyle(isTotal ? GagColors.onSurface : GagColors.onSurfaceVariant)
            Spacer()
            Text(Formatters.price(value))
                .font(isTotal ? GagTypography.titleMedium : GagTypography.bodyMedium)
                .foregroundStyle(GagColors.onSurface)
        }
    }
}
