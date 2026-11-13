import Foundation
import Supabase

// MARK: - Remote rows (tolerant: every non-key field is optional)

private nonisolated struct RemoteReviewReplyRow: Decodable, Sendable {
    let id: String
    let vendorId: String?
    let replyText: String
    let createdAt: String?
    let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case vendorId = "vendor_id"
        case replyText = "reply_text"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        vendorId = try? c.decodeIfPresent(String.self, forKey: .vendorId)
        replyText = (try? c.decodeIfPresent(String.self, forKey: .replyText)) ?? ""
        createdAt = try? c.decodeIfPresent(String.self, forKey: .createdAt)
        updatedAt = try? c.decodeIfPresent(String.self, forKey: .updatedAt)
    }

    var domain: ReviewReply {
        ReviewReply(
            id: id,
            vendorId: vendorId,
            replyText: replyText,
            createdAt: createdAt ?? "",
            updatedAt: updatedAt
        )
    }
}

private nonisolated struct RemoteFoodReviewRow: Decodable, Sendable {
    let id: String
    let studentId: String
    let studentName: String
    let foodItemId: String
    let orderId: String
    let orderItemId: String
    let rating: Int
    let reviewText: String?
    let isVisible: Bool
    let createdAt: String
    let updatedAt: String?
    let vendorReply: RemoteReviewReplyRow?

    enum CodingKeys: String, CodingKey {
        case id, rating
        case studentId = "student_id"
        case studentName = "student_name"
        case foodItemId = "food_item_id"
        case orderId = "order_id"
        case orderItemId = "order_item_id"
        case reviewText = "review_text"
        case isVisible = "is_visible"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case vendorReply = "vendor_reply"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        studentId = (try? c.decodeIfPresent(String.self, forKey: .studentId)) ?? ""
        studentName = (try? c.decodeIfPresent(String.self, forKey: .studentName)) ?? ""
        foodItemId = (try? c.decodeIfPresent(String.self, forKey: .foodItemId)) ?? ""
        orderId = (try? c.decodeIfPresent(String.self, forKey: .orderId)) ?? ""
        orderItemId = (try? c.decodeIfPresent(String.self, forKey: .orderItemId)) ?? ""
        rating = (try? c.decodeIfPresent(Int.self, forKey: .rating)) ?? 0
        reviewText = try? c.decodeIfPresent(String.self, forKey: .reviewText)
        isVisible = (try? c.decodeIfPresent(Bool.self, forKey: .isVisible)) ?? true
        createdAt = (try? c.decodeIfPresent(String.self, forKey: .createdAt)) ?? ""
        updatedAt = try? c.decodeIfPresent(String.self, forKey: .updatedAt)
        vendorReply = try? c.decodeIfPresent(RemoteReviewReplyRow.self, forKey: .vendorReply)
    }

    var domain: FoodReview {
        FoodReview(
            id: id,
            studentId: studentId,
            studentName: studentName,
            foodItemId: foodItemId,
            orderId: orderId,
            orderItemId: orderItemId,
            rating: rating,
            reviewText: reviewText,
            isVisible: isVisible,
            createdAt: createdAt,
            updatedAt: updatedAt,
            vendorReply: vendorReply?.domain
        )
    }
}

