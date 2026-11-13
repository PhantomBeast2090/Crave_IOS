import Foundation

/// Whether the student is ordering for hostel delivery or outlet pickup.
/// Mirrors Android's `OrderingMode` (`OrderingModeRepository.kt`).
///
/// This is a client-only preference: the live backend has no delivery mode or
/// hostel address columns, and `place_order` accepts only
/// `(p_cart_id, p_pickup_slot_id, p_payment_method)` (verified against the live
/// PostgREST schema cache). Android persists the same preference in DataStore
/// and never transmits it, so iOS keeps it on-device too.
nonisolated enum OrderingMode: String, Sendable, CaseIterable, Identifiable {
    case pickup = "PICKUP"
    case delivery = "DELIVERY"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pickup: return "Pickup"
        case .delivery: return "Delivery"
        }
    }

    var systemImage: String {
        switch self {
        case .pickup: return "bag"
        case .delivery: return "scooter"
        }
    }
}

/// Hostel delivery address captured on-device. Mirrors Android's
/// `HostelAddress` (`OrderingModeRepository.kt`) including its formatting:
/// hostel + block + room are required, notes are optional.
nonisolated struct HostelAddress: Sendable, Equatable {
    var hostel: String
    var block: String
    var room: String
    var notes: String

    init(
        hostel: String = "",
        block: String = "",
        room: String = "",
        notes: String = ""
    ) {
        self.hostel = hostel
        self.block = block
        self.room = room
        self.notes = notes
    }

    /// Trimmed values, so whitespace-only input never counts as a complete
    /// address and summaries never render stray spaces.
    private var cleaned: (hostel: String, block: String, room: String, notes: String) {
        (
            hostel.trimmingCharacters(in: .whitespacesAndNewlines),
            block.trimmingCharacters(in: .whitespacesAndNewlines),
            room.trimmingCharacters(in: .whitespacesAndNewlines),
            notes.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    /// Android: hostel, block and room are required; notes are optional.
    var isComplete: Bool {
        let value = cleaned
        return !value.hostel.isEmpty && !value.block.isEmpty && !value.room.isEmpty
    }

    /// Human-readable one-liner used in UI summaries.
    /// Android: `"$hostel • $block • Room $room"` (empty when incomplete).
    var displaySummary: String {
        guard isComplete else { return "" }
        let value = cleaned
        return "\(value.hostel) • \(value.block) • Room \(value.room)"
    }

    /// Delivery instructions in Android's exact format:
    /// `"DELIVERY: <hostel>, <block>, Room <room>[. Note: <notes>]"`.
    func deliveryInstructions() -> String {
        guard isComplete else { return "" }
        let value = cleaned
        let base = "DELIVERY: \(value.hostel), \(value.block), Room \(value.room)"
        return value.notes.isEmpty ? base : "\(base). Note: \(value.notes)"
    }

    /// Checkout composition (Android `CheckoutViewModel.placeOrder`):
    /// delivery instructions first, then the free-text note joined by `" | "`.
    /// Pickup orders simply use the free-text note.
    func combinedInstructions(with specialInstructions: String) -> String {
        let base = deliveryInstructions()
        let extra = specialInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.isEmpty { return extra }
        return extra.isEmpty ? base : "\(base) | \(extra)"
    }

    /// Normalised copy for persistence (Android trims before saving).
    func trimmed() -> HostelAddress {
        let value = cleaned
        return HostelAddress(
            hostel: value.hostel,
            block: value.block,
            room: value.room,
            notes: value.notes
        )
    }
}
