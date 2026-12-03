import SwiftUI

struct ManagementOperationsHubView: View {
    var body: some View {
        List {
            Section("Live Monitoring") {
                NavigationLink { ManagementLiveCampusView() } label: {
                    Label("Live Campus Queue", systemImage: "waveform.path.ecg")
                }
                NavigationLink { ManagementInventoryView() } label: {
                    Label("Campus Inventory", systemImage: "shippingbox")
                }
                NavigationLink { ManagementPickupSlotsView() } label: {
                    Label("Pickup Slots Monitor", systemImage: "calendar.badge.clock")
                }
            }

            Section("Moderation & Support") {
                NavigationLink { ManagementReviewsView() } label: {
                    Label("Reviews Moderation", systemImage: "star.bubble")
                }
                NavigationLink { ManagementSupportView() } label: {
                    Label("Support Tickets", systemImage: "lifepreserver")
                }
            }

            Section("Content & Alerts") {
                NavigationLink { ManagementContentView() } label: {
                    Label("Categories & Content", systemImage: "square.grid.2x2")
                }
                NavigationLink { ManagementNotificationsView() } label: {
                    Label("Notifications Log", systemImage: "bell")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Operations")
    }
}

struct ManagementInventoryView: View {
    @Environment(AppState.self) private var appState
    @State private var items: [ManagementInventoryItem] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if isLoading {
                GagLoadingView(message: "Loading inventory…")
            } else if let errorMessage, items.isEmpty {
                GagErrorView(message: errorMessage) { Task { await load() } }
            } else if items.isEmpty {
                GagEmptyView(icon: "shippingbox", title: "No inventory records", message: "")
            } else {
                ScrollView {
                    LazyVStack(spacing: GagShapes.spacingM) {
                        CravePanel(background: GagColors.craveSun.opacity(0.24), borderColor: GagColors.ink, padding: GagShapes.spacingM) {
                            Text("Campus read-only stock monitor. Vendors update quantities from their portal.")
                                .font(GagTypography.bodySmall)
                                .foregroundStyle(GagColors.onSurface)
                        }
                        ForEach(items) { item in
                            CravePanel(borderColor: GagColors.ink, padding: GagShapes.spacingM) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(item.foodName)
                                            .font(GagTypography.titleSmall)
                                        Text("\(item.outletName) · \(item.categoryName)")
                                            .font(GagTypography.bodySmall)
                                            .foregroundStyle(GagColors.onSurfaceVariant)
                                    }
                                    Spacer()
                                    CraveStateBadge(
                                        text: item.quantityAvailable >= 100_000 ? "Unlimited" : "\(item.quantityAvailable) left",
                                        tint: item.quantityAvailable <= 0 ? GagColors.error : GagColors.success
                                    )
                                }
                            }
                        }
                    }
                    .padding(GagShapes.pagePadding)
                }
                .refreshable { await load() }
            }
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Campus Inventory")
        .task { await load() }
    }

    @MainActor
    private func load() async {
        isLoading = items.isEmpty
        errorMessage = nil
        defer { isLoading = false }
        do {
            items = try await appState.repository.management.getInventory()
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ManagementPickupSlotsView: View {
    @Environment(AppState.self) private var appState
    @State private var slots: [ManagementPickupSlotItem] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if isLoading {
                GagLoadingView(message: "Loading pickup slots…")
            } else if let errorMessage, slots.isEmpty {
                GagErrorView(message: errorMessage) { Task { await load() } }
            } else if slots.isEmpty {
                GagEmptyView(icon: "calendar.badge.clock", title: "No pickup slots", message: "")
            } else {
                ScrollView {
                    LazyVStack(spacing: GagShapes.spacingM) {
                        ForEach(slots) { slot in
                            CravePanel(borderColor: GagColors.ink, padding: GagShapes.spacingM) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(slot.outletName)
                                            .font(GagTypography.titleSmall)
                                        Text("\(slot.slotDate) · \(slot.startTime)–\(slot.endTime)")
                                            .font(GagTypography.mono)
                                            .foregroundStyle(GagColors.onSurfaceVariant)
                                    }
                                    Spacer()
                                    CraveStateBadge(
                                        text: "\(slot.bookedCount)/\(slot.capacity)",
                                        tint: slot.status == .full ? GagColors.error : GagColors.success
                                    )
                                }
                            }
                        }
                    }
                    .padding(GagShapes.pagePadding)
                }
                .refreshable { await load() }
            }
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Pickup Slots")
        .task { await load() }
    }

    @MainActor
    private func load() async {
        isLoading = slots.isEmpty
        errorMessage = nil
        defer { isLoading = false }
        do {
            slots = try await appState.repository.management.getPickupSlots()
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ManagementLiveCampusView: View {
    @Environment(AppState.self) private var appState
    @State private var outlets: [Outlet] = []
    @State private var activeOrders: [Order] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if isLoading {
                GagLoadingView(message: "Loading live campus…")
            } else if let errorMessage, outlets.isEmpty {
                GagErrorView(message: errorMessage) { Task { await load() } }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                        HStack(spacing: GagShapes.spacingM) {
                            GagStatTile(title: "Open Outlets", value: "\(outlets.filter(\.isOpen).count)/\(outlets.count)", accent: GagColors.success)
                            GagStatTile(title: "Live Orders", value: "\(activeOrders.count)", accent: GagColors.brandOrange)
                        }
                        ForEach(outlets) { outlet in
                            let count = activeOrders.filter { $0.outletId == outlet.id }.count
                            CravePanel(borderColor: GagColors.ink, padding: GagShapes.spacingM) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(outlet.name).font(GagTypography.titleSmall)
                                        Text("\(count) active order\(count == 1 ? "" : "s")")
                                            .font(GagTypography.bodySmall)
                                            .foregroundStyle(GagColors.onSurfaceVariant)
                                    }
                                    Spacer()
                                    CraveStateBadge(
                                        text: outlet.isOpen ? "Open" : "Closed",
                                        tint: outlet.isOpen ? GagColors.success : GagColors.error
                                    )
                                }
                            }
                        }
                    }
                    .padding(GagShapes.pagePadding)
                }
                .refreshable { await load() }
            }
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Live Campus")
        .task { await load() }
    }

    @MainActor
    private func load() async {
        isLoading = outlets.isEmpty
        errorMessage = nil
        defer { isLoading = false }
        do {
            async let oTask = appState.repository.outlets.refreshAllOutlets()
            async let ordTask = appState.repository.management.getAllOrders(limit: 80)
            let (o, ord) = try await (oTask, ordTask)
            outlets = o
            activeOrders = ord.filter { $0.status.isActive }
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ManagementReviewsView: View {
    @Environment(AppState.self) private var appState
    @State private var reviews: [ManagementReviewItem] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if isLoading {
                GagLoadingView(message: "Loading reviews…")
            } else if let errorMessage, reviews.isEmpty {
                GagErrorView(message: errorMessage) { Task { await load() } }
            } else if reviews.isEmpty {
                GagEmptyView(icon: "star.bubble", title: "No reviews yet", message: "")
            } else {
                ScrollView {
                    LazyVStack(spacing: GagShapes.spacingM) {
                        if let errorMessage {
                            Text(errorMessage)
                                .font(GagTypography.labelMedium)
                                .foregroundStyle(GagColors.error)
                        }
                        ForEach(reviews) { item in
                            CravePanel(borderColor: GagColors.ink, padding: GagShapes.spacingM) {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text("\(item.targetName) · \(item.outletName)")
                                            .font(GagTypography.titleSmall)
                                        Spacer()
                                        CraveStateBadge(
                                            text: item.isVisible ? "Visible" : "Hidden",
                                            tint: item.isVisible ? GagColors.success : GagColors.error
                                        )
                                    }
                                    StarRatingView(rating: item.rating, size: 14)
                                    if let comment = item.comment, !comment.isEmpty {
                                        Text(comment)
                                            .font(GagTypography.bodySmall)
                                            .foregroundStyle(GagColors.onSurfaceVariant)
                                    }
                                    HStack {
                                        Text("by \(item.authorName)")
                                            .font(GagTypography.labelSmall)
                                            .foregroundStyle(GagColors.onSurfaceDim)
                                        Spacer()
                                        Button(item.isVisible ? "Hide Review" : "Show Review") {
                                            Task { await toggleVisibility(item) }
                                        }
                                        .font(GagTypography.labelMedium)
                                        .foregroundStyle(item.isVisible ? GagColors.error : GagColors.success)
                                        .frame(minHeight: 44)
                                    }
                                }
                            }
                        }
                    }
                    .padding(GagShapes.pagePadding)
                }
                .refreshable { await load() }
            }
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Reviews Moderation")
        .task { await load() }
    }

    @MainActor
    private func load() async {
        isLoading = reviews.isEmpty
        errorMessage = nil
        defer { isLoading = false }
        do {
            reviews = try await appState.repository.management.getReviews()
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func toggleVisibility(_ item: ManagementReviewItem) async {
        errorMessage = nil
        do {
            try await appState.repository.management.setReviewVisibility(
                reviewId: item.id,
                kind: item.kind,
                isVisible: !item.isVisible
            )
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ManagementContentView: View {
    @Environment(AppState.self) private var appState
    @State private var categories: [FoodCategory] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if isLoading {
                GagLoadingView(message: "Loading categories…")
            } else if let errorMessage, categories.isEmpty {
                GagErrorView(message: errorMessage) { Task { await load() } }
            } else {
                ScrollView {
                    LazyVStack(spacing: GagShapes.spacingM) {
                        ForEach(categories) { category in
                            CravePanel(borderColor: GagColors.ink, padding: GagShapes.spacingM) {
                                HStack {
                                    Text(category.emoji.isEmpty ? "🍽️" : category.emoji)
                                        .font(.system(size: 22))
                                    Text(category.name)
                                        .font(GagTypography.titleSmall)
                                    Spacer()
                                }
                            }
                        }
                    }
                    .padding(GagShapes.pagePadding)
                }
                .refreshable { await load() }
            }
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Categories & Content")
        .task { await load() }
    }

    @MainActor
    private func load() async {
        isLoading = categories.isEmpty
        errorMessage = nil
        defer { isLoading = false }
        do {
            categories = try await appState.repository.food.getCategories()
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ManagementNotificationsView: View {
    @Environment(AppState.self) private var appState
    @State private var notifications: [AppNotification] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if isLoading {
                GagLoadingView(message: "Loading notifications…")
            } else if let errorMessage, notifications.isEmpty {
                GagErrorView(message: errorMessage) { Task { await load() } }
            } else if notifications.isEmpty {
                GagEmptyView(icon: "bell", title: "No notifications", message: "")
            } else {
                ScrollView {
                    LazyVStack(spacing: GagShapes.spacingM) {
                        ForEach(notifications) { item in
                            CravePanel(borderColor: GagColors.ink, padding: GagShapes.spacingM) {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(item.title).font(GagTypography.titleSmall)
                                        Spacer()
                                        Text(Formatters.relativeTime(item.createdAt))
                                            .font(GagTypography.labelSmall)
                                            .foregroundStyle(GagColors.onSurfaceDim)
                                    }
                                    Text(item.body)
                                        .font(GagTypography.bodySmall)
                                        .foregroundStyle(GagColors.onSurfaceVariant)
                                }
                            }
                        }
                    }
                    .padding(GagShapes.pagePadding)
                }
                .refreshable { await load() }
            }
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Notifications Log")
        .task { await load() }
    }

    @MainActor
    private func load() async {
        isLoading = notifications.isEmpty
        errorMessage = nil
        defer { isLoading = false }
        do {
            notifications = try await appState.repository.management.getNotifications(limit: 100)
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ManagementSupportView: View {
    @Environment(AppState.self) private var appState
    @State private var queue: [SupportTicketSummary] = []
    @State private var isLoading = true
    @State private var backendUnavailable = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if isLoading {
                GagLoadingView(message: "Loading support queue…")
            } else if backendUnavailable {
                VStack(spacing: GagShapes.spacingL) {
                    CraveBrutalCard {
                        VStack(spacing: GagShapes.spacingM) {
                            CraveBlob(systemImage: "lifepreserver", tint: GagColors.craveSun, size: 72)
                            Text("MIGRATION 023 REQUIRED")
                                .font(GagTypography.eyebrow)
                                .foregroundStyle(GagColors.onSurfaceVariant)
                            Text("Support Queue Unavailable")
                                .font(GagTypography.titleLarge)
                            Text("The support_tickets migration (023) has not been applied on Supabase yet.")
                                .font(GagTypography.bodyMedium)
                                .foregroundStyle(GagColors.onSurfaceVariant)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(GagShapes.pagePadding)
            } else if let errorMessage {
                GagErrorView(message: errorMessage) { Task { await load() } }
            } else if queue.isEmpty {
                GagEmptyView(icon: "checkmark.seal", title: "Support queue clear", message: "")
            } else {
                ScrollView {
                    LazyVStack(spacing: GagShapes.spacingM) {
                        ForEach(queue) { row in
                            NavigationLink {
                                ManagementTicketDetailView(ticketId: row.id)
                            } label: {
                                CravePanel(borderColor: GagColors.ink, padding: GagShapes.spacingM) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(row.ticketNumber).font(GagTypography.mono)
                                            Spacer()
                                            CraveStateBadge(text: row.status.displayName, tint: row.status.isActive ? GagColors.info : GagColors.success)
                                        }
                                        Text(row.subject).font(GagTypography.titleSmall)
                                        Text("\(row.studentName) · \(row.category.displayName)")
                                            .font(GagTypography.bodySmall)
                                            .foregroundStyle(GagColors.onSurfaceVariant)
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
        .navigationTitle("Support Queue")
        .task { await load() }
    }

    @MainActor
    private func load() async {
        isLoading = queue.isEmpty && !backendUnavailable
        errorMessage = nil
        backendUnavailable = false
        defer { isLoading = false }
        do {
            queue = try await appState.repository.support.getQueue(limit: 50, offset: 0)
        } catch let err as SupportFeatureError where err == .backendNotDeployed {
            backendUnavailable = true
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ManagementTicketDetailView: View {
    @Environment(AppState.self) private var appState
    let ticketId: String

    @State private var detail: SupportTicketDetail?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var replyText = ""

    var body: some View {
        Group {
            if isLoading {
                GagLoadingView(message: "Loading ticket…")
            } else if let errorMessage, detail == nil {
                GagErrorView(message: errorMessage) { Task { await load() } }
            } else if let detail {
                ScrollView {
                    VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                        CraveBrutalCard {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(detail.ticket.ticketNumber).font(GagTypography.mono)
                                Text(detail.ticket.subject).font(GagTypography.titleLarge)
                                Text(detail.ticket.description).font(GagTypography.bodyMedium)
                                Text("Student: \(detail.studentName) (\(detail.studentEmail))")
                                    .font(GagTypography.bodySmall)
                                    .foregroundStyle(GagColors.onSurfaceVariant)
                            }
                        }

                        ForEach(detail.messages) { msg in
                            CravePanel(borderColor: GagColors.ink, padding: GagShapes.spacingM) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(msg.authorRole.rawValue).font(GagTypography.eyebrow)
                                    Text(msg.body).font(GagTypography.bodyMedium)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }

                        CravePanel(borderColor: GagColors.ink) {
                            VStack(spacing: GagShapes.spacingS) {
                                GagTextField(title: "Admin Reply", text: $replyText, placeholder: "Respond to student…")
                                GagButton(
                                    title: "Send Reply",
                                    isEnabled: !replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ) {
                                    Task { await respond() }
                                }
                            }
                        }
                    }
                    .padding(GagShapes.pagePadding)
                }
            }
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Ticket Detail")
        .task { await load() }
    }

    @MainActor
    private func load() async {
        isLoading = detail == nil
        errorMessage = nil
        defer { isLoading = false }
        do {
            detail = try await appState.repository.support.getTicketDetail(ticketId)
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func respond() async {
        do {
            _ = try await appState.repository.support.respond(ticketId: ticketId, body: replyText)
            replyText = ""
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
