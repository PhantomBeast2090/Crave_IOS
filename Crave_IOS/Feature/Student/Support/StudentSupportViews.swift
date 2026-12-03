import SwiftUI
import UIKit

// =============================================================================
// Student Support Screens (Android StudentSupportScreens.kt parity)
// Backed by migration 023_support_tickets.sql via `appState.repository.support`.
// Truthfully renders a backend-unavailable banner if 023 is not yet applied.
// =============================================================================

struct MyTicketsView: View {
    @Environment(AppState.self) private var appState
    @State private var tickets: [SupportTicket] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var backendUnavailable = false

    var body: some View {
        Group {
            if isLoading {
                GagLoadingView(message: "Loading tickets…")
            } else if backendUnavailable {
                backendUnavailableView
            } else if let errorMessage {
                GagErrorView(message: errorMessage) {
                    Task { await load() }
                }
                .padding(.horizontal, GagShapes.pagePadding)
            } else if tickets.isEmpty {
                GagEmptyView(
                    icon: "lifepreserver",
                    title: "No support tickets",
                    message: "Need help with an order or payment? Report a problem anytime."
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: GagShapes.spacingM) {
                        ForEach(tickets) { ticket in
                            NavigationLink {
                                StudentTicketDetailView(ticketId: ticket.id)
                            } label: {
                                ticketRowCard(ticket)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, GagShapes.pagePadding)
                    .padding(.vertical, GagShapes.spacingM)
                }
            }
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("My Support Tickets")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    ReportProblemView()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(GagColors.brandOrange)
                }
                .accessibilityLabel("Report a problem")
            }
        }
        .task { await load() }
        .refreshable { await load() }
    }

    private var backendUnavailableView: some View {
        ScrollView {
            VStack(spacing: GagShapes.spacingL) {
                CraveBrutalCard {
                    VStack(spacing: GagShapes.spacingM) {
                        CraveBlob(systemImage: "wrench.and.screwdriver.fill", tint: GagColors.craveSun, size: 76)
                        Text("SUPPORT TICKETS PENDING BACKEND")
                            .font(GagTypography.eyebrow)
                            .tracking(1.1)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                        Text("In-App Tickets Unavailable")
                            .font(GagTypography.titleLarge)
                            .foregroundStyle(GagColors.onSurface)
                        Text("The support_tickets backend migration (023) is not deployed on this environment yet. You can reach campus support directly by email.")
                            .font(GagTypography.bodyMedium)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                            .multilineTextAlignment(.center)
                        GagButton(title: "Email Campus Support") {
                            if let url = URL(string: "mailto:support@srmfood.com?subject=Crave%20App%20Support%20Request") {
                                Task { @MainActor in await UIApplication.shared.open(url) }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(GagShapes.pagePadding)
        }
    }

    private func ticketRowCard(_ ticket: SupportTicket) -> some View {
        CraveBrutalCard(padding: GagShapes.spacingM) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(ticket.ticketNumber)
                        .font(GagTypography.mono)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                    Spacer()
                    CraveStateBadge(
                        text: ticket.status.displayName,
                        tint: ticket.status.isActive ? GagColors.info : GagColors.success
                    )
                }
                Text(ticket.subject)
                    .font(GagTypography.titleMedium)
                    .foregroundStyle(GagColors.onSurface)
                    .lineLimit(1)
                HStack {
                    Text(ticket.category.displayName)
                        .font(GagTypography.labelSmall)
                        .foregroundStyle(GagColors.brandOrange)
                    Spacer()
                    Text(Formatters.relativeTime(ticket.createdAt))
                        .font(GagTypography.labelSmall)
                        .foregroundStyle(GagColors.onSurfaceDim)
                }
            }
        }
    }

    @MainActor
    private func load() async {
        isLoading = tickets.isEmpty && !backendUnavailable
        errorMessage = nil
        backendUnavailable = false
        defer { isLoading = false }

        do {
            tickets = try await appState.repository.support.getMyTickets()
        } catch let err as SupportFeatureError where err == .backendNotDeployed {
            backendUnavailable = true
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ReportProblemView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    var orderId: String? = nil
    var outletId: String? = nil
    var foodItemId: String? = nil

    @State private var category: TicketCategory = .order
    @State private var subject = ""
    @State private var description = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var createdTicket: SupportTicket?

    private var availableCategories: [TicketCategory] {
        orderId == nil ? TicketCategory.selectable.filter { !$0.requiresOrder } : TicketCategory.selectable
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                if let createdTicket {
                    CraveBrutalCard {
                        VStack(spacing: GagShapes.spacingM) {
                            CraveBlob(systemImage: "checkmark", tint: GagColors.craveChartreuse, size: 72)
                            Text("TICKET SUBMITTED")
                                .font(GagTypography.eyebrow)
                                .foregroundStyle(GagColors.onSurfaceVariant)
                            Text(createdTicket.ticketNumber)
                                .font(GagTypography.displaySmall)
                                .foregroundStyle(GagColors.onSurface)
                            Text("We received your report and will update you in My Support Tickets.")
                                .font(GagTypography.bodyMedium)
                                .foregroundStyle(GagColors.onSurfaceVariant)
                                .multilineTextAlignment(.center)
                            GagButton(title: "Done") { dismiss() }
                        }
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    CraveBrutalCard {
                        VStack(alignment: .leading, spacing: GagShapes.spacingM) {
                            Text("CATEGORY")
                                .font(GagTypography.eyebrow)
                                .foregroundStyle(GagColors.onSurfaceVariant)

                            Picker("Category", selection: $category) {
                                ForEach(availableCategories, id: \.self) { cat in
                                    Text(cat.displayName).tag(cat)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(GagColors.brandOrange)

                            GagTextField(
                                title: "Subject",
                                text: $subject,
                                placeholder: "Short summary of the issue",
                                autocapitalization: .sentences
                            )

                            VStack(alignment: .leading, spacing: 6) {
                                Text("DESCRIPTION")
                                    .font(GagTypography.eyebrow)
                                    .foregroundStyle(GagColors.onSurfaceVariant)
                                TextEditor(text: $description)
                                    .font(GagTypography.bodyMedium)
                                    .frame(minHeight: 120)
                                    .padding(8)
                                    .background(GagColors.surfaceVariant)
                                    .clipShape(GagShapes.cornerRadius(GagShapes.radiusMedium))
                                    .overlay(
                                        GagShapes.cornerRadius(GagShapes.radiusMedium)
                                            .stroke(GagColors.ink, lineWidth: 1.5)
                                    )
                            }

                            if let errorMessage {
                                Text(errorMessage)
                                    .font(GagTypography.labelMedium)
                                    .foregroundStyle(GagColors.error)
                            }

                            GagButton(
                                title: "Submit Report",
                                isLoading: isSubmitting,
                                isEnabled: !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                    && !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ) {
                                Task { await submit() }
                            }
                        }
                    }
                }
            }
            .padding(GagShapes.pagePadding)
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Report a Problem")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if orderId == nil && category.requiresOrder {
                category = .payment
            }
        }
    }

    @MainActor
    private func submit() async {
        guard !isSubmitting else { return }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        do {
            createdTicket = try await appState.repository.support.createTicket(
                category: category,
                subject: subject,
                description: description,
                orderId: orderId,
                foodItemId: foodItemId,
                outletId: outletId,
                clientRequestId: UUID().uuidString
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct StudentTicketDetailView: View {
    @Environment(AppState.self) private var appState
    let ticketId: String

    @State private var ticket: SupportTicket?
    @State private var messages: [SupportTicketMessage] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var replyText = ""
    @State private var isSending = false

    var body: some View {
        Group {
            if isLoading {
                GagLoadingView(message: "Loading ticket…")
            } else if let errorMessage, ticket == nil {
                GagErrorView(message: errorMessage) { Task { await load() } }
                    .padding(.horizontal, GagShapes.pagePadding)
            } else if let ticket {
                ScrollView {
                    VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                        CraveBrutalCard {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(ticket.ticketNumber)
                                        .font(GagTypography.mono)
                                        .foregroundStyle(GagColors.onSurfaceVariant)
                                    Spacer()
                                    CraveStateBadge(
                                        text: ticket.status.displayName,
                                        tint: ticket.status.isActive ? GagColors.info : GagColors.success
                                    )
                                }
                                Text(ticket.subject)
                                    .font(GagTypography.titleLarge)
                                    .foregroundStyle(GagColors.onSurface)
                                Text(ticket.description)
                                    .font(GagTypography.bodyMedium)
                                    .foregroundStyle(GagColors.onSurfaceVariant)
                            }
                        }

                        if !messages.isEmpty {
                            CraveHeading(eyebrow: "CONVERSATION", title: "Messages")
                            ForEach(messages) { msg in
                                CravePanel(
                                    background: msg.authorRole == .management ? GagColors.craveAqua.opacity(0.25) : GagColors.surface,
                                    borderColor: GagColors.ink,
                                    padding: GagShapes.spacingM
                                ) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(msg.authorRole == .management ? "SUPPORT TEAM" : "YOU")
                                            .font(GagTypography.eyebrow)
                                            .foregroundStyle(GagColors.onSurfaceVariant)
                                        Text(msg.body)
                                            .font(GagTypography.bodyMedium)
                                            .foregroundStyle(GagColors.onSurface)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }

                        if let errorMessage {
                            Text(errorMessage)
                                .font(GagTypography.labelMedium)
                                .foregroundStyle(GagColors.error)
                        }

                        if ticket.status.isActive {
                            CravePanel(borderColor: GagColors.ink) {
                                VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                                    GagTextField(
                                        title: "Add Reply",
                                        text: $replyText,
                                        placeholder: "Write an update…",
                                        autocapitalization: .sentences
                                    )
                                    GagButton(
                                        title: "Send Reply",
                                        isLoading: isSending,
                                        isEnabled: !replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                    ) {
                                        Task { await sendReply() }
                                    }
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
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    @MainActor
    private func load() async {
        isLoading = ticket == nil
        errorMessage = nil
        defer { isLoading = false }
        do {
            async let ticketTask = appState.repository.support.getMyTicket(ticketId)
            async let messagesTask = appState.repository.support.getMessages(ticketId: ticketId)
            let (t, m) = try await (ticketTask, messagesTask)
            ticket = t
            messages = m
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func sendReply() async {
        guard !isSending else { return }
        isSending = true
        errorMessage = nil
        defer { isSending = false }
        do {
            let sent = try await appState.repository.support.addStudentMessage(ticketId: ticketId, body: replyText)
            messages.append(sent)
            replyText = ""
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
