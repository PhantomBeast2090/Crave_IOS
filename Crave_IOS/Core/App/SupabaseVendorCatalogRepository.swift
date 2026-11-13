import Foundation
import Supabase

final class SupabaseVendorCatalogRepository: VendorCatalogRepository, Sendable {
    private let client: SupabaseClient
    private let auth: AuthClient

    init(client: SupabaseClient, auth: AuthClient) {
        self.client = client
        self.auth = auth
    }

    func getMyOutlets() async throws -> [VendorOutlet] {
        let userId = try requireUserId()
        let rows: [VendorOutletRow] = try await client
            .from("outlets")
            .select("id,name,is_open,is_active")
            .eq("vendor_id", value: userId)
            .order("name")
            .execute()
            .value
        return rows.map { VendorOutlet(id: $0.id, name: $0.name, isOpen: $0.isOpen, isActive: $0.isActive) }
    }

    func getCategories() async throws -> [FoodCategory] {
        let rows: [CategoryRow] = try await client
            .from("categories")
            .select("id,name,emoji,image_url")
            .order("name")
            .execute()
            .value
        return rows.map { FoodCategory(id: $0.id, name: $0.name, emoji: $0.emoji, imageUrl: $0.imageUrl) }
    }

    func getFood(_ foodId: String) async throws -> VendorFoodDraft {
        let ownedIds = try await ownedOutletIds()
        let row: VendorFoodRow = try await client
            .from("food_items")
            .select("id,outlet_id,category_id,name,description,image_url,price,is_veg,is_available,prep_time_minutes")
            .eq("id", value: foodId)
            .single()
            .execute()
            .value
        guard ownedIds.contains(row.outletId) else {
            throw AppError.message("Food item not found.")
        }
        return row.draft
    }

