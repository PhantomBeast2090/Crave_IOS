import Foundation
import Observation

/// Single-order view model: detail + cancel + tracking status + the student's
/// own reviews (food items and outlet).
///
/// Reviews are only queried once the order is `PICKED_UP`, matching Android and
/// the server's purchase-check triggers. The client never decides whether a
/// review is allowed — a failed lookup simply shows the "rate" call to action,
/// and the backend rejects it if the purchase rule is not met.
@MainActor
@Observable
final class OrderDetailViewModel {
    enum State {
        case idle
        case loading
        case loaded(Order)
        case error(message: String)
    }

    private(set) var state: State = .idle
    private(set) var isCancelling = false
    /// Last cancel failure, shown inline by the detail screen (a silent
    /// dismiss previously left users retrying blindly).
    private(set) var cancelError: String?
    /// orderItemId -> the signed-in student's review, when one exists.
    private(set) var itemReviews: [String: FoodReview] = [:]
    /// The signed-in student's review for this order's outlet, when one exists.
    private(set) var outletReview: OutletReview?
    /// True once the review lookups finished (successfully or not). The screen
    /// uses this to avoid flashing "Rate this food" for already-reviewed items.
    private(set) var reviewsLoaded = false

    let orderId: String
    private let repository: AppRepository

    init(orderId: String, repository: AppRepository) {
        self.orderId = orderId
        self.repository = repository
    }

    var order: Order? {
        if case .loaded(let order) = state { return order }
        return nil
    }

    func load() async {
        guard case .idle = state else { return }
        state = .loading
        do {
            let order = try await repository.orders.getOrderById(orderId)
            state = .loaded(order)
            // Only picked-up orders can be reviewed. Lookups are non-fatal:
            // a failure must not hide the order.
            if order.status == .pickedUp {
                await loadReviews(for: order)
            }
        } catch is CancellationError {
            state = .idle
        } catch {
            state = .error(message: error.localizedDescription)
        }
    }

    func refresh() async {
        state = .idle
        await load()
    }

    /// Re-fetch the student's reviews after the composer saves, so the rate /
    /// edit affordances and the outlet card reflect the new row immediately.
    func refreshReviews() async {
        guard let order, order.status == .pickedUp else { return }
        await loadReviews(for: order)
    }

    private func loadReviews(for order: Order) async {
        var found: [String: FoodReview] = [:]
        for item in order.items {
            // `try?` flattens the optional result: nil means "no review yet"
            // or a failed lookup — both render the same "Rate this food" CTA.
            if let review = try? await repository.reviews.getFoodReview(orderItemId: item.id) {
                found[item.id] = review
            }
        }
        itemReviews = found
        outletReview = try? await repository.reviews.getOutletReview(orderId: order.id)
        reviewsLoaded = true
    }

    /// Apply a realtime status update to the loaded order.
    func applyStatus(_ status: OrderStatus) {
        guard case .loaded(let order) = state, order.status != status else { return }
        Task {
            // Re-fetch for full consistency (timestamps, payment state).
            if let updated = try? await repository.orders.getOrderById(orderId) {
                state = .loaded(updated)
                if updated.status == .pickedUp {
                    await loadReviews(for: updated)
                }
            }
        }
    }

    /// Student cancel (PLACED/CREATED — enforced again server-side).
    func cancel(reason: String = "Cancelled by user") async -> Bool {
        guard !isCancelling else { return false }
        isCancelling = true
        cancelError = nil
        defer { isCancelling = false }
        do {
            state = .loaded(try await repository.orders.cancelOrder(orderId: orderId, reason: reason))
            return true
        } catch is CancellationError {
            return false
        } catch {
            cancelError = error.localizedDescription
            return false
        }
    }
}
