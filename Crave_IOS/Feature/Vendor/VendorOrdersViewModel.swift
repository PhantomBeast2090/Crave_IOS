import Foundation
import Observation

@MainActor
@Observable
final class VendorOrdersViewModel {
    enum State {
        case idle
        case loading
        case loaded([Order])
        case error(message: String)
    }

    enum StatusFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case placed = "Placed"
        case accepted = "Accepted"
        case preparing = "Preparing"
        case ready = "Ready"
        case pickedUp = "Picked Up"
        case cancelled = "Cancelled"
        var id: String { rawValue }
    }

    private(set) var state: State = .idle
    private(set) var refreshError: String?
    var filter: StatusFilter = .all
    private let repository: OrderRepository

    init(repository: OrderRepository) {
        self.repository = repository
    }

    var orders: [Order] {
        if case .loaded(let orders) = state { return orders }
        return []
    }

    var filteredOrders: [Order] {
        switch filter {
        case .all: return orders
        case .placed: return orders.filter { $0.status == .placed }
        case .accepted: return orders.filter { $0.status == .accepted }
        case .preparing: return orders.filter { $0.status == .preparing }
        case .ready: return orders.filter { $0.status == .ready }
        case .pickedUp: return orders.filter { $0.status == .pickedUp }
        case .cancelled: return orders.filter { $0.status == .cancelled || $0.status == .rejected || $0.status == .expired }
        }
    }

    func load() async {
        guard case .idle = state else { return }
        state = .loading
        await fetch()
    }

    func refresh() async {
        await fetch()
    }

    private func fetch() async {
        refreshError = nil
        do {
            state = .loaded(try await repository.getVendorOrders(status: nil))
        } catch is CancellationError {
            if case .loading = state { state = .idle }
        } catch {
            if orders.isEmpty {
                state = .error(message: error.localizedDescription)
            } else {
                refreshError = error.localizedDescription
            }
        }
    }
}
