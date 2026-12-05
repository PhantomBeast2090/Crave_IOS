import Foundation
import SwiftData
import Supabase

struct DefaultAppRepository: AppRepository, Sendable {
    let outlets: OutletRepository
    let food: FoodRepository
    let search: SearchRepository
    let cart: CartRepository
    let orders: OrderRepository
    let notifications: NotificationRepository
    let payments: PaymentRepository
    let admin: AdminRepository
    let reviews: ReviewRepository
    let vendorCatalog: VendorCatalogRepository
    let management: ManagementRepository
    let support: SupportRepository
    let cartIntelligence: CartIntelligenceRepository

    init(
        outlets: OutletRepository,
        food: FoodRepository,
        cart: CartRepository,
        orders: OrderRepository,
        notifications: NotificationRepository,
        payments: PaymentRepository,
        admin: AdminRepository,
        reviews: ReviewRepository,
        vendorCatalog: VendorCatalogRepository? = nil,
        management: ManagementRepository? = nil,
        support: SupportRepository? = nil,
        search: SearchRepository? = nil,
        cartIntelligence: CartIntelligenceRepository? = nil
    ) {
        self.outlets = outlets
        self.food = food
        self.cart = cart
        self.orders = orders
        self.notifications = notifications
        self.payments = payments
        self.admin = admin
        self.reviews = reviews
        self.vendorCatalog = vendorCatalog ?? UnavailableVendorCatalogRepository()
        self.management = management ?? UnavailableManagementRepository()
        self.support = support ?? UnavailableSupportRepository()
        self.search = search ?? SupabaseSearchRepository(
            client: nil,
            food: food,
            outlets: outlets,
            orders: orders
        )
        self.cartIntelligence = cartIntelligence ?? NoopCartIntelligenceRepository()
    }

    static func makeWithSwiftData(modelContainer: ModelContainer) -> DefaultAppRepository {
        // Shared client — a second SupabaseClient would lose the auth session.
        let client = SupabaseClientProvider.shared

        let outletCache = SwiftDataOutletCache(modelContainer: modelContainer)
        let foodCache = SwiftDataFoodCache(modelContainer: modelContainer)
        let cartStore = SwiftDataCartStore(modelContainer: modelContainer)

        let outlets = SupabaseOutletRepository(client: client, localCache: outletCache)
        let food = SupabaseFoodRepository(client: client, auth: client.auth, localCache: foodCache)
        let cart = SupabaseCartRepository(client: client, store: cartStore)
        let orders = SupabaseOrderRepository(client: client, modelContainer: modelContainer)
        let notifications = SupabaseNotificationRepository(client: client)
        let payments = SupabasePaymentRepository(client: client)
        let admin = SupabaseAdminRepository(client: client)
        let reviews = SupabaseReviewRepository(client: client)
        let vendorCatalog = SupabaseVendorCatalogRepository(client: client, auth: client.auth)
        let management = SupabaseManagementRepository(client: client)
        let support = SupabaseSupportRepository(client: client, auth: client.auth)
        let search = SupabaseSearchRepository(client: client, food: food, outlets: outlets, orders: orders)
        let cartIntelligence = SupabaseCartIntelligenceRepository(client: client, food: food, outlets: outlets)

        return DefaultAppRepository(outlets: outlets, food: food, cart: cart,
                                    orders: orders, notifications: notifications,
                                    payments: payments, admin: admin, reviews: reviews,
                                    vendorCatalog: vendorCatalog,
                                    management: management,
                                    support: support,
                                    search: search,
                                    cartIntelligence: cartIntelligence)
    }

    static func makeInMemory() -> DefaultAppRepository {
        // Shared client — a second SupabaseClient would lose the auth session.
        let client = SupabaseClientProvider.shared

        let outletCache = InMemoryOutletCache()
        let foodCache = InMemoryFoodCache()
        let cartStore = InMemoryCartStore()

        let outlets = SupabaseOutletRepository(client: client, localCache: outletCache)
        let food = SupabaseFoodRepository(client: client, auth: client.auth, localCache: foodCache)
        let cart = SupabaseCartRepository(client: client, store: cartStore)
        let notifications = SupabaseNotificationRepository(client: client)
        let payments = SupabasePaymentRepository(client: client)
        let admin = SupabaseAdminRepository(client: client)
        // No persistent store in this flavour — order history keeps the last
        // fetched results in memory.
        let orders = SupabaseOrderRepository(client: client, modelContainer: nil)
        let reviews = SupabaseReviewRepository(client: client)
        let vendorCatalog = SupabaseVendorCatalogRepository(client: client, auth: client.auth)
        let management = SupabaseManagementRepository(client: client)
        let support = SupabaseSupportRepository(client: client, auth: client.auth)
        let search = SupabaseSearchRepository(client: client, food: food, outlets: outlets, orders: orders)
        let cartIntelligence = SupabaseCartIntelligenceRepository(client: client, food: food, outlets: outlets)

        return DefaultAppRepository(outlets: outlets, food: food, cart: cart,
                                    orders: orders, notifications: notifications,
                                    payments: payments, admin: admin, reviews: reviews,
                                    vendorCatalog: vendorCatalog,
                                    management: management,
                                    support: support,
                                    search: search,
                                    cartIntelligence: cartIntelligence)
    }
}
