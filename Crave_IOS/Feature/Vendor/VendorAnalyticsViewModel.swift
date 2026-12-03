import Foundation
import Observation

/// Vendor analytics from real orders (mirrors Android VendorAnalyticsScreen):
/// revenue + completed count over PICKED_UP orders, top-5 items by quantity.
@MainActor
@Observable
final class VendorAnalyticsViewModel {
    enum Timeframe: String, CaseIterable, Identifiable {
        case today = "Today"
        case week = "7 Days"
        case month = "30 Days"
        case all = "All Time"
        var id: String { rawValue }
    }

    struct TopItem: Identifiable, Equatable {
        let name: String
        var id: String { name }
        let sold: Int
    }

    struct Metrics: Equatable {
        let totalRevenue: Double
        let completedOrders: Int
        let averageOrderValue: Double
        let cancelledOrRejected: Int
        let topItems: [TopItem]
    }

    enum State {
        case idle
        case loading
        case loaded(Metrics)
        case error(message: String)
    }

    private(set) var state: State = .idle
    private var allOrders: [Order] = []
    var timeframe: Timeframe = .all {
        didSet { recompute() }
    }
    private let repository: OrderRepository

    init(repository: OrderRepository) {
        self.repository = repository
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
        do {
            allOrders = try await repository.getVendorOrders(status: nil)
            recompute()
        } catch is CancellationError {
            if case .loading = state { state = .idle }
        } catch {
            if case .loaded = state {
                print("⚠️ [VendorAnalytics] refresh failed: \(error)")
            } else {
                state = .error(message: error.localizedDescription)
            }
        }
    }

    private func recompute() {
        let filtered = filterOrders(allOrders, for: timeframe)
        let completed = filtered.filter { $0.status == .pickedUp }
        let cancelled = filtered.filter { $0.status == .cancelled || $0.status == .rejected }.count
        let revenue = completed.reduce(0) { $0 + $1.total }
        let aov = completed.isEmpty ? 0 : revenue / Double(completed.count)

        var counts: [String: Int] = [:]
        for order in completed {
            for item in order.items {
                counts[item.foodName, default: 0] += item.quantity
            }
        }
        let top = counts.map { TopItem(name: $0.key, sold: $0.value) }
            .sorted { $0.sold > $1.sold }
            .prefix(5)
            .map { $0 }

        state = .loaded(Metrics(
            totalRevenue: revenue,
            completedOrders: completed.count,
            averageOrderValue: aov,
            cancelledOrRejected: cancelled,
            topItems: top
        ))
    }

    private func filterOrders(_ orders: [Order], for timeframe: Timeframe) -> [Order] {
        guard timeframe != .all else { return orders }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Kolkata") ?? .current
        let now = Date()
        let cutoff: Date
        switch timeframe {
        case .today: cutoff = cal.startOfDay(for: now)
        case .week: cutoff = cal.date(byAdding: .day, value: -7, to: now) ?? now
        case .month: cutoff = cal.date(byAdding: .day, value: -30, to: now) ?? now
        case .all: return orders
        }
        return orders.filter { order in
            guard let dt = parseIsoDate(order.createdAt) else { return true }
            return dt >= cutoff
        }
    }

    private func parseIsoDate(_ raw: String) -> Date? {
        let f1 = ISO8601DateFormatter()
        f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f1.date(from: raw) { return d }
        let f2 = ISO8601DateFormatter()
        f2.formatOptions = [.withInternetDateTime]
        return f2.date(from: raw)
    }
}
