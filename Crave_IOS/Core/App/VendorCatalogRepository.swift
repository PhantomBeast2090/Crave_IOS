import Foundation

protocol VendorCatalogRepository: Sendable {
    func getMyOutlets() async throws -> [VendorOutlet]
    func getCategories() async throws -> [FoodCategory]
    func getFood(_ foodId: String) async throws -> VendorFoodDraft
    func saveFood(_ draft: VendorFoodDraft) async throws -> String
    func getInventory() async throws -> [VendorInventoryRow]
    func setStock(inventoryId: String, expectedQuantity: Int, newQuantity: Int, lowStockThreshold: Int) async throws
    func setFoodAvailability(foodId: String, available: Bool) async throws
    func updateOutlet(
        outletId: String,
        isOpen: Bool,
        description: String,
        phone: String?,
        openTime: String,
        closeTime: String,
        daysOpen: [String]
    ) async throws
    func getSlots(outletId: String, date: String) async throws -> [VendorPickupSlot]
    func createSlot(outletId: String, date: String, startTime: String, endTime: String, capacity: Int) async throws
    func updateSlotCapacity(_ slot: VendorPickupSlot, capacity: Int) async throws
    func deleteSlot(_ slot: VendorPickupSlot) async throws
}

struct VendorOutlet: Sendable, Identifiable, Hashable {
    let id: String
    let name: String
    let description: String
    let phone: String
    let isOpen: Bool
    let isActive: Bool
    let openTime: String
    let closeTime: String
    let daysOpen: [String]
    let building: String
    let floor: String
    let locationDescription: String

    init(
        id: String,
        name: String,
        description: String = "",
        phone: String = "",
        isOpen: Bool,
        isActive: Bool,
        openTime: String = "08:00",
        closeTime: String = "22:00",
        daysOpen: [String] = [],
        building: String = "",
        floor: String = "",
        locationDescription: String = ""
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.phone = phone
        self.isOpen = isOpen
        self.isActive = isActive
        self.openTime = openTime
        self.closeTime = closeTime
        self.daysOpen = daysOpen
        self.building = building
        self.floor = floor
        self.locationDescription = locationDescription
    }
}

struct VendorFoodDraft: Sendable, Equatable {
    var id: String?
    var outletId: String
    var categoryId: String
    var name: String
    var description: String
    var priceText: String
    var prepTimeText: String
    var imageUrl: String
    var isVeg: Bool
    var isAvailable: Bool

    init(
        id: String? = nil,
        outletId: String = "",
        categoryId: String = "",
        name: String = "",
        description: String = "",
        priceText: String = "",
        prepTimeText: String = "5",
        imageUrl: String = "",
        isVeg: Bool = true,
        isAvailable: Bool = true
    ) {
        self.id = id
        self.outletId = outletId
        self.categoryId = categoryId
        self.name = name
        self.description = description
        self.priceText = priceText
        self.prepTimeText = prepTimeText
        self.imageUrl = imageUrl
        self.isVeg = isVeg
        self.isAvailable = isAvailable
    }
}

struct VendorInventoryRow: Sendable, Identifiable, Hashable {
    let inventoryId: String
    let foodItemId: String
    let foodName: String
    let quantity: Int
    let lowStockThreshold: Int
    let isAvailable: Bool
    let outletId: String

    var id: String { inventoryId }
    var status: StockStatus {
        VendorRules.stockStatus(quantity: quantity, lowThreshold: lowStockThreshold)
    }
}

/// Pickup-slot row managed from vendor settings. Declared at file scope:
/// every consumer (`VendorCatalogRepository`, `VendorSettingsViews`) refers to
/// it unqualified. It was accidentally nested inside `VendorInventoryRow`.
struct VendorPickupSlot: Sendable, Identifiable, Hashable {
    let id: String
    let outletId: String
    let date: String
    let startTime: String
    let endTime: String
    let capacity: Int
    let bookedCount: Int
    let status: SlotStatus

    var remaining: Int { max(capacity - bookedCount, 0) }
    var isPast: Bool {
        VendorRules.isPast(date: date, endTime: endTime)
    }
}

enum StockStatus: Sendable {
    case outOfStock, low, ok, notTracked
}

enum VendorCatalogError: LocalizedError {
    case unavailable
    case conflict

    var errorDescription: String? {
        switch self {
        case .unavailable: "Vendor catalog is unavailable in this test repository."
        case .conflict: "Stock changed while you were editing. The list was refreshed; please try again."
        }
    }
}

struct UnavailableVendorCatalogRepository: VendorCatalogRepository {
    func getMyOutlets() async throws -> [VendorOutlet] { throw VendorCatalogError.unavailable }
    func getCategories() async throws -> [FoodCategory] { throw VendorCatalogError.unavailable }
    func getFood(_ foodId: String) async throws -> VendorFoodDraft { throw VendorCatalogError.unavailable }
    func saveFood(_ draft: VendorFoodDraft) async throws -> String { throw VendorCatalogError.unavailable }
    func getInventory() async throws -> [VendorInventoryRow] { throw VendorCatalogError.unavailable }
    func setStock(inventoryId: String, expectedQuantity: Int, newQuantity: Int, lowStockThreshold: Int) async throws { throw VendorCatalogError.unavailable }
    func setFoodAvailability(foodId: String, available: Bool) async throws { throw VendorCatalogError.unavailable }
    func updateOutlet(outletId: String, isOpen: Bool, description: String, phone: String?, openTime: String, closeTime: String, daysOpen: [String]) async throws { throw VendorCatalogError.unavailable }
    func getSlots(outletId: String, date: String) async throws -> [VendorPickupSlot] { throw VendorCatalogError.unavailable }
    func createSlot(outletId: String, date: String, startTime: String, endTime: String, capacity: Int) async throws { throw VendorCatalogError.unavailable }
    func updateSlotCapacity(_ slot: VendorPickupSlot, capacity: Int) async throws { throw VendorCatalogError.unavailable }
    func deleteSlot(_ slot: VendorPickupSlot) async throws { throw VendorCatalogError.unavailable }
}
