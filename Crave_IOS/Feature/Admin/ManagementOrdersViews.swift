import SwiftUI

struct ManagementOrdersView: View {
    enum Filter: String, CaseIterable, Identifiable {
        case all = "All"
        case placed = "Placed"
        case accepted = "Accepted"
        case preparing = "Preparing"
        case ready = "Ready"
        case pickedUp = "Picked Up"
        case cancelled = "Cancelled"
        var id: String { rawValue }
    }

    @Environment(AppState.self) private var appState
    @State private var orders: [Order] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var query = ""
    @State private var filter: Filter = .all

    private var filteredOrders: [Order] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return orders.filter { order in
            let matchesStatus: Bool = switch filter {
            case .all: true
            case .placed: order.status == .placed
            case .accepted: order.status == .accepted
            case .preparing: order.status == .preparing
            case .ready: order.status == .ready
            case .pickedUp: order.status == .pickedUp
            case .cancelled: order.status == .cancelled || order.status == .rejected || order.status == .expired
            }
            if !matchesStatus { return false }
            if q.isEmpty { return true }
            return order.orderNumber.lowercased().contains(q)
                || order.outletName.lowercased().contains(q)
        }
    }

    var body: some View {
        Group {
            if isLoading {
                GagLoadingView(message: "Loading campus orders…")
            } else if let errorMessage, orders.isEmpty {
                GagErrorView(message: errorMessage) { Task { await load() } }
                    .padding(.horizontal, GagShapes.pagePadding)
            } else {
                VStack(spacing: 0) {
                    VStack(spacing: GagShapes.spacingS) {
                        HStack(spacing: GagShapes.spacingS) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(GagColors.onSurfaceVariant)
                            TextField("Search order # or outlet…", text: $query)
                                .font(GagTypography.bodyMedium)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                        }
                        .padding(.horizontal, GagShapes.spacingM)
                        .frame(height: 44)
                        .craveSurface(
                            level: .level2,
                            radius: GagShapes.radiusButton,
                            fill: GagColors.surfaceElevated
                        )

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: GagShapes.spacingS) {
                                ForEach(Filter.allCases) { option in
                                    let selected = filter == option
                                    Button {
                                        filter = option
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
                        }
                    }
                    .padding(.horizontal, GagShapes.pagePadding)
                    .padding(.top, GagShapes.spacingS)

                    if filteredOrders.isEmpty {
                        GagEmptyView(icon: "receipt", title: "No matching orders", message: "")
                        Spacer()
                    } else {
                        ScrollView {
                            LazyVStack(spacing: GagShapes.spacingM) {
                                ForEach(filteredOrders) { order in
                                    NavigationLink {
                                        ManagementOrderDetailView(order: order)
                                    } label: {
                                        CravePanel(borderColor: GagColors.ink, padding: GagShapes.spacingM) {
                                            VStack(alignment: .leading, spacing: 6) {
                                                HStack {
                                                    Text(order.orderNumber)
                                                        .font(GagTypography.mono)
                                                        .foregroundStyle(GagColors.onSurface)
                                                    Spacer()
                                                    OrderStatusBadge(status: order.status)
                                                }
                                                Text(order.outletName.isEmpty ? "Outlet" : order.outletName)
                                                    .font(GagTypography.titleSmall)
                                                    .foregroundStyle(GagColors.onSurface)
                                                HStack {
                                                    Text(Formatters.price(order.total))
                                                        .font(GagTypography.mono)
                                                    Spacer()
                                                    Text(order.paymentStatus.rawValue.capitalized)
                                                        .font(GagTypography.labelSmall)
                                                        .foregroundStyle(order.paymentStatus.isSettled ? GagColors.success : GagColors.amberDark)
                                                }
                                            }
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(GagShapes.pagePadding)
                        }
                        .refreshable { await load() }
                    }
                }
            }
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Campus Orders")
        .task { await load() }
    }

    @MainActor
    private func load() async {
        isLoading = orders.isEmpty
        errorMessage = nil
        defer { isLoading = false }
        do {
            orders = try await appState.repository.management.getAllOrders(limit: 100)
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ManagementOrderDetailView: View {
    let order: Order

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                CraveBrutalCard {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(order.orderNumber)
                                .font(GagTypography.mono)
                            Spacer()
                            OrderStatusBadge(status: order.status)
                        }
                        Text(order.outletName)
                            .font(GagTypography.titleLarge)
                        if let slot = order.pickupSlot {
                            Label("Pickup: \(slot.displayTime)", systemImage: "clock")
                                .font(GagTypography.bodySmall)
                                .foregroundStyle(GagColors.onSurfaceVariant)
                        }
                        Text("Payment: \(order.paymentMethod.displayName) · \(order.paymentStatus.rawValue.capitalized)")
                            .font(GagTypography.labelMedium)
                            .foregroundStyle(order.paymentStatus.isSettled ? GagColors.success : GagColors.amberDark)
                    }
                }

                CravePanel(borderColor: GagColors.ink) {
                    VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                        Text("ITEMS")
                            .font(GagTypography.eyebrow)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                        ForEach(order.items) { item in
                            HStack {
                                VegIndicator(isVeg: item.isVeg, size: 12)
                                Text("\(item.foodName) × \(item.quantity)")
                                    .font(GagTypography.bodyMedium)
                                Spacer()
                                Text(Formatters.price(item.totalPrice))
                                    .font(GagTypography.mono)
                            }
                            if !item.customizations.isEmpty {
                                Text(item.customizations.joined(separator: ", "))
                                    .font(GagTypography.bodySmall)
                                    .foregroundStyle(GagColors.onSurfaceVariant)
                            }
                        }
                        Divider()
                        SummaryRow(label: "Subtotal", value: order.subtotal)
                        if order.tax > 0 {
                            SummaryRow(label: "GST", value: order.tax)
                        }
                        SummaryRow(label: "Total", value: order.total, isTotal: true)
                    }
                }

                if let note = order.specialInstructions, !note.isEmpty {
                    CravePanel(borderColor: GagColors.ink) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("SPECIAL INSTRUCTIONS")
                                .font(GagTypography.eyebrow)
                                .foregroundStyle(GagColors.onSurfaceVariant)
                            Text(note)
                                .font(GagTypography.bodyMedium)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                if let reason = order.cancellationReason, !reason.isEmpty {
                    CravePanel(background: GagColors.errorContainer, borderColor: GagColors.error) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("CANCELLATION REASON")
                                .font(GagTypography.eyebrow)
                                .foregroundStyle(GagColors.error)
                            Text(reason)
                                .font(GagTypography.bodyMedium)
                                .foregroundStyle(GagColors.error)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(GagShapes.pagePadding)
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Order Detail")
        .navigationBarTitleDisplayMode(.inline)
    }
}
