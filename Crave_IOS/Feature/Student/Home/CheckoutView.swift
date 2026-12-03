import SwiftUI

struct CheckoutView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @State private var viewModel: CheckoutViewModel?
    @State private var showTracking = false
    @State private var showQR = false
    @State private var successOrder: Order?
    @State private var showHostelAddressSheet = false

    let cart: Cart

    var body: some View {
        NavigationStack {
            Group {
                if let viewModel {
                    checkoutContent(viewModel: viewModel)
                } else {
                    GagLoadingView(message: "Preparing checkout…")
                }
            }
            .background(GagColors.background.ignoresSafeArea())
            .navigationTitle("Checkout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
            .task { await setupViewModel() }
            .navigationDestination(isPresented: $showTracking) {
                if let successOrder {
                    OrderTrackingView(orderId: successOrder.id)
                } else {
                    GagLoadingView(message: "Loading order…")
                }
            }
            .sheet(isPresented: $showQR) {
                if let successOrder {
                    NavigationStack { OrderQRView(orderId: successOrder.id) }
                } else {
                    GagLoadingView(message: "Loading order…")
                }
            }
        }
    }

    private func setupViewModel() async {
        guard viewModel == nil else { return }
        let vm = CheckoutViewModel(
            cart: cart,
            repository: appState.repository,
            userEmail: appState.currentUser?.email,
            orderingMode: appState.orderingModeStore.mode,
            hostelAddress: appState.orderingModeStore.hostelAddress
        )
        self.viewModel = vm
        async let slotsTask: Void = vm.loadSlots()
        async let profileTask: User? = try? appState.fetchProfile()
        _ = await slotsTask
        if let phone = await profileTask?.phone, !phone.isEmpty {
            vm.updateUserPhone(phone)
        }
    }

    @ViewBuilder
    private func checkoutContent(viewModel: CheckoutViewModel) -> some View {
        switch viewModel.flowState {
        case .success(let order):
            confirmationContent(order: order)
                .sensoryFeedback(.success, trigger: order.id)
        default:
            checkoutForm(viewModel: viewModel)
        }
    }

    // MARK: - Form

    @ViewBuilder
    private func checkoutForm(viewModel: CheckoutViewModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                orderCard
                fulfillmentSection(viewModel: viewModel)
                instructionsSection(viewModel: viewModel)
                orderTotalsSection
                paymentMethodSection
                flowStatusSection(viewModel: viewModel)

                let placing: Bool = {
                    if case .placing = viewModel.flowState { return true }
                    if case .verifying = viewModel.flowState { return true }
                    if case .awaitingPayment = viewModel.flowState { return true }
                    return false
                }()
                GagButton(
                    title: viewModel.placeOrderButtonTitle,
                    isLoading: placing,
                    // Delivery without an address keeps the button tappable so
                    // it can open the address sheet (Android's identical CTA is
                    // a disabled dead-end; deliberate iOS fix).
                    isEnabled: viewModel.needsHostelAddress || viewModel.canPlaceOrder,
                    accessibilityIdentifier: "placeOrderButton",
                    action: {
                        if viewModel.needsHostelAddress {
                            showHostelAddressSheet = true
                        } else {
                            Task { await viewModel.placeOrder() }
                        }
                    }
                )
            }
            .padding(GagShapes.spacingL)
        }
        .sheet(isPresented: $showHostelAddressSheet) {
            HostelAddressSheet(address: appState.orderingModeStore.hostelAddress) { address in
                appState.orderingModeStore.setHostelAddress(address)
                viewModel.updateHostelAddress(address)
            }
        }
        .onChange(of: appState.orderingModeStore.mode) { _, newMode in
            viewModel.updateOrderingMode(newMode)
        }
        .onChange(of: appState.orderingModeStore.hostelAddress) { _, newAddress in
            viewModel.updateHostelAddress(newAddress)
        }
    }

    private var orderCard: some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingS) {
            HStack(spacing: GagShapes.spacingS) {
                Image(systemName: "storefront")
                    .font(.system(size: 14))
                    .foregroundStyle(GagColors.brandOrange)
                Text(cart.outletName.isEmpty ? "Outlet" : cart.outletName)
                    .font(GagTypography.titleSmall)
                    .foregroundStyle(GagColors.onSurface)
            }

            ForEach(cart.items) { item in
                HStack {
                    Text("\(item.foodName) × \(item.quantity)")
                        .font(GagTypography.bodyMedium)
                        .foregroundStyle(GagColors.onSurface)
                    Spacer()
                    Text(Formatters.price(item.itemTotal))
                        .font(GagTypography.bodyMedium)
                        .foregroundStyle(GagColors.onSurface)
                }
                if !item.selectedCustomizations.isEmpty {
                    Text(item.selectedCustomizations.map { $0.optionName }.joined(separator: ", "))
                        .font(GagTypography.bodySmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                }
            }

            Divider()
            SummaryRow(label: "Subtotal", value: cart.subtotal)
        }
        .gagCard()
    }

    private func fulfillmentSection(viewModel: CheckoutViewModel) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            Text("PICKUP DATE & SLOT")
                .font(GagTypography.eyebrow)
                .tracking(1.1)
                .foregroundStyle(GagColors.onSurfaceVariant)

            Text(viewModel.isDelivery ? "Delivery Details" : "Pickup Slot")
                .font(GagTypography.titleMedium)
                .foregroundStyle(GagColors.onSurface)

            if viewModel.isDelivery {
                hostelAddressRow(viewModel: viewModel)

                Text("Delivery time")
                    .font(GagTypography.labelMedium)
                    .foregroundStyle(GagColors.onSurfaceVariant)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: GagShapes.spacingS) {
                    ForEach(viewModel.availableDates) { option in
                        dateChip(option, viewModel: viewModel)
                    }
                }
            }

            slotsStateView(viewModel: viewModel)
        }
        .gagCard()
    }

    /// Delivery address summary inside checkout. Tapping Add/Change opens the
    /// same sheet used by Home and Outlet detail.
    private func hostelAddressRow(viewModel: CheckoutViewModel) -> some View {
        HStack(spacing: GagShapes.spacingM) {
            Image(systemName: "house.fill")
                .font(.system(size: 17))
                .foregroundStyle(GagColors.brandOrange)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("Deliver to hostel")
                    .font(GagTypography.labelSmall)
                    .foregroundStyle(GagColors.onSurfaceVariant)

                Text(
                    viewModel.hostelAddress.isComplete
                        ? viewModel.hostelAddress.displaySummary
                        : "Add hostel address"
                )
                .font(GagTypography.labelLarge)
                .fontWeight(.semibold)
                .foregroundStyle(
                    viewModel.hostelAddress.isComplete
                        ? GagColors.onSurface
                        : GagColors.brandOrange
                )
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)

            Spacer(minLength: 0)

            Button(viewModel.hostelAddress.isComplete ? "Change" : "Add") {
                showHostelAddressSheet = true
            }
            .font(GagTypography.labelMedium)
            .fontWeight(.semibold)
            .foregroundStyle(GagColors.brandOrange)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityIdentifier("checkoutHostelAddressAction")
        }
        .padding(GagShapes.spacingM)
        .background(GagColors.surfaceVariant)
        .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
        .overlay(
            GagShapes.cornerRadius(GagShapes.radiusLarge)
                .stroke(GagColors.ink, lineWidth: 1)
        )
    }

    /// Android's `03 · Special instructions` section.
    private func instructionsSection(viewModel: CheckoutViewModel) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            Text("Special Instructions")
                .font(GagTypography.titleSmall)
                .foregroundStyle(GagColors.onSurface)

            TextField(
                "e.g. Less spice, extra sauce…",
                text: Binding(
                    get: { viewModel.specialInstructions },
                    set: { viewModel.specialInstructions = $0 }
                ),
                axis: .vertical
            )
            .lineLimit(3...3)
            .font(GagTypography.bodyLarge)
            .foregroundStyle(GagColors.onSurface)
            .padding(GagShapes.spacingM)
            .frame(minHeight: 84, alignment: .topLeading)
            .background(GagColors.surfaceVariant)
            .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
            .overlay(
                GagShapes.cornerRadius(GagShapes.radiusLarge)
                    .stroke(GagColors.ink, lineWidth: 1.5)
            )
            .accessibilityIdentifier("specialInstructionsField")
            .accessibilityLabel("Special instructions, optional")
        }
        .gagCard()
    }

    private func dateChip(_ option: CheckoutViewModel.PickupDateOption, viewModel: CheckoutViewModel) -> some View {
        let isSelected = viewModel.selectedDate == option.value
        return Button {
            Task { await viewModel.selectDate(option.value) }
        } label: {
            Text(option.label)
                .font(GagTypography.labelLarge)
                .foregroundStyle(isSelected ? Color(hex: 0xFFFDF9) : GagColors.onSurface)
                .padding(.horizontal, GagShapes.spacingM)
                .frame(height: 36)
                .background(isSelected ? GagColors.brandOrange : GagColors.surface)
                .clipShape(GagShapes.cornerRadius(GagShapes.radiusPill))
                .overlay(
                    GagShapes.cornerRadius(GagShapes.radiusPill)
                        .stroke(GagColors.ink, lineWidth: isSelected ? 1.5 : 1)
                )
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("pickupDateChip")
        .accessibilityLabel(option.label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func slotsStateView(viewModel: CheckoutViewModel) -> some View {
        switch viewModel.slotsState {
        case .idle, .loading:
            HStack {
                ProgressView()
                    .tint(GagColors.brandOrange)
                Text("Loading slots…")
                    .font(GagTypography.bodyMedium)
                    .foregroundStyle(GagColors.onSurfaceVariant)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, GagShapes.spacingM)

        case .empty:
            VStack(spacing: GagShapes.spacingS) {
                Text(emptySlotsMessage(viewModel: viewModel))
                    .font(GagTypography.bodyMedium)
                    .foregroundStyle(GagColors.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                Button("Check Again") {
                    Task { await viewModel.retrySlots() }
                }
                .font(GagTypography.labelLarge)
                .foregroundStyle(GagColors.brandOrange)
            }
            .frame(maxWidth: .infinity)

        case .error(let message):
            VStack(spacing: GagShapes.spacingS) {
                Text(message)
                    .font(GagTypography.bodyMedium)
                    .foregroundStyle(GagColors.error)
                    .multilineTextAlignment(.center)
                Button("Retry") {
                    Task { await viewModel.retrySlots() }
                }
                .font(GagTypography.labelLarge)
                .foregroundStyle(GagColors.brandOrange)
            }
            .frame(maxWidth: .infinity)

        case .loaded(let slots):
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))], spacing: GagShapes.spacingS) {
                ForEach(slots) { slot in
                    PickupSlotRow(
                        slot: slot,
                        isSelected: viewModel.selectedSlot?.id == slot.id,
                        action: { viewModel.selectSlot(slot) }
                    )
                }
            }
        }
    }

    private func emptySlotsMessage(viewModel: CheckoutViewModel) -> String {
        let isToday = viewModel.selectedDate == viewModel.availableDates.first?.value
        return isToday
            ? "No more pickup slots available today. Try selecting another date."
            : "No pickup slots available for this date. Try another date."
    }

    private var orderTotalsSection: some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingS) {
            Text("Order Total")
                .font(GagTypography.titleSmall)
                .foregroundStyle(GagColors.onSurface)
            Divider()
            SummaryRow(label: "Subtotal", value: cart.subtotal)
            SummaryRow(label: "GST (5%)", value: cart.tax)
            Divider()
            SummaryRow(label: "Total", value: cart.total, isTotal: true)
        }
        .gagCard()
    }

    private var paymentMethodSection: some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            Text("Payment Method")
                .font(GagTypography.titleSmall)
                .foregroundStyle(GagColors.onSurface)

            // ONLINE only (product decision): the backend still supports
            // PAY_AT_COUNTER, but the student UI no longer offers it.
            HStack(spacing: GagShapes.spacingM) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(GagColors.brandOrange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(PaymentMethod.online.displayName)
                        .font(GagTypography.bodyMedium)
                        .foregroundStyle(GagColors.onSurface)
                    Text("Pay securely via Razorpay")
                        .font(GagTypography.labelSmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                }
                Spacer()
            }
            .padding(GagShapes.spacingM)
            .background(GagColors.surfaceVariant)
            .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Payment method: Online Payment. Pay securely via Razorpay.")
            .accessibilityIdentifier("onlinePaymentRow")
        }
        .gagCard()
    }

    @ViewBuilder
    private func flowStatusSection(viewModel: CheckoutViewModel) -> some View {
        switch viewModel.flowState {
        case .error(let message):
            VStack(spacing: GagShapes.spacingS) {
                Text(message)
                    .font(GagTypography.labelMedium)
                    .foregroundStyle(GagColors.error)
                    .multilineTextAlignment(.center)
                Button(viewModel.isPendingVerification ? "Retry Verification" : "Try Again") {
                    Task { await viewModel.retryAfterError() }
                }
                .font(GagTypography.labelLarge)
                .foregroundStyle(GagColors.brandOrange)
                if let orderId = viewModel.pendingVerificationOrderId {
                    Text("Order: \(orderId.prefix(8))…")
                        .font(GagTypography.labelSmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                }
            }
        case .paymentCancelled(let orderId):
            VStack(spacing: GagShapes.spacingS) {
                Text("Payment was cancelled. Your order is kept and your cart is intact — you can retry payment.")
                    .font(GagTypography.labelMedium)
                    .foregroundStyle(GagColors.amber)
                    .multilineTextAlignment(.center)
                Button("Retry Payment") {
                    Task { await viewModel.retryAfterError() }
                }
                .font(GagTypography.labelLarge)
                .foregroundStyle(GagColors.brandOrange)
                Text("Order: \(orderId.prefix(8))…")
                    .font(GagTypography.labelSmall)
                    .foregroundStyle(GagColors.onSurfaceVariant)
            }
        case .awaitingPayment:
            VStack(spacing: GagShapes.spacingS) {
                HStack {
                    ProgressView().tint(GagColors.brandOrange)
                    Text("Waiting for payment…")
                        .font(GagTypography.bodyMedium)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                }
                // Escape hatch: the native sheet can be killed without a
                // callback (backgrounding, OS reclaim). Cancelling keeps the
                // order and cart intact for a later retry.
                Button("Cancel Payment") {
                    viewModel.cancelAwaitingPayment()
                }
                .font(GagTypography.labelLarge)
                .foregroundStyle(GagColors.brandOrange)
            }
        case .verifying:
            HStack {
                ProgressView().tint(GagColors.brandOrange)
                Text("Verifying payment…")
                    .font(GagTypography.bodyMedium)
                    .foregroundStyle(GagColors.onSurfaceVariant)
            }
        default:
            EmptyView()
        }
    }

    // MARK: - Confirmation (mirrors Android OrderConfirmation)

    private func confirmationContent(order: Order) -> some View {
        ScrollView {
            VStack(spacing: GagShapes.spacingL) {
                VStack(spacing: GagShapes.spacingM) {
                    CraveBlob(systemImage: "checkmark", tint: GagColors.craveChartreuse, size: 78)
                    Text("ORDER CONFIRMED")
                        .font(GagTypography.eyebrow)
                        .tracking(1.2)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                    Text("Order Placed!")
                        .font(GagTypography.displaySmall)
                        .foregroundStyle(GagColors.onSurface)
                    Text("Campus Checkout")
                        .font(GagTypography.titleMedium)
                        .foregroundStyle(GagColors.brandOrange)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, GagShapes.spacingL)

                CraveBrutalCard {
                    VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                        Text(order.outletName)
                            .font(GagTypography.titleMedium)
                            .foregroundStyle(GagColors.onSurface)
                        Text("Order \(order.orderNumber)")
                            .font(GagTypography.mono)
                            .foregroundStyle(GagColors.brandOrange)
                        if let slot = order.pickupSlot {
                            confirmationRow("Pickup", slot.displayTime)
                        }
                        confirmationRow("Total", Formatters.price(order.total))
                        confirmationRow("Payment", order.paymentMethod.displayName)
                        confirmationRow("Status", order.status.displayName)

                        HStack(spacing: GagShapes.spacingM) {
                            GagButton(title: "Track Order", style: .primary) {
                                successOrder = order
                                showTracking = true
                            }
                            GagButton(title: "Pickup QR", style: .secondary) {
                                successOrder = order
                                showQR = true
                            }
                        }
                        .padding(.top, GagShapes.spacingS)
                    }
                }

                Text("You'll receive a notification when it's ready for pickup.")
                    .font(GagTypography.bodyMedium)
                    .foregroundStyle(GagColors.onSurfaceVariant)
                    .multilineTextAlignment(.center)

                Button("Done") { dismiss() }
                    .font(GagTypography.labelLarge)
                    .foregroundStyle(GagColors.onSurfaceVariant)
            }
            .padding(GagShapes.spacingL)
        }
    }

    private func confirmationRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(GagTypography.bodyMedium)
                .foregroundStyle(GagColors.onSurfaceVariant)
            Spacer()
            Text(value)
                .font(GagTypography.bodyMedium)
                .foregroundStyle(GagColors.onSurface)
        }
    }
}

struct PickupSlotRow: View {
    let slot: PickupSlot
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(slot.displayTime)
                    .font(GagTypography.labelLarge)
                    .foregroundStyle(GagColors.onSurface)
                if slot.status == .full {
                    Text("FULL")
                        .font(GagTypography.labelSmall)
                        .foregroundStyle(GagColors.slotFull)
                } else {
                    Text("\(slot.availableCount) left")
                        .font(GagTypography.labelSmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(GagShapes.spacingM)
            .background(isSelected ? GagColors.brandOrangeContainer : GagColors.surface)
            .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
            .overlay(
                GagShapes.cornerRadius(GagShapes.radiusLarge)
                    .stroke(isSelected ? GagColors.ink : GagColors.outline, lineWidth: isSelected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("pickupSlotRow")
        .disabled(!slot.isSelectable)
        .opacity(slot.isSelectable ? 1 : 0.5)
    }
}
