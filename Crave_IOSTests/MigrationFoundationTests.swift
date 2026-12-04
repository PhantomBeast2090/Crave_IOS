import XCTest
import UIKit
@testable import Crave_IOS

private actor StubRoleRefreshAuthService: AuthService {
    private var currentRole: UserRole

    init(initialRole: UserRole) {
        self.currentRole = initialRole
    }

    func setRole(_ role: UserRole) {
        self.currentRole = role
    }

    func restoreSession() async throws -> AuthUser? {
        AuthUser(id: "user-1", email: "vendor@srmist.edu.in", role: currentRole)
    }

    func signIn(email: String, password: String) async throws -> AuthUser {
        AuthUser(id: "user-1", email: email, role: currentRole)
    }

    func signUp(
        name: String,
        email: String,
        password: String,
        phone: String?,
        registrationNumber: String?,
        requestedRole: UserRole
    ) async throws -> AuthUser {
        AuthUser(id: "user-1", email: email, role: currentRole)
    }

    func signOut() async throws {}

    func fetchProfile() async throws -> User {
        User(
            id: "user-1",
            name: "Campus Vendor",
            email: "vendor@srmist.edu.in",
            phone: nil,
            role: currentRole,
            profileImageUrl: nil,
            registrationNumber: nil,
            isActive: true,
            createdAt: "2026-11-01T10:00:00Z"
        )
    }

    func updateProfile(name: String, phone: String?, registrationNumber: String?) async throws -> User {
        try await fetchProfile()
    }
}

private final class StubInventoryCatalog: VendorCatalogRepository, @unchecked Sendable {
    var inventory: [VendorInventoryRow] = []
    var lastWrite: (inventoryId: String, expected: Int, new: Int, low: Int)?

    func getMyOutlets() async throws -> [VendorOutlet] { [] }
    func getCategories() async throws -> [FoodCategory] { [] }
    func getFood(_ foodId: String) async throws -> VendorFoodDraft { throw VendorCatalogError.unavailable }
    func saveFood(_ draft: VendorFoodDraft) async throws -> String { "" }
    func getInventory() async throws -> [VendorInventoryRow] { inventory }
    func setStock(inventoryId: String, expectedQuantity: Int, newQuantity: Int, lowStockThreshold: Int) async throws {
        lastWrite = (inventoryId, expectedQuantity, newQuantity, lowStockThreshold)
    }
    func setFoodAvailability(foodId: String, available: Bool) async throws {}
    func updateOutlet(outletId: String, isOpen: Bool, description: String, phone: String?, openTime: String, closeTime: String, daysOpen: [String]) async throws {}
    func getSlots(outletId: String, date: String) async throws -> [VendorPickupSlot] { [] }
    func createSlot(outletId: String, date: String, startTime: String, endTime: String, capacity: Int) async throws {}
    func updateSlotCapacity(_ slot: VendorPickupSlot, capacity: Int) async throws {}
    func deleteSlot(_ slot: VendorPickupSlot) async throws {}
}

private final class StubManagementRepository: ManagementRepository, @unchecked Sendable {
    var analytics = ManagementAnalytics(
        ordersToday: 8, revenueToday: 1600, ordersThisWeek: 40, revenueThisWeek: 8000,
        ordersThisMonth: 150, revenueThisMonth: 32000, totalOrders: 500, completedOrders: 470,
        cancelledOrders: 15, rejectedOrders: 5, activeOrders: 10, paidRevenue: 120000,
        refundedAmount: 500, cashRevenue: 2000, razorpayRevenue: 118000, totalStudents: 220,
        totalVendors: 10, totalOutlets: 6, activeOutlets: 5, totalFoodItems: 140,
        availableFoodItems: 130, trendToday: [], trendWeek: [], trendMonth: []
    )
    var vendors: [ManagementUser] = []
    var toggleError: Error?
    private(set) var toggled: (id: String, isOpen: Bool)?