private nonisolated struct RemoteOutletReviewRow: Decodable, Sendable {
    let id: String
    let studentId: String
    let studentName: String
    let outletId: String
    let orderId: String
    let rating: Int
    let reviewText: String?
    let isVisible: Bool
    let createdAt: String
    let updatedAt: String?
    let vendorReply: RemoteReviewReplyRow?

    enum CodingKeys: String, CodingKey {
        case id, rating
        case studentId = "student_id"
        case studentName = "student_name"
        case outletId = "outlet_id"
        case orderId = "order_id"
        case reviewText = "review_text"
        case isVisible = "is_visible"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case vendorReply = "vendor_reply"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        studentId = (try? c.decodeIfPresent(String.self, forKey: .studentId)) ?? ""
        studentName = (try? c.decodeIfPresent(String.self, forKey: .studentName)) ?? ""
        outletId = (try? c.decodeIfPresent(String.self, forKey: .outletId)) ?? ""
        orderId = (try? c.decodeIfPresent(String.self, forKey: .orderId)) ?? ""
        rating = (try? c.decodeIfPresent(Int.self, forKey: .rating)) ?? 0
        reviewText = try? c.decodeIfPresent(String.self, forKey: .reviewText)
        isVisible = (try? c.decodeIfPresent(Bool.self, forKey: .isVisible)) ?? true
        createdAt = (try? c.decodeIfPresent(String.self, forKey: .createdAt)) ?? ""
        updatedAt = try? c.decodeIfPresent(String.self, forKey: .updatedAt)
        vendorReply = try? c.decodeIfPresent(RemoteReviewReplyRow.self, forKey: .vendorReply)
    }

    var domain: OutletReview {
        OutletReview(
            id: id,
            studentId: studentId,
            studentName: studentName,
            outletId: outletId,
            orderId: orderId,
            rating: rating,
            reviewText: reviewText,
            isVisible: isVisible,
            createdAt: createdAt,
            updatedAt: updatedAt,
            vendorReply: vendorReply?.domain
        )
    }
}

private nonisolated struct RemoteReviewPage<Row: Decodable & Sendable>: Decodable, Sendable {
    let reviews: [Row]
    let total: Int

    enum CodingKeys: String, CodingKey { case reviews, total }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        reviews = (try? c.decodeIfPresent([Row].self, forKey: .reviews)) ?? []
        total = (try? c.decodeIfPresent(Int.self, forKey: .total)) ?? reviews.count
    }
}

// MARK: - RPC params / insert payloads

private nonisolated struct FoodReviewsParams: Encodable, Sendable {
    let foodItemId: String
    let limit: Int
    let offset: Int
    enum CodingKeys: String, CodingKey {
        case foodItemId = "p_food_item_id"
        case limit = "p_limit"
        case offset = "p_offset"
    }
}

private nonisolated struct OutletReviewsParams: Encodable, Sendable {
    let outletId: String
    let limit: Int
    let offset: Int
    enum CodingKeys: String, CodingKey {
        case outletId = "p_outlet_id"
        case limit = "p_limit"
        case offset = "p_offset"
    }
}

private nonisolated struct OrderItemReviewParams: Encodable, Sendable {
    let orderItemId: String
    enum CodingKeys: String, CodingKey { case orderItemId = "p_order_item_id" }
}

private nonisolated struct OrderOutletReviewParams: Encodable, Sendable {
    let orderId: String
    enum CodingKeys: String, CodingKey { case orderId = "p_order_id" }
}

private nonisolated struct CreateFoodReviewPayload: Encodable, Sendable {
    let studentId: String
    let foodItemId: String
    let orderId: String
    let orderItemId: String
    let rating: Int
    let reviewText: String?
    enum CodingKeys: String, CodingKey {
        case studentId = "student_id"
        case foodItemId = "food_item_id"
        case orderId = "order_id"
        case orderItemId = "order_item_id"
        case rating
        case reviewText = "review_text"
    }
}

private nonisolated struct UpdateReviewPayload: Encodable, Sendable {
    let rating: Int
    let reviewText: String?
    enum CodingKeys: String, CodingKey {
        case rating
        case reviewText = "review_text"
    }
}

private nonisolated struct CreateOutletReviewPayload: Encodable, Sendable {
    let studentId: String
    let outletId: String
    let orderId: String
    let rating: Int
    let reviewText: String?
    enum CodingKeys: String, CodingKey {
        case studentId = "student_id"
        case outletId = "outlet_id"
        case orderId = "order_id"
        case rating
        case reviewText = "review_text"
    }

}

private nonisolated struct PaginatedReviewsParams: Encodable, Sendable {
    let limit: Int
    let offset: Int
    enum CodingKeys: String, CodingKey {
        case limit = "p_limit"
        case offset = "p_offset"
    }
}

