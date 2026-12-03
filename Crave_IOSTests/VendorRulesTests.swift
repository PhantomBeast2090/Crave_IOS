import XCTest
@testable import Crave_IOS

// MARK: - Fake vendor catalog

/// In-memory `VendorCatalogRepository` for the vendor management view models.
/// Records writes so tests can prove what would reach the backend.
final class FakeVendorCatalog: VendorCatalogRepository, @unchecked Sendable {
    struct OutletUpdate: Equatable {
        let outletId: String
        let isOpen: Bool
        let description: String
        let phone: String?
        let openTime: String
        let closeTime: String
        let daysOpen: [String]
    }

    struct SlotCreate: Equatable {
        let outletId: String
        let date: String
        let startTime: String
        let endTime: String
        let capacity: Int
    }

    struct StockWrite: Equatable {
        let inventoryId: String
        let expectedQuantity: Int
        let newQuantity: Int
        let lowStockThreshold: Int
    }

    var outlets: [VendorOutlet] = []
    var categories: [FoodCategory] = []
    var foodDraft: VendorFoodDraft?
    var inventory: [VendorInventoryRow] = []
    var slots: [VendorPickupSlot] = []

    var updateError: Error?
    var saveFoodError: Error?
    var stockError: Error?

    private(set) var outletUpdates: [OutletUpdate] = []
    private(set) var savedFoods: [VendorFoodDraft] = []
    private(set) var stockWrites: [StockWrite] = []
    private(set) var createdSlots: [SlotCreate] = []
    private(set) var capacityUpdates: [(slotId: String, capacity: Int)] = []
    private(set) var deletedSlotIds: [String] = []

    func getMyOutlets() async throws -> [VendorOutlet] { outlets }

    func getCategories() async throws -> [FoodCategory] { categories }

    func getFood(_ foodId: String) async throws -> VendorFoodDraft {
        foodDraft ?? VendorFoodDraft(id: foodId)
    }

    func saveFood(_ draft: VendorFoodDraft) async throws -> String {
        if let saveFoodError { throw saveFoodError }
        savedFoods.append(draft)
        return draft.id ?? "food-new"
    }

    func getInventory() async throws -> [VendorInventoryRow] { inventory }

    func setStock(inventoryId: String, expectedQuantity: Int, newQuantity: Int, lowStockThreshold: Int) async throws {
        if let stockError { throw stockError }
        stockWrites.append(StockWrite(
            inventoryId: inventoryId,
            expectedQuantity: expectedQuantity,
            newQuantity: newQuantity,
            lowStockThreshold: lowStockThreshold
        ))
    }

    func setFoodAvailability(foodId: String, available: Bool) async throws {}

    func updateOutlet(
        outletId: String,
        isOpen: Bool,
        description: String,
        phone: String?,
        openTime: String,
        closeTime: String,
        daysOpen: [String]
    ) async throws {
        if let updateError { throw updateError }
        outletUpdates.append(OutletUpdate(
            outletId: outletId,
            isOpen: isOpen,
            description: description,
            phone: phone,
            openTime: openTime,
            closeTime: closeTime,
            daysOpen: daysOpen
        ))
    }

    func getSlots(outletId: String, date: String) async throws -> [VendorPickupSlot] {
        slots.filter { $0.date == date }
    }

    func createSlot(outletId: String, date: String, startTime: String, endTime: String, capacity: Int) async throws {
        createdSlots.append(SlotCreate(
            outletId: outletId, date: date, startTime: startTime,
            endTime: endTime, capacity: capacity
        ))
    }

    func updateSlotCapacity(_ slot: VendorPickupSlot, capacity: Int) async throws {
        capacityUpdates.append((slot.id, capacity))
    }

    func deleteSlot(_ slot: VendorPickupSlot) async throws {
        deletedSlotIds.append(slot.id)
    }
}

// MARK: - Fixtures

private enum VendorFixtures {
    static let ist = TimeZone(identifier: "Asia/Kolkata")!

    /// A fixed instant expressed in IST: 2026-11-13 10:00.
    static func date(
        _ year: Int = 2026, _ month: Int = 11, _ day: Int = 13,
        _ hour: Int = 10, _ minute: Int = 0
    ) -> Date {
        var components = DateComponents()
        components.calendar = Calendar(identifier: .gregorian)
        components.timeZone = ist
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        return components.date!
    }

