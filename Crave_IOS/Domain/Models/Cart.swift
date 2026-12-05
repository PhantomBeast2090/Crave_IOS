import Foundation

/// One cart holds items from exactly one outlet (Android parity: the backend
/// enforces `enforce_cart_single_outlet`, and adding a dish from another
/// outlet requires the user to confirm clearing the current cart).
/// Outlet-scoped partition inside a unified multi-outlet cart.
nonisolated struct CartOutletSection: Sendable, Hashable, Identifiable {
    let outletId: String
    let outletName: String
    var items: [CartItem]
    var subtotal: Double
    var tax: Double
    var total: Double
    var estimatedPrepMinutes: Int
    var isOutletOpen: Bool

    var id: String { outletId }
    var totalItems: Int { items.reduce(0) { $0 + $1.quantity } }
    var hasUnavailableItems: Bool { !isOutletOpen || items.contains { !$0.isAvailable } }

    init(
        outletId: String,
        outletName: String,
        items: [CartItem],
        subtotal: Double,
        tax: Double,
        total: Double,
        estimatedPrepMinutes: Int,
        isOutletOpen: Bool = true
    ) {
        self.outletId = outletId
        self.outletName = outletName
        self.items = items
        self.subtotal = subtotal
        self.tax = tax
        self.total = total
        self.estimatedPrepMinutes = estimatedPrepMinutes
        self.isOutletOpen = isOutletOpen
    }
}

nonisolated struct Cart: Sendable, Hashable {
    let outletId: String
    let outletName: String
    var items: [CartItem]
    var subtotal: Double
    var tax: Double
    var total: Double
    var estimatedPrepMinutes: Int
    var sections: [CartOutletSection]

    var isEmpty: Bool { items.isEmpty }
    var totalItems: Int { items.reduce(0) { $0 + $1.quantity } }
    var isMultiOutlet: Bool { sections.count > 1 }
    var outletCount: Int { sections.isEmpty ? (items.isEmpty ? 0 : 1) : sections.count }
    var hasUnavailableItems: Bool {
        sections.contains(where: \.hasUnavailableItems) || items.contains { !$0.isAvailable }
    }

    init(
        outletId: String,
        outletName: String,
        items: [CartItem],
        subtotal: Double,
        tax: Double,
        total: Double,
        estimatedPrepMinutes: Int,
        sections: [CartOutletSection]? = nil
    ) {
        self.outletId = outletId
        self.outletName = outletName
        self.items = items
        self.subtotal = subtotal
        self.tax = tax
        self.total = total
        self.estimatedPrepMinutes = estimatedPrepMinutes
        if let sections {
            self.sections = sections
        } else if !items.isEmpty {
            self.sections = [
                CartOutletSection(
                    outletId: outletId,
                    outletName: outletName,
                    items: items,
                    subtotal: subtotal,
                    tax: tax,
                    total: total,
                    estimatedPrepMinutes: estimatedPrepMinutes
                )
            ]
        } else {
            self.sections = []
        }
    }
}

nonisolated struct CartItem: Sendable, Hashable, Identifiable {
    let id: String
    let foodItemId: String
    let foodName: String
    let foodImageUrl: String?
    let outletId: String
    var outletName: String = ""
    let price: Double
    var quantity: Int
    var selectedCustomizations: [SelectedCustomization]
    let isVeg: Bool
    let specialInstructions: String?
    var isAvailable: Bool = true

    /// Unit price including customization extras, times quantity.
    var itemTotal: Double {
        (price + selectedCustomizations.reduce(0) { $0 + $1.extraPrice }) * Double(quantity)
    }
}

nonisolated struct SelectedCustomization: Sendable, Hashable, Identifiable, Codable {
    let customizationId: String
    let customizationName: String
    let optionId: String
    let optionName: String
    let extraPrice: Double

    var id: String { "\(customizationId)-\(optionId)" }
}

/// One user intent to add a dish. Kept as a value so the conflict prompt can
/// hold the request while the user decides to clear the cart or cancel.
nonisolated struct CartAddRequest: Sendable, Hashable {
    let foodItem: FoodItem
    let outletName: String
    let quantity: Int
    let customizations: [SelectedCustomization]
    let specialInstructions: String?

    init(
        foodItem: FoodItem,
        outletName: String,
        quantity: Int = 1,
        customizations: [SelectedCustomization] = [],
        specialInstructions: String? = nil
    ) {
        self.foodItem = foodItem
        self.outletName = outletName
        self.quantity = quantity
        self.customizations = customizations
        self.specialInstructions = specialInstructions
    }
}