    func getAnalytics() async throws -> ManagementAnalytics { analytics }
    func getAllOrders(limit: Int) async throws -> [Order] { [] }
    func getInventory() async throws -> [ManagementInventoryItem] { [] }
    func getPickupSlots() async throws -> [ManagementPickupSlotItem] { [] }
    func getVendors() async throws -> [ManagementUser] { vendors }
    func getUsers() async throws -> [ManagementUser] { [] }
    func updateUserRole(userId: String, role: UserRole) async throws {}
    func setUserActive(userId: String, isActive: Bool) async throws {}
    func toggleOutletStatus(outletId: String, isOpen: Bool) async throws {
        if let toggleError { throw toggleError }
        toggled = (outletId, isOpen)
    }
    func getAllFoodItems() async throws -> [FoodItem] { [] }
    func getPayments(limit: Int) async throws -> [ManagementPayment] { [] }
    func getReviews() async throws -> [ManagementReviewItem] { [] }
    func setReviewVisibility(reviewId: String, kind: ManagementReviewItem.Kind, isVisible: Bool) async throws {}
    func getNotifications(limit: Int) async throws -> [AppNotification] { [] }
}

final class MigrationFoundationTests: XCTestCase {
    func testCraveFontsRegisterAndroidFontFaces() {
        CraveFonts.register()

        XCTAssertNotNil(UIFont(name: CraveFonts.dmMonoRegularName, size: 13))
        XCTAssertNotNil(UIFont(name: CraveFonts.dmMonoMediumName, size: 13))
        XCTAssertFalse(UIFont.fontNames(forFamilyName: CraveFonts.spaceGroteskFamily).isEmpty)
    }

    func testOrderToEntityPreservesCancellationReason() {
        let order = Order(
            id: "ord-1",
            orderNumber: "GAG-20261202-001",
            userId: "u-1",
            vendorId: "v-1",
            outletId: "o-1",
            outletName: "Java Green",
            items: [],
            subtotal: 100,
            tax: 5,
            total: 105,
            status: .cancelled,
            pickupSlot: nil,
            estimatedPrepMinutes: 10,
            actualPrepMinutes: nil,
            createdAt: "2026-12-02T10:00:00Z",
            placedAt: "2026-12-02T10:01:00Z",
            acceptedAt: nil,
            preparingAt: nil,
            readyAt: nil,
            pickedUpAt: nil,
            cancelledAt: "2026-12-02T10:05:00Z",
            cancellationReason: "Changed my mind",
            paymentStatus: .refunded,
            paymentMethod: .online,
            specialInstructions: nil,
            qrToken: nil
        )

        let (entity, _) = order.toEntity()
        XCTAssertEqual(entity.cancellationReason, "Changed my mind")
        XCTAssertNotNil(entity.cancelledAt)
    }

    func testManagementAnalyticsDtoDecodesMetricsAndTrends() throws {
        let json = """
        {
          "ordersToday": 12,
          "revenueToday": 2450.5,
          "ordersThisWeek": 80,
          "revenueThisWeek": 15200.0,
          "ordersThisMonth": 320,
          "revenueThisMonth": 64000.0,
          "totalOrders": 1200,
          "completedOrders": 1100,
          "cancelledOrders": 40,
          "rejectedOrders": 10,
          "activeOrders": 15,
          "paidRevenue": 210000.0,
          "refundedAmount": 1200.0,
          "cashRevenue": 5000.0,
          "razorpayRevenue": 205000.0,
          "totalStudents": 450,
          "totalVendors": 18,
          "totalOutlets": 14,
          "activeOutlets": 11,
          "totalFoodItems": 280,
          "availableFoodItems": 240,
          "trendToday": [{"label": "12:00", "orders": 5, "revenue": 900.0}],
          "trendWeek": [{"label": "Mon", "orders": 20, "revenue": 4100.0}],
          "trendMonth": [{"label": "01 Dec", "orders": 45, "revenue": 9500.0}]
        }
        """.data(using: .utf8)!

        let domain = try JSONDecoder().decode(ManagementAnalyticsDto.self, from: json).toDomain()
        XCTAssertEqual(domain.ordersToday, 12)
        XCTAssertEqual(domain.razorpayRevenue, 205000.0)
        XCTAssertEqual(domain.activeOutlets, 11)
        XCTAssertEqual(domain.trendToday.first?.label, "12:00")
        XCTAssertEqual(domain.trendWeek.first?.orders, 20)
        XCTAssertEqual(domain.trendMonth.first?.revenue, 9500.0)
    }

