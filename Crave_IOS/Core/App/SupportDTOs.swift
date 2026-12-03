import Foundation

nonisolated let supportTicketStudentColumns =
    "id,ticket_number,student_id,order_id,outlet_id,food_item_id,category,subject,description,priority,status,resolution_reason,created_at,updated_at,resolved_at,closed_at"

nonisolated struct SupportTicketDto: Decodable, Sendable {
    let id: String
    let ticketNumber: String
    let studentId: String
    let orderId: String?
    let outletId: String?
    let foodItemId: String?
    let category: String
    let subject: String
    let description: String
    let priority: String
    let status: String
    let resolutionReason: String?
    let createdAt: String
    let updatedAt: String
    let resolvedAt: String?
    let closedAt: String?
    let assignedTo: String?

    enum CodingKeys: String, CodingKey {
        case id, category, subject, description, priority, status
        case ticketNumber = "ticket_number"
        case studentId = "student_id"
        case orderId = "order_id"
        case outletId = "outlet_id"
        case foodItemId = "food_item_id"
        case resolutionReason = "resolution_reason"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case resolvedAt = "resolved_at"
        case closedAt = "closed_at"
        case assignedTo = "assigned_to"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        ticketNumber = dtoString(c, .ticketNumber)
        studentId = dtoString(c, .studentId)
        orderId = dtoOptString(c, .orderId)
        outletId = dtoOptString(c, .outletId)
        foodItemId = dtoOptString(c, .foodItemId)
        category = dtoString(c, .category, defaultValue: "OTHER")
        subject = dtoString(c, .subject)
        description = dtoString(c, .description)
        priority = dtoString(c, .priority, defaultValue: "NORMAL")
        status = dtoString(c, .status, defaultValue: "OPEN")
        resolutionReason = dtoOptString(c, .resolutionReason)
        createdAt = dtoString(c, .createdAt)
        updatedAt = dtoString(c, .updatedAt)
        resolvedAt = dtoOptString(c, .resolvedAt)
        closedAt = dtoOptString(c, .closedAt)
        assignedTo = dtoOptString(c, .assignedTo)
    }

    func toDomain() -> SupportTicket {
        SupportTicket(
            id: id,
            ticketNumber: ticketNumber,
            studentId: studentId,
            orderId: orderId,
            outletId: outletId,
            foodItemId: foodItemId,
            category: TicketCategory(fromString: category),
            subject: subject,
            description: description,
            priority: TicketPriority(fromString: priority),
            status: TicketStatus(fromString: status),
            resolutionReason: resolutionReason,
            createdAt: createdAt,
            updatedAt: updatedAt,
            resolvedAt: resolvedAt,
            closedAt: closedAt
        )
    }
}

nonisolated struct SupportTicketMessageDto: Decodable, Sendable {
    let id: String
    let ticketId: String?
    let authorRole: String
    let body: String
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, body
        case ticketId = "ticket_id"
        case authorRole = "author_role"
        case createdAt = "created_at"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        ticketId = dtoOptString(c, .ticketId)
        authorRole = dtoString(c, .authorRole, defaultValue: "STUDENT")
        body = dtoString(c, .body)
        createdAt = dtoString(c, .createdAt)
    }

    func toDomain(fallbackTicketId: String = "") -> SupportTicketMessage {
        SupportTicketMessage(
            id: id,
            ticketId: ticketId ?? fallbackTicketId,
            authorRole: SupportAuthorRole(fromString: authorRole),
            body: body,
            createdAt: createdAt
        )
    }
}