    static func outlet(
        id: String = "outlet-1",
        name: String = "Java Green",
        isOpen: Bool = true,
        isActive: Bool = true
    ) -> VendorOutlet {
        VendorOutlet(
            id: id,
            name: name,
            description: "Campus favourite since 2019",
            phone: "+91 98765 43210",
            isOpen: isOpen,
            isActive: isActive,
            openTime: "09:30",
            closeTime: "21:45",
            daysOpen: ["Mon", "Wed", "Fri"],
            building: "Tech Park",
            floor: "Ground",
            locationDescription: "Near the main gate"
        )
    }

    static func slot(
        id: String = "slot-1",
        date: String = "2030-01-15",
        startTime: String = "12:00",
        endTime: String = "12:30",
        capacity: Int = 20,
        bookedCount: Int = 0
    ) -> VendorPickupSlot {
        VendorPickupSlot(
            id: id, outletId: "outlet-1", date: date,
            startTime: startTime, endTime: endTime,
            capacity: capacity, bookedCount: bookedCount,
            status: VendorRules.slotStatus(booked: bookedCount, capacity: capacity)
        )
    }

    static func inventoryRow(
        id: String = "inv-1",
        quantity: Int = 12,
        lowThreshold: Int = 5,
        isAvailable: Bool = true
    ) -> VendorInventoryRow {
        VendorInventoryRow(
            inventoryId: id, foodItemId: "food-1", foodName: "Masala Dosa",
            quantity: quantity, lowStockThreshold: lowThreshold,
            isAvailable: isAvailable, outletId: "outlet-1"
        )
    }

    static func validFoodDraft() -> VendorFoodDraft {
        VendorFoodDraft(
            outletId: "outlet-1",
            categoryId: "cat-1",
            name: "Masala Dosa",
            description: "Crisp dosa with potato masala",
            priceText: "120",
            prepTimeText: "10",
            imageUrl: "https://example.com/dosa.jpg"
        )
    }
}

// MARK: - Food rules

final class VendorFoodRulesTests: XCTestCase {
    func testValidDraftHasNoErrors() {
        XCTAssertFalse(VendorRules.validateFood(VendorFixtures.validFoodDraft()).any)
    }

    func testEmptyDraftReportsEveryRequiredField() {
        let errors = VendorRules.validateFood(VendorFoodDraft(prepTimeText: ""))
        XCTAssertNotNil(errors.name)
        XCTAssertNotNil(errors.price)
        XCTAssertNotNil(errors.category)
        XCTAssertNotNil(errors.prep)
        XCTAssertNotNil(errors.outlet)
        XCTAssertEqual(errors.first, errors.name)
    }

    func testNameIsTrimmedAndLengthBounded() {
        var draft = VendorFixtures.validFoodDraft()
        draft.name = "  A  "
        XCTAssertNotNil(VendorRules.validateFood(draft).name)

        draft.name = String(repeating: "a", count: 81)
        XCTAssertNotNil(VendorRules.validateFood(draft).name)

        draft.name = "  Dosa  "
        XCTAssertNil(VendorRules.validateFood(draft).name)
    }

    func testPriceBoundsAndDecimalPlaces() {
        var draft = VendorFixtures.validFoodDraft()
        for value in ["0", "-1", "10001", "abc", ""] {
            draft.priceText = value
            XCTAssertNotNil(VendorRules.validateFood(draft).price, value)
        }

        draft.priceText = "1.239"
        XCTAssertNotNil(VendorRules.validateFood(draft).price)

        // Trailing zeros are not significant.
        for value in ["1.2", "1.20", "1.200", "10000"] {
            draft.priceText = value
            XCTAssertNil(VendorRules.validateFood(draft).price, value)
        }
    }

    func testDescriptionAndImageLinkRules() {
        var draft = VendorFixtures.validFoodDraft()
        draft.description = String(repeating: "x", count: 501)
        XCTAssertNotNil(VendorRules.validateFood(draft).description)

        draft.description = "Fine"
        for image in ["http://example.com/a.jpg", "https://example.com/a b.jpg", "not a link"] {
            draft.imageUrl = image
            XCTAssertNotNil(VendorRules.validateFood(draft).image, image)
        }

        draft.imageUrl = "https://example.com/a.jpg"
        XCTAssertNil(VendorRules.validateFood(draft).image)

        draft.imageUrl = "   "
        XCTAssertNil(VendorRules.validateFood(draft).image, "Image is optional")
    }

