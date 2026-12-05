import SwiftUI
import Observation

@MainActor
@Observable
final class ParentOrderTrackingViewModel {
    private(set) var group: CheckoutGroup?
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private(set) var cancellingOrderId: String?

    private let groupId: String
    private let ordersRepo: OrderRepository
    private let paymentRepo: PaymentRepository
    private var realtimeTasks: [Task<Void, Never>] = []

    init(
        groupId: String,
        ordersRepo: OrderRepository,
        paymentRepo: PaymentRepository
    ) {
        self.groupId = groupId
        self.ordersRepo = ordersRepo
        self.paymentRepo = paymentRepo
    }

    func load() async {
        isLoading = group == nil
        errorMessage = nil
        defer { isLoading = false }
        do {
            let loaded = try await ordersRepo.getCheckoutGroup(id: groupId)
            group = loaded
            subscribeRealtime(for: loaded.orders)
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func stop() {
        realtimeTasks.forEach { $0.cancel() }
        realtimeTasks.removeAll()
    }

    func cancelChild(_ order: Order, reason: String = "Cancelled by customer") async {
        guard cancellingOrderId == nil else { return }
        cancellingOrderId = order.id
        errorMessage = nil
        defer { cancellingOrderId = nil }
        do {
            _ = try await ordersRepo.cancelChildOrder(orderId: order.id, reason: reason)
            if order.paymentMethod == .online && order.paymentStatus.isSettled {
                _ = try? await paymentRepo.initiateRefund(orderId: order.id, reason: reason)
            }
            await load()
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func subscribeRealtime(for orders: [Order]) {
        stop()
        for order in orders {
            let task = Task { @MainActor [weak self] in
                guard let self else { return }
                for await newStatus in self.ordersRepo.observeOrderStatus(orderId: order.id) {
                    if Task.isCancelled { break }
                    self.patchChildStatus(orderId: order.id, status: newStatus)
                }
            }
            realtimeTasks.append(task)
        }
    }

    private func patchChildStatus(orderId: String, status: OrderStatus) {
        guard var current = group,
              let index = current.orders.firstIndex(where: { $0.id == orderId }) else { return }
        let old = current.orders[index]
        guard old.status != status else { return }
        let updated = Order(
            id: old.id,
            orderNumber: old.orderNumber,
            userId: old.userId,
            vendorId: old.vendorId,
            outletId: old.outletId,
            outletName: old.outletName,
            items: old.items,
            subtotal: old.subtotal,
            tax: old.tax,
            total: old.total,
            status: status,
            pickupSlot: old.pickupSlot,
            estimatedPrepMinutes: old.estimatedPrepMinutes,
            actualPrepMinutes: old.actualPrepMinutes,
            createdAt: old.createdAt,
            placedAt: old.placedAt,
            acceptedAt: old.acceptedAt,
            preparingAt: old.preparingAt,
            readyAt: old.readyAt,
            pickedUpAt: old.pickedUpAt,
            cancelledAt: old.cancelledAt,
            cancellationReason: old.cancellationReason,
            paymentStatus: old.paymentStatus,
            paymentMethod: old.paymentMethod,
            specialInstructions: old.specialInstructions,
            qrToken: old.qrToken,
            checkoutGroupId: old.checkoutGroupId,
            discountAmount: old.discountAmount,
            refundStatus: old.refundStatus
        )
        var orders = current.orders
        orders[index] = updated
        current = CheckoutGroup(
            id: current.id,
            groupNumber: current.groupNumber,
            userId: current.userId,
            subtotal: current.subtotal,
            discountAmount: current.discountAmount,
            tax: current.tax,
            total: current.total,
            paymentMethod: current.paymentMethod,
            paymentStatus: current.paymentStatus,
            status: CheckoutGroupStatus.aggregate(from: orders),
            orders: orders,
            createdAt: current.createdAt
        )
        group = current
    }
}

struct ParentOrderTrackingView: View {
    let groupId: String
    @Environment(AppState.self) private var appState
    @State private var viewModel: ParentOrderTrackingViewModel?
    @State private var qrOrderId: String?
    @State private var cancelTarget: Order?

    var body: some View {
        Group {
            if let viewModel {
                content(viewModel: viewModel)
            } else {
                GagLoadingView(message: "Loading stall tickets…")
            }
        }
        .background(AppTheme.screenBackground.ignoresSafeArea())
        .navigationTitle("Market Order")
        .navigationBarTitleDisplayMode(.inline)
        .task { await setup() }
        .onDisappear { viewModel?.stop() }
        .sheet(
            item: Binding(
                get: { qrOrderId.map { QRTarget(id: $0) } },
                set: { qrOrderId = $0?.id }
            )
        ) { target in
            NavigationStack { OrderQRView(orderId: target.id) }
        }
        .confirmationDialog(
            "Cancel this stall's ticket?",
            isPresented: Binding(
                get: { cancelTarget != nil },
                set: { if !$0 { cancelTarget = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let order = cancelTarget {
                Button("Cancel \(order.outletName)", role: .destructive) {
                    Task { await viewModel?.cancelChild(order) }
                }
            }
            Button("Keep Order", role: .cancel) {}
        } message: {
            Text("Only this stall's items will be cancelled. Any other stalls in your order remain active, and online payments are refunded for cancelled items.")
        }
    }

    private func setup() async {
        if viewModel == nil {
            viewModel = ParentOrderTrackingViewModel(
                groupId: groupId,
                ordersRepo: appState.repository.orders,
                paymentRepo: appState.repository.payments
            )
        }
        await viewModel?.load()
    }

    @ViewBuilder
    private func content(viewModel: ParentOrderTrackingViewModel) -> some View {
        if viewModel.isLoading && viewModel.group == nil {
            GagLoadingView(message: "Loading stall tickets…")
        } else if let group = viewModel.group {
            ScrollView {
                VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                    parentSummaryCard(group)

                    if let error = viewModel.errorMessage {
                        Text(error)
                            .font(GagTypography.labelMedium)
                            .foregroundStyle(GagColors.error)
                    }

                    Text("STALL TICKETS (\(group.orders.count))")
                        .font(GagTypography.eyebrow)
                        .foregroundStyle(GagColors.onSurfaceVariant)

                    ForEach(group.orders) { order in
                        childOrderCard(order, viewModel: viewModel)
                    }
                }
                .padding(GagShapes.spacingL)
            }
            .refreshable { await viewModel.load() }
        } else {
            GagErrorView(message: viewModel.errorMessage ?? "Couldn't load order.") {
                Task { await viewModel.load() }
            }
            .padding(GagShapes.spacingL)
        }
    }

    private func parentSummaryCard(_ group: CheckoutGroup) -> some View {
        CraveBrutalCard(padding: GagShapes.spacingL) {
            VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("UNIFIED MARKET RECEIPT")
                            .font(GagTypography.eyebrow)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                        Text(group.groupNumber)
                            .font(GagTypography.titleMedium)
                            .foregroundStyle(GagColors.onSurface)
                    }
                    Spacer()
                    Text(group.status.displayName)
                        .font(GagTypography.labelMedium)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(GagColors.brandOrangeContainer)
                        .foregroundStyle(GagColors.brandOrange)
                        .clipShape(Capsule())
                }

                Divider()
                SummaryRow(label: "Subtotal", value: group.subtotal)
                if group.discountAmount > 0 {
                    HStack {
                        Text("Reward Savings")
                            .font(GagTypography.bodyMedium)
                            .foregroundStyle(GagColors.success)
                        Spacer()
                        Text("-\(Formatters.price(group.discountAmount))")
                            .font(GagTypography.labelLarge)
                            .monospacedDigit()
                            .foregroundStyle(GagColors.success)
                    }
                }
                SummaryRow(label: "Tax", value: group.tax)
                Divider()
                SummaryRow(label: "Total Paid", value: group.total, isTotal: true)
            }
        }
    }

    private func childOrderCard(_ order: Order, viewModel: ParentOrderTrackingViewModel) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(order.outletName.isEmpty ? "Campus Stall" : order.outletName)
                        .font(GagTypography.titleSmall)
                        .foregroundStyle(GagColors.onSurface)
                    Text("#\(order.orderNumber)")
                        .font(GagTypography.mono)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                }
                Spacer()
                OrderStatusBadge(status: order.status)
            }

            if let slot = order.pickupSlot {
                Label("Pickup: \(slot.displayTime)", systemImage: "clock")
                    .font(GagTypography.labelMedium)
                    .foregroundStyle(GagColors.brandOrange)
            }

            ForEach(order.items) { item in
                HStack {
                    Text("\(item.quantity)× \(item.foodName)")
                        .font(GagTypography.bodySmall)
                        .foregroundStyle(GagColors.onSurface)
                    Spacer()
                    Text(Formatters.price(item.totalPrice))
                        .font(GagTypography.labelMedium)
                        .monospacedDigit()
                        .foregroundStyle(GagColors.onSurfaceVariant)
                }
            }

            if order.status == .cancelled || order.status == .rejected || order.status == .refunded {
                let refundLabel = order.refundStatus ?? (order.paymentStatus == .refunded ? "PROCESSED" : (order.paymentStatus.isSettled ? "REFUND INITIATED" : "CANCELLED"))
                Text("Refund status: \(refundLabel)")
                    .font(GagTypography.labelSmall)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(GagColors.amber.opacity(0.16))
                    .foregroundStyle(GagColors.amberDark)
                    .clipShape(Capsule())
            }

            HStack(spacing: GagShapes.spacingS) {
                if order.status.isActive {
                    GagButton(title: "Pickup QR", style: .primary) {
                        qrOrderId = order.id
                    }
                }
                NavigationLink {
                    OrderTrackingView(orderId: order.id)
                } label: {
                    Text("Track")
                        .font(GagTypography.labelLarge)
                        .foregroundStyle(GagColors.onSurface)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(GagColors.surfaceSubtle)
                        .clipShape(RoundedRectangle(cornerRadius: GagShapes.radiusControl, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: GagShapes.radiusControl, style: .continuous)
                                .stroke(GagColors.cardBorder, lineWidth: 1.25)
                        )
                }
                .buttonStyle(.plain)

                if order.status == .placed || order.status == .created {
                    Button {
                        cancelTarget = order
                    } label: {
                        Text(viewModel.cancellingOrderId == order.id ? "…" : "Cancel")
                            .font(GagTypography.labelLarge)
                            .foregroundStyle(GagColors.error)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.cancellingOrderId != nil)
                }
            }
        }
        .padding(GagShapes.spacingM)
        .craveSurface(level: .level1, radius: GagShapes.radiusCard, fill: GagColors.surfacePrimary)
    }
}

private struct QRTarget: Identifiable {
    let id: String
}
