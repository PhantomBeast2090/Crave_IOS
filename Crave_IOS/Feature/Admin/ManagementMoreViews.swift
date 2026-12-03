import SwiftUI

struct ManagementMoreHubView: View {
    @Environment(AppState.self) private var appState
    let dashboardViewModel: AdminDashboardViewModel?
    @State private var showSignOutConfirmation = false

    var body: some View {
        List {
            Section("Vendors & Kitchens") {
                NavigationLink { ManagementVendorsView() } label: {
                    Label("Vendors & Approvals", systemImage: "person.badge.shield.checkmark")
                }
                if let dashboardViewModel {
                    NavigationLink {
                        ManagementOutletsView(outlets: dashboardViewModel.outlets, viewModel: dashboardViewModel)
                    } label: {
                        Label("Campus Outlets", systemImage: "storefront")
                    }
                }
                NavigationLink { ManagementMenuView() } label: {
                    Label("Campus Menu", systemImage: "menucard")
                }
            }

            Section("Finance & Directory") {
                NavigationLink { ManagementPaymentsView() } label: {
                    Label("Payments Ledger", systemImage: "indianrupeesign.circle")
                }
                NavigationLink { ManagementUsersView() } label: {
                    Label("Users Directory", systemImage: "person.3")
                }
            }

            Section("Account") {
                NavigationLink { SettingsView() } label: {
                    Label("Settings", systemImage: "gearshape")
                }
                Button("Sign Out", role: .destructive) { showSignOutConfirmation = true }
            }
        }
        .scrollContentBackground(.hidden)
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Management")
        .confirmationDialog("Sign out of Crave?", isPresented: $showSignOutConfirmation, titleVisibility: .visible) {
            Button("Sign Out", role: .destructive) {
                Task { await appState.signOut() }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct ManagementVendorsView: View {
    @Environment(AppState.self) private var appState
    @State private var vendors: [ManagementUser] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    private var pendingVendors: [ManagementUser] {
        vendors.filter { $0.role == .pendingVendor }
    }

    private var approvedVendors: [ManagementUser] {
        vendors.filter { $0.role == .vendor }
    }

    var body: some View {
        Group {
            if isLoading {
                GagLoadingView(message: "Loading vendors…")
            } else if let errorMessage, vendors.isEmpty {
                GagErrorView(message: errorMessage) { Task { await load() } }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                        if !pendingVendors.isEmpty {
                            CraveHeading(eyebrow: "NEEDS REVIEW", title: "Pending Applications")
                            ForEach(pendingVendors) { vendor in
                                vendorLink(vendor)
                            }
                        }

                        CraveHeading(eyebrow: "ACTIVE DIRECTORY", title: "Approved Vendors")
                        if approvedVendors.isEmpty {
                            Text("No approved vendors found.")
                                .font(GagTypography.bodyMedium)
                                .foregroundStyle(GagColors.onSurfaceVariant)
                        } else {
                            ForEach(approvedVendors) { vendor in
                                vendorLink(vendor)
                            }
                        }
                    }
                    .padding(GagShapes.pagePadding)
                }
                .refreshable { await load() }
            }
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Vendors")
        .task { await load() }
    }

    private func vendorLink(_ vendor: ManagementUser) -> some View {
        NavigationLink {
            ManagementVendorDetailView(vendor: vendor, onUpdated: { Task { await load() } })
        } label: {
            CravePanel(borderColor: GagColors.ink, padding: GagShapes.spacingM) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(vendor.name).font(GagTypography.titleSmall)
                        Text(vendor.email)
                            .font(GagTypography.bodySmall)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                        if !vendor.outlets.isEmpty {
                            Text(vendor.outlets.map(\.name).joined(separator: ", "))
                                .font(GagTypography.labelSmall)
                                .foregroundStyle(GagColors.brandOrange)
                        }
                    }
                    Spacer()
                    CraveStateBadge(
                        text: vendor.role == .pendingVendor ? "Pending" : (vendor.isActive ? "Active" : "Suspended"),
                        tint: vendor.role == .pendingVendor ? GagColors.warning : (vendor.isActive ? GagColors.success : GagColors.error)
                    )
                }
            }
        }
        .buttonStyle(.plain)
    }

