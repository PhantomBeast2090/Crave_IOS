import Foundation
import Observation

@MainActor
@Observable
final class OutletDetailViewModel {
    enum State: Equatable {
        case idle
        case loading
        case loaded(outlet: Outlet, menu: [FoodItem])
        case error(message: String)
    }
    
    private(set) var state: State = .idle
    /// Inline reviews section (Android loads the first 5 on outlet detail).
    private(set) var reviewsState: ReviewsState = .idle
    private let repository: AppRepository
    let outletId: String

    static let reviewLimit = 5

    init(outletId: String, repository: AppRepository) {
        self.outletId = outletId
        self.repository = repository
    }
    
    func load() async {
        guard case .idle = state else { return }
        state = .loading
        
        do {
            async let outlet = repository.outlets.getOutletById(outletId)
            async let menu = repository.food.getMenuByOutlet(outletId)
            
            let (outletResult, menuResult) = try await (outlet, menu)
            state = .loaded(outlet: outletResult, menu: menuResult)
            // Non-fatal: the menu is already visible while reviews load.
            await loadReviews()
        } catch is CancellationError {
            // Task was cancelled (e.g. view re-rendered mid-load).
            // Reset so a retry can run; never surface this as an error.
            state = .idle
        } catch {
            state = .error(message: error.localizedDescription)
        }
    }

    /// Visible reviews only — the RPC filters `is_visible` server-side.
    func loadReviews() async {
        reviewsState = .loading
        do {
            let page = try await repository.reviews.getOutletReviews(
                outletId: outletId,
                limit: Self.reviewLimit,
                offset: 0
            )
            reviewsState = .loaded(page.reviews.map(\.display))
        } catch is CancellationError {
            reviewsState = .idle
        } catch {
            reviewsState = .error(message: "Failed to load reviews.")
        }
    }
    
    func refresh() async {
        state = .idle
        await load()
    }
}
