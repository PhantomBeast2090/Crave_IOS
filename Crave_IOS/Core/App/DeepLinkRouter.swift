import Foundation

/// Deep link destination parser mirroring Android `NavGraph.kt` routes
/// (`gag://orders/{orderId}` and `gag://tickets/{ticketId}`).
nonisolated enum DeepLinkRoute: Equatable, Hashable, Sendable, Identifiable {
    case order(String)
    case ticket(String)

    var id: String {
        switch self {
        case .order(let id): return "order-\(id)"
        case .ticket(let id): return "ticket-\(id)"
        }
    }

    static func parse(_ url: URL) -> DeepLinkRoute? {
        guard let scheme = url.scheme?.lowercased(), scheme == "gag" else { return nil }
        guard let host = url.host?.lowercased() else { return nil }
        let components = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        guard let targetId = components.first, !targetId.isEmpty else { return nil }

        switch host {
        case "orders", "order":
            return .order(targetId)
        case "tickets", "ticket":
            return .ticket(targetId)
        default:
            return nil
        }
    }
}