private nonisolated struct CreateVendorReplyPayload: Encodable, Sendable {
    let reviewId: String
    let vendorId: String
    let replyText: String
    enum CodingKeys: String, CodingKey {
        case reviewId = "review_id"
        case vendorId = "vendor_id"
        case replyText = "reply_text"
    }
}

private nonisolated struct UpdateVendorReplyPayload: Encodable, Sendable {
    let replyText: String
    enum CodingKeys: String, CodingKey { case replyText = "reply_text" }
}

// MARK: - Repository

final class SupabaseReviewRepository: ReviewRepository, Sendable {
    private let client: SupabaseClient

    init(client: SupabaseClient = SupabaseClientProvider.shared) {
        self.client = client
    }

    private var userId: String? { client.auth.currentSession?.user.id.uuidString }

    // MARK: Reads

    func getFoodReviews(foodItemId: String, limit: Int, offset: Int) async throws -> ReviewPage<FoodReview> {
        do {
            let page: RemoteReviewPage<RemoteFoodReviewRow> = try await client
                .rpc("get_food_reviews", params: FoodReviewsParams(
                    foodItemId: foodItemId, limit: limit, offset: offset
                ))
                .execute()
                .value
            return ReviewPage(reviews: page.reviews.map(\.domain), total: page.total)
        } catch {
            print("❌ [Reviews] get_food_reviews failed: \(describeDecodingError(error))")
            throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't load reviews.")
        }
    }

    func getOutletReviews(outletId: String, limit: Int, offset: Int) async throws -> ReviewPage<OutletReview> {
        do {
            let page: RemoteReviewPage<RemoteOutletReviewRow> = try await client
                .rpc("get_outlet_reviews", params: OutletReviewsParams(
                    outletId: outletId, limit: limit, offset: offset
                ))
                .execute()
                .value
            return ReviewPage(reviews: page.reviews.map(\.domain), total: page.total)
        } catch {
            print("❌ [Reviews] get_outlet_reviews failed: \(describeDecodingError(error))")
            throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't load reviews.")
        }
    }

    func getFoodReview(orderItemId: String) async throws -> FoodReview? {
        do {
            let response = try await client
                .rpc("get_review_for_order_item", params: OrderItemReviewParams(orderItemId: orderItemId))
                .execute()
            return try decodeNullable(RemoteFoodReviewRow.self, from: response.data)?.domain
        } catch {
            print("❌ [Reviews] get_review_for_order_item failed: \(describeDecodingError(error))")
            throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't load your review.")
        }
    }

    func getOutletReview(orderId: String) async throws -> OutletReview? {
        do {
            let response = try await client
                .rpc("get_outlet_review_for_order", params: OrderOutletReviewParams(orderId: orderId))
                .execute()
            return try decodeNullable(RemoteOutletReviewRow.self, from: response.data)?.domain
        } catch {
            print("❌ [Reviews] get_outlet_review_for_order failed: \(describeDecodingError(error))")
            throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't load your review.")
        }
    }

    // MARK: Food mutations

    @discardableResult
    func createFoodReview(
        orderId: String,
        orderItemId: String,
        foodItemId: String,
        rating: Int,
        reviewText: String?
    ) async throws -> FoodReview {
        guard let studentId = userId else { throw CartError.notSignedIn }
        do {
            let row: RemoteFoodReviewRow = try await client.from("reviews")
                .insert(CreateFoodReviewPayload(
                    studentId: studentId,
                    foodItemId: foodItemId,
                    orderId: orderId,
                    orderItemId: orderItemId,
                    rating: rating,
                    reviewText: ReviewRules.normalizedText(reviewText ?? "")
                ))
                .select()
                .single()
                .execute()
                .value
            return row.domain
        } catch {
            print("❌ [Reviews] create review failed: \(describeDecodingError(error))")
            throw AppError.message(parsePostgrestMessage(error) ?? "Unable to submit your review.")
        }
    }

