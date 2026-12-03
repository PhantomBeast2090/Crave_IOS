import Foundation

// =============================================================================
// Tolerant Management / Admin DTOs (matching migrations 017, 018, 019)
// =============================================================================

nonisolated struct ManagementTrendPointDto: Decodable, Sendable {
    let label: String
    let orders: Int
    let revenue: Double

    enum CodingKeys: String, CodingKey {
        case label, orders, revenue
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        label = dtoString(c, .label)
        orders = dtoInt(c, .orders)
        revenue = dtoDouble(c, .revenue)
    }

    func toDomain() -> ManagementTrendPoint {
        ManagementTrendPoint(label: label, orders: orders, revenue: revenue)
    }
}

nonisolated struct ManagementAnalyticsDto: Decodable, Sendable {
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
    let trendToday: [ManagementTrendPointDto]
    let trendWeek: [ManagementTrendPointDto]
    let trendMonth: [ManagementTrendPointDto]

    enum CodingKeys: String, CodingKey {
        case ordersToday, revenueToday, ordersThisWeek, revenueThisWeek
        case ordersThisMonth, revenueThisMonth
        case totalOrders, completedOrders, cancelledOrders, rejectedOrders, activeOrders
        case paidRevenue, refundedAmount, cashRevenue, razorpayRevenue
        case totalStudents, totalVendors, totalOutlets, activeOutlets
        case totalFoodItems, availableFoodItems
        case trendToday, trendWeek, trendMonth
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ordersToday = dtoInt(c, .ordersToday)
        revenueToday = dtoDouble(c, .revenueToday)
        ordersThisWeek = dtoInt(c, .ordersThisWeek)
        revenueThisWeek = dtoDouble(c, .revenueThisWeek)
        ordersThisMonth = dtoInt(c, .ordersThisMonth)
        revenueThisMonth = dtoDouble(c, .revenueThisMonth)
        totalOrders = dtoInt(c, .totalOrders)
        completedOrders = dtoInt(c, .completedOrders)
        cancelledOrders = dtoInt(c, .cancelledOrders)
        rejectedOrders = dtoInt(c, .rejectedOrders)
        activeOrders = dtoInt(c, .activeOrders)
        paidRevenue = dtoDouble(c, .paidRevenue)
        refundedAmount = dtoDouble(c, .refundedAmount)
        cashRevenue = dtoDouble(c, .cashRevenue)
        razorpayRevenue = dtoDouble(c, .razorpayRevenue)
        totalStudents = dtoInt(c, .totalStudents)
        totalVendors = dtoInt(c, .totalVendors)
        totalOutlets = dtoInt(c, .totalOutlets)
        activeOutlets = dtoInt(c, .activeOutlets)
        totalFoodItems = dtoInt(c, .totalFoodItems)
        availableFoodItems = dtoInt(c, .availableFoodItems)
        trendToday = (try? c.decodeIfPresent([ManagementTrendPointDto].self, forKey: .trendToday)) ?? []
        trendWeek = (try? c.decodeIfPresent([ManagementTrendPointDto].self, forKey: .trendWeek)) ?? []
        trendMonth = (try? c.decodeIfPresent([ManagementTrendPointDto].self, forKey: .trendMonth)) ?? []
    }

    func toDomain() -> ManagementAnalytics {
        ManagementAnalytics(
            ordersToday: ordersToday,
            revenueToday: revenueToday,
            ordersThisWeek: ordersThisWeek,
            revenueThisWeek: revenueThisWeek,
            ordersThisMonth: ordersThisMonth,
            revenueThisMonth: revenueThisMonth,
            totalOrders: totalOrders,
            completedOrders: completedOrders,
            cancelledOrders: cancelledOrders,
            rejectedOrders: rejectedOrders,
            activeOrders: activeOrders,
            paidRevenue: paidRevenue,
            refundedAmount: refundedAmount,
            cashRevenue: cashRevenue,
            razorpayRevenue: razorpayRevenue,
            totalStudents: totalStudents,
            totalVendors: totalVendors,
            totalOutlets: totalOutlets,
            activeOutlets: activeOutlets,
            totalFoodItems: totalFoodItems,
            availableFoodItems: availableFoodItems,
            trendToday: trendToday.map { $0.toDomain() },
            trendWeek: trendWeek.map { $0.toDomain() },
            trendMonth: trendMonth.map { $0.toDomain() }
        )
    }
}