    func testPreparationMinutes() {
        var draft = VendorFixtures.validFoodDraft()
        for value in ["", "abc", "-1", "181"] {
            draft.prepTimeText = value
            XCTAssertNotNil(VendorRules.validateFood(draft).prep, value)
        }
        for value in ["0", "180"] {
            draft.prepTimeText = value
            XCTAssertNil(VendorRules.validateFood(draft).prep, value)
        }
    }
}

// MARK: - Stock rules

final class VendorStockRulesTests: XCTestCase {
    func testStockStatusThresholds() {
        XCTAssertEqual(VendorRules.stockStatus(quantity: 0, lowThreshold: 5), .outOfStock)
        XCTAssertEqual(VendorRules.stockStatus(quantity: 5, lowThreshold: 5), .low)
        XCTAssertEqual(VendorRules.stockStatus(quantity: 6, lowThreshold: 5), .ok)
        XCTAssertEqual(VendorRules.stockStatus(quantity: 1_000_000, lowThreshold: 5), .notTracked)
    }

    func testStockValidation() {
        XCTAssertNil(VendorRules.validateStock("0"))
        XCTAssertNil(VendorRules.validateStock("99999"))
        XCTAssertNotNil(VendorRules.validateStock("100000"))
        XCTAssertNotNil(VendorRules.validateStock("-1"))
        XCTAssertNotNil(VendorRules.validateStock("1.5"))
        XCTAssertNotNil(VendorRules.validateStock(""))
    }

    func testLowThresholdValidation() {
        XCTAssertNil(VendorRules.validateLowThreshold("0"))
        XCTAssertNil(VendorRules.validateLowThreshold("10000"))
        XCTAssertNotNil(VendorRules.validateLowThreshold("10001"))
        XCTAssertNotNil(VendorRules.validateLowThreshold("many"))
    }
}

// MARK: - Pickup slot rules

final class VendorSlotRulesTests: XCTestCase {
    func testSlotStatusMatchesPlaceOrderThresholds() {
        XCTAssertEqual(VendorRules.slotStatus(booked: 0, capacity: 10), .available)
        XCTAssertEqual(VendorRules.slotStatus(booked: 7, capacity: 10), .available)
        XCTAssertEqual(VendorRules.slotStatus(booked: 8, capacity: 10), .limited)
        XCTAssertEqual(VendorRules.slotStatus(booked: 10, capacity: 10), .full)
    }

    func testPastUsesAsiaKolkataTime() {
        let now = VendorFixtures.date(2026, 11, 13, 10, 0)
        XCTAssertTrue(VendorRules.isPast(date: "2026-11-13", endTime: "09:30", now: now))
        XCTAssertTrue(VendorRules.isPast(date: "2026-11-12", endTime: "23:59", now: now))
        XCTAssertFalse(VendorRules.isPast(date: "2026-11-13", endTime: "10:01", now: now))
        XCTAssertFalse(VendorRules.isPast(date: "2026-11-14", endTime: "00:01", now: now))
    }

    func testTodayIsComputedInIst() {
        // 2026-11-13 19:00 UTC is already 2026-11-14 00:30 in IST.
        let now = VendorFixtures.date(2026, 11, 13, 0, 30) // built as IST
        XCTAssertEqual(VendorRules.todayIst(now: now), "2026-11-13")

        let utcEvening = ISO8601DateFormatter().date(from: "2026-11-13T19:00:00Z")!
        XCTAssertEqual(VendorRules.todayIst(now: utcEvening), "2026-11-14")
    }

    func testNewSlotRejectsInvalidTimesAndCapacity() {
        let now = VendorFixtures.date()
        XCTAssertEqual(
            VendorRules.validateNewSlot(date: "2026-11-13", startTime: "12:30", endTime: "12:00", capacity: 10, existing: [], now: now),
            "End time must be after start time"
        )
        XCTAssertEqual(
            VendorRules.validateNewSlot(date: "2026-11-13", startTime: "9am", endTime: "10:00", capacity: 10, existing: [], now: now),
            "Times must look like 12:30"
        )
        XCTAssertEqual(
            VendorRules.validateNewSlot(date: "2026-11-13", startTime: "09:30", endTime: "10:30", capacity: 10, existing: [], now: now),
            "Start time has already passed (IST)"
        )
        XCTAssertEqual(
            VendorRules.validateNewSlot(date: "2026-11-14", startTime: "10:00", endTime: "11:00", capacity: 0, existing: [], now: now),
            "Capacity must be between 1 and 500"
        )
        XCTAssertEqual(
            VendorRules.validateNewSlot(date: "2026-11-14", startTime: "10:00", endTime: "11:00", capacity: 501, existing: [], now: now),
            "Capacity must be between 1 and 500"
        )
    }