    @discardableResult
    func updateFoodReview(reviewId: String, rating: Int, reviewText: String?) async throws -> FoodReview {
        do {
            let row: RemoteFoodReviewRow = try await client.from("reviews")
                .update(UpdateReviewPayload(
                    rating: rating,
                    reviewText: ReviewRules.normalizedText(reviewText ?? "")
                ))
                .eq("id", value: reviewId)
                .select()
                .single()
                .execute()
                .value
            return row.domain
        } catch {
            print("❌ [Reviews] update review failed: \(describeDecodingError(error))")
            throw AppError.message(parsePostgrestMessage(error) ?? "Unable to update your review.")
        }
    }

    func deleteFoodReview(reviewId: String) async throws {
        do {
            try await client.from("reviews").delete().eq("id", value: reviewId).execute()
        } catch {
            print("❌ [Reviews] delete review failed: \(describeDecodingError(error))")
            throw AppError.message(parsePostgrestMessage(error) ?? "Unable to delete your review.")
        }
    }

    // MARK: Outlet mutations

    @discardableResult
    func createOutletReview(
        outletId: String,
        orderId: String,
        rating: Int,
        reviewText: String?
    ) async throws -> OutletReview {
        guard let studentId = userId else { throw CartError.notSignedIn }
        do {
            let row: RemoteOutletReviewRow = try await client.from("outlet_reviews")
                .insert(CreateOutletReviewPayload(
                    studentId: studentId,
                    outletId: outletId,
                    orderId: orderId,
                    rating: rating,
                    reviewText: ReviewRules.normalizedText(reviewText ?? "")
                ))
                .select()
                .single()
                .execute()
                .value
            return row.domain
        } catch {
            print("❌ [Reviews] create outlet review failed: \(describeDecodingError(error))")
            throw AppError.message(parsePostgrestMessage(error) ?? "Unable to submit your review.")
        }
    }

    @discardableResult
    func updateOutletReview(reviewId: String, rating: Int, reviewText: String?) async throws -> OutletReview {
        do {
            let row: RemoteOutletReviewRow = try await client.from("outlet_reviews")
                .update(UpdateReviewPayload(
                    rating: rating,
                    reviewText: ReviewRules.normalizedText(reviewText ?? "")
                ))
                .eq("id", value: reviewId)
                .select()
                .single()
                .execute()
                .value
            return row.domain
        } catch {
            print("❌ [Reviews] update outlet review failed: \(describeDecodingError(error))")
            throw AppError.message(parsePostgrestMessage(error) ?? "Unable to update your review.")
        }
    }

    func deleteOutletReview(reviewId: String) async throws {
        do {
            try await client.from("outlet_reviews").delete().eq("id", value: reviewId).execute()
        } catch {
            print("❌ [Reviews] delete outlet review failed: \(describeDecodingError(error))")
            throw AppError.message(parsePostgrestMessage(error) ?? "Unable to delete your review.")
        }
    }

    // MARK: Vendor operations

    func getVendorReviews(limit: Int, offset: Int) async throws -> ReviewPage<FoodReview> {
            do {
                let page: RemoteReviewPage<RemoteFoodReviewRow> = try await client
                    .rpc("get_vendor_reviews", params: PaginatedReviewsParams(limit: limit, offset: offset))
                    .execute()
                    .value
                return ReviewPage(reviews: page.reviews.map(\.domain), total: page.total)
            } catch {
                print("❌ [Reviews] get_vendor_reviews failed: \(describeDecodingError(error))")
                throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't load vendor reviews.")
    }
        }

    @discardableResult
    func createVendorReply(reviewId: String, vendorId: String, replyText: String) async throws -> ReviewReply {
            let text = replyText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, text.count <= 1000 else {
                throw AppError.message("Reply must be between 1 and 1000 characters.")
    }
            do {
                let row: RemoteReviewReplyRow = try await client
                    .from("review_replies")
                    .insert(CreateVendorReplyPayload(reviewId: reviewId, vendorId: vendorId, replyText: text))
                    .select()
                    .single()
                    .execute()
                    .value
                return row.domain
            } catch {
                print("❌ [Reviews] create vendor reply failed: \(describeDecodingError(error))")
                throw AppError.message(parsePostgrestMessage(error) ?? "Unable to submit your reply.")
            }
        }

