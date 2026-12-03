import Foundation

// =============================================================================
// Management / Admin Domain Models (backed by migrations 017, 018, 019 & PostgREST)
// =============================================================================

nonisolated struct ManagementTrendPoint: Decodable, Sendable, Hashable, Identifiable {
    var id: String { label }
    let label: String
    let orders: Int
    let revenue: Double
}

nonisolated struct ManagementAnalytics: Sendable, Hashable {
    let ordersToday: Int
    let revenueToday: Double
    let ordersThisWeek: Int
    let revenueThisWeek: Double
    let ordersThisMonth: Int
    let revenueThisMonth: Double

    let totalOrders: Int
    let completedOrders: Int
    let cancelledOrders: Int
    let rejectedOrders: Int
    let activeOrders: Int

    let paidRevenue: Double
    let refundedAmount: Double
    let cashRevenue: Double
    let razorpayRevenue: Double

    let totalStudents: Int
    let totalVendors: Int
    let totalOutlets: Int
    let activeOutlets: Int
    let totalFoodItems: Int
    let availableFoodItems: Int

    let trendToday: [ManagementTrendPoint]
    let trendWeek: [ManagementTrendPoint]
    let trendMonth: [ManagementTrendPoint]
}

nonisolated struct ManagementInventoryItem: Sendable, Hashable, Identifiable {
    let id: String
    let foodItemId: String
    let foodName: String
    let foodImage: String?
    let outletName: String
    let categoryName: String
    let quantityAvailable: Int
    let lowStockThreshold: Int
    let isFoodAvailable: Bool
    let price: Double
    let updatedAt: String
}

nonisolated struct ManagementPayment: Sendable, Hashable, Identifiable {
    let id: String
    let orderId: String
    let amount: Double
    let status: PaymentStatus
    let gatewayProvider: String
    let razorpayOrderId: String?
    let razorpayPaymentId: String?
    let createdAt: String
}

nonisolated struct ManagementUser: Sendable, Hashable, Identifiable {
    let id: String
    let name: String
    let email: String
    let phone: String?
    let registrationNumber: String?
    let role: UserRole
    let isActive: Bool
    let createdAt: String
    let outlets: [Outlet]
}

nonisolated struct ManagementReviewItem: Sendable, Hashable, Identifiable {
    enum Kind: String, Sendable, Hashable {
        case food
        case outlet
    }

    let id: String
    let kind: Kind
    let targetName: String
    let outletName: String
    let authorName: String
    let rating: Int
    let comment: String?
    let isVisible: Bool
    let createdAt: String
}

nonisolated struct ManagementPickupSlotItem: Sendable, Hashable, Identifiable {
    let id: String
    let outletId: String
    let outletName: String
    let slotDate: String
    let startTime: String
    let endTime: String
    let capacity: Int
    let bookedCount: Int
    let status: SlotStatus
}
