import Foundation

/// A food outlet / canteen (street-market stall in Crave's UI).
nonisolated struct Outlet: Sendable, Hashable, Identifiable {
    let id: String
    let name: String
    let description: String
    let imageUrl: String?
    let location: OutletLocation
    let isOpen: Bool
    let operatingHours: OperatingHours
    let currentQueueSize: Int
    let estimatedWaitMinutes: Int
    let categories: [String]
    let rating: Double
    let totalReviews: Int
    let vendorId: String
    let isActive: Bool
    let phone: String?

    // Optional Campus Street Market metadata (migration 017, safely nil when absent).
    let campusZone: String?
    let stallTagline: String?
    let stallAccent: String?
    let mapX: Double?
    let mapY: Double?

    init(
        id: String,
        name: String,
        description: String,
        imageUrl: String?,
        location: OutletLocation,
        isOpen: Bool,
        operatingHours: OperatingHours,
        currentQueueSize: Int,
        estimatedWaitMinutes: Int,
        categories: [String],
        rating: Double,
        totalReviews: Int,
        vendorId: String,
        isActive: Bool,
        phone: String?,
        campusZone: String? = nil,
        stallTagline: String? = nil,
        stallAccent: String? = nil,
        mapX: Double? = nil,
        mapY: Double? = nil
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.imageUrl = imageUrl
        self.location = location
        self.isOpen = isOpen
        self.operatingHours = operatingHours
        self.currentQueueSize = currentQueueSize
        self.estimatedWaitMinutes = estimatedWaitMinutes
        self.categories = categories
        self.rating = rating
        self.totalReviews = totalReviews
        self.vendorId = vendorId
        self.isActive = isActive
        self.phone = phone
        self.campusZone = campusZone
        self.stallTagline = stallTagline
        self.stallAccent = stallAccent
        self.mapX = mapX
        self.mapY = mapY
    }

    var queueLevel: QueueLevel { QueueLevel.fromQueueSize(currentQueueSize) }

    /// Concise campus zone display label derived from `campusZone` or `location.building`.
    var displayZone: String {
        if let campusZone, !campusZone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return campusZone
        }
        let b = location.building.trimmingCharacters(in: .whitespacesAndNewlines)
        return b.isEmpty ? "SRM KTR Campus" : b
    }
}

nonisolated struct OutletLocation: Sendable, Hashable {
    let building: String
    let floor: String
    let description: String
    let latitude: Double?
    let longitude: Double?
}

nonisolated struct OperatingHours: Sendable, Hashable {
    /// "08:00"
    let openTime: String
    /// "22:00"
    let closeTime: String
    /// ["Mon", "Tue", ...]
    let daysOpen: [String]
}

/// Queue level derived from queue size.
nonisolated enum QueueLevel: String, Sendable, Hashable {
    case low, moderate, high, veryHigh

    static func fromQueueSize(_ size: Int) -> QueueLevel {
        switch size {
        case ...5: return .low
        case 6...15: return .moderate
        case 16...30: return .high
        default: return .veryHigh
        }
    }

    var label: String {
        switch self {
        case .low: return "Low"
        case .moderate: return "Moderate"
        case .high: return "High"
        case .veryHigh: return "Very High"
        }
    }
}
