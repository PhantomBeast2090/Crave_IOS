import Foundation

/// Complete order lifecycle model.
/// The server is ALWAYS authoritative for order status — never set status client-side.
nonisolated struct Order: Sendable, Hashable, Identifiable {
    let id: String
    /// Human-readable number, e.g. "GAG-20240115-ABC123"
    let orderNumber: String
    let userId: String
    let vendorId: String
    let outletId: String
    let outletName: String
    let items: [OrderItem]
    let subtotal: Double
    let tax: Double
    let total: Double
    let status: OrderStatus
    let pickupSlot: PickupSlot?
    let estimatedPrepMinutes: Int
    let actualPrepMinutes: Int?
    let createdAt: String
    let placedAt: String?
    let acceptedAt: String?
    let preparingAt: String?
    let readyAt: String?
    let pickedUpAt: String?
    let cancelledAt: String?
    let cancellationReason: String?
    let paymentStatus: PaymentStatus
    let paymentMethod: PaymentMethod
    let specialInstructions: String?
    /// Short-lived pickup token (not sensitive by itself).
    let qrToken: String?
    let checkoutGroupId: String?
    let discountAmount: Double
    let refundStatus: String?

    init(
        id: String,
        orderNumber: String,
        userId: String,
        vendorId: String,
        outletId: String,
        outletName: String,
        items: [OrderItem],
        subtotal: Double,
        tax: Double,
        total: Double,
        status: OrderStatus,
        pickupSlot: PickupSlot?,
        estimatedPrepMinutes: Int,
        actualPrepMinutes: Int?,
        createdAt: String,
        placedAt: String?,
        acceptedAt: String?,
        preparingAt: String?,
        readyAt: String?,
        pickedUpAt: String?,
        cancelledAt: String?,
        cancellationReason: String?,
        paymentStatus: PaymentStatus,
        paymentMethod: PaymentMethod,
        specialInstructions: String?,
        qrToken: String?,
        checkoutGroupId: String? = nil,
        discountAmount: Double = 0,
        refundStatus: String? = nil
    ) {
        self.id = id
        self.orderNumber = orderNumber
        self.userId = userId
        self.vendorId = vendorId
        self.outletId = outletId
        self.outletName = outletName
        self.items = items
        self.subtotal = subtotal
        self.tax = tax
        self.total = total
        self.status = status
        self.pickupSlot = pickupSlot
        self.estimatedPrepMinutes = estimatedPrepMinutes
        self.actualPrepMinutes = actualPrepMinutes
        self.createdAt = createdAt
        self.placedAt = placedAt
        self.acceptedAt = acceptedAt
        self.preparingAt = preparingAt
        self.readyAt = readyAt
        self.pickedUpAt = pickedUpAt
        self.cancelledAt = cancelledAt
        self.cancellationReason = cancellationReason
        self.paymentStatus = paymentStatus
        self.paymentMethod = paymentMethod
        self.specialInstructions = specialInstructions
        self.qrToken = qrToken
        self.checkoutGroupId = checkoutGroupId
        self.discountAmount = discountAmount
        self.refundStatus = refundStatus
    }
}

nonisolated enum CheckoutGroupStatus: String, Sendable, Codable, CaseIterable {
    case pendingPayment = "PENDING_PAYMENT"
    case placed = "PLACED"
    case partiallyAccepted = "PARTIALLY_ACCEPTED"
    case accepted = "ACCEPTED"
    case preparing = "PREPARING"
    case partiallyReady = "PARTIALLY_READY"
    case readyForPickup = "READY_FOR_PICKUP"
    case partiallyCollected = "PARTIALLY_COLLECTED"
    case partiallyFulfilled = "PARTIALLY_FULFILLED"
    case completed = "COMPLETED"
    case refundPending = "REFUND_PENDING"
    case refunded = "REFUNDED"
    case cancelled = "CANCELLED"

    init(fromString raw: String) {
        self = CheckoutGroupStatus(rawValue: raw.uppercased()) ?? .placed
    }

    var displayName: String {
        switch self {
        case .pendingPayment: return "Awaiting Payment"
        case .placed: return "Orders Placed"
        case .partiallyAccepted: return "Partially Accepted"
        case .accepted: return "All Stalls Accepted"
        case .preparing: return "Preparing"
        case .partiallyReady: return "Partially Ready"
        case .readyForPickup: return "All Ready for Pickup"
        case .partiallyCollected: return "Partially Collected"
        case .partiallyFulfilled: return "Partially Fulfilled"
        case .completed: return "Completed"
        case .refundPending: return "Refund Pending"
        case .refunded: return "Refunded"
        case .cancelled: return "Cancelled"
        }
    }

    /// Monotonic client-side projection matching SQL `compute_checkout_group_status`.
    /// Never marks `.completed` while any child order is uncollected or cancelled/rejected.
    static func aggregate(from orders: [Order]) -> CheckoutGroupStatus {
        guard !orders.isEmpty else { return .placed }
        let total = orders.count
        let pendingPay = orders.filter {
            $0.status == .created || ($0.paymentMethod == .online && $0.paymentStatus == .pending)
        }.count
        let accepted = orders.filter { $0.status == .accepted }.count
        let preparing = orders.filter { $0.status == .preparing }.count
        let ready = orders.filter { $0.status == .ready }.count
        let pickedUp = orders.filter { $0.status == .pickedUp }.count
        let terminated = orders.filter {
            $0.status == .cancelled || $0.status == .rejected || $0.status == .expired || $0.status == .refunded || $0.paymentStatus == .refunded
        }.count
        let cancelledOrRejected = orders.filter {
            $0.status == .cancelled || $0.status == .rejected || $0.status == .expired
        }.count
        let refundPending = orders.filter {
            ($0.status == .cancelled || $0.status == .rejected) && $0.paymentStatus.isSettled
        }.count
        let refunded = orders.filter {
            $0.paymentStatus == .refunded || $0.status == .refunded
        }.count
        let activeCount = orders.filter {
            $0.status == .placed || $0.status == .accepted || $0.status == .preparing || $0.status == .ready
        }.count

        if terminated == total {
            if refundPending > 0 { return .refundPending }
            if refunded > 0 { return .refunded }
            return .cancelled
        }
        if pickedUp == total {
            return .completed
        }
        if pickedUp > 0 && (pickedUp + terminated) == total {
            if refundPending > 0 { return .refundPending }
            return .partiallyFulfilled
        }
        if pendingPay == total { return .pendingPayment }
        if refundPending > 0 && activeCount == 0 { return .refundPending }
        if pickedUp > 0 { return .partiallyCollected }
        if ready == total { return .readyForPickup }
        if ready > 0 { return .partiallyReady }
        if preparing > 0 { return .preparing }
        if accepted == total { return .accepted }
        if accepted > 0 { return .partiallyAccepted }
        if cancelledOrRejected > 0 { return .partiallyFulfilled }
        return .placed
    }
}