    func testNewSlotRejectsDuplicateAndOverlap() {
        let now = VendorFixtures.date()
        let existing = [
            VendorFixtures.slot(id: "a", date: "2030-01-15", startTime: "12:00", endTime: "12:30"),
            VendorFixtures.slot(id: "b", date: "2030-01-15", startTime: "13:00", endTime: "13:30")
        ]

        XCTAssertEqual(
            VendorRules.validateNewSlot(date: "2030-01-15", startTime: "12:00", endTime: "12:15", capacity: 5, existing: existing, now: now),
            "A slot starting at that time already exists"
        )
        XCTAssertEqual(
            VendorRules.validateNewSlot(date: "2030-01-15", startTime: "12:15", endTime: "13:15", capacity: 5, existing: existing, now: now),
            "Overlaps an existing slot"
        )
        XCTAssertNil(
            VendorRules.validateNewSlot(date: "2030-01-15", startTime: "12:30", endTime: "13:00", capacity: 5, existing: existing, now: now),
            "Adjacent slots do not overlap"
        )
    }

    func testCapacityChangeRespectsBookingsAndPastSlots() {
        let future = VendorFixtures.slot(capacity: 20, bookedCount: 8)
        XCTAssertNil(VendorRules.validateCapacityChange(future, newCapacity: 8, now: VendorFixtures.date()))
        XCTAssertEqual(
            VendorRules.validateCapacityChange(future, newCapacity: 7, now: VendorFixtures.date()),
            "8 orders are already booked in this slot"
        )

        let past = VendorFixtures.slot(date: "2026-11-12")
        XCTAssertEqual(
            VendorRules.validateCapacityChange(past, newCapacity: 10, now: VendorFixtures.date()),
            "Past slots can't be changed"
        )
    }

    func testDeleteRules() {
        let now = VendorFixtures.date()
        XCTAssertNil(VendorRules.canDeleteSlot(VendorFixtures.slot(), now: now))
        XCTAssertEqual(
            VendorRules.canDeleteSlot(VendorFixtures.slot(bookedCount: 1), now: now),
            "Slots with bookings can't be deleted"
        )
        XCTAssertEqual(
            VendorRules.canDeleteSlot(VendorFixtures.slot(date: "2026-11-12"), now: now),
            "Past slots can't be changed"
        )
    }
}

// MARK: - Outlet rules

final class VendorOutletRulesTests: XCTestCase {
    func testHoursValidation() {
        XCTAssertNil(VendorRules.validateHours(open: "08:00", close: "22:00"))
        XCTAssertEqual(
            VendorRules.validateHours(open: "22:00", close: "08:00"),
            "Closing time must be after opening time"
        )
        XCTAssertEqual(
            VendorRules.validateHours(open: "08:00", close: "08:00"),
            "Closing time must be after opening time"
        )
        XCTAssertEqual(
            VendorRules.validateHours(open: "8am", close: "22:00"),
            "Opening time must look like 08:00"
        )
        XCTAssertEqual(
            VendorRules.validateHours(open: "08:00", close: "24:00"),
            "Closing time must look like 22:00"
        )
    }

    func testPhoneValidation() {
        XCTAssertNil(VendorRules.validatePhone(""))
        XCTAssertNil(VendorRules.validatePhone("   "))
        XCTAssertNil(VendorRules.validatePhone("9876543210"))
        XCTAssertNil(VendorRules.validatePhone("+91 98765 43210"))
        XCTAssertNotNil(VendorRules.validatePhone("call me"))
        XCTAssertNotNil(VendorRules.validatePhone("123"))
    }
}

// MARK: - Outlet settings view model

