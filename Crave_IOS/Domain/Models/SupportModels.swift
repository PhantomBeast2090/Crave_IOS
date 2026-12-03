import Foundation

// =============================================================================
// Support Ticket Domain Models (backed by Android migration 023_support_tickets)
// =============================================================================

nonisolated enum TicketCategory: String, CaseIterable, Sendable, Hashable {
    case order = "ORDER"
    case foodQuality = "FOOD_QUALITY"
    case missingItems = "MISSING_ITEMS"
    case payment = "PAYMENT"
    case pickup = "PICKUP"
    case vendorConduct = "VENDOR_CONDUCT"
    case other = "OTHER"
    case unknown = "UNKNOWN"

    init(fromString value: String) {
        self = TicketCategory(rawValue: value.uppercased()) ?? .unknown
    }

    var requiresOrder: Bool {
        switch self {
        case .order, .foodQuality, .missingItems, .pickup: return true
        case .payment, .vendorConduct, .other, .unknown: return false
        }
    }

    var displayName: String {
        switch self {
        case .order: return "Order Issue"
        case .foodQuality: return "Food Quality"
        case .missingItems: return "Missing Items"
        case .payment: return "Payment"
        case .pickup: return "Pickup"
        case .vendorConduct: return "Vendor Conduct"
        case .other: return "Other"
        case .unknown: return "General"
        }
    }

    static var selectable: [TicketCategory] {
        allCases.filter { $0 != .unknown }
    }
}

nonisolated enum TicketStatus: String, CaseIterable, Sendable, Hashable {
    case open = "OPEN"
    case underReview = "UNDER_REVIEW"
    case waitingForStudent = "WAITING_FOR_STUDENT"
    case resolved = "RESOLVED"
    case closed = "CLOSED"
    case unknown = "UNKNOWN"

    init(fromString value: String) {
        self = TicketStatus(rawValue: value.uppercased()) ?? .unknown
    }

    var isActive: Bool {
        self == .open || self == .underReview || self == .waitingForStudent
    }

    var displayName: String {
        switch self {
        case .open: return "Open"
        case .underReview: return "Under Review"
        case .waitingForStudent: return "Needs Reply"
        case .resolved: return "Resolved"
        case .closed: return "Closed"
        case .unknown: return "Unknown"
        }
    }
}

nonisolated enum TicketPriority: String, CaseIterable, Sendable, Hashable {
    case low = "LOW"
    case normal = "NORMAL"
    case high = "HIGH"
    case urgent = "URGENT"
    case unknown = "UNKNOWN"

    init(fromString value: String) {
        self = TicketPriority(rawValue: value.uppercased()) ?? .unknown
    }

    static var selectable: [TicketPriority] {
        allCases.filter { $0 != .unknown }
    }
}

nonisolated enum SupportAuthorRole: String, Sendable, Hashable {
    case student = "STUDENT"
    case management = "MANAGEMENT"

    init(fromString value: String) {
        self = value.uppercased() == "MANAGEMENT" ? .management : .student
    }
}

nonisolated struct SupportTicket: Sendable, Hashable, Identifiable {
    let id: String
    let ticketNumber: String
    let studentId: String
    let orderId: String?
    let outletId: String?
    let foodItemId: String?
    let category: TicketCategory
    let subject: String
    let description: String
    let priority: TicketPriority
    let status: TicketStatus
    let resolutionReason: String?
    let createdAt: String
    let updatedAt: String
    let resolvedAt: String?
    let closedAt: String?
}

nonisolated struct SupportTicketMessage: Sendable, Hashable, Identifiable {
    let id: String
    let ticketId: String
    let authorRole: SupportAuthorRole
    let body: String
    let createdAt: String
}

nonisolated struct SupportTicketSummary: Sendable, Hashable, Identifiable {
    let id: String
    let ticketNumber: String
    let status: TicketStatus
    let priority: TicketPriority
    let category: TicketCategory
    let subject: String
    let studentName: String
    let studentEmail: String
    let orderId: String?
    let orderNumber: String?
    let createdAt: String
    let updatedAt: String
}

nonisolated struct SupportTicketDetail: Sendable, Hashable {
    let ticket: SupportTicket
    let assignedTo: String?
    let assigneeName: String?
    let studentName: String
    let studentEmail: String
    let orderNumber: String?
    let orderStatus: String?
    let outletName: String?
    let messages: [SupportTicketMessage]
}

nonisolated enum SupportFeatureError: LocalizedError, Sendable, Equatable {
    case backendNotDeployed

    var errorDescription: String? {
        switch self {
        case .backendNotDeployed:
            return "Support tickets are unavailable until backend migration 023_support_tickets is deployed."
        }
    }

    static func classify(_ error: Error) -> Error {
        if let e = error as? SupportFeatureError { return e }
        let msg = "\(error) \(error.localizedDescription)".lowercased()
        if msg.contains("404")
            || msg.contains("pgrst205")
            || msg.contains("pgrst202")
            || msg.contains("could not find the table")
            || msg.contains("could not find the function")
            || msg.contains("does not exist") {
            return SupportFeatureError.backendNotDeployed
        }
        return AppError.message(parsePostgrestMessage(error) ?? error.localizedDescription)
    }
}