    @MainActor
    private func load() async {
        isLoading = vendors.isEmpty
        errorMessage = nil
        defer { isLoading = false }
        do {
            vendors = try await appState.repository.management.getVendors()
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ManagementVendorDetailView: View {
    @Environment(AppState.self) private var appState
    let vendor: ManagementUser
    var onUpdated: (() -> Void)? = nil

    @State private var role: UserRole
    @State private var isActive: Bool
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(vendor: ManagementUser, onUpdated: (() -> Void)? = nil) {
        self.vendor = vendor
        self.onUpdated = onUpdated
        _role = State(initialValue: vendor.role)
        _isActive = State(initialValue: vendor.isActive)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                CraveBrutalCard {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(vendor.name).font(GagTypography.titleLarge)
                            Spacer()
                            CraveStateBadge(
                                text: role.rawValue,
                                tint: role == .pendingVendor ? GagColors.warning : GagColors.success
                            )
                        }
                        Text(vendor.email).font(GagTypography.bodyMedium)
                        if let phone = vendor.phone, !phone.isEmpty {
                            Text(phone).font(GagTypography.bodySmall).foregroundStyle(GagColors.onSurfaceVariant)
                        }
                        Text(isActive ? "Account active" : "Account suspended")
                            .font(GagTypography.labelMedium)
                            .foregroundStyle(isActive ? GagColors.success : GagColors.error)
                    }
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(GagTypography.labelMedium)
                        .foregroundStyle(GagColors.error)
                }

                if role == .pendingVendor {
                    GagButton(title: "Approve Vendor", style: .primary, isLoading: isSaving) {
                        Task { await approveVendor() }
                    }
                }

                GagButton(
                    title: isActive ? "Suspend Account" : "Reactivate Account",
                    style: isActive ? .danger : .secondary,
                    isLoading: isSaving
                ) {
                    Task { await toggleActive() }
                }

                if !vendor.outlets.isEmpty {
                    CraveHeading(eyebrow: "OWNED KITCHENS", title: "Outlets")
                    ForEach(vendor.outlets) { outlet in
                        CravePanel(borderColor: GagColors.ink, padding: GagShapes.spacingM) {
                            HStack {
                                Text(outlet.name).font(GagTypography.titleSmall)
                                Spacer()
                                CraveStateBadge(text: outlet.isOpen ? "Open" : "Closed", tint: outlet.isOpen ? GagColors.success : GagColors.error)
                            }
                        }
                    }
                }
            }
            .padding(GagShapes.pagePadding)
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Vendor Detail")
    }

