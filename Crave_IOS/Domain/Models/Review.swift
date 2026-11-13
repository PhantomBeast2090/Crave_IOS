import Foundation

// MARK: - Food reviews (backend: reviews / review_replies, migration 018)

/// A food-item review. One per purchased order item, validated server-side by
/// the `validate_review_purchase` trigger — the client never decides
/// eligibility.
nonisolated struct FoodReview: Sendable, Hashable, Identifiable {
    let id: String
    let studentId: String
    let studentName: String
    let foodItemId: String
    let orderId: String
    let orderItemId: String
    /// 1–5.
    let rating: Int
    let reviewText: String?
    let isVisible: Bool
    let createdAt: String
    let updatedAt: String?
    let vendorReply: ReviewReply?
}

/// A vendor's public reply to a food review (one per review).
nonisolated struct ReviewReply: Sendable, Hashable, Identifiable {
    let id: String
    let vendorId: String?
    let replyText: String
    let createdAt: String
    let updatedAt: String?
}

// MARK: - Outlet reviews (backend: outlet_reviews, migration 019)

/// An outlet review. One per picked-up order, validated server-side by the
/// `validate_outlet_review_purchase` trigger.
nonisolated struct OutletReview: Sendable, Hashable, Identifiable {
    let id: String
    let studentId: String
    let studentName: String
    let outletId: String
    let orderId: String
    /// 1–5.
    let rating: Int
    let reviewText: String?
    let isVisible: Bool
    let createdAt: String
    let updatedAt: String?
    let vendorReply: ReviewReply?
}

// MARK: - Pages

/// One page of reviews plus the server-reported total (`get_*_reviews` RPCs).
nonisolated struct ReviewPage<Item: Sendable & Hashable>: Sendable, Hashable {
    let reviews: [Item]
    let total: Int

    static var empty: ReviewPage<Item> { ReviewPage(reviews: [], total: 0) }
}

extension ReviewPage {
    var hasMore: Bool { reviews.count < total }
}

// MARK: - Shared display helpers

/// UI-ready projection shared by food and outlet reviews, so one card/list
/// component renders both (Android keeps two near-identical composables).
nonisolated struct ReviewDisplay: Sendable, Hashable, Identifiable {
    let id: String
    let author: String
    /// 1–5.
    let rating: Int
    let text: String?
    let dateLabel: String
    let vendorReply: String?
}

/// Loading state for an inline reviews section.
enum ReviewsState: Equatable {
    case idle
    case loading
    /// Empty array means "no reviews yet" (never an error).
    case loaded([ReviewDisplay])
    case error(message: String)
}

extension FoodReview {
    var displayName: String { studentName.isEmpty ? "Student" : studentName }
    var comment: String? { reviewText?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty }
    var dateLabel: String { Formatters.relativeTime(createdAt) }

    var display: ReviewDisplay {
        ReviewDisplay(
            id: id,
            author: displayName,
            rating: rating,
            text: comment,
            dateLabel: dateLabel,
            vendorReply: vendorReply?.replyText.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        )
    }
}

extension OutletReview {
    var displayName: String { studentName.isEmpty ? "Student" : studentName }
    var comment: String? { reviewText?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty }
    var dateLabel: String { Formatters.relativeTime(createdAt) }

    var display: ReviewDisplay {
        ReviewDisplay(
            id: id,
            author: displayName,
            rating: rating,
            text: comment,
            dateLabel: dateLabel,
            vendorReply: vendorReply?.replyText.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        )
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