    func saveFood(_ draft: VendorFoodDraft) async throws -> String {
        let price = try validate(draft)
        let ownedIds = try await ownedOutletIds()
        guard ownedIds.contains(draft.outletId) else {
            throw AppError.message("That outlet does not belong to your account.")
        }
        let payload = FoodWrite(
            outletId: draft.outletId,
            categoryId: draft.categoryId,
            name: draft.name.trimmingCharacters(in: .whitespacesAndNewlines),
            description: draft.description.trimmingCharacters(in: .whitespacesAndNewlines),
            imageUrl: draft.imageUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : draft.imageUrl,
            price: price,
            isVeg: draft.isVeg,
            isAvailable: draft.isAvailable,
            prepTimeMinutes: Int(draft.prepTimeText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 5
        )

        if let id = draft.id {
            let rows: [IdRow] = try await client
                .from("food_items")
                .update(payload)
                .eq("id", value: id)
                .eq("outlet_id", value: draft.outletId)
                .select("id")
                .execute()
                .value
            guard rows.count == 1 else { throw AppError.message("Nothing was saved: the item was not found or is not yours.") }
            return id
        } else {
            let row: IdRow = try await client
                .from("food_items")
                .insert(payload)
                .select("id")
                .single()
                .execute()
                .value
            return row.id
        }
    }

    func getInventory() async throws -> [VendorInventoryRow] {
        let ids = try await ownedOutletIds()
        guard !ids.isEmpty else { return [] }
        let rows: [InventoryRow] = try await client
            .from("inventory")
            .select("id,food_item_id,quantity_available,low_stock_threshold,food_items!inner(id,name,is_available,outlet_id)")
            .in("food_items.outlet_id", values: ids)
            .execute()
            .value
        return rows.map {
            VendorInventoryRow(
                inventoryId: $0.id,
                foodItemId: $0.foodItemId,
                foodName: $0.food.name,
                quantity: $0.quantity,
                lowStockThreshold: $0.lowStockThreshold,
                isAvailable: $0.food.isAvailable,
                outletId: $0.food.outletId
            )
        }
        .sorted { $0.foodName.localizedCaseInsensitiveCompare($1.foodName) == .orderedAscending }
    }

    func setStock(
        inventoryId: String,
        expectedQuantity: Int,
        newQuantity: Int,
        lowStockThreshold: Int
    ) async throws {
        guard (0...99_999).contains(newQuantity), (0...10_000).contains(lowStockThreshold) else {
            throw AppError.message("Enter valid stock values.")
        }
        let rows: [IdRow] = try await client
            .from("inventory")
            .update(StockWrite(quantity: newQuantity, lowStockThreshold: lowStockThreshold))
            .eq("id", value: inventoryId)
            .eq("quantity_available", value: expectedQuantity)
            .select("id")
            .execute()
            .value
        guard rows.count == 1 else { throw VendorCatalogError.conflict }
    }

    func setFoodAvailability(foodId: String, available: Bool) async throws {
        let ids = try await ownedOutletIds()
        let rows: [IdRow] = try await client
            .from("food_items")
            .update(["is_available": available])
            .eq("id", value: foodId)
            .in("outlet_id", values: ids)
            .select("id")
            .execute()
            .value
        guard rows.count == 1 else { throw AppError.message("Nothing was changed: the item was not found or is not yours.") }
    }

    func updateOutlet(
        outletId: String,
        isOpen: Bool,
        description: String,
        phone: String?,
        openTime: String,
        closeTime: String,
        daysOpen: [String]
    ) async throws {
        let userId = try requireUserId()
        guard try await ownedOutletIds().contains(outletId) else {
            throw AppError.message("That outlet does not belong to your account.")
        }
        guard let open = parseMinutes(openTime), let close = parseMinutes(closeTime), close > open else {
            throw AppError.message("Closing time must be after opening time.")
        }
        let payload = OutletWrite(
            isOpen: isOpen,
            description: String(description.prefix(300)),
            phone: phone?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
            operatingHours: OperatingHoursWrite(openTime: openTime, closeTime: closeTime, daysOpen: daysOpen)
        )
        let rows: [IdRow] = try await client
            .from("outlets")
            .update(payload)
            .eq("id", value: outletId)
            .eq("vendor_id", value: userId)
            .select("id")
            .execute()
            .value
        guard rows.count == 1 else { throw AppError.message("Nothing was saved: the outlet was not found or is not yours.") }
    }

    func getSlots(outletId: String, date: String) async throws -> [VendorPickupSlot] {
        guard try await ownedOutletIds().contains(outletId) else {
            throw AppError.message("That outlet does not belong to your account.")
        }
        let rows: [SlotRow] = try await client
            .from("pickup_slots")
            .select("id,outlet_id,slot_date,start_time,end_time,capacity,booked_count,status")
            .eq("outlet_id", value: outletId)
            .eq("slot_date", value: date)
            .order("start_time")
            .execute()
            .value
        return rows.map(\.domain)
    }

    func createSlot(outletId: String, date: String, startTime: String, endTime: String, capacity: Int) async throws {
        guard try await ownedOutletIds().contains(outletId) else {
            throw AppError.message("That outlet does not belong to your account.")
        }
        guard validTime(startTime), validTime(endTime), startTime < endTime else {
            throw AppError.message("Enter valid start and end times.")
        }
        guard (1...500).contains(capacity) else {
            throw AppError.message("Capacity must be between 1 and 500.")
        }
        let existing = try await getSlots(outletId: outletId, date: date)
        if existing.contains(where: { startTime < $0.endTime && endTime > $0.startTime }) {
            throw AppError.message("This slot overlaps an existing slot.")
        }
        try await client
            .from("pickup_slots")
            .insert(SlotWrite(outletId: outletId, date: date, startTime: startTime, endTime: endTime, capacity: capacity))
            .execute()
    }

    func updateSlotCapacity(_ slot: VendorPickupSlot, capacity: Int) async throws {
        guard (1...500).contains(capacity), capacity >= slot.bookedCount else {
            throw AppError.message("Capacity must be at least the number already booked.")
        }
        let rows: [IdRow] = try await client
            .from("pickup_slots")
            .update(SlotCapacityWrite(
                capacity: capacity,
                status: slotStatus(booked: slot.bookedCount, capacity: capacity)
            ))
            .eq("id", value: slot.id)
            .eq("booked_count", value: slot.bookedCount)
            .select("id")
            .execute()
            .value
        guard rows.count == 1 else { throw VendorCatalogError.conflict }
    }

    func deleteSlot(_ slot: VendorPickupSlot) async throws {
        guard slot.bookedCount == 0, !slot.isPast else {
            throw AppError.message("Only unused future slots can be removed.")
        }
        let rows: [IdRow] = try await client
            .from("pickup_slots")
            .delete()
            .eq("id", value: slot.id)
            .eq("booked_count", value: 0)
            .select("id")
            .execute()
            .value
        guard rows.count == 1 else { throw VendorCatalogError.conflict }
    }

    private func requireUserId() throws -> String {
        guard let id = auth.currentSession?.user.id.uuidString else {
            throw AppError.message("Not logged in")
        }
        return id
    }

    private func ownedOutletIds() async throws -> [String] {
        let userId = try requireUserId()
        let rows: [IdRow] = try await client
            .from("outlets")
            .select("id")
            .eq("vendor_id", value: userId)
            .execute()
            .value
        return rows.map(\.id)
    }

    private func validate(_ draft: VendorFoodDraft) throws -> Double {
        let price = Double(draft.priceText.trimmingCharacters(in: .whitespacesAndNewlines))
        guard draft.name.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 else {
            throw AppError.message("Enter a name with at least 2 characters.")
        }
        guard let price, price > 0, price <= 10_000 else { throw AppError.message("Enter a price between ₹0 and ₹10,000.") }
        guard draft.description.count <= 500 else { throw AppError.message("Keep the description under 500 characters.") }
        guard !draft.categoryId.isEmpty else { throw AppError.message("Choose a category.") }
        guard let prep = Int(draft.prepTimeText), (0...180).contains(prep) else {
            throw AppError.message("Preparation time must be between 0 and 180 minutes.")
        }
        if !draft.imageUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           !(draft.imageUrl.hasPrefix("https://") && !draft.imageUrl.contains(" ") && draft.imageUrl.count <= 500) {
            throw AppError.message("Use a full https:// image link or leave it empty.")
        }
        return price
    }

    private func parseMinutes(_ value: String) -> Int? {
        let parts = value.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]), (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        return hour * 60 + minute
    }