    func testSupportErrorClassifierDetectsMissingMigration023() {
        let notFound = SupportFeatureError.classify(
            NSError(domain: "Postgrest", code: 404, userInfo: [
                NSLocalizedDescriptionKey: "Could not find the table 'public.support_tickets' (PGRST205)"
            ])
        )
        XCTAssertEqual(notFound as? SupportFeatureError, .backendNotDeployed)

        let generic = SupportFeatureError.classify(AppError.message("Permission denied"))
        XCTAssertEqual((generic as? AppError)?.errorDescription, "Permission denied")
    }

    @MainActor
    func testAppStateRefreshUserRolePromotesPendingVendorToVendor() async throws {
        let stub = StubRoleRefreshAuthService(initialRole: .pendingVendor)
        let state = AppState(auth: stub)

        await state.launch()
        XCTAssertEqual(state.phase, .main(.pendingVendor))

        await stub.setRole(.vendor)
        let updated = try await state.refreshUserRole()

        XCTAssertEqual(updated, .vendor)
        XCTAssertEqual(state.phase, .main(.vendor))
        XCTAssertEqual(state.currentUser?.role, .vendor)
    }

    @MainActor
    func testCategoryResultsVisibleDishCountAndOptionLabel() async {
        XCTAssertEqual(CategoryResultsViewModel.optionCountLabel(0), "0 options")
        XCTAssertEqual(CategoryResultsViewModel.optionCountLabel(1), "1 option")
        XCTAssertEqual(CategoryResultsViewModel.optionCountLabel(2), "2 options")

        let food = StubFood()
        food.categorySections = [
            CategoryOutlet(outletId: "o1", outletName: "Java Green", dishes: [
                Fixtures.foodItem(id: "f1", name: "Veg Biryani", price: 90),
                FoodItem(
                    id: "f2", name: "Chicken Biryani", description: "", imageUrl: nil,
                    price: 150, outletId: "o1", outletName: "Java Green", category: "Biryani",
                    isVeg: false, isAvailable: true, prepTimeMinutes: 10, rating: 4.5,
                    totalReviews: 1, ingredients: [], customizations: [], tags: [],
                    calories: nil, isPopular: false, isRecommended: false
                )
            ])
        ]
        let repo = DefaultAppRepository(
            outlets: StubOutlets(), food: food, cart: FakeCart(),
            orders: FakeOrders(), notifications: StubNotifications(),
            payments: FakePayments(), admin: StubAdmin(), reviews: FakeReviews()
        )
        let vm = CategoryResultsViewModel(
            category: FoodCategory(id: "c1", name: "Biryani", emoji: "", imageUrl: nil),
            repository: repo
        )
        await vm.load()
        XCTAssertEqual(vm.dishCount, 2)
        XCTAssertEqual(vm.visibleDishCount, 2)

        vm.under100Only = true
        XCTAssertEqual(vm.visibleDishCount, 1)
    }