@MainActor
final class VendorOutletSettingsViewModelTests: XCTestCase {
    func testLoadPrefillsEveryServerField() async {
        let repository = FakeVendorCatalog()
        repository.outlets = [VendorFixtures.outlet(isOpen: false, isActive: false)]
        let viewModel = VendorOutletSettingsViewModel(repository: repository)

        await viewModel.load()

        XCTAssertEqual(viewModel.selectedOutletId, "outlet-1")
        XCTAssertFalse(viewModel.isOpen)
        XCTAssertEqual(viewModel.description, "Campus favourite since 2019")
        XCTAssertEqual(viewModel.phone, "+91 98765 43210")
        XCTAssertEqual(viewModel.openTime, "09:30")
        XCTAssertEqual(viewModel.closeTime, "21:45")
        XCTAssertEqual(viewModel.daysOpen, ["Mon", "Wed", "Fri"])
        XCTAssertEqual(viewModel.selectedOutlet?.isActive, false)
    }

    func testSaveSendsThePrefilledValuesInsteadOfBlankStrings() async {
        let repository = FakeVendorCatalog()
        repository.outlets = [VendorFixtures.outlet()]
        let viewModel = VendorOutletSettingsViewModel(repository: repository)
        await viewModel.load()

        viewModel.isOpen = false
        await viewModel.save()

        XCTAssertEqual(repository.outletUpdates, [
            FakeVendorCatalog.OutletUpdate(
                outletId: "outlet-1",
                isOpen: false,
                description: "Campus favourite since 2019",
                phone: "+91 98765 43210",
                openTime: "09:30",
                closeTime: "21:45",
                daysOpen: ["Mon", "Wed", "Fri"]
            )
        ])
        XCTAssertEqual(viewModel.message, "Outlet saved.")
    }

    func testSaveNormalisesDayOrderAndKeepsEditedFields() async {
        let repository = FakeVendorCatalog()
        repository.outlets = [VendorFixtures.outlet()]
        let viewModel = VendorOutletSettingsViewModel(repository: repository)
        await viewModel.load()

        viewModel.description = "New description"
        viewModel.phone = ""
        viewModel.openTime = "10:00"
        viewModel.closeTime = "20:00"
        viewModel.daysOpen = ["Sun", "Tue"]
        await viewModel.save()

        let update = repository.outletUpdates.first
        XCTAssertEqual(update?.description, "New description")
        XCTAssertEqual(update?.phone, "")
        XCTAssertEqual(update?.openTime, "10:00")
        XCTAssertEqual(update?.closeTime, "20:00")
        XCTAssertEqual(update?.daysOpen, ["Tue", "Sun"])
    }

    func testInvalidHoursAndPhoneNeverReachTheBackend() async {
        let repository = FakeVendorCatalog()
        repository.outlets = [VendorFixtures.outlet()]
        let viewModel = VendorOutletSettingsViewModel(repository: repository)
        await viewModel.load()

        viewModel.openTime = "22:00"
        viewModel.closeTime = "08:00"
        await viewModel.save()
        XCTAssertEqual(viewModel.message, "Closing time must be after opening time")

        viewModel.openTime = "08:00"
        viewModel.closeTime = "22:00"
        viewModel.phone = "not a phone"
        await viewModel.save()
        XCTAssertEqual(viewModel.message, "Enter a valid phone number or leave empty")

        XCTAssertTrue(repository.outletUpdates.isEmpty)
    }

    func testSwitchingOutletsRefillsTheForm() async {
        let repository = FakeVendorCatalog()
        repository.outlets = [
            VendorFixtures.outlet(id: "outlet-1", name: "Java Green"),
            VendorOutlet(
                id: "outlet-2", name: "Biryani House",
                description: "Second outlet", phone: "",
                isOpen: false, isActive: true,
                openTime: "11:00", closeTime: "23:00",
                daysOpen: ["Sat", "Sun"],
                building: "", floor: "", locationDescription: ""
            )
        ]
        let viewModel = VendorOutletSettingsViewModel(repository: repository)
        await viewModel.load()

        viewModel.select("outlet-2")

        XCTAssertEqual(viewModel.description, "Second outlet")
        XCTAssertEqual(viewModel.phone, "")
        XCTAssertEqual(viewModel.openTime, "11:00")
        XCTAssertEqual(viewModel.closeTime, "23:00")
        XCTAssertEqual(viewModel.daysOpen, ["Sat", "Sun"])
        XCTAssertFalse(viewModel.isOpen)
    }

    func testSaveErrorIsSurfacedAndFormIsKept() async {
        let repository = FakeVendorCatalog()
        repository.outlets = [VendorFixtures.outlet()]
        repository.updateError = AppError.message("network down")
        let viewModel = VendorOutletSettingsViewModel(repository: repository)
        await viewModel.load()

        await viewModel.save()

        XCTAssertEqual(viewModel.message, "network down")
        XCTAssertEqual(viewModel.description, "Campus favourite since 2019")
    }
}

