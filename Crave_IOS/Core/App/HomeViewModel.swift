import Foundation
import Observation

@MainActor
@Observable
final class HomeViewModel {
    enum State: Equatable {
        case idle
        case loading
        case loaded(outlets: [Outlet], categories: [FoodCategory])
        case error(message: String)
    }
    
    private(set) var state: State = .idle
    private(set) var popularItems: [FoodItem] = []
    private(set) var activeOrder: Order?
    private let repository: AppRepository

    init(repository: AppRepository) {
        self.repository = repository
    }

    func load() async {
        guard case .idle = state else { return }
        state = .loading

        do {
            async let outlets = repository.outlets.refreshOutlets()
            async let categories = repository.food.getCategories()
            async let popular = fetchPopularBestEffort()
            async let active = fetchActiveOrderBestEffort()

            let (outletsResult, categoriesResult) = try await (outlets, categories)
            popularItems = await popular
            activeOrder = await active
            state = .loaded(outlets: outletsResult, categories: categoriesResult)
        } catch is CancellationError {
            // Task was cancelled (e.g. view re-rendered mid-load).
            // Reset so a retry can run; never surface this as an error.
            state = .idle
        } catch {
            state = .error(message: error.localizedDescription)
        }
    }

    func refresh() async {
        state = .idle
        await load()
    }

    private func fetchPopularBestEffort() async -> [FoodItem] {
        do {
            let items = try await repository.food.getPopularFood()
            if !items.isEmpty {
                return Array(items.filter { $0.isAvailable }.prefix(8))
            }
            let all = try await repository.food.getAllFood()
            return Array(all.filter { $0.isAvailable }.prefix(8))
        } catch {
            return popularItems
        }
    }

    private func fetchActiveOrderBestEffort() async -> Order? {
        do {
            let orders = try await repository.orders.refreshOrders()
            return orders.first { $0.status.isActive }
        } catch {
            return activeOrder
        }
    }
}