    @MainActor
    func testHomeViewModelLoadsPopularItemsAndActiveOrderSafely() async {
        let food = StubFood()
        food.categoriesToReturn = [FoodCategory(id: "c1", name: "Meals", emoji: "", imageUrl: nil)]
        food.popularToReturn = (1...10).map { i in
            Fixtures.foodItem(id: "pop-\(i)", name: "Dish \(i)", isAvailable: i != 10, isPopular: true)
        }
        let orders = FakeOrders()
        orders.placedOrders = [
            Fixtures.order(id: "done-1", status: .pickedUp),
            Fixtures.order(id: "active-1", status: .preparing)
        ]

        let repo = DefaultAppRepository(
            outlets: StubOutlets(), food: food, cart: FakeCart(),
            orders: orders, notifications: StubNotifications(),
            payments: FakePayments(), admin: StubAdmin(), reviews: FakeReviews()
        )
        let vm = HomeViewModel(repository: repo)
        await vm.load()

        guard case .loaded(_, let categories) = vm.state else {
            return XCTFail("Expected loaded state")
        }
        XCTAssertEqual(categories.count, 1)
        XCTAssertEqual(vm.popularItems.count, 8)
        XCTAssertFalse(vm.popularItems.contains { $0.id == "pop-10" })
        XCTAssertEqual(vm.activeOrder?.id, "active-1")
    }

    func testDeepLinkRouteParsesOrdersAndTickets() {
        XCTAssertEqual(
            DeepLinkRoute.parse(URL(string: "gag://orders/ord-123")!),
            .order("ord-123")
        )
        XCTAssertEqual(
            DeepLinkRoute.parse(URL(string: "GAG://tickets/tkt-456")!),
            .ticket("tkt-456")
        )
        XCTAssertNil(DeepLinkRoute.parse(URL(string: "https://crave.app/orders/123")!))
        XCTAssertNil(DeepLinkRoute.parse(URL(string: "gag://orders")!))
        XCTAssertNil(DeepLinkRoute.parse(URL(string: "gag://unknown/123")!))
    }

    @MainActor
    func testOrderTrackingHeroCopyReflectsDistinctOrderStates() {
        XCTAssertEqual(OrderTrackingView.heroCopy(for: .placed).title, "Order placed — waiting for outlet")
        XCTAssertEqual(OrderTrackingView.heroCopy(for: .accepted).title, "Accepted! Kitchen will start soon")
        XCTAssertEqual(OrderTrackingView.heroCopy(for: .preparing).title, "Preparing your order…")
        XCTAssertEqual(OrderTrackingView.heroCopy(for: .ready).title, "Your order is ready! 🎉")
        XCTAssertEqual(OrderTrackingView.heroCopy(for: .cancelled).title, "Order cancelled")
        XCTAssertEqual(OrderTrackingView.heroCopy(for: .pickedUp).title, "Order picked up")
    }

    @MainActor
    func testVendorInventorySaveEditTrimsWhitespaceInputs() async {
        let repository = StubInventoryCatalog()
        let row = VendorInventoryRow(
            inventoryId: "inv-1",
            foodItemId: "food-1",
            foodName: "Dosa",
            quantity: 10,
            lowStockThreshold: 2,
            isAvailable: true,
            outletId: "outlet-1"
        )
        repository.inventory = [row]
        let viewModel = VendorInventoryViewModel(repository: repository)
        await viewModel.load()
        viewModel.beginEdit(row)

        viewModel.quantityText = " 14 "
        viewModel.lowThresholdText = " 4\n"
        await viewModel.saveEdit()

        XCTAssertEqual(repository.lastWrite?.new, 14)
        XCTAssertEqual(repository.lastWrite?.low, 4)
        XCTAssertEqual(viewModel.message, "Stock updated")
    }

    @MainActor
    func testAdminDashboardViewModelUsesManagementAnalyticsAndHandlesToggleError() async {
        let management = StubManagementRepository()
        management.vendors = [
            ManagementUser(
                id: "v-1", name: "New Kitchen", email: "kitchen@srmist.edu.in",
                phone: nil, registrationNumber: nil, role: .pendingVendor,
                isActive: true, createdAt: "", outlets: []
            )
        ]
        let repo = DefaultAppRepository(
            outlets: StubOutlets(), food: StubFood(), cart: FakeCart(),
            orders: FakeOrders(), notifications: StubNotifications(),
            payments: FakePayments(), admin: StubAdmin(), reviews: FakeReviews(),
            management: management
        )
        let vm = AdminDashboardViewModel(repository: repo)
        await vm.load()

        XCTAssertEqual(vm.analytics?.ordersToday, 8)
        XCTAssertEqual(vm.pendingVendorCount, 1)

        let outlet = Fixtures.outlet(id: "outlet-1")
        await vm.toggleOutlet(outlet, isOpen: false)
        XCTAssertEqual(management.toggled?.id, "outlet-1")
        XCTAssertEqual(management.toggled?.isOpen, false)
        XCTAssertNil(vm.actionError)

        management.toggleError = AppError.message("Unauthorized")
        await vm.toggleOutlet(outlet, isOpen: true)
        XCTAssertEqual(vm.actionError, "Unauthorized")
    }
}

