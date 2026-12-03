import Foundation

protocol ManagementRepository: Sendable {
    func getAnalytics() async throws -> ManagementAnalytics
    func getAllOrders(limit: Int) async throws -> [Order]
    func getInventory() async throws -> [ManagementInventoryItem]
    func getPickupSlots() async throws -> [ManagementPickupSlotItem]
    func getVendors() async throws -> [ManagementUser]
    func getUsers() async throws -> [ManagementUser]
    func updateUserRole(userId: String, role: UserRole) async throws
    func setUserActive(userId: String, isActive: Bool) async throws
    func toggleOutletStatus(outletId: String, isOpen: Bool) async throws
    func getAllFoodItems() async throws -> [FoodItem]
    func getPayments(limit: Int) async throws -> [ManagementPayment]
    func getReviews() async throws -> [ManagementReviewItem]
    func setReviewVisibility(reviewId: String, kind: ManagementReviewItem.Kind, isVisible: Bool) async throws
    func getNotifications(limit: Int) async throws -> [AppNotification]
}

struct UnavailableManagementRepository: ManagementRepository, Sendable {
    func getAnalytics() async throws -> ManagementAnalytics { throw AppError.notConfigured }
    func getAllOrders(limit: Int) async throws -> [Order] { throw AppError.notConfigured }
    func getInventory() async throws -> [ManagementInventoryItem] { throw AppError.notConfigured }
    func getPickupSlots() async throws -> [ManagementPickupSlotItem] { throw AppError.notConfigured }
    func getVendors() async throws -> [ManagementUser] { throw AppError.notConfigured }
    func getUsers() async throws -> [ManagementUser] { throw AppError.notConfigured }
    func updateUserRole(userId: String, role: UserRole) async throws { throw AppError.notConfigured }
    func setUserActive(userId: String, isActive: Bool) async throws { throw AppError.notConfigured }
    func toggleOutletStatus(outletId: String, isOpen: Bool) async throws { throw AppError.notConfigured }
    func getAllFoodItems() async throws -> [FoodItem] { throw AppError.notConfigured }
    func getPayments(limit: Int) async throws -> [ManagementPayment] { throw AppError.notConfigured }
    func getReviews() async throws -> [ManagementReviewItem] { throw AppError.notConfigured }
    func setReviewVisibility(reviewId: String, kind: ManagementReviewItem.Kind, isVisible: Bool) async throws { throw AppError.notConfigured }
    func getNotifications(limit: Int) async throws -> [AppNotification] { throw AppError.notConfigured }
}