nonisolated struct ManagementInventoryRowDto: Decodable, Sendable {
    struct NestedName: Decodable, Sendable { let name: String? }
    struct NestedFood: Decodable, Sendable {
        let id: String?
        let name: String?
        let imageUrl: String?
        let price: Double?
        let isAvailable: Bool?
        let outlets: NestedName?
        let categories: NestedName?
        enum CodingKeys: String, CodingKey {
            case id, name, price, outlets, categories
            case imageUrl = "image_url"
            case isAvailable = "is_available"
        }
    }

    let id: String
    let foodItemId: String
    let quantityAvailable: Int
    let lowStockThreshold: Int
    let updatedAt: String
    let foodItems: NestedFood?

    enum CodingKeys: String, CodingKey {
        case id
        case foodItemId = "food_item_id"
        case quantityAvailable = "quantity_available"
        case lowStockThreshold = "low_stock_threshold"
        case updatedAt = "updated_at"
        case foodItems = "food_items"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        foodItemId = dtoString(c, .foodItemId)
        quantityAvailable = dtoInt(c, .quantityAvailable)
        lowStockThreshold = dtoInt(c, .lowStockThreshold, defaultValue: 5)
        updatedAt = dtoString(c, .updatedAt)
        foodItems = try? c.decodeIfPresent(NestedFood.self, forKey: .foodItems)
    }

    func toDomain() -> ManagementInventoryItem? {
        guard let food = foodItems else { return nil }
        return ManagementInventoryItem(
            id: id,
            foodItemId: foodItemId,
            foodName: food.name ?? "Unknown Item",
            foodImage: food.imageUrl,
            outletName: food.outlets?.name ?? "Unknown",
            categoryName: food.categories?.name ?? "Unknown",
            quantityAvailable: quantityAvailable,
            lowStockThreshold: lowStockThreshold,
            isFoodAvailable: food.isAvailable ?? true,
            price: food.price ?? 0,
            updatedAt: updatedAt
        )
    }
}

nonisolated struct ManagementPaymentRowDto: Decodable, Sendable {
    let id: String
    let orderId: String
    let amount: Double
    let status: String
    let gatewayProvider: String
    let razorpayOrderId: String?
    let razorpayPaymentId: String?
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, amount, status
        case orderId = "order_id"
        case gatewayProvider = "gateway_provider"
        case razorpayOrderId = "razorpay_order_id"
        case razorpayPaymentId = "razorpay_payment_id"
        case createdAt = "created_at"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        orderId = dtoString(c, .orderId)
        amount = dtoDouble(c, .amount)
        status = dtoString(c, .status, defaultValue: "PENDING")
        gatewayProvider = dtoString(c, .gatewayProvider, defaultValue: "RAZORPAY")
        razorpayOrderId = dtoOptString(c, .razorpayOrderId)
        razorpayPaymentId = dtoOptString(c, .razorpayPaymentId)
        createdAt = dtoString(c, .createdAt)
    }

    func toDomain() -> ManagementPayment {
        ManagementPayment(
            id: id,
            orderId: orderId,
            amount: amount,
            status: PaymentStatus(fromString: status),
            gatewayProvider: gatewayProvider,
            razorpayOrderId: razorpayOrderId,
            razorpayPaymentId: razorpayPaymentId,
            createdAt: createdAt
        )
    }
}