    @MainActor
    private func approveVendor() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await appState.repository.management.updateUserRole(userId: vendor.id, role: .vendor)
            role = .vendor
            onUpdated?()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func toggleActive() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let next = !isActive
            try await appState.repository.management.setUserActive(userId: vendor.id, isActive: next)
            isActive = next
            onUpdated?()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ManagementOutletsView: View {
    let outlets: [Outlet]
    let viewModel: AdminDashboardViewModel

    var body: some View {
        ScrollView {
            LazyVStack(spacing: GagShapes.spacingM) {
                if let actionError = viewModel.actionError {
                    Text(actionError)
                        .font(GagTypography.labelMedium)
                        .foregroundStyle(GagColors.error)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                ForEach(viewModel.outlets.isEmpty ? outlets : viewModel.outlets) { outlet in
                    CravePanel(borderColor: GagColors.ink, padding: GagShapes.spacingM) {
                        HStack {
                            NavigationLink {
                                ManagementOutletDetailView(outlet: outlet, viewModel: viewModel)
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(outlet.name)
                                        .font(GagTypography.titleSmall)
                                        .foregroundStyle(GagColors.onSurface)
                                    Text("\(outlet.location.building) · \(outlet.isActive ? "Active" : "Inactive")")
                                        .font(GagTypography.bodySmall)
                                        .foregroundStyle(GagColors.onSurfaceVariant)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)

                            Toggle("", isOn: Binding(
                                get: { outlet.isOpen },
                                set: { newValue in
                                    Task { await viewModel.toggleOutlet(outlet, isOpen: newValue) }
                                }
                            ))
                            .labelsHidden()
                            .tint(GagColors.brandOrange)
                            .disabled(viewModel.togglingOutletId == outlet.id)
                        }
                    }
                }
            }
            .padding(GagShapes.pagePadding)
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Campus Outlets")
        .refreshable { await viewModel.refresh() }
    }
}

struct ManagementOutletDetailView: View {
    let outlet: Outlet
    let viewModel: AdminDashboardViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                CraveBrutalCard {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(outlet.name).font(GagTypography.titleLarge)
                            Spacer()
                            CraveStateBadge(text: outlet.isOpen ? "Open" : "Closed", tint: outlet.isOpen ? GagColors.success : GagColors.error)
                        }
                        if !outlet.description.isEmpty {
                            Text(outlet.description)
                                .font(GagTypography.bodyMedium)
                                .foregroundStyle(GagColors.onSurfaceVariant)
                        }
                        Text("Hours: \(outlet.operatingHours.openTime)–\(outlet.operatingHours.closeTime)")
                            .font(GagTypography.mono)
                        Text("Building: \(outlet.location.building) Floor \(outlet.location.floor)")
                            .font(GagTypography.bodySmall)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                    }
                }

                if let actionError = viewModel.actionError {
                    Text(actionError)
                        .font(GagTypography.labelMedium)
                        .foregroundStyle(GagColors.error)
                }

                GagButton(
                    title: outlet.isOpen ? "Close Outlet for Orders" : "Open Outlet for Orders",
                    style: outlet.isOpen ? .danger : .primary,
                    isLoading: viewModel.togglingOutletId == outlet.id
                ) {
                    Task { await viewModel.toggleOutlet(outlet, isOpen: !outlet.isOpen) }
                }
            }
            .padding(GagShapes.pagePadding)
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Outlet Detail")
    }
}

struct ManagementMenuView: View {
    @Environment(AppState.self) private var appState
    @State private var items: [FoodItem] = []
    @State private var query = ""
    @State private var isLoading = true
    @State private var errorMessage: String?