// MARK: - Campus Street Market Design-to-Backend Integration Tests

@MainActor
final class CampusMarketTests: XCTestCase {
    func testOutletDtoDecodesOptionalCampusMarketMetadata() throws {
        let jsonWithMetadata = Data("""
        {
          "id": "out-1",
          "name": "Java Green Wok",
          "description": "Hand-pulled noodles",
          "is_open": true,
          "is_active": true,
          "campus_zone": "Java Green Food Court",
          "stall_tagline": "Midnight wok & dumplings",
          "stall_accent": "chartreuse",
          "map_x": 0.42,
          "map_y": 0.68,
          "estimated_wait_minutes": 12,
          "current_queue_size": 4
        }
        """.utf8)

        let decoded = try JSONDecoder().decode(OutletDto.self, from: jsonWithMetadata).toDomain()
        XCTAssertEqual(decoded.campusZone, "Java Green Food Court")
        XCTAssertEqual(decoded.stallTagline, "Midnight wok & dumplings")
        XCTAssertEqual(decoded.stallAccent, "chartreuse")
        XCTAssertEqual(decoded.mapX, 0.42)
        XCTAssertEqual(decoded.mapY, 0.68)
        XCTAssertEqual(decoded.estimatedWaitMinutes, 12)
        XCTAssertEqual(decoded.currentQueueSize, 4)
        XCTAssertEqual(decoded.displayZone, "Java Green Food Court")

        let legacyJson = Data("""
        {
          "id": "out-2",
          "name": "Sharjah Centre",
          "description": "",
          "is_open": true,
          "is_active": true
        }
        """.utf8)
        let legacyDecoded = try JSONDecoder().decode(OutletDto.self, from: legacyJson).toDomain()
        XCTAssertNil(legacyDecoded.campusZone)
        XCTAssertNil(legacyDecoded.mapX)
        XCTAssertEqual(legacyDecoded.estimatedWaitMinutes, 0)
        XCTAssertEqual(legacyDecoded.displayZone, "SRM KTR Campus")
    }

    func testSpatialMarketLayoutClampsServerCoordsAndProvidesDeterministicFallback() {
        let withCoords = Outlet(
            id: "o1",
            name: "Sharjah Centre",
            description: "",
            imageUrl: nil,
            location: OutletLocation(building: "North Quad", floor: "", description: "", latitude: nil, longitude: nil),
            isOpen: true,
            operatingHours: OperatingHours(openTime: "08:00", closeTime: "22:00", daysOpen: []),
            currentQueueSize: 0,
            estimatedWaitMinutes: 10,
            categories: [],
            rating: 4.5,
            totalReviews: 12,
            vendorId: "v1",
            isActive: true,
            phone: nil,
            campusZone: "North Quad",
            stallTagline: nil,
            stallAccent: "orange",
            mapX: 0.99,
            mapY: 0.02
        )
        let clamped = SpatialMarketLayout.position(for: withCoords, index: 0, total: 9)
        XCTAssertEqual(clamped.x, 0.88, accuracy: 0.0001)
        XCTAssertEqual(clamped.y, 0.16, accuracy: 0.0001)

        let fallback = Fixtures.outlet(id: "o2")
        let p0 = SpatialMarketLayout.position(for: fallback, index: 0, total: 9)
        let p1 = SpatialMarketLayout.position(for: fallback, index: 1, total: 9)
        XCTAssertNotEqual(p0, p1)
        XCTAssertTrue((0.12...0.88).contains(p0.x))
        XCTAssertTrue((0.16...0.82).contains(p0.y))
    }

