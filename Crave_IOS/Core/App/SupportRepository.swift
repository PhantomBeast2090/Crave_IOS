import Foundation

protocol SupportRepository: Sendable {
    func createTicket(
        category: TicketCategory,
        subject: String,
        description: String,
        orderId: String?,
        foodItemId: String?,
        outletId: String?,
        clientRequestId: String
    ) async throws -> SupportTicket

    func getMyTickets() async throws -> [SupportTicket]
    func getMyTicket(_ ticketId: String) async throws -> SupportTicket
    func getMessages(ticketId: String) async throws -> [SupportTicketMessage]
    func addStudentMessage(ticketId: String, body: String) async throws -> SupportTicketMessage

    func getQueue(limit: Int, offset: Int) async throws -> [SupportTicketSummary]
    func getTicketDetail(_ ticketId: String) async throws -> SupportTicketDetail
    func respond(ticketId: String, body: String) async throws -> SupportTicketMessage
    func setStatus(ticketId: String, status: TicketStatus, reason: String?) async throws -> SupportTicket
}

struct UnavailableSupportRepository: SupportRepository, Sendable {
    func createTicket(
        category: TicketCategory,
        subject: String,
        description: String,
        orderId: String?,
        foodItemId: String?,
        outletId: String?,
        clientRequestId: String
    ) async throws -> SupportTicket { throw SupportFeatureError.backendNotDeployed }
    func getMyTickets() async throws -> [SupportTicket] { throw SupportFeatureError.backendNotDeployed }
    func getMyTicket(_ ticketId: String) async throws -> SupportTicket { throw SupportFeatureError.backendNotDeployed }
    func getMessages(ticketId: String) async throws -> [SupportTicketMessage] { throw SupportFeatureError.backendNotDeployed }
    func addStudentMessage(ticketId: String, body: String) async throws -> SupportTicketMessage { throw SupportFeatureError.backendNotDeployed }
    func getQueue(limit: Int, offset: Int) async throws -> [SupportTicketSummary] { throw SupportFeatureError.backendNotDeployed }
    func getTicketDetail(_ ticketId: String) async throws -> SupportTicketDetail { throw SupportFeatureError.backendNotDeployed }
    func respond(ticketId: String, body: String) async throws -> SupportTicketMessage { throw SupportFeatureError.backendNotDeployed }
    func setStatus(ticketId: String, status: TicketStatus, reason: String?) async throws -> SupportTicket { throw SupportFeatureError.backendNotDeployed }
}
