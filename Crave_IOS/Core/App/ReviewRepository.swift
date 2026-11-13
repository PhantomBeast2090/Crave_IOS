import Foundation

// MARK: - Review Repository Protocol
//
// Mirrors Android's ReviewRepository for the student-facing flows.
//
// Security model (enforced by the database, never here):
// - INSERT reviews / outlet_reviews → purchase-validation triggers
//   (`validate_review_purchase`, `validate_outlet_review_purchase`).
// - UPDATE / DELETE → RLS (student owns the row).
// - Vendor replies → ownership triggers (vendor side, later milestone).
//
// The client therefore never decides eligibility; it only reflects the
// server's answer.

protocol ReviewRepository: Sendable {
    // MARK: Student reads

    /// Visible food reviews for an item, newest first (`get_food_reviews`).
    func getFoodReviews(foodItemId: String, limit: Int, offset: Int) async throws -> ReviewPage<FoodReview>

    /// Visible outlet reviews, newest first (`get_outlet_reviews`).
    func getOutletReviews(outletId: String, limit: Int, offset: Int) async throws -> ReviewPage<OutletReview>

    /// The signed-in student's review for one purchased order item, if any.
    func getFoodReview(orderItemId: String) async throws -> FoodReview?

    /// The signed-in student's review for one picked-up order, if any.
    func getOutletReview(orderId: String) async throws -> OutletReview?

    // MARK: Student mutations

    @discardableResult
    func createFoodReview(
        orderId: String,
        orderItemId: String,
        foodItemId: String,
        rating: Int,
        reviewText: String?
    ) async throws -> FoodReview

    @discardableResult
    func updateFoodReview(reviewId: String, rating: Int, reviewText: String?) async throws -> FoodReview

    func deleteFoodReview(reviewId: String) async throws

    @discardableResult
    func createOutletReview(
        outletId: String,
        orderId: String,
        rating: Int,
        reviewText: String?
    ) async throws -> OutletReview

    @discardableResult
    func updateOutletReview(reviewId: String, rating: Int, reviewText: String?) async throws -> OutletReview

    func deleteOutletReview(reviewId: String) async throws

    // MARK: Vendor operations

    /// Reviews for food items owned by the signed-in vendor.
    func getVendorReviews(limit: Int, offset: Int) async throws -> ReviewPage<FoodReview>

    @discardableResult
    func createVendorReply(reviewId: String, vendorId: String, replyText: String) async throws -> ReviewReply

    @discardableResult
    func updateVendorReply(replyId: String, replyText: String) async throws -> ReviewReply

    func deleteVendorReply(replyId: String) async throws

    /// Outlet reviews for outlets owned by the signed-in vendor.
    func getVendorOutletReviews(limit: Int, offset: Int) async throws -> ReviewPage<OutletReview>

    @discardableResult
    func createVendorOutletReply(reviewId: String, vendorId: String, replyText: String) async throws -> ReviewReply

    @discardableResult
    func updateVendorOutletReply(replyId: String, replyText: String) async throws -> ReviewReply

    func deleteVendorOutletReply(replyId: String) async throws
}

// MARK: - Convenience defaults

extension ReviewRepository {
    func getFoodReviews(foodItemId: String) async throws -> ReviewPage<FoodReview> {
        try await getFoodReviews(foodItemId: foodItemId, limit: 20, offset: 0)
    }

    func getOutletReviews(outletId: String) async throws -> ReviewPage<OutletReview> {
        try await getOutletReviews(outletId: outletId, limit: 20, offset: 0)
    }
}

// MARK: - Composer validation (shared, unit-tested)

nonisolated enum ReviewRules: Sendable {
    static let maxTextLength = 2000

    /// Rating must be 1–5 and text at most 2000 characters (matches the DB
    /// CHECK constraints). Empty text is stored as NULL, like Android.
    static func validate(rating: Int, text: String) -> String? {
        guard (1...5).contains(rating) else { return "Please select a rating" }
        guard text.count <= maxTextLength else {
            return "Review must be \(maxTextLength) characters or fewer"
        }
        return nil
    }

    /// Trim then collapse whitespace-only text to nil (DB stores NULL).
    static func normalizedText(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