nonisolated struct CheckoutGroup: Sendable, Hashable, Identifiable {
    let id: String
    let groupNumber: String
    let userId: String
    let subtotal: Double
    let discountAmount: Double
    let tax: Double
    let total: Double
    let paymentMethod: PaymentMethod
    let paymentStatus: PaymentStatus
    let status: CheckoutGroupStatus
    let orders: [Order]
    let createdAt: String
}

nonisolated struct BatchCheckoutSlotSelection: Sendable, Hashable {
    let cartId: String
    let outletId: String
    let pickupSlotId: String
    let specialInstructions: String?

    init(
        cartId: String,
        outletId: String,
        pickupSlotId: String,
        specialInstructions: String? = nil
    ) {
        self.cartId = cartId
        self.outletId = outletId
        self.pickupSlotId = pickupSlotId
        self.specialInstructions = specialInstructions
    }
}

nonisolated struct OrderItem: Sendable, Hashable, Identifiable {
    let id: String
    let foodItemId: String
    let foodName: String
    let foodImageUrl: String?
    let quantity: Int
    let unitPrice: Double
    let totalPrice: Double
    let customizations: [String]
    let isVeg: Bool
}

nonisolated enum OrderStatus: String, Sendable, Codable, CaseIterable {
    case created = "CREATED"
    case placed = "PLACED"
    case accepted = "ACCEPTED"
    case preparing = "PREPARING"
    case ready = "READY"
    case pickedUp = "PICKED_UP"
    case rejected = "REJECTED"
    case cancelled = "CANCELLED"
    case expired = "EXPIRED"
    case refunded = "REFUNDED"

    init(fromString raw: String) {
        self = OrderStatus(rawValue: raw.uppercased()) ?? .created
    }

    var isTerminal: Bool {
        switch self {
        case .pickedUp, .rejected, .cancelled, .expired, .refunded: return true
        default: return false
        }
    }

    var isActive: Bool {
        switch self {
        case .placed, .accepted, .preparing, .ready: return true
        default: return false
        }
    }

    var displayName: String {
        switch self {
        case .created: return "Created"
        case .placed: return "Order Placed"
        case .accepted: return "Accepted"
        case .preparing: return "Preparing"
        case .ready: return "Ready for Pickup"
        case .pickedUp: return "Picked Up"
        case .rejected: return "Rejected"
        case .cancelled: return "Cancelled"
        case .expired: return "Expired"
        case .refunded: return "Refunded"
        }
    }
}

nonisolated enum PaymentStatus: String, Sendable, Codable, CaseIterable {
    case pending = "PENDING"
    case paid = "PAID"
    case failed = "FAILED"
    case refunded = "REFUNDED"
    case created = "CREATED"
    case authorized = "AUTHORIZED"
    case captured = "CAPTURED"

    init(fromString raw: String) {
        self = PaymentStatus(rawValue: raw.uppercased()) ?? .pending
    }

    var isSettled: Bool { self == .paid || self == .captured }
}

nonisolated enum PaymentMethod: String, Sendable, Codable, CaseIterable {
    case payAtCounter = "PAY_AT_COUNTER"
    case online = "ONLINE"

    init(fromString raw: String) {
        self = raw.uppercased() == "ONLINE" ? .online : .payAtCounter
    }

    var displayName: String {
        switch self {
        case .payAtCounter: return "Pay at Counter"
        case .online: return "Online Payment"
        }
    }
}