// MARK: - Food editor view model

@MainActor
final class VendorFoodEditorViewModelTests: XCTestCase {
    func testInvalidDraftShowsFieldErrorsAndDoesNotSave() async {
        let repository = FakeVendorCatalog()
        let viewModel = VendorFoodEditorViewModel(repository: repository)
        viewModel.draft = VendorFoodDraft(outletId: "outlet-1", name: "A", priceText: "0", prepTimeText: "")

        await viewModel.save()

        XCTAssertTrue(viewModel.showErrors)
        XCTAssertTrue(viewModel.errors.any)
        XCTAssertFalse(viewModel.didSave)
        XCTAssertTrue(repository.savedFoods.isEmpty)
    }

    func testValidDraftSavesAndKeepsDraftValues() async {
        let repository = FakeVendorCatalog()
        let viewModel = VendorFoodEditorViewModel(repository: repository)
        viewModel.draft = VendorFixtures.validFoodDraft()

        await viewModel.save()

        XCTAssertTrue(viewModel.didSave)
        XCTAssertEqual(repository.savedFoods.count, 1)
        XCTAssertEqual(repository.savedFoods.first?.name, "Masala Dosa")
        XCTAssertEqual(repository.savedFoods.first?.priceText, "120")
    }

    func testRepositoryFailureIsShown() async {
        let repository = FakeVendorCatalog()
        repository.saveFoodError = AppError.message("network down")
        let viewModel = VendorFoodEditorViewModel(repository: repository)
        viewModel.draft = VendorFixtures.validFoodDraft()

        await viewModel.save()

        XCTAssertFalse(viewModel.didSave)
        XCTAssertEqual(viewModel.validationError, "network down")
    }
}

// MARK: - Inventory view model

@MainActor
final class VendorInventoryViewModelTests: XCTestCase {
    func testLoadAndFilters() async {
        let repository = FakeVendorCatalog()
        repository.inventory = [
            VendorFixtures.inventoryRow(id: "ok", quantity: 20, lowThreshold: 5),
            VendorFixtures.inventoryRow(id: "low", quantity: 5, lowThreshold: 5),
            VendorFixtures.inventoryRow(id: "out", quantity: 0, lowThreshold: 5),
            VendorFixtures.inventoryRow(id: "untracked", quantity: 1_000_000, lowThreshold: 5)
        ]
        let viewModel = VendorInventoryViewModel(repository: repository)
        await viewModel.load()

        XCTAssertEqual(viewModel.rows.count, 4)
        XCTAssertEqual(viewModel.visibleRows.map(\.inventoryId), ["ok", "low", "out", "untracked"])

        viewModel.filter = .attention
        XCTAssertEqual(Set(viewModel.visibleRows.map(\.inventoryId)), ["low", "out", "untracked"])

        viewModel.filter = .out
        XCTAssertEqual(viewModel.visibleRows.map(\.inventoryId), ["out"])
    }

    func testUntrackedQuantityStartsBlankInTheEditSheet() {
        let viewModel = VendorInventoryViewModel(repository: FakeVendorCatalog())
        viewModel.beginEdit(VendorFixtures.inventoryRow(quantity: 1_000_000, lowThreshold: 4))

        XCTAssertEqual(viewModel.quantityText, "")
        XCTAssertEqual(viewModel.lowThresholdText, "4")
    }

    func testInvalidStockNeverReachesTheBackend() async {
        let repository = FakeVendorCatalog()
        let row = VendorFixtures.inventoryRow(quantity: 10)
        repository.inventory = [row]
        let viewModel = VendorInventoryViewModel(repository: repository)
        await viewModel.load()
        viewModel.beginEdit(row)

        viewModel.quantityText = "abc"
        await viewModel.saveEdit()
        XCTAssertEqual(viewModel.actionError, "Enter a whole number")

        viewModel.quantityText = "10"
        viewModel.lowThresholdText = "10001"
        await viewModel.saveEdit()
        XCTAssertEqual(viewModel.actionError, "Between 0 and 10000")

        XCTAssertTrue(repository.stockWrites.isEmpty)
    }