nonisolated struct SupportTicketQueueRowDto: Decodable, Sendable {
    let id: String
    let ticketNumber: String
    let status: String
    let priority: String
    let category: String
    let subject: String
    let studentName: String
    let studentEmail: String
    let orderId: String?
    let orderNumber: String?
    let createdAt: String
    let updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, status, priority, category, subject
        case ticketNumber = "ticket_number"
        case studentName = "student_name"
        case studentEmail = "student_email"
        case orderId = "order_id"
        case orderNumber = "order_number"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        ticketNumber = dtoString(c, .ticketNumber)
        status = dtoString(c, .status, defaultValue: "OPEN")
        priority = dtoString(c, .priority, defaultValue: "NORMAL")
        category = dtoString(c, .category, defaultValue: "OTHER")
        subject = dtoString(c, .subject)
        studentName = dtoString(c, .studentName, defaultValue: "Student")
        studentEmail = dtoString(c, .studentEmail)
        orderId = dtoOptString(c, .orderId)
        orderNumber = dtoOptString(c, .orderNumber)
        createdAt = dtoString(c, .createdAt)
        updatedAt = dtoString(c, .updatedAt)
    }

    func toDomain() -> SupportTicketSummary {
        SupportTicketSummary(
            id: id,
            ticketNumber: ticketNumber,
            status: TicketStatus(fromString: status),
            priority: TicketPriority(fromString: priority),
            category: TicketCategory(fromString: category),
            subject: subject,
            studentName: studentName,
            studentEmail: studentEmail,
            orderId: orderId,
            orderNumber: orderNumber,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

nonisolated struct SupportTicketDetailDto: Decodable, Sendable {
    struct Person: Decodable, Sendable { let id: String; let name: String?; let email: String? }
    struct OrderRef: Decodable, Sendable {
        let id: String
        let orderNumber: String?
        let status: String?
        enum CodingKeys: String, CodingKey { case id, status; case orderNumber = "order_number" }
    }
    struct OutletRef: Decodable, Sendable { let id: String; let name: String? }

    let ticket: SupportTicketDto
    let student: Person
    let order: OrderRef?
    let outlet: OutletRef?
    let assignee: Person?
    let messages: [SupportTicketMessageDto]

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ticket = try c.decode(SupportTicketDto.self, forKey: .ticket)
        student = try c.decode(Person.self, forKey: .student)
        order = try? c.decodeIfPresent(OrderRef.self, forKey: .order)
        outlet = try? c.decodeIfPresent(OutletRef.self, forKey: .outlet)
        assignee = try? c.decodeIfPresent(Person.self, forKey: .assignee)
        messages = (try? c.decodeIfPresent([SupportTicketMessageDto].self, forKey: .messages)) ?? []
    }

    enum CodingKeys: String, CodingKey {
        case ticket, student, order, outlet, assignee, messages
    }

    func toDomain() -> SupportTicketDetail {
        SupportTicketDetail(
            ticket: ticket.toDomain(),
            assignedTo: ticket.assignedTo,
            assigneeName: assignee?.name,
            studentName: student.name ?? "Student",
            studentEmail: student.email ?? "",
            orderNumber: order?.orderNumber,
            orderStatus: order?.status,
            outletName: outlet?.name,
            messages: messages.map { $0.toDomain(fallbackTicketId: ticket.id) }
        )
    }
}

nonisolated struct CreateSupportTicketParams: Encodable, Sendable {
    let pCategory: String
    let pSubject: String
    let pDescription: String
    let pOrderId: String?
    let pFoodItemId: String?
    let pOutletId: String?
    let pClientRequestId: String

    enum CodingKeys: String, CodingKey {
        case pCategory = "p_category"
        case pSubject = "p_subject"
        case pDescription = "p_description"
        case pOrderId = "p_order_id"
        case pFoodItemId = "p_food_item_id"
        case pOutletId = "p_outlet_id"
        case pClientRequestId = "p_client_request_id"
    }
}

nonisolated struct SupportTicketBodyParams: Encodable, Sendable {
    let pTicketId: String
    let pBody: String
    enum CodingKeys: String, CodingKey {
        case pTicketId = "p_ticket_id"
        case pBody = "p_body"
    }
}

nonisolated struct SupportTicketIdParams: Encodable, Sendable {
    let pTicketId: String
    enum CodingKeys: String, CodingKey { case pTicketId = "p_ticket_id" }
}

nonisolated struct SupportTicketStatusParams: Encodable, Sendable {
    let pTicketId: String
    let pStatus: String
    let pReason: String?
    enum CodingKeys: String, CodingKey {
        case pTicketId = "p_ticket_id"
        case pStatus = "p_status"
        case pReason = "p_reason"
    }
}

nonisolated struct SupportTicketQueueParams: Encodable, Sendable {
    let pLimit: Int
    let pOffset: Int
    enum CodingKeys: String, CodingKey {
        case pLimit = "p_limit"
        case pOffset = "p_offset"
    }
}