    func testThemeManagerDayNightTogglePreservesModeAndRawValues() {
        XCTAssertEqual(AppThemeMode.system.rawValue, "SYSTEM")
        XCTAssertEqual(AppThemeMode.light.rawValue, "LIGHT")
        XCTAssertEqual(AppThemeMode.dark.rawValue, "DARK")
        XCTAssertEqual(AppThemeMode.light.marketDisplayName, "Day Market")
        XCTAssertEqual(AppThemeMode.dark.marketDisplayName, "Night Market")

        let tm = ThemeManager.shared
        let previousMode = tm.mode
        let previousId = tm.transitionID
        defer { tm.mode = previousMode }

        tm.mode = .light
        tm.toggleDayNight(currentScheme: .light)
        XCTAssertEqual(tm.mode, .dark)
        XCTAssertTrue(tm.transitionToNight)
        XCTAssertEqual(tm.transitionID, previousId + 1)

        tm.toggleDayNight(currentScheme: .dark)
        XCTAssertEqual(tm.mode, .light)
        XCTAssertFalse(tm.transitionToNight)
    }

    func testStallAccentMappingCoversAllAllowedTokens() {
        XCTAssertEqual(GagColors.stallAccent(named: "orange"), GagColors.brandOrange)
        XCTAssertEqual(GagColors.stallAccent(named: "chartreuse"), GagColors.craveChartreuse)
        XCTAssertEqual(GagColors.stallAccent(named: "lavender"), GagColors.craveLavender)
        XCTAssertEqual(GagColors.stallAccent(named: "aqua"), GagColors.craveAqua)
        XCTAssertEqual(GagColors.stallAccent(named: "sun"), GagColors.craveSun)
        XCTAssertEqual(GagColors.stallAccent(named: nil, fallbackIndex: 1), GagColors.craveChartreuse)
    }
}

// MARK: - Canonical Dish Photo Catalog Tests

@MainActor
final class DishPhotoCatalogTests: XCTestCase {
    func testAllCanonicalAssetsExistAndLoadInMainBundle() {
        XCTAssertEqual(DishPhotoCatalog.allAssetNames.count, 34)
        for asset in DishPhotoCatalog.allAssetNames {
            XCTAssertNotNil(
                UIImage(named: asset),
                "Missing or invalid image asset in Assets.xcassets/FoodPhotos: \(asset)"
            )
        }
    }

    func testSameDishAcrossDifferentOutletsResolvesToIdenticalPhoto() {
        let outletA = FoodItem(
            id: "1", name: "Chicken  Biryani", description: "", imageUrl: nil,
            price: 180, outletId: "out-a", outletName: "Sohana Biryani House",
            category: "Biryani", isVeg: false, isAvailable: true,
            prepTimeMinutes: 15, rating: 4.5, totalReviews: 10,
            ingredients: [], customizations: [], tags: [],
            calories: nil, isPopular: true, isRecommended: false
        )
        let outletB = FoodItem(
            id: "2", name: "chicken biryani", description: "", imageUrl: nil,
            price: 190, outletId: "out-b", outletName: "Classic Biryani - Evergreen",
            category: "Biryani / Pulao", isVeg: false, isAvailable: true,
            prepTimeMinutes: 12, rating: 4.2, totalReviews: 5,
            ingredients: [], customizations: [], tags: [],
            calories: nil, isPopular: false, isRecommended: true
        )

        XCTAssertEqual(DishPhotoCatalog.canonicalKey(forDishName: outletA.name), "chicken biryani")
        XCTAssertEqual(DishPhotoCatalog.canonicalKey(forDishName: outletB.name), "chicken biryani")
        XCTAssertEqual(DishPhotoCatalog.assetName(for: outletA), "food_chicken_biryani")
        XCTAssertEqual(DishPhotoCatalog.assetName(for: outletA), DishPhotoCatalog.assetName(for: outletB))
    }

