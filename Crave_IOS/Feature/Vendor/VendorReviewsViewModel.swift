import Foundation
import Observation

@MainActor
@Observable
final class VendorReviewsViewModel {
    enum State {
        case idle
        case loading
        case loaded(food: [FoodReview], outlet: [OutletReview])
        case error(String)
    }

    private(set) var state: State = .idle
    private(set) var actionError: String?
    private(set) var busyReviewId: String?

    private let repository: ReviewRepository
    private let vendorId: String

    init(repository: ReviewRepository, vendorId: String) {
        self.repository = repository
        self.vendorId = vendorId
    }

    var foodReviews: [FoodReview] {
        if case .loaded(let food, _) = state { return food }
        return []
    }

    var outletReviews: [OutletReview] {
        if case .loaded(_, let outlet) = state { return outlet }
        return []
    }

    func load() async {
        guard case .idle = state else { return }
        await refresh()
    }

    func refresh() async {
        state = .loading
        do {
            async let food = repository.getVendorReviews(limit: 50, offset: 0)
            async let outlet = repository.getVendorOutletReviews(limit: 50, offset: 0)
            let foodPage = try await food
            let outletPage = try await outlet
            state = .loaded(food: foodPage.reviews, outlet: outletPage.reviews)
            actionError = nil
        } catch is CancellationError {
            if case .loading = state { state = .idle }
        } catch {
            state = .error(error.localizedDescription)
        }
    }

    func submitFoodReply(_ review: FoodReview, text: String) async {
        await submit(reviewId: review.id, text: text) {
            if let reply = review.vendorReply {
                return try await self.repository.updateVendorReply(replyId: reply.id, replyText: text)
            }
            return try await self.repository.createVendorReply(
                reviewId: review.id, vendorId: self.vendorId, replyText: text
            )
        } update: { reply in
            guard case .loaded(var food, let outlet) = self.state else { return }
            food = food.map { $0.id == review.id ? FoodReview(
                id: $0.id, studentId: $0.studentId, studentName: $0.studentName,
                foodItemId: $0.foodItemId, orderId: $0.orderId, orderItemId: $0.orderItemId,
                rating: $0.rating, reviewText: $0.reviewText, isVisible: $0.isVisible,
                createdAt: $0.createdAt, updatedAt: $0.updatedAt, vendorReply: reply
            ) : $0 }
            self.state = .loaded(food: food, outlet: outlet)
        }
    }

    func submitOutletReply(_ review: OutletReview, text: String) async {
        await submit(reviewId: review.id, text: text) {
            if let reply = review.vendorReply {
                return try await self.repository.updateVendorOutletReply(replyId: reply.id, replyText: text)
            }
            return try await self.repository.createVendorOutletReply(
                reviewId: review.id, vendorId: self.vendorId, replyText: text
            )
        } update: { reply in
            guard case .loaded(let food, var outlet) = self.state else { return }
            outlet = outlet.map { $0.id == review.id ? OutletReview(
                id: $0.id, studentId: $0.studentId, studentName: $0.studentName,
                outletId: $0.outletId, orderId: $0.orderId, rating: $0.rating,
                reviewText: $0.reviewText, isVisible: $0.isVisible, createdAt: $0.createdAt,
                updatedAt: $0.updatedAt, vendorReply: reply
            ) : $0 }
            self.state = .loaded(food: food, outlet: outlet)
        }
    }

    func deleteFoodReply(_ review: FoodReview) async {
        guard let reply = review.vendorReply, busyReviewId == nil else { return }
        busyReviewId = review.id
        actionError = nil
        defer { busyReviewId = nil }
        do {
            try await repository.deleteVendorReply(replyId: reply.id)
            if case .loaded(var food, let outlet) = state {
                food = food.map { $0.id == review.id ? FoodReview(
                    id: $0.id, studentId: $0.studentId, studentName: $0.studentName,
                    foodItemId: $0.foodItemId, orderId: $0.orderId, orderItemId: $0.orderItemId,
                    rating: $0.rating, reviewText: $0.reviewText, isVisible: $0.isVisible,
                    createdAt: $0.createdAt, updatedAt: $0.updatedAt, vendorReply: nil
                ) : $0 }
                state = .loaded(food: food, outlet: outlet)
            }
        } catch is CancellationError {
        } catch {
            actionError = error.localizedDescription
        }
    }

    func deleteOutletReply(_ review: OutletReview) async {
        guard let reply = review.vendorReply, busyReviewId == nil else { return }
        busyReviewId = review.id
        actionError = nil
        defer { busyReviewId = nil }
        do {
            try await repository.deleteVendorOutletReply(replyId: reply.id)
            if case .loaded(let food, var outlet) = state {
                outlet = outlet.map { $0.id == review.id ? OutletReview(
                    id: $0.id, studentId: $0.studentId, studentName: $0.studentName,
                    outletId: $0.outletId, orderId: $0.orderId, rating: $0.rating,
                    reviewText: $0.reviewText, isVisible: $0.isVisible, createdAt: $0.createdAt,
                    updatedAt: $0.updatedAt, vendorReply: nil
                ) : $0 }
                state = .loaded(food: food, outlet: outlet)
            }
        } catch is CancellationError {
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func submit(
        reviewId: String,
        text: String,
        operation: @escaping () async throws -> ReviewReply,
        update: @escaping (ReviewReply) -> Void
    ) async {
        guard busyReviewId == nil else { return }
        busyReviewId = reviewId
        actionError = nil
        defer { busyReviewId = nil }
        do {
            update(try await operation())
        } catch is CancellationError {
        } catch {
            actionError = error.localizedDescription
        }
    }
}