    func testValidStockSavesWithCompareAndSetExpectedQuantity() async {
        let repository = FakeVendorCatalog()
        let row = VendorFixtures.inventoryRow(quantity: 10)
        repository.inventory = [row]
        let viewModel = VendorInventoryViewModel(repository: repository)
        await viewModel.load()
        viewModel.beginEdit(row)

        viewModel.quantityText = "7"
        viewModel.lowThresholdText = "3"
        await viewModel.saveEdit()

        XCTAssertEqual(repository.stockWrites, [
            FakeVendorCatalog.StockWrite(
                inventoryId: "inv-1", expectedQuantity: 10,
                newQuantity: 7, lowStockThreshold: 3
            )
        ])
        XCTAssertEqual(viewModel.message, "Stock updated")
        XCTAssertNil(viewModel.editing)
    }
}

// MARK: - Pickup slot view model

@MainActor
final class VendorPickupSlotsViewModelTests: XCTestCase {
    private func makeViewModel(
        repository: FakeVendorCatalog,
        date: Date? = nil
    ) async -> VendorPickupSlotsViewModel {
        let resolvedDate = date ?? VendorFixtures.date(2030, 1, 15, 9, 0)
        repository.outlets = [VendorFixtures.outlet()]
        let viewModel = VendorPickupSlotsViewModel(repository: repository)
        await viewModel.load()
        viewModel.selectedDate = resolvedDate
        return viewModel
    }

    func testLoadSelectsTheFirstOutletAndFetchesSlots() async {
        let repository = FakeVendorCatalog()
        repository.slots = [VendorFixtures.slot(date: VendorRules.todayIst())]
        let viewModel = await makeViewModel(repository: repository)

        XCTAssertEqual(viewModel.selectedOutletId, "outlet-1")
        XCTAssertEqual(viewModel.slots.count, 1)
    }

    func testNewSlotIsCreatedThroughSharedRules() async {
        let repository = FakeVendorCatalog()
        let viewModel = await makeViewModel(repository: repository)
        viewModel.newSlot()
        viewModel.startTime = "12:00"
        viewModel.endTime = "12:30"
        viewModel.capacityText = "20"

        await viewModel.save()

        XCTAssertEqual(repository.createdSlots, [
            FakeVendorCatalog.SlotCreate(
                outletId: "outlet-1", date: viewModel.dateString,
                startTime: "12:00", endTime: "12:30", capacity: 20
            )
        ])
        XCTAssertEqual(viewModel.message, "Slot added")
    }

    func testOverlappingSlotIsRejectedBeforeTheBackend() async {
        let repository = FakeVendorCatalog()
        let viewModel = await makeViewModel(repository: repository)
        repository.slots = [VendorFixtures.slot(date: viewModel.dateString, startTime: "12:00", endTime: "12:30")]
        try? await viewModel.loadSlots()
        viewModel.newSlot()
        viewModel.startTime = "12:15"
        viewModel.endTime = "12:45"

        await viewModel.save()

        XCTAssertEqual(viewModel.message, "Overlaps an existing slot")
        XCTAssertTrue(repository.createdSlots.isEmpty)
    }

    func testCapacityBelowBookingsIsRejected() async {
        let repository = FakeVendorCatalog()
        let viewModel = await makeViewModel(repository: repository)
        let booked = VendorFixtures.slot(date: viewModel.dateString, capacity: 20, bookedCount: 8)
        viewModel.edit(booked)
        viewModel.capacityText = "7"

        await viewModel.save()

        XCTAssertEqual(viewModel.message, "8 orders are already booked in this slot")
        XCTAssertTrue(repository.capacityUpdates.isEmpty)
    }

    func testBookedSlotCannotBeDeleted() async {
        let repository = FakeVendorCatalog()
        let viewModel = await makeViewModel(repository: repository)
        let booked = VendorFixtures.slot(date: viewModel.dateString, bookedCount: 1)

        await viewModel.delete(booked)

        XCTAssertEqual(viewModel.message, "Slots with bookings can't be deleted")
        XCTAssertTrue(repository.deletedSlotIds.isEmpty)
    }

    func testUnusedSlotCanBeDeleted() async {
        let repository = FakeVendorCatalog()
        let viewModel = await makeViewModel(repository: repository)
        let free = VendorFixtures.slot(date: viewModel.dateString)

        await viewModel.delete(free)

        XCTAssertEqual(repository.deletedSlotIds, ["slot-1"])
        XCTAssertEqual(viewModel.message, "Slot removed")
    }
}
