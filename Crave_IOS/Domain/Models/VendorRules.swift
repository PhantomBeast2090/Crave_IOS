import Foundation

/// Pure vendor-side business rules, ported from Android's `VendorRules`
/// (`domain/model/vendor/VendorModels.kt`). The database remains authoritative;
/// these rules only keep obviously-invalid input from reaching it and mirror
/// the copy Android shows.
nonisolated enum VendorRules {
    static let ist = TimeZone(identifier: "Asia/Kolkata") ?? .current

    /// The seed trigger gives every new item 1,000,000 units; treat anything
    /// that large as "not tracked yet".
    static let untrackedThreshold = 100_000
    static let maxStock = 99_999
    static let maxSlotCapacity = 500
    static let maxPrice = 10_000.0

    // MARK: - Dates (Asia/Kolkata)

    struct FoodErrors: Equatable, Sendable {
        var name: String?
        var description: String?
        var price: String?
        var category: String?
        var prep: String?
        var image: String?
        var outlet: String?

        var any: Bool {
            [name, description, price, category, prep, image, outlet].contains { $0 != nil }
        }

        /// First error in field order, for screens that show a single message.
        var first: String? {
            name ?? description ?? price ?? category ?? prep ?? image ?? outlet
        }
    }

    static func todayIst(now: Date = Date()) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: now)
        return String(
            format: "%04d-%02d-%02d",
            components.year ?? 1970,
            components.month ?? 1,
            components.day ?? 1
        )
    }

    static func isPast(date: String, endTime: String, now: Date = Date()) -> Bool {
        guard let end = dateTime(date: date, time: endTime) else { return false }
        return end <= now
    }

    /// `"yyyy-MM-dd"` + `"HH:mm"` interpreted in IST.
    static func dateTime(date: String, time: String) -> Date? {
        let dateParts = date.split(separator: "-").compactMap { Int($0) }
        let timeParts = time.split(separator: ":").compactMap { Int($0) }
        guard dateParts.count == 3, timeParts.count >= 2,
              (0...23).contains(timeParts[0]), (0...59).contains(timeParts[1]) else {
            return nil
        }
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = ist
        components.year = dateParts[0]
        components.month = dateParts[1]
        components.day = dateParts[2]
        components.hour = timeParts[0]
        components.minute = timeParts[1]
        return calendar.date(from: components)
    }

    // MARK: - Food

    static func parsePrice(_ text: String) -> Double? {
        guard let value = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)),
              value.isFinite else { return nil }
        return value
    }

    static func validateFood(_ draft: VendorFoodDraft) -> FoodErrors {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let price = parsePrice(draft.priceText)
        let prep = Int(draft.prepTimeText.trimmingCharacters(in: .whitespacesAndNewlines))
        let image = draft.imageUrl.trimmingCharacters(in: .whitespacesAndNewlines)

        return FoodErrors(
            name: name.count < 2
                ? "Enter a name (at least 2 characters)"
                : (name.count > 80 ? "Keep the name under 80 characters" : nil),
            description: draft.description.trimmingCharacters(in: .whitespacesAndNewlines).count > 500
                ? "Keep the description under 500 characters"
                : nil,
            price: priceError(draft.priceText, price: price),
            category: draft.categoryId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Choose a category"
                : nil,
            prep: prep == nil
                ? "Enter minutes"
                : ((0...180).contains(prep!) ? nil : "Between 0 and 180 minutes"),
            image: image.isEmpty
                || (image.hasPrefix("https://") && image.count <= 500 && !image.contains(" "))
                ? nil
                : "Use a full https:// link (or leave empty)",
            outlet: draft.outletId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "No outlet available for this account"
                : nil
        )
    }

    private static func priceError(_ raw: String, price: Double?) -> String? {
        guard let price else { return "Enter a price" }
        if price <= 0 { return "Price must be greater than 0" }
        if price > maxPrice { return "Price looks too high (max ₹\(Int(maxPrice)))" }
        if decimalPlaces(in: raw) > 2 { return "Use at most 2 decimal places" }
        return nil
    }

    /// Counts significant fractional digits, so `"1.230"` is two places.
    private static func decimalPlaces(in raw: String) -> Int {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let dot = trimmed.firstIndex(of: ".") else { return 0 }
        let fraction = trimmed[trimmed.index(after: dot)...]
        guard fraction.allSatisfy(\.isNumber) else { return 0 }
        return fraction.reversed().drop { $0 == "0" }.count
    }

    // MARK: - Inventory

    static func stockStatus(quantity: Int, lowThreshold: Int) -> StockStatus {
        if quantity >= untrackedThreshold { return .notTracked }
        if quantity <= 0 { return .outOfStock }
        if quantity <= lowThreshold { return .low }
        return .ok
    }

    static func validateStock(_ text: String) -> String? {
        guard let quantity = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return "Enter a whole number"
        }
        return (0...maxStock).contains(quantity) ? nil : "Between 0 and \(maxStock)"
    }

    static func validateLowThreshold(_ text: String) -> String? {
        guard let value = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return "Enter a whole number"
        }
        return (0...10_000).contains(value) ? nil : "Between 0 and 10000"
    }

    // MARK: - Pickup slots

    /// Same thresholds as `place_order`: FULL at capacity, LIMITED from 80%.
    static func slotStatus(booked: Int, capacity: Int) -> SlotStatus {
        if booked >= capacity { return .full }
        if Double(booked) >= Double(capacity) * 0.8 { return .limited }
        return .available
    }

    static func canEditSlot(_ slot: VendorPickupSlot, now: Date = Date()) -> Bool {
        !isPast(date: slot.date, endTime: slot.endTime, now: now)
    }

    static func validateNewSlot(
        date: String,
        startTime: String,
        endTime: String,
        capacity: Int,
        existing: [VendorPickupSlot],
        now: Date = Date()
    ) -> String? {
        guard let start = minutes(startTime), let end = minutes(endTime) else {
            return "Times must look like 12:30"
        }
        if end <= start { return "End time must be after start time" }
        if isPast(date: date, endTime: endTime, now: now) {
            return "That time has already passed (IST)"
        }
        let today = todayIst(now: now)
        if date == today, let nowMinutes = minutes(timeStringIst(now)), start <= nowMinutes {
            return "Start time has already passed (IST)"
        }
        guard (1...maxSlotCapacity).contains(capacity) else {
            return "Capacity must be between 1 and \(maxSlotCapacity)"
        }
        if existing.contains(where: { $0.date == date && minutes($0.startTime) == start }) {
            return "A slot starting at that time already exists"
        }
        if existing.contains(where: { slot in
            guard slot.date == date, let existingStart = minutes(slot.startTime),
                  let existingEnd = minutes(slot.endTime) else { return false }
            return start < existingEnd && end > existingStart
        }) {
            return "Overlaps an existing slot"
        }
        return nil
    }

    static func validateCapacityChange(
        _ slot: VendorPickupSlot,
        newCapacity: Int,
        now: Date = Date()
    ) -> String? {
        if !canEditSlot(slot, now: now) { return "Past slots can't be changed" }
        guard (1...maxSlotCapacity).contains(newCapacity) else {
            return "Capacity must be between 1 and \(maxSlotCapacity)"
        }
        if newCapacity < slot.bookedCount {
            return "\(slot.bookedCount) orders are already booked in this slot"
        }
        return nil
    }

    static func canDeleteSlot(_ slot: VendorPickupSlot, now: Date = Date()) -> String? {
        if slot.bookedCount > 0 { return "Slots with bookings can't be deleted" }
        if !canEditSlot(slot, now: now) { return "Past slots can't be changed" }
        return nil
    }

    // MARK: - Outlet

    static func validateHours(open: String, close: String) -> String? {
        guard let openMinutes = minutes(open) else {
            return "Opening time must look like 08:00"
        }
        guard let closeMinutes = minutes(close) else {
            return "Closing time must look like 22:00"
        }
        return closeMinutes > openMinutes ? nil : "Closing time must be after opening time"
    }

    static func validatePhone(_ phone: String) -> String? {
        let trimmed = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        return trimmed.range(of: #"^[+0-9][0-9 ()-]{6,17}$"#, options: .regularExpression) != nil
            ? nil
            : "Enter a valid phone number or leave empty"
    }

    // MARK: - Helpers

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = ist
        return calendar
    }

    private static func minutes(_ value: String) -> Int? {
        let parts = value.split(separator: ":")
        guard parts.count >= 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        return hour * 60 + minute
    }

    private static func timeStringIst(_ now: Date) -> String {
        let components = calendar.dateComponents([.hour, .minute], from: now)
        return String(format: "%02d:%02d", components.hour ?? 0, components.minute ?? 0)
    }
}