    @discardableResult
    func updateVendorReply(replyId: String, replyText: String) async throws -> ReviewReply {
            let text = replyText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, text.count <= 1000 else {
                throw AppError.message("Reply must be between 1 and 1000 characters.")
    }
            do {
                let row: RemoteReviewReplyRow = try await client
                    .from("review_replies")
                    .update(UpdateVendorReplyPayload(replyText: text))
                    .eq("id", value: replyId)
                    .select()
                    .single()
                    .execute()
                    .value
                return row.domain
            } catch {
                print("❌ [Reviews] update vendor reply failed: \(describeDecodingError(error))")
                throw AppError.message(parsePostgrestMessage(error) ?? "Unable to update your reply.")
            }
        }

    func deleteVendorReply(replyId: String) async throws {
            do {
                try await client.from("review_replies").delete().eq("id", value: replyId).execute()
            } catch {
                print("❌ [Reviews] delete vendor reply failed: \(describeDecodingError(error))")
                throw AppError.message(parsePostgrestMessage(error) ?? "Unable to delete your reply.")
    }
        }

    func getVendorOutletReviews(limit: Int, offset: Int) async throws -> ReviewPage<OutletReview> {
            do {
                let page: RemoteReviewPage<RemoteOutletReviewRow> = try await client
                    .rpc("get_vendor_outlet_reviews", params: PaginatedReviewsParams(limit: limit, offset: offset))
                    .execute()
                    .value
                return ReviewPage(reviews: page.reviews.map(\.domain), total: page.total)
            } catch {
                print("❌ [Reviews] get_vendor_outlet_reviews failed: \(describeDecodingError(error))")
                throw AppError.message(parsePostgrestMessage(error) ?? "Couldn't load outlet reviews.")
    }
        }

    @discardableResult
    func createVendorOutletReply(reviewId: String, vendorId: String, replyText: String) async throws -> ReviewReply {
            let text = replyText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, text.count <= 1000 else {
                throw AppError.message("Reply must be between 1 and 1000 characters.")
    }
            do {
                let row: RemoteReviewReplyRow = try await client
                    .from("outlet_review_replies")
                    .insert(CreateVendorReplyPayload(reviewId: reviewId, vendorId: vendorId, replyText: text))
                    .select()
                    .single()
                    .execute()
                    .value
                return row.domain
            } catch {
                print("❌ [Reviews] create outlet vendor reply failed: \(describeDecodingError(error))")
                throw AppError.message(parsePostgrestMessage(error) ?? "Unable to submit your reply.")
            }
        }

    @discardableResult
    func updateVendorOutletReply(replyId: String, replyText: String) async throws -> ReviewReply {
            let text = replyText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, text.count <= 1000 else {
                throw AppError.message("Reply must be between 1 and 1000 characters.")
    }
            do {
                let row: RemoteReviewReplyRow = try await client
                    .from("outlet_review_replies")
                    .update(UpdateVendorReplyPayload(replyText: text))
                    .eq("id", value: replyId)
                    .select()
                    .single()
                    .execute()
                    .value
                return row.domain
            } catch {
                print("❌ [Reviews] update outlet vendor reply failed: \(describeDecodingError(error))")
                throw AppError.message(parsePostgrestMessage(error) ?? "Unable to update your reply.")
            }
        }

    func deleteVendorOutletReply(replyId: String) async throws {
            do {
                try await client.from("outlet_review_replies").delete().eq("id", value: replyId).execute()
            } catch {
                print("❌ [Reviews] delete outlet vendor reply failed: \(describeDecodingError(error))")
                throw AppError.message(parsePostgrestMessage(error) ?? "Unable to delete your reply.")
        }
    }

    // MARK: - Helpers

    /// The `*_for_order*` RPCs return SQL NULL (JSON `null`) when no review
    /// exists. Decode explicitly so `null` is "no review", never an error.
    private func decodeNullable<T: Decodable>(_ type: T.Type, from data: Data) throws -> T? {
        guard !data.isEmpty else { return nil }
        let raw = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard raw != "null" else { return nil }
        return try JSONDecoder().decode(T.self, from: data)
    }
}