    private func validTime(_ value: String) -> Bool {
        let parts = value.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else { return false }
        return (0...23).contains(hour) && (0...59).contains(minute)
    }

    private func slotStatus(booked: Int, capacity: Int) -> String {
        if booked >= capacity { return "FULL" }
        if Double(booked) >= Double(capacity) * 0.8 { return "LIMITED" }
        return "AVAILABLE"
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

private struct IdRow: Decodable, Sendable {
    let id: String
}

private struct VendorOutletRow: Decodable, Sendable {
    let id: String
    let name: String
    let isOpen: Bool
    let isActive: Bool

    enum CodingKeys: String, CodingKey {
        case id, name
        case isOpen = "is_open"
        case isActive = "is_active"
    }
}

private struct CategoryRow: Decodable, Sendable {
    let id: String
    let name: String
    let emoji: String
    let imageUrl: String?

    enum CodingKeys: String, CodingKey {
        case id, name, emoji
        case imageUrl = "image_url"
    }
}

private struct VendorFoodRow: Decodable, Sendable {
    let id: String
    let outletId: String
    let categoryId: String
    let name: String
    let description: String
    let imageUrl: String?
    let price: Double
    let isVeg: Bool?
    let isAvailable: Bool
    let prepTimeMinutes: Int?

    enum CodingKeys: String, CodingKey {
        case id, name, description, price
        case outletId = "outlet_id"
        case categoryId = "category_id"
        case imageUrl = "image_url"
        case isVeg = "is_veg"
        case isAvailable = "is_available"
        case prepTimeMinutes = "prep_time_minutes"
    }

    var draft: VendorFoodDraft {
        VendorFoodDraft(
            id: id,
            outletId: outletId,
            categoryId: categoryId,
            name: name,
            description: description,
            priceText: String(format: "%.2f", price),
            prepTimeText: String(prepTimeMinutes ?? 5),
            imageUrl: imageUrl ?? "",
            isVeg: isVeg ?? true,
            isAvailable: isAvailable
        )
    }
}

private struct FoodWrite: Encodable, Sendable {
    let outletId: String
    let categoryId: String
    let name: String
    let description: String
    let imageUrl: String?
    let price: Double
    let isVeg: Bool
    let isAvailable: Bool
    let prepTimeMinutes: Int

    enum CodingKeys: String, CodingKey {
        case name, description, imageUrl = "image_url", price
        case outletId = "outlet_id", categoryId = "category_id"
        case isVeg = "is_veg", isAvailable = "is_available"
        case prepTimeMinutes = "prep_time_minutes"
    }
}

private struct InventoryRow: Decodable, Sendable {
    let id: String
    let foodItemId: String
    let quantity: Int
    let lowStockThreshold: Int
    let food: FoodRef

    enum CodingKeys: String, CodingKey {
        case id, food
        case foodItemId = "food_item_id"
        case quantity = "quantity_available"
        case lowStockThreshold = "low_stock_threshold"
        case rawFood = "food_items"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        foodItemId = try container.decode(String.self, forKey: .foodItemId)
        quantity = (try? container.decode(Int.self, forKey: .quantity)) ?? 1_000_000
        lowStockThreshold = (try? container.decode(Int.self, forKey: .lowStockThreshold)) ?? 5
        if let embedded = try? container.decode(FoodRef.self, forKey: .food) {
            food = embedded
        } else {
            food = try container.decode(FoodRef.self, forKey: .rawFood)
        }
    }
}

private struct FoodRef: Decodable, Sendable {
    let name: String
    let isAvailable: Bool
    let outletId: String

    enum CodingKeys: String, CodingKey {
        case name
        case isAvailable = "is_available"
        case outletId = "outlet_id"
    }
}

private struct StockWrite: Encodable, Sendable {
    let quantity: Int
    let lowStockThreshold: Int

    enum CodingKeys: String, CodingKey {
        case quantity = "quantity_available"
        case lowStockThreshold = "low_stock_threshold"
    }
}

private struct OperatingHoursWrite: Encodable, Sendable {
    let openTime: String
    let closeTime: String
    let daysOpen: [String]

    enum CodingKeys: String, CodingKey {
        case openTime, closeTime, daysOpen
    }
}

private struct OutletWrite: Encodable, Sendable {
    let isOpen: Bool
    let description: String
    let phone: String?
    let operatingHours: OperatingHoursWrite

    enum CodingKeys: String, CodingKey {
        case isOpen = "is_open"
        case description, phone
        case operatingHours = "operating_hours"
    }


}

// MARK: - Pickup slot payloads

private struct SlotRow: Decodable, Sendable {
    let id: String
    let outletId: String
    let date: String
    let startTime: String
    let endTime: String
    let capacity: Int
    let bookedCount: Int
    let status: String

    enum CodingKeys: String, CodingKey {
        case id, capacity, status
        case outletId = "outlet_id"
        case date = "slot_date"
        case startTime = "start_time"
        case endTime = "end_time"
        case bookedCount = "booked_count"
    }

    var domain: VendorPickupSlot {
        VendorPickupSlot(
            id: id,
            outletId: outletId,
            date: date,
            startTime: String(startTime.prefix(5)),
            endTime: String(endTime.prefix(5)),
            capacity: capacity,
            bookedCount: bookedCount,
            status: SlotStatus(fromString: status)
        )
    }
}

private struct SlotWrite: Encodable, Sendable {
    let outletId: String
    let date: String
    let startTime: String
    let endTime: String
    let capacity: Int

    enum CodingKeys: String, CodingKey {
        case outletId = "outlet_id"
        case date = "slot_date"
        case startTime = "start_time"
        case endTime = "end_time"
        case capacity
    }
}

private struct SlotCapacityWrite: Encodable, Sendable {
    let capacity: Int
    let status: String
}
