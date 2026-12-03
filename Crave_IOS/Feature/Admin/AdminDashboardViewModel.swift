import Foundation
import Observation

@MainActor
@Observable
final class AdminDashboardViewModel {
    enum State {
        case idle
        case loading
        case loaded(analytics: ManagementAnalytics, outlets: [Outlet])
        case error(message: String)
    }

    private(set) var state: State = .idle
    private(set) var pendingVendorCount: Int = 0
    private(set) var togglingOutletId: String?
    private(set) var actionError: String?

    private let repository: AppRepository

    init(repository: AppRepository) {
        self.repository = repository
    }

    var analytics: ManagementAnalytics? {
        if case .loaded(let analytics, _) = state { return analytics }
        return nil
    }

    var outlets: [Outlet] {
        if case .loaded(_, let outlets) = state { return outlets }
        return []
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
            async let analyticsTask = repository.management.getAnalytics()
            async let outletsTask = repository.outlets.refreshAllOutlets()
            async let vendorsTask = fetchPendingVendorCountBestEffort()
            let (analyticsResult, outletsResult) = try await (analyticsTask, outletsTask)
            pendingVendorCount = await vendorsTask
            state = .loaded(analytics: analyticsResult, outlets: outletsResult)
        } catch is CancellationError {
            if case .loading = state { state = .idle }
        } catch {
            if analytics == nil {
                state = .error(message: error.localizedDescription)
            } else {
                actionError = error.localizedDescription
            }
        }
    }

    private func fetchPendingVendorCountBestEffort() async -> Int {
        do {
            let vendors = try await repository.management.getVendors()
            return vendors.filter { $0.role == .pendingVendor }.count
        } catch {
            return pendingVendorCount
        }
    }

    func toggleOutlet(_ outlet: Outlet, isOpen: Bool) async {
        guard togglingOutletId == nil else { return }
        togglingOutletId = outlet.id
        actionError = nil
        defer { togglingOutletId = nil }
        do {
            try await repository.management.toggleOutletStatus(outletId: outlet.id, isOpen: isOpen)
            await fetch()
        } catch is CancellationError {
        } catch {
            actionError = error.localizedDescription
        }
    }
}
