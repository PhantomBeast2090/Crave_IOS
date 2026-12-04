import SwiftUI

/// Order detail (mirrors Android OrderDetailScreen): header, items, totals,
/// instructions, cancellation reason, and status-appropriate actions.
struct OrderDetailView: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel: OrderDetailViewModel?
    @State private var showTracking = false
    @State private var showQR = false
    @State private var showCancelConfirm = false
    /// Non-nil while the review composer sheet is open (food or outlet).
    @State private var composerTarget: ReviewComposerTarget?
    let orderId: String

    var body: some View {
        Group {
            if let viewModel {
                content(viewModel: viewModel)
            } else {
                GagLoadingView(message: "Loading order…")
            }
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Order Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task { await setupViewModel() }
        .task {
            for await status in appState.repository.orders.observeOrderStatus(orderId: orderId) {
                viewModel?.applyStatus(status)
            }
        }
        .navigationDestination(isPresented: $showTracking) {
            OrderTrackingView(orderId: orderId)
        }
        .sheet(isPresented: $showQR) {
            NavigationStack { OrderQRView(orderId: orderId) }
        }
        .sheet(item: $composerTarget) { target in
            ReviewComposerView(target: target) {
                // Re-read the student's reviews so the CTA flips to "Edit
                // Review" without leaving the screen.
                Task { await viewModel?.refreshReviews() }
            }
        }
    }

    private func setupViewModel() async {
        guard viewModel == nil else { return }
        let vm = OrderDetailViewModel(orderId: orderId, repository: appState.repository)
        self.viewModel = vm
        await vm.load()
    }

    @ViewBuilder
    private func content(viewModel: OrderDetailViewModel) -> some View {
        switch viewModel.state {
        case .idle, .loading:
            GagLoadingView(message: "Loading order…")
        case .error(let message):
            GagErrorView(message: message) {
                Task { await viewModel.refresh() }
            }
            .padding(.horizontal, GagShapes.spacingL)
        case .loaded(let order):
            detailContent(order: order, viewModel: viewModel)
        }
    }

    private func detailContent(order: Order, viewModel: OrderDetailViewModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                headerCard(order)
                itemsCard(order, viewModel: viewModel)
                summaryCard(order)
                outletReviewCard(order, viewModel: viewModel)

                if let instructions = order.specialInstructions, !instructions.isEmpty {
                    VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                        Text("Special Instructions")
                            .font(GagTypography.labelLarge)
                            .foregroundStyle(GagColors.onSurface)
                        Text(instructions)
                            .font(GagTypography.bodyMedium)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                    }
                    .gagCard()
                }

                if let reason = order.cancellationReason, !reason.isEmpty {
                    VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                        Text("Cancellation Reason")
                            .font(GagTypography.labelLarge)
                            .foregroundStyle(GagColors.error)
                        Text(reason)
                            .font(GagTypography.bodySmall)
                            .foregroundStyle(GagColors.error)
                    }
                    .gagCard()
                }

                actionsSection(order: order, viewModel: viewModel)
                if let cancelError = viewModel.cancelError {
                    Text(cancelError)
                        .font(GagTypography.labelMedium)
                        .foregroundStyle(GagColors.error)
                }
            }
            .padding(GagShapes.spacingL)
        }
        .refreshable { await viewModel.refresh() }
        .confirmationDialog("Cancel this order?", isPresented: $showCancelConfirm, titleVisibility: .visible) {
            Button("Cancel Order", role: .destructive) {
                Task { await viewModel.cancel() }
            }
            Button("Keep Order", role: .cancel) {}
        }
    }

    private func headerCard(_ order: Order) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingS) {
            HStack {
                Text(order.orderNumber)
                    .font(GagTypography.titleMedium)
                    .foregroundStyle(GagColors.onSurface)
                Spacer()
                OrderStatusBadge(status: order.status)
            }
            if !order.outletName.isEmpty {
                Text(order.outletName)
                    .font(GagTypography.bodyMedium)
                    .foregroundStyle(GagColors.onSurfaceVariant)
            }
            HStack(spacing: GagShapes.spacingM) {
                if let slot = order.pickupSlot {
                    Label("Pickup: \(slot.displayTime)", systemImage: "clock")
                        .foregroundStyle(GagColors.info)
                }
                Label(Formatters.relativeTime(order.createdAt), systemImage: "calendar")
                    .foregroundStyle(GagColors.onSurfaceVariant)
            }
            .font(GagTypography.labelMedium)
        }
        .gagCard()
    }

    private func itemsCard(_ order: Order, viewModel: OrderDetailViewModel) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            Text("Items")
                .font(GagTypography.titleSmall)
                .foregroundStyle(GagColors.onSurface)
            ForEach(Array(order.items.enumerated()), id: \.element.id) { index, item in
                VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                    HStack(spacing: GagShapes.spacingM) {
                        CraveDishPhotoView(orderItem: item)
                            .frame(width: 44, height: 44)
                            .clipped()
                            .clipShape(GagShapes.cornerRadius(GagShapes.radiusMedium))
                            .overlay(
                                GagShapes.cornerRadius(GagShapes.radiusMedium)
                                    .stroke(GagColors.ink, lineWidth: 1)
                            )

                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                VegIndicator(isVeg: item.isVeg)
                                Text(item.foodName)
                                    .font(GagTypography.bodyMedium)
                                    .foregroundStyle(GagColors.onSurface)
                            }
                            if !item.customizations.isEmpty {
                                Text(item.customizations.joined(separator: ", "))
                                    .font(GagTypography.bodySmall)
                                    .foregroundStyle(GagColors.onSurfaceVariant)
                            }
                        }
                        Spacer()
                        VStack(alignment: .trailing) {
                            Text("\(item.quantity) × \(Formatters.price(item.unitPrice))")
                                .font(GagTypography.labelMedium)
                                .foregroundStyle(GagColors.onSurfaceVariant)
                            Text(Formatters.price(item.totalPrice))
                                .font(GagTypography.labelLarge)
                                .foregroundStyle(GagColors.onSurface)
                        }
                    }

                    if order.status == .pickedUp {
                        foodReviewRow(order: order, item: item, viewModel: viewModel)
                    }
                }

                if index < order.items.count - 1 {
                    Divider()
                }
            }
        }
        .gagCard()
    }

    /// Per-item review affordance, only after pickup (Android parity).
    @ViewBuilder
    private func foodReviewRow(order: Order, item: OrderItem, viewModel: OrderDetailViewModel) -> some View {
        if viewModel.reviewsLoaded {
            if let review = viewModel.itemReviews[item.id] {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Your review")
                            .font(GagTypography.labelSmall)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                        StarRatingView(rating: review.rating, size: 12)
                    }
                    Spacer()
                    reviewTextButton("Edit Review", identifier: "editFoodReviewButton") {
                        composerTarget = .food(
                            orderId: order.id,
                            orderItemId: item.id,
                            foodItemId: item.foodItemId,
                            foodName: item.foodName,
                            existing: ExistingReviewSnapshot(
                                id: review.id,
                                rating: review.rating,
                                text: review.comment
                            )
                        )
                    }
                }
            } else {
                HStack {
                    Spacer()
                    reviewTextButton("Rate this food", identifier: "rateFoodButton") {
                        composerTarget = .food(
                            orderId: order.id,
                            orderItemId: item.id,
                            foodItemId: item.foodItemId,
                            foodName: item.foodName,
                            existing: nil
                        )
                    }
                }
            }
        }
    }

    /// Outlet-level review card, only after pickup (Android parity).
    @ViewBuilder
    private func outletReviewCard(_ order: Order, viewModel: OrderDetailViewModel) -> some View {
        if order.status == .pickedUp && viewModel.reviewsLoaded {
            VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                if let review = viewModel.outletReview {
                    HStack {
                        Text("Your Outlet Review")
                            .font(GagTypography.titleSmall)
                            .foregroundStyle(GagColors.onSurface)
                        Spacer()
                        reviewTextButton("Edit Review", identifier: "editOutletReviewButton") {
                            composerTarget = .outlet(
                                outletId: order.outletId,
                                orderId: order.id,
                                outletName: order.outletName,
                                existing: ExistingReviewSnapshot(
                                    id: review.id,
                                    rating: review.rating,
                                    text: review.comment
                                )
                            )
                        }
                    }
                    StarRatingView(rating: review.rating, size: 16)
                    if let text = review.comment {
                        Text("\"\(text)\"")
                            .font(GagTypography.bodyMedium)
                            .foregroundStyle(GagColors.onSurface)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text("Rate your experience")
                        .font(GagTypography.titleSmall)
                        .foregroundStyle(GagColors.onSurface)
                    Text("How was your order?")
                        .font(GagTypography.bodyMedium)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                    GagButton(
                        title: "Submit Outlet Review",
                        accessibilityIdentifier: "rateOutletButton"
                    ) {
                        composerTarget = .outlet(
                            outletId: order.outletId,
                            orderId: order.id,
                            outletName: order.outletName,
                            existing: nil
                        )
                    }
                    .padding(.top, GagShapes.spacingS)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .gagCard()
        }
    }

    /// Text-style action matching Android's `TextButton` ("Edit Review" /
    /// "Rate this food") with a 44 pt hit target.
    private func reviewTextButton(
        _ title: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(GagTypography.labelMedium)
                .fontWeight(.bold)
                .foregroundStyle(GagColors.brandOrange)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private func summaryCard(_ order: Order) -> some View {
        VStack(spacing: GagShapes.spacingS) {
            SummaryRow(label: "Subtotal", value: order.subtotal)
            if order.tax > 0 {
                SummaryRow(label: "Tax & Fees", value: order.tax)
            }
            Divider()
            SummaryRow(label: "Total", value: order.total, isTotal: true)
            HStack {
                Text(order.paymentMethod.displayName)
                    .font(GagTypography.labelMedium)
                    .foregroundStyle(GagColors.onSurfaceVariant)
                Spacer()
                Text(order.paymentStatus.rawValue.capitalized)
                    .font(GagTypography.labelMedium)
                    .foregroundStyle(order.paymentStatus.isSettled ? GagColors.success : GagColors.amber)
            }
        }
        .gagCard()
    }

    @ViewBuilder
    private func actionsSection(order: Order, viewModel: OrderDetailViewModel) -> some View {
        if order.status == .ready {
            GagButton(title: "Show Pickup QR", action: { showQR = true })
        }
        if order.status.isActive && order.status != .ready {
            GagButton(title: "Track Order", action: { showTracking = true })
        }
        if order.status == .placed || order.status == .created {
            GagButton(
                title: "Cancel Order",
                style: .danger,
                isLoading: viewModel.isCancelling,
                action: { showCancelConfirm = true }
            )
        }
        NavigationLink {
            ReportProblemView(orderId: order.id, outletId: order.outletId)
        } label: {
            HStack {
                Image(systemName: "exclamationmark.bubble")
                Text("Report a Problem")
                    .font(GagTypography.labelLarge)
            }
            .foregroundStyle(GagColors.onSurface)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(GagColors.surface)
            .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
            .overlay(
                GagShapes.cornerRadius(GagShapes.radiusLarge)
                    .stroke(GagColors.ink, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("reportProblemButton")
    }
}