nonisolated struct ManagementProfileRowDto: Decodable, Sendable {
    let id: String
    let name: String
    let email: String
    let phone: String?
    let registrationNumber: String?
    let role: String
    let isActive: Bool
    let createdAt: String
    let outlets: [OutletDto]

    enum CodingKeys: String, CodingKey {
        case id, name, email, phone, role, outlets
        case registrationNumber = "registration_number"
        case isActive = "is_active"
        case createdAt = "created_at"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = dtoString(c, .name, defaultValue: "User")
        email = dtoString(c, .email)
        phone = dtoOptString(c, .phone)
        registrationNumber = dtoOptString(c, .registrationNumber)
        role = dtoString(c, .role, defaultValue: "STUDENT")
        isActive = dtoBool(c, .isActive, defaultValue: true)
        createdAt = dtoString(c, .createdAt)
        outlets = (try? c.decodeIfPresent([OutletDto].self, forKey: .outlets)) ?? []
    }

    func toDomain() -> ManagementUser {
        ManagementUser(
            id: id,
            name: name,
            email: email,
            phone: phone,
            registrationNumber: registrationNumber,
            role: UserRole(fromString: role),
            isActive: isActive,
            createdAt: createdAt,
            outlets: outlets.map { $0.toDomain() }
        )
    }
}

nonisolated struct ManagementReviewRowDto: Decodable, Sendable {
    struct NestedName: Decodable, Sendable { let name: String? }
    struct NestedFood: Decodable, Sendable {
        let name: String?
        let outlets: NestedName?
    }

    let id: String
    let rating: Int
    let comment: String?
    let isVisible: Bool
    let createdAt: String
    let profiles: NestedName?
    let foodItems: NestedFood?
    let outlets: NestedName?

    enum CodingKeys: String, CodingKey {
        case id, rating, comment, profiles, outlets
        case isVisible = "is_visible"
        case createdAt = "created_at"
        case foodItems = "food_items"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        rating = dtoInt(c, .rating, defaultValue: 5)
        comment = dtoOptString(c, .comment)
        isVisible = dtoBool(c, .isVisible, defaultValue: true)
        createdAt = dtoString(c, .createdAt)
        profiles = try? c.decodeIfPresent(NestedName.self, forKey: .profiles)
        foodItems = try? c.decodeIfPresent(NestedFood.self, forKey: .foodItems)
        outlets = try? c.decodeIfPresent(NestedName.self, forKey: .outlets)
    }

    func toDomain(kind: ManagementReviewItem.Kind) -> ManagementReviewItem {
        let target: String
        let outlet: String
        switch kind {
        case .food:
            target = foodItems?.name ?? "Food Item"
            outlet = foodItems?.outlets?.name ?? outlets?.name ?? "Outlet"
        case .outlet:
            target = outlets?.name ?? "Outlet"
            outlet = outlets?.name ?? "Outlet"
        }
        return ManagementReviewItem(
            id: id,
            kind: kind,
            targetName: target,
            outletName: outlet,
            authorName: profiles?.name ?? "Student",
            rating: rating,
            comment: comment,
            isVisible: isVisible,
            createdAt: createdAt
        )
    }
}

nonisolated struct ManagementPickupSlotRowDto: Decodable, Sendable {
    struct NestedName: Decodable, Sendable { let name: String? }

    let id: String
    let outletId: String
    let slotDate: String
    let startTime: String
    let endTime: String
    let capacity: Int
    let bookedCount: Int
    let status: String
    let outlets: NestedName?

    enum CodingKeys: String, CodingKey {
        case id, capacity, status, outlets
        case outletId = "outlet_id"
        case slotDate = "slot_date"
        case startTime = "start_time"
        case endTime = "end_time"
        case bookedCount = "booked_count"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        outletId = dtoString(c, .outletId)
        slotDate = dtoString(c, .slotDate)
        startTime = dtoString(c, .startTime)
        endTime = dtoString(c, .endTime)
        capacity = dtoInt(c, .capacity)
        bookedCount = dtoInt(c, .bookedCount)
        status = dtoString(c, .status, defaultValue: "AVAILABLE")
        outlets = try? c.decodeIfPresent(NestedName.self, forKey: .outlets)
    }

    func toDomain() -> ManagementPickupSlotItem {
        ManagementPickupSlotItem(
            id: id,
            outletId: outletId,
            outletName: outlets?.name ?? "Outlet",
            slotDate: slotDate,
            startTime: startTime,
            endTime: endTime,
            capacity: capacity,
            bookedCount: bookedCount,
            status: SlotStatus(fromString: status)
        )
    }
}
