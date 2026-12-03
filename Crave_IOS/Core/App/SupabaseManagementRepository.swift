import Foundation
import Supabase

/// Live Supabase management repository aligned with Android `AdminRepositoryImpl`
/// (`get_management_analytics`) and PostgREST management queries.
struct SupabaseManagementRepository: ManagementRepository, Sendable {
    private let client: SupabaseClient

    init(client: SupabaseClient = SupabaseClientProvider.shared) {
        self.client = client
    }

    func getAnalytics() async throws -> ManagementAnalytics {
        do {
            let dto: ManagementAnalyticsDto = try await client
                .rpc("get_management_analytics")
                .execute()
                .value
            return dto.toDomain()
        } catch {
            throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't load management analytics.")
        }
    }

    func getAllOrders(limit: Int = 100) async throws -> [Order] {
        do {
            let dtos: [OrderDto] = try await client
                .from("orders")
                .select("*, outlets(name), pickup_slots(*), items:order_items(*, order_item_customizations(*))")
                .order("created_at", ascending: false)
                .limit(limit)
                .execute()
                .value
            return dtos.map { $0.toDomain() }
        } catch {
            throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't load campus orders.")
        }
    }

    func getInventory() async throws -> [ManagementInventoryItem] {
        do {
            let rows: [ManagementInventoryRowDto] = try await client
                .from("inventory")
                .select("id, food_item_id, quantity_available, low_stock_threshold, updated_at, food_items(id, name, image_url, price, is_available, outlets(name), categories(name))")
                .order("updated_at", ascending: false)
                .execute()
                .value
            return rows.compactMap { $0.toDomain() }
        } catch {
            throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't load inventory.")
        }
    }

    func getPickupSlots() async throws -> [ManagementPickupSlotItem] {
        do {
            let rows: [ManagementPickupSlotRowDto] = try await client
                .from("pickup_slots")
                .select("id, outlet_id, slot_date, start_time, end_time, capacity, booked_count, status, outlets(name)")
                .order("slot_date", ascending: false)
                .order("start_time", ascending: true)
                .limit(150)
                .execute()
                .value
            return rows.map { $0.toDomain() }
        } catch {
            throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't load pickup slots.")
        }
    }

    func getVendors() async throws -> [ManagementUser] {
        do {
            let rows: [ManagementProfileRowDto] = try await client
                .from("profiles")
                .select("*, outlets(*)")
                .in("role", values: ["VENDOR", "PENDING_VENDOR"])
                .order("created_at", ascending: false)
                .execute()
                .value
            return rows.map { $0.toDomain() }
        } catch {
            throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't load vendors.")
        }
    }

    func getUsers() async throws -> [ManagementUser] {
        do {
            let rows: [ManagementProfileRowDto] = try await client
                .from("profiles")
                .select("*")
                .order("created_at", ascending: false)
                .limit(200)
                .execute()
                .value
            return rows.map { $0.toDomain() }
        } catch {
            throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't load users.")
        }
    }

    func updateUserRole(userId: String, role: UserRole) async throws {
        do {
            try await client
                .from("profiles")
                .update(["role": role.rawValue])
                .eq("id", value: userId)
                .execute()
        } catch {
            throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't update user role.")
        }
    }

    func setUserActive(userId: String, isActive: Bool) async throws {
        do {
            try await client
                .from("profiles")
                .update(["is_active": isActive])
                .eq("id", value: userId)
                .execute()
        } catch {
            throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't update user status.")
        }
    }

    func toggleOutletStatus(outletId: String, isOpen: Bool) async throws {
        do {
            try await client
                .rpc(
                    "admin_toggle_outlet_status",
                    params: ToggleOutletStatusParams(outletId: outletId, isOpen: isOpen)
                )
                .execute()
        } catch {
            throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't update outlet status.")
        }
    }

    func getAllFoodItems() async throws -> [FoodItem] {
        do {
            let rows: [FoodItemDto] = try await client
                .from("food_items")
                .select("*, outlet:outlets(name), category:categories(name, emoji, image_url)")
                .is("deleted_at", value: nil)
                .order("name", ascending: true)
                .execute()
                .value
            return rows.map { $0.toDomain(favoriteIds: []) }
        } catch {
            throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't load menu items.")
        }
    }

    func getPayments(limit: Int = 100) async throws -> [ManagementPayment] {
        do {
            let rows: [ManagementPaymentRowDto] = try await client
                .from("payments")
                .select("id, order_id, amount, status, gateway_provider, razorpay_order_id, razorpay_payment_id, created_at")
                .order("created_at", ascending: false)
                .limit(limit)
                .execute()
                .value
            return rows.map { $0.toDomain() }
        } catch {
            throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't load payments.")
        }
    }

    func getReviews() async throws -> [ManagementReviewItem] {
        do {
            async let foodRowsTask: [ManagementReviewRowDto] = client
                .from("reviews")
                .select("id, rating, comment, is_visible, created_at, profiles(name), food_items(name, outlets(name))")
                .order("created_at", ascending: false)
                .limit(100)
                .execute()
                .value
            async let outletRowsTask: [ManagementReviewRowDto] = client
                .from("outlet_reviews")
                .select("id, rating, comment, is_visible, created_at, profiles(name), outlets(name)")
                .order("created_at", ascending: false)
                .limit(100)
                .execute()
                .value
            let (foodRows, outletRows) = try await (foodRowsTask, outletRowsTask)
            let combined = foodRows.map { $0.toDomain(kind: .food) } + outletRows.map { $0.toDomain(kind: .outlet) }
            return combined.sorted { $0.createdAt > $1.createdAt }
        } catch {
            throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't load reviews.")
        }
    }

    func setReviewVisibility(reviewId: String, kind: ManagementReviewItem.Kind, isVisible: Bool) async throws {
        let table = kind == .food ? "reviews" : "outlet_reviews"
        do {
            try await client
                .from(table)
                .update(["is_visible": isVisible])
                .eq("id", value: reviewId)
                .execute()
        } catch {
            throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't update review visibility.")
        }
    }

    func getNotifications(limit: Int = 100) async throws -> [AppNotification] {
        do {
            let rows: [NotificationDto] = try await client
                .from("notifications")
                .select("*")
                .order("created_at", ascending: false)
                .limit(limit)
                .execute()
                .value
            return rows.map { $0.toDomain() }
        } catch {
            throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't load notifications.")
        }
    }
}