    func testWordBoundaryEdgeCasesAndDietarySafety() {
        // "steam" must not trigger "tea"
        XCTAssertEqual(
            DishPhotoCatalog.assetName(name: "Steam Chicken Momo's", category: "Momo's", isVeg: false),
            "food_momos"
        )
        // "Bread Omelet" must beat category substring "Momos"
        XCTAssertEqual(
            DishPhotoCatalog.assetName(name: "Bread Omelet", category: "Momos / Omelet / Jumbo Sandwich", isVeg: false),
            "food_bread_omelette"
        )
        // "Booster" must not trigger "Boost" chocolate shake
        XCTAssertEqual(
            DishPhotoCatalog.assetName(name: "Abc Booster", category: "Special / Health Shake", isVeg: true),
            "food_fresh_juice"
        )
        // Vegetarian items must NEVER resolve to meat/egg photos
        let vegProbes: [(String, String)] = [
            ("Veg Shawarma Roll", "Shawarma"),
            ("Paneer Roll", "Veg Roll"),
            ("Veg Biryani", "Biryani"),
            ("Gobi 65", "Starter"),
            ("Paneer Tikka", "Tandoori"),
        ]
        for (name, cat) in vegProbes {
            let resolved = DishPhotoCatalog.assetName(name: name, category: cat, isVeg: true)
            XCTAssertFalse(
                DishPhotoCatalog.nonVegOnlyAssets.contains(resolved),
                "Vegetarian dish '\(name)' resolved to non-veg asset '\(resolved)'"
            )
        }
    }

    func testCuratedExploreCategoriesFiltersSyntheticAndDeduplicatesSpotlight() {
        let sample = [
            FoodCategory(id: "z1", name: "ZZ-SYNTH e7f784fa", emoji: "x", imageUrl: nil),
            FoodCategory(id: "a1", name: "Add-on", emoji: "🍽️", imageUrl: nil),
            FoodCategory(id: "c1", name: "Biryani", emoji: "🍽️", imageUrl: nil),
            FoodCategory(id: "c2", name: "Biryani / Pulao", emoji: "🍽️", imageUrl: nil),
            FoodCategory(id: "c3", name: "Kabab Shawarma", emoji: "🍽️", imageUrl: nil),
            FoodCategory(id: "c4", name: "Signature Dosa", emoji: "🍽️", imageUrl: nil),
            FoodCategory(id: "c5", name: "Momo's", emoji: "🍽️", imageUrl: nil),
            FoodCategory(id: "c6", name: "Rice / Noodles", emoji: "🍽️", imageUrl: nil),
            FoodCategory(id: "c7", name: "Chicken Roll", emoji: "🍽️", imageUrl: nil),
            FoodCategory(id: "c8", name: "Fresh Juice", emoji: "🍽️", imageUrl: nil),
            FoodCategory(id: "c9", name: "Mojito", emoji: "🍽️", imageUrl: nil),
            FoodCategory(id: "c10", name: "Pasta", emoji: "🍽️", imageUrl: nil),
        ]

        let curated = DishPhotoCatalog.curatedExploreCategories(from: sample, spotlightLimit: 8)
        XCTAssertFalse(curated.allClean.contains { $0.name.contains("ZZ-SYNTH") })
        XCTAssertFalse(curated.allClean.contains { $0.name == "Add-on" })
        XCTAssertEqual(curated.spotlight.count, 8)
        XCTAssertEqual(curated.more.count, 2)
        // Spotlight prefers distinct canonical photos rather than both Biryani rows
        let spotlightAssets = Set(curated.spotlight.map { DishPhotoCatalog.assetName(forCategory: $0.name) })
        XCTAssertEqual(spotlightAssets.count, 8)
        for cat in curated.allClean {
            XCTAssertNotNil(UIImage(named: DishPhotoCatalog.assetName(forCategory: cat.name)))
        }
    }
}
