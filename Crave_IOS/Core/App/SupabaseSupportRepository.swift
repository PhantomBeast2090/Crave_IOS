import Foundation
import Supabase

/// Supabase implementation of `SupportRepository` (migration 023_support_tickets).
/// Gracefully surfaces `SupportFeatureError.backendNotDeployed` until migration
/// 023 is applied on the live Supabase project.
struct SupabaseSupportRepository: SupportRepository, Sendable {
    private let client: SupabaseClient
    private let auth: AuthClient

    init(client: SupabaseClient = SupabaseClientProvider.shared, auth: AuthClient? = nil) {
        self.client = client
        self.auth = auth ?? client.auth
    }

    func createTicket(
        category: TicketCategory,
        subject: String,
        description: String,
        orderId: String?,
        foodItemId: String?,
        outletId: String?,
        clientRequestId: String
    ) async throws -> SupportTicket {
        guard auth.currentSession != nil else { throw AppError.message("Please sign in first.") }
        do {
            let dto: SupportTicketDto = try await client
                .rpc(
                    "create_support_ticket",
                    params: CreateSupportTicketParams(
                        pCategory: category.rawValue,
                        pSubject: subject.trimmingCharacters(in: .whitespacesAndNewlines),
                        pDescription: description.trimmingCharacters(in: .whitespacesAndNewlines),
                        pOrderId: orderId,
                        pFoodItemId: foodItemId,
                        pOutletId: outletId,
                        pClientRequestId: clientRequestId
                    )
                )
                .execute()
                .value
            return dto.toDomain()
        } catch {
            throw SupportFeatureError.classify(error)
        }
    }

    func getMyTickets() async throws -> [SupportTicket] {
        guard let uid = auth.currentSession?.user.id.uuidString else {
            throw AppError.message("Please sign in first.")
        }
        do {
            let dtos: [SupportTicketDto] = try await client
                .from("support_tickets")
                .select(supportTicketStudentColumns)
                .eq("student_id", value: uid)
                .order("created_at", ascending: false)
                .execute()
                .value
            return dtos.map { $0.toDomain() }
        } catch {
            throw SupportFeatureError.classify(error)
        }
    }

    func getMyTicket(_ ticketId: String) async throws -> SupportTicket {
        guard auth.currentSession != nil else { throw AppError.message("Please sign in first.") }
        do {
            let dto: SupportTicketDto = try await client
                .from("support_tickets")
                .select(supportTicketStudentColumns)
                .eq("id", value: ticketId)
                .single()
                .execute()
                .value
            return dto.toDomain()
        } catch {
            throw SupportFeatureError.classify(error)
        }
    }

    func getMessages(ticketId: String) async throws -> [SupportTicketMessage] {
        guard auth.currentSession != nil else { throw AppError.message("Please sign in first.") }
        do {
            let dtos: [SupportTicketMessageDto] = try await client
                .from("support_ticket_messages")
                .select("id,ticket_id,author_role,body,created_at")
                .eq("ticket_id", value: ticketId)
                .order("created_at", ascending: true)
                .execute()
                .value
            return dtos.map { $0.toDomain(fallbackTicketId: ticketId) }
        } catch {
            throw SupportFeatureError.classify(error)
        }
    }

    func addStudentMessage(ticketId: String, body: String) async throws -> SupportTicketMessage {
        guard auth.currentSession != nil else { throw AppError.message("Please sign in first.") }
        do {
            let dto: SupportTicketMessageDto = try await client
                .rpc(
                    "add_support_ticket_message",
                    params: SupportTicketBodyParams(
                        pTicketId: ticketId,
                        pBody: body.trimmingCharacters(in: .whitespacesAndNewlines)
                    )
                )
                .execute()
                .value
            return dto.toDomain(fallbackTicketId: ticketId)
        } catch {
            throw SupportFeatureError.classify(error)
        }
    }

    func getQueue(limit: Int = 50, offset: Int = 0) async throws -> [SupportTicketSummary] {
        guard auth.currentSession != nil else { throw AppError.message("Please sign in first.") }
        do {
            let dtos: [SupportTicketQueueRowDto] = try await client
                .rpc("admin_list_support_tickets", params: SupportTicketQueueParams(pLimit: limit, pOffset: offset))
                .execute()
                .value
            return dtos.map { $0.toDomain() }
        } catch {
            throw SupportFeatureError.classify(error)
        }
    }

    func getTicketDetail(_ ticketId: String) async throws -> SupportTicketDetail {
        guard auth.currentSession != nil else { throw AppError.message("Please sign in first.") }
        do {
            let dto: SupportTicketDetailDto = try await client
                .rpc("admin_get_support_ticket", params: SupportTicketIdParams(pTicketId: ticketId))
                .execute()
                .value
            return dto.toDomain()
        } catch {
            throw SupportFeatureError.classify(error)
        }
    }

    func respond(ticketId: String, body: String) async throws -> SupportTicketMessage {
        guard auth.currentSession != nil else { throw AppError.message("Please sign in first.") }
        do {
            let dto: SupportTicketMessageDto = try await client
                .rpc(
                    "admin_respond_support_ticket",
                    params: SupportTicketBodyParams(
                        pTicketId: ticketId,
                        pBody: body.trimmingCharacters(in: .whitespacesAndNewlines)
                    )
                )
                .execute()
                .value
            return dto.toDomain(fallbackTicketId: ticketId)
        } catch {
            throw SupportFeatureError.classify(error)
        }
    }

    func setStatus(ticketId: String, status: TicketStatus, reason: String?) async throws -> SupportTicket {
        guard auth.currentSession != nil else { throw AppError.message("Please sign in first.") }
        do {
            let dto: SupportTicketDto = try await client
                .rpc(
                    "admin_set_support_ticket_status",
                    params: SupportTicketStatusParams(
                        pTicketId: ticketId,
                        pStatus: status.rawValue,
                        pReason: reason?.trimmingCharacters(in: .whitespacesAndNewlines)
                    )
                )
                .execute()
                .value
            return dto.toDomain()
        } catch {
            throw SupportFeatureError.classify(error)
        }
    }
}
