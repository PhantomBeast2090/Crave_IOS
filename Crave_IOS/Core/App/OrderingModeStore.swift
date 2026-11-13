import Foundation
import Observation

/// Persistent ordering-mode preference and hostel address.
///
/// Android stores these in DataStore (`OrderingModeRepositoryImpl`), so the
/// choice survives Home → Outlet → Cart → Checkout. iOS uses `UserDefaults`
/// instead of SwiftData: this is a device preference, not user data, and it
/// must be readable before any repository is built.
///
/// No backend sync exists on either platform (see `OrderingMode.swift`).
@MainActor
@Observable
final class OrderingModeStore {
    private enum Keys {
        static let mode = "crave.orderingMode"
        static let hostel = "crave.hostelAddress.hostel"
        static let block = "crave.hostelAddress.block"
        static let room = "crave.hostelAddress.room"
        static let notes = "crave.hostelAddress.notes"
    }

    /// Pickup is the default (Android `OrderingModeRepositoryImpl`).
    private(set) var mode: OrderingMode
    private(set) var hostelAddress: HostelAddress

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.mode = OrderingMode(rawValue: defaults.string(forKey: Keys.mode) ?? "") ?? .pickup
        self.hostelAddress = HostelAddress(
            hostel: defaults.string(forKey: Keys.hostel) ?? "",
            block: defaults.string(forKey: Keys.block) ?? "",
            room: defaults.string(forKey: Keys.room) ?? "",
            notes: defaults.string(forKey: Keys.notes) ?? ""
        )
    }

    func setMode(_ newMode: OrderingMode) {
        guard newMode != mode else { return }
        mode = newMode
        defaults.set(newMode.rawValue, forKey: Keys.mode)
    }

    func setHostelAddress(_ address: HostelAddress) {
        let normalised = address.trimmed()
        hostelAddress = normalised
        defaults.set(normalised.hostel, forKey: Keys.hostel)
        defaults.set(normalised.block, forKey: Keys.block)
        defaults.set(normalised.room, forKey: Keys.room)
        defaults.set(normalised.notes, forKey: Keys.notes)
    }
}
