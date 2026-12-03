import SwiftUI

/// Status pill used across order lists, details, and tracking (`CraveStateBadge` parity).
struct OrderStatusBadge: View {
    let status: OrderStatus

    var body: some View {
        CraveStateBadge(text: status.displayName, tint: statusColor)
    }

    private var statusColor: Color {
        switch status {
        case .created: return GagColors.statusCreated
        case .placed: return GagColors.statusPlaced
        case .accepted: return GagColors.statusAccepted
        case .preparing: return GagColors.statusPreparing
        case .ready: return GagColors.statusReady
        case .pickedUp: return GagColors.statusPickedUp
        case .cancelled: return GagColors.statusCancelled
        case .rejected: return GagColors.statusRejected
        case .expired: return GagColors.statusExpired
        case .refunded: return GagColors.statusRefunded
        }
    }
}