    private var filteredItems: [FoodItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return items }
        return items.filter {
            $0.name.lowercased().contains(q)
                || $0.outletName.lowercased().contains(q)
                || $0.category.lowercased().contains(q)
        }
    }

    var body: some View {
        Group {
            if isLoading {
                GagLoadingView(message: "Loading campus menu…")
            } else if let errorMessage, items.isEmpty {
                GagErrorView(message: errorMessage) { Task { await load() } }
            } else {
                ScrollView {
                    LazyVStack(spacing: GagShapes.spacingM) {
                        HStack(spacing: GagShapes.spacingS) {
                            Image(systemName: "magnifyingglass").foregroundStyle(GagColors.onSurfaceVariant)
                            TextField("Search dish, outlet, or category…", text: $query)
                                .font(GagTypography.bodyMedium)
                        }
                        .padding(.horizontal, GagShapes.spacingM)
                        .frame(height: 44)
                        .background(GagColors.surface)
                        .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
                        .overlay(GagShapes.cornerRadius(GagShapes.radiusLarge).stroke(GagColors.ink, lineWidth: 1.5))

                        ForEach(filteredItems) { item in
                            NavigationLink {
                                ManagementFoodDetailView(item: item)
                            } label: {
                                CravePanel(borderColor: GagColors.ink, padding: GagShapes.spacingM) {
                                    HStack {
                                        VegIndicator(isVeg: item.isVeg)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.name).font(GagTypography.titleSmall)
                                            Text("\(item.outletName) · \(item.category)")
                                                .font(GagTypography.bodySmall)
                                                .foregroundStyle(GagColors.onSurfaceVariant)
                                        }
                                        Spacer()
                                        Text(Formatters.price(item.price)).font(GagTypography.mono)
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
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Campus Menu")
        .task { await load() }
    }

    @MainActor
    private func load() async {
        isLoading = items.isEmpty
        errorMessage = nil
        defer { isLoading = false }
        do {
            items = try await appState.repository.management.getAllFoodItems()
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ManagementFoodDetailView: View {
    let item: FoodItem

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                CraveBrutalCard {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VegIndicator(isVeg: item.isVeg)
                            Text(item.name).font(GagTypography.titleLarge)
                            Spacer()
                            CraveStateBadge(
                                text: item.isAvailable ? "Available" : "Unavailable",
                                tint: item.isAvailable ? GagColors.success : GagColors.error
                            )
                        }
                        Text("\(item.outletName) · \(item.category)")
                            .font(GagTypography.bodyMedium)
                            .foregroundStyle(GagColors.brandOrange)
                        Text(Formatters.price(item.price))
                            .font(GagTypography.mono)
                        if !item.description.isEmpty {
                            Text(item.description)
                                .font(GagTypography.bodySmall)
                                .foregroundStyle(GagColors.onSurfaceVariant)
                        }
                    }
                }
            }
            .padding(GagShapes.pagePadding)
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Food Inspector")
    }
}

struct ManagementPaymentsView: View {
    @Environment(AppState.self) private var appState
    @State private var payments: [ManagementPayment] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if isLoading {
                GagLoadingView(message: "Loading payments…")
            } else if let errorMessage, payments.isEmpty {
                GagErrorView(message: errorMessage) { Task { await load() } }
            } else if payments.isEmpty {
                GagEmptyView(icon: "indianrupeesign.circle", title: "No payment logs", message: "")
            } else {
                ScrollView {
                    LazyVStack(spacing: GagShapes.spacingM) {
                        ForEach(payments) { payment in
                            NavigationLink {
                                ManagementPaymentDetailView(payment: payment)
                            } label: {
                                CravePanel(borderColor: GagColors.ink, padding: GagShapes.spacingM) {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(Formatters.price(payment.amount)).font(GagTypography.mono)
                                            Text("\(payment.gatewayProvider) · Order \(payment.orderId.prefix(8))…")
                                                .font(GagTypography.bodySmall)
                                                .foregroundStyle(GagColors.onSurfaceVariant)
                                        }
                                        Spacer()
                                        CraveStateBadge(
                                            text: payment.status.rawValue,
                                            tint: payment.status.isSettled ? GagColors.success : GagColors.warning
                                        )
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
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Payments")
        .task { await load() }
    }

    @MainActor
    private func load() async {
        isLoading = payments.isEmpty
        errorMessage = nil
        defer { isLoading = false }
        do {
            payments = try await appState.repository.management.getPayments(limit: 100)
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ManagementPaymentDetailView: View {
    let payment: ManagementPayment

    var body: some View {
        ScrollView {
            CraveBrutalCard {
                VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                    Text(Formatters.price(payment.amount)).font(GagTypography.displaySmall)
                    CraveStateBadge(text: payment.status.rawValue, tint: payment.status.isSettled ? GagColors.success : GagColors.warning)
                    Divider()
                    row("Payment ID", payment.id)
                    row("Order ID", payment.orderId)
                    row("Gateway", payment.gatewayProvider)
                    if let rzpOrder = payment.razorpayOrderId { row("Razorpay Order", rzpOrder) }
                    if let rzpPay = payment.razorpayPaymentId { row("Razorpay Payment", rzpPay) }
                    row("Created", Formatters.relativeTime(payment.createdAt))
                }
            }
            .padding(GagShapes.pagePadding)
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Payment Detail")
    }

    private func row(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased()).font(GagTypography.eyebrow).foregroundStyle(GagColors.onSurfaceVariant)
            Text(value).font(GagTypography.mono)
        }
    }
}

struct ManagementUsersView: View {
    @Environment(AppState.self) private var appState
    @State private var users: [ManagementUser] = []
    @State private var query = ""
    @State private var isLoading = true
    @State private var errorMessage: String?

    private var filteredUsers: [ManagementUser] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return users }
        return users.filter { $0.name.lowercased().contains(q) || $0.email.lowercased().contains(q) }
    }

    var body: some View {
        Group {
            if isLoading {
                GagLoadingView(message: "Loading users…")
            } else if let errorMessage, users.isEmpty {
                GagErrorView(message: errorMessage) { Task { await load() } }
            } else {
                ScrollView {
                    LazyVStack(spacing: GagShapes.spacingM) {
                        HStack(spacing: GagShapes.spacingS) {
                            Image(systemName: "magnifyingglass").foregroundStyle(GagColors.onSurfaceVariant)
                            TextField("Search name or email…", text: $query)
                                .font(GagTypography.bodyMedium)
                        }
                        .padding(.horizontal, GagShapes.spacingM)
                        .frame(height: 44)
                        .background(GagColors.surface)
                        .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
                        .overlay(GagShapes.cornerRadius(GagShapes.radiusLarge).stroke(GagColors.ink, lineWidth: 1.5))

                        ForEach(filteredUsers) { user in
                            NavigationLink {
                                ManagementUserDetailView(user: user, onUpdated: { Task { await load() } })
                            } label: {
                                CravePanel(borderColor: GagColors.ink, padding: GagShapes.spacingM) {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(user.name).font(GagTypography.titleSmall)
                                            Text(user.email)
                                                .font(GagTypography.bodySmall)
                                                .foregroundStyle(GagColors.onSurfaceVariant)
                                        }
                                        Spacer()
                                        CraveStateBadge(
                                            text: user.role.rawValue,
                                            tint: user.isActive ? GagColors.info : GagColors.error
                                        )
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
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Users")
        .task { await load() }
    }

    @MainActor
    private func load() async {
        isLoading = users.isEmpty
        errorMessage = nil
        defer { isLoading = false }
        do {
            users = try await appState.repository.management.getUsers()
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ManagementUserDetailView: View {
    @Environment(AppState.self) private var appState
    let user: ManagementUser
    var onUpdated: (() -> Void)? = nil

    @State private var isActive: Bool
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(user: ManagementUser, onUpdated: (() -> Void)? = nil) {
        self.user = user
        self.onUpdated = onUpdated
        _isActive = State(initialValue: user.isActive)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                CraveBrutalCard {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(user.name).font(GagTypography.titleLarge)
                            Spacer()
                            CraveStateBadge(text: user.role.rawValue, tint: GagColors.info)
                        }
                        Text(user.email).font(GagTypography.bodyMedium)
                        if let reg = user.registrationNumber, !reg.isEmpty {
                            Text("Reg: \(reg)").font(GagTypography.mono)
                        }
                        Text(isActive ? "Active" : "Suspended")
                            .font(GagTypography.labelMedium)
                            .foregroundStyle(isActive ? GagColors.success : GagColors.error)
                    }
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(GagTypography.labelMedium)
                        .foregroundStyle(GagColors.error)
                }

                if user.role != .admin {
                    GagButton(
                        title: isActive ? "Suspend User" : "Reactivate User",
                        style: isActive ? .danger : .secondary,
                        isLoading: isSaving
                    ) {
                        Task { await toggleActive() }
                    }
                }
            }
            .padding(GagShapes.pagePadding)
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("User Detail")
    }

    @MainActor
    private func toggleActive() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let next = !isActive
            try await appState.repository.management.setUserActive(userId: user.id, isActive: next)
            isActive = next
            onUpdated?()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
