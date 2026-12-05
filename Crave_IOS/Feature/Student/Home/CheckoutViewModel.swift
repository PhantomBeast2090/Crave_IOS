import Foundation
import Observation

/// Unified checkout state machine supporting both single-outlet and multi-outlet
/// campus marketplace trays.
///
/// The backend remains authoritative for item pricing, discount/reward rules,
/// tax, slot holds (`reserve_pickup_slots`), atomic order creation
/// (`place_orders_batch_v2` / `place_order`), and Razorpay verification.
/// The cart is cleared ONLY after server-side payment verification succeeds
/// (or immediately for PAY_AT_COUNTER); failed/cancelled payments leave orders
/// and cart items untouched.
@MainActor
@Observable
final class CheckoutViewModel {
    enum SlotsState: Equatable {
        case idle
        case loading
        case loaded([PickupSlot])
        case empty
        case error(message: String)

        static func == (lhs: SlotsState, rhs: SlotsState) -> Bool {
            switch (lhs, rhs) {
            case (.idle, .idle), (.loading, .loading), (.empty, .empty): return true
            case (.loaded(let a), .loaded(let b)): return a == b
            case (.error(let a), .error(let b)): return a == b
            default: return false
            }
        }
    }

    struct OutletSlotSelectionState: Equatable {
        var selectedDate: String
        var slotsState: SlotsState = .idle
        var slots: [PickupSlot] = []
        var selectedSlot: PickupSlot?
    }

    enum FlowState: Equatable {
        case idle
        case placing
        case awaitingPayment(order: Order)
        case verifying(order: Order)
        case success(order: Order)
        case paymentCancelled(orderId: String)
        case error(message: String)

        static func == (lhs: FlowState, rhs: FlowState) -> Bool {
            switch (lhs, rhs) {
            case (.idle, .idle), (.placing, .placing): return true
            case (.awaitingPayment(let a), .awaitingPayment(let b)): return a.id == b.id
            case (.verifying(let a), .verifying(let b)): return a.id == b.id
            case (.success(let a), .success(let b)): return a.id == b.id
            case (.paymentCancelled(let a), .paymentCancelled(let b)): return a == b
            case (.error(let a), .error(let b)): return a == b
            default: return false
            }
        }
    }

    /// One of the four pre-order dates Android offers (today + 3).
    nonisolated struct PickupDateOption: Sendable, Hashable, Identifiable {
        /// "yyyy-MM-dd" in IST.
        let value: String
        /// "Today" / "Tomorrow" / "Tue, Nov 4".
        let label: String
        var id: String { value }
    }

    // MARK: - Slot state (primary convenience + multi-outlet map)

    private(set) var availableDates: [PickupDateOption]
    private(set) var selectedDate: String
    private(set) var slotsState: SlotsState = .idle
    private(set) var slots: [PickupSlot] = []
    private(set) var selectedSlot: PickupSlot?
    private(set) var outletSlots: [String: OutletSlotSelectionState] = [:]

    // MARK: - Flow & Reward state

    private(set) var flowState: FlowState = .idle
    private(set) var completedCheckoutGroup: CheckoutGroup?
    var paymentMethod: PaymentMethod = .online
    let appliedRewardRuleId: String?
    let estimatedDiscount: Double

    // MARK: - Delivery context

    private(set) var orderingMode: OrderingMode
    private(set) var hostelAddress: HostelAddress
    var specialInstructions = ""

    let cart: Cart
    private let repository: AppRepository
    private let sheet: any PaymentSheetProvider
    private let userEmail: String?
    private var userPhone: String?
    private let now: @Sendable () -> Date

    private static let sheetTimeout: Duration = .seconds(300)
    private let slotTimeout: Duration
    private var sheetTimeoutTask: Task<Void, Never>?

    private var pendingOrderId: String?
    private var pendingGroup: CheckoutGroup?
    private var pendingVerification: (order: Order, request: PaymentVerificationRequest)?
    private var pendingGroupVerification: (group: CheckoutGroup, request: GroupPaymentVerificationRequest)?
    private var batchSessionId = UUID().uuidString
    private var loggedAbandonment = false

    nonisolated static let istTimeZone = TimeZone(identifier: "Asia/Kolkata") ?? .current

    private var primaryOutletId: String {
        cart.sections.first?.outletId ?? cart.outletId
    }

    init(
        cart: Cart,
        repository: AppRepository,
        userEmail: String? = nil,
        userPhone: String? = nil,
        sheet: (any PaymentSheetProvider)? = nil,
        now: @escaping @Sendable () -> Date = { Date() },
        slotTimeout: Duration = .seconds(15),
        orderingMode: OrderingMode = .pickup,
        hostelAddress: HostelAddress = HostelAddress(),
        appliedRewardRuleId: String? = nil,
        estimatedDiscount: Double = 0
    ) {
        self.cart = cart
        self.repository = repository
        self.userEmail = userEmail
        self.userPhone = userPhone
        self.sheet = sheet ?? RazorpayService.shared
        self.now = now
        self.slotTimeout = slotTimeout
        self.orderingMode = orderingMode
        self.hostelAddress = hostelAddress
        self.appliedRewardRuleId = appliedRewardRuleId
        self.estimatedDiscount = estimatedDiscount

        let dates = Self.dateOptions(now: now())
        let defaultDate = dates.first?.value ?? Self.isoDate(now(), timeZone: Self.istTimeZone)
        self.availableDates = dates
        self.selectedDate = defaultDate

        var initialSlots: [String: OutletSlotSelectionState] = [:]
        for section in cart.sections {
            initialSlots[section.outletId] = OutletSlotSelectionState(selectedDate: defaultDate)
        }
        if initialSlots.isEmpty && !cart.outletId.isEmpty {
            initialSlots[cart.outletId] = OutletSlotSelectionState(selectedDate: defaultDate)
        }
        self.outletSlots = initialSlots
    }

    // MARK: - Delivery & Summary Helpers

    var isDelivery: Bool { orderingMode == .delivery }
    var needsHostelAddress: Bool { isDelivery && !hostelAddress.isComplete }

    var combinedInstructions: String {
        guard isDelivery else {
            return specialInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return hostelAddress.combinedInstructions(with: specialInstructions)
    }

    var estimatedPayableTotal: Double {
        max(0, cart.subtotal - estimatedDiscount) + cart.tax
    }

    var allOutletsHaveValidSlots: Bool {
        let requiredIds = cart.sections.isEmpty ? (cart.outletId.isEmpty ? [] : [cart.outletId]) : cart.sections.map(\.outletId)
        guard !requiredIds.isEmpty else { return false }
        for outletId in requiredIds {
            guard let state = outletSlots[outletId],
                  let slot = state.selectedSlot,
                  slot.date == state.selectedDate else {
                return false
            }
        }
        return true
    }

    var placeOrderButtonTitle: String {
        if cart.hasUnavailableItems { return "Items Unavailable" }
        if needsHostelAddress { return "Add Hostel Address" }
        if !allOutletsHaveValidSlots {
            return cart.isMultiOutlet ? "Select Slots for All Stalls" : "Select a Pickup Slot"
        }
        return "Place Order"
    }

    func updateOrderingMode(_ mode: OrderingMode) { orderingMode = mode }
    func updateHostelAddress(_ address: HostelAddress) { hostelAddress = address }
    func updateUserPhone(_ phone: String?) { userPhone = phone }

    var isPendingVerification: Bool {
        pendingVerification != nil || pendingGroupVerification != nil
    }

    var pendingVerificationOrderId: String? {
        pendingVerification?.order.id ?? pendingGroupVerification?.group.orders.first?.id
    }

    var canPlaceOrder: Bool {
        guard !cart.isEmpty, !cart.hasUnavailableItems else { return false }
        guard !needsHostelAddress, allOutletsHaveValidSlots else { return false }
        switch flowState {
        case .placing, .verifying, .awaitingPayment: return false
        default: return true
        }
    }

    func state(forOutlet outletId: String) -> OutletSlotSelectionState {
        outletSlots[outletId] ?? OutletSlotSelectionState(selectedDate: selectedDate)
    }

    // MARK: - Dates & slots (4 days, IST filtering, stale-response guard)

    nonisolated static func dateOptions(
        now: Date,
        timeZone: TimeZone = istTimeZone
    ) -> [PickupDateOption] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let today = calendar.startOfDay(for: now)

        let iso = DateFormatter()
        iso.calendar = calendar
        iso.timeZone = timeZone
        iso.locale = Locale(identifier: "en_US_POSIX")
        iso.dateFormat = "yyyy-MM-dd"

        let weekday = DateFormatter()
        weekday.calendar = calendar
        weekday.timeZone = timeZone
        weekday.locale = Locale(identifier: "en_US_POSIX")
        weekday.dateFormat = "EEE, MMM d"

        return (0..<4).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: today) else { return nil }
            let label: String
            switch offset {
            case 0: label = "Today"
            case 1: label = "Tomorrow"
            default: label = weekday.string(from: date)
            }
            return PickupDateOption(value: iso.string(from: date), label: label)
        }
    }

    nonisolated static func isoDate(_ date: Date, timeZone: TimeZone = istTimeZone) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    nonisolated static func startMinutes(_ raw: String) -> Int? {
        let head = raw.trimmingCharacters(in: .whitespaces)
            .prefix { $0.isNumber || $0 == ":" }
        let parts = head.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count >= 2,
              let hour = Int(parts[0]),
              let minute = Int(parts[1]),
              (0..<24).contains(hour),
              (0..<60).contains(minute) else { return nil }
        return hour * 60 + minute
    }

    nonisolated static func istMinutes(_ date: Date, timeZone: TimeZone = istTimeZone) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    nonisolated static func validSlots(
        _ slots: [PickupSlot],
        date: String,
        now: Date
    ) -> [PickupSlot] {
        guard date == isoDate(now) else { return slots }
        let cutoff = istMinutes(now)
        return slots.filter { slot in
            guard let start = startMinutes(slot.startTime) else { return false }
            return start > cutoff
        }
    }

    nonisolated static func defaultSlot(
        in slots: [PickupSlot],
        date: String,
        now: Date,
        leadMinutes: Int = 15
    ) -> PickupSlot? {
        let cutoff = date == isoDate(now) ? istMinutes(now) + leadMinutes : Int.min
        return slots
            .filter { $0.status != .full }
            .filter { (startMinutes($0.startTime) ?? Int.max) >= cutoff }
            .min { (startMinutes($0.startTime) ?? Int.max) < (startMinutes($1.startTime) ?? Int.max) }
    }

    // Single-outlet convenience methods (also update primary outlet entry)
    func loadSlots() async {
        await loadSlots(forOutlet: primaryOutletId)
    }

    func retrySlots() async {
        await retrySlots(forOutlet: primaryOutletId)
    }

    func selectDate(_ date: String) async {
        await selectDate(date, forOutlet: primaryOutletId)
    }

    func selectSlot(_ slot: PickupSlot) {
        selectSlot(slot, forOutlet: primaryOutletId)
    }

    // Multi-outlet slot loaders
    func loadAllSlots() async {
        let targetIds = cart.sections.isEmpty ? [cart.outletId] : cart.sections.map(\.outletId)
        await withTaskGroup(of: Void.self) { group in
            for outletId in targetIds where !outletId.isEmpty {
                group.addTask { @MainActor [weak self] in
                    await self?.loadSlots(forOutlet: outletId)
                }
            }
        }
    }

    func loadSlots(forOutlet outletId: String) async {
        var current = outletSlots[outletId] ?? OutletSlotSelectionState(selectedDate: selectedDate)
        let requested = current.selectedDate
        current.slotsState = .loading
        outletSlots[outletId] = current
        syncPrimarySlotPropertiesIfNeeded(outletId: outletId)

        let orders = repository.orders
        let timeout = slotTimeout
        do {
            let fetched = try await Self.fetchSlots(
                orders: orders,
                outletId: outletId,
                date: requested,
                timeout: timeout
            )
            guard outletSlots[outletId]?.selectedDate == requested else { return }
            let valid = Self.validSlots(fetched, date: requested, now: now())
            var next = outletSlots[outletId] ?? OutletSlotSelectionState(selectedDate: requested)
            next.slots = valid
            next.slotsState = valid.isEmpty ? .empty : .loaded(valid)
            if next.selectedSlot == nil,
               let first = Self.defaultSlot(in: valid, date: requested, now: now()) {
                next.selectedSlot = first
            }
            outletSlots[outletId] = next
        } catch is CancellationError {
            guard outletSlots[outletId]?.selectedDate == requested else { return }
            outletSlots[outletId]?.slotsState = .idle
        } catch {
            guard outletSlots[outletId]?.selectedDate == requested else { return }
            outletSlots[outletId]?.slotsState = .error(message: error.localizedDescription)
        }
        syncPrimarySlotPropertiesIfNeeded(outletId: outletId)
    }

    func retrySlots(forOutlet outletId: String) async {
        outletSlots[outletId]?.slotsState = .idle
        syncPrimarySlotPropertiesIfNeeded(outletId: outletId)
        await loadSlots(forOutlet: outletId)
    }

    func selectDate(_ date: String, forOutlet outletId: String) async {
        let existing = outletSlots[outletId] ?? OutletSlotSelectionState(selectedDate: selectedDate)
        guard date != existing.selectedDate else { return }
        outletSlots[outletId] = OutletSlotSelectionState(
            selectedDate: date,
            slotsState: .idle,
            slots: [],
            selectedSlot: nil
        )
        syncPrimarySlotPropertiesIfNeeded(outletId: outletId)
        await loadSlots(forOutlet: outletId)
    }

    func selectSlot(_ slot: PickupSlot, forOutlet outletId: String) {
        let currentDate = outletSlots[outletId]?.selectedDate ?? selectedDate
        guard slot.isSelectable, slot.date == currentDate else { return }
        var state = outletSlots[outletId] ?? OutletSlotSelectionState(selectedDate: currentDate)
        state.selectedSlot = slot
        outletSlots[outletId] = state
        syncPrimarySlotPropertiesIfNeeded(outletId: outletId)
    }

    private func syncPrimarySlotPropertiesIfNeeded(outletId: String) {
        guard outletId == primaryOutletId, let primary = outletSlots[outletId] else { return }
        selectedDate = primary.selectedDate
        slotsState = primary.slotsState
        slots = primary.slots
        selectedSlot = primary.selectedSlot
    }

    private nonisolated static func fetchSlots(
        orders: any OrderRepository,
        outletId: String,
        date: String,
        timeout: Duration
    ) async throws -> [PickupSlot] {
        try await withThrowingTaskGroup(of: [PickupSlot].self) { group in
            group.addTask {
                try await orders.getPickupSlots(outletId: outletId, date: date)
            }
            group.addTask {
                try await Task.sleep(for: timeout)
                throw AppError.message("Loading pickup slots timed out. Please try again.")
            }
            defer { group.cancelAll() }
            guard let result = try await group.next() else {
                throw AppError.message("Couldn't load pickup slots.")
            }
            return result
        }
    }

    // MARK: - Placement & Unified Payment

    func placeOrder() async {
        guard !cart.isEmpty else { return }
        if cart.hasUnavailableItems {
            flowState = .error(message: "Some items or stalls in your cart are unavailable.")
            return
        }

        // Validate every outlet slot selection matches its active date.
        let requiredIds = cart.sections.isEmpty ? [cart.outletId] : cart.sections.map(\.outletId)
        for outletId in requiredIds {
            guard let state = outletSlots[outletId], let slot = state.selectedSlot else { return }
            if slot.date != state.selectedDate {
                outletSlots[outletId]?.selectedSlot = nil
                syncPrimarySlotPropertiesIfNeeded(outletId: outletId)
                flowState = .error(message: "Please select a pickup slot for the selected date.")
                return
            }
        }

        switch flowState {
        case .idle, .error, .paymentCancelled: break
        default: return
        }

        if case .error = flowState, isPendingVerification {
            await retryVerification()
            return
        }

        if needsHostelAddress {
            flowState = .error(message: "Please add your hostel delivery address before placing the order.")
            return
        }

        if cart.isMultiOutlet || appliedRewardRuleId != nil {
            await placeMultiOutletBatchOrder()
        } else {
            await placeSingleOutletOrder()
        }
    }

    private func placeSingleOutletOrder() async {
        guard let slot = selectedSlot else { return }
        flowState = .placing
        do {
            if let stale = pendingOrderId {
                _ = try? await repository.orders.cancelOrder(
                    orderId: stale,
                    reason: "Payment retried or cancelled by user"
                )
                pendingOrderId = nil
            }

            try await repository.cart.pushToBackend()
            let cartId = try await repository.orders.backendCartId()
            let order = try await repository.orders.placeOrder(
                cartId: cartId,
                pickupSlotId: slot.id,
                paymentMethod: paymentMethod,
                specialInstructions: combinedInstructions
            )

            if paymentMethod == .payAtCounter {
                try? await repository.cart.clearCart()
                pendingOrderId = nil
                flowState = .success(order: order)
                await logCheckoutCompleted(subtotal: order.subtotal, orderCount: 1, groupId: order.checkoutGroupId)
                return
            }

            pendingOrderId = order.id
            pendingVerification = nil
            flowState = .awaitingPayment(order: order)

            let details: RazorpayOrderDetails
            do {
                details = try await repository.payments.createRazorpayOrder(orderId: order.id)
            } catch {
                flowState = .error(message: "Payment setup failed: \(error.localizedDescription)")
                return
            }

            armSheetTimeout(for: order.id)
            let sheetResult = await sheet.pay(
                keyId: details.keyId,
                amountPaise: details.amount,
                currency: details.currency,
                razorpayOrderId: details.razorpayOrderId,
                outletName: cart.outletName,
                email: userEmail,
                phone: userPhone
            )
            disarmSheetTimeout()

            switch sheetResult {
            case .success(let paymentId, let rzOrderId, let signature):
                let request = PaymentVerificationRequest(
                    orderId: order.id,
                    razorpayOrderId: rzOrderId,
                    razorpayPaymentId: paymentId,
                    razorpaySignature: signature
                )
                pendingVerification = (order, request)
                flowState = .verifying(order: order)
                try await verifySinglePayment(order: order, request: request)

            case .cancelled:
                flowState = .paymentCancelled(orderId: order.id)

            case .failed(let message):
                flowState = .error(message: message)
            }
        } catch is CancellationError {
            flowState = .idle
        } catch {
            flowState = .error(message: error.localizedDescription)
        }
    }

    private func placeMultiOutletBatchOrder() async {
        flowState = .placing
        do {
            if let staleGroup = pendingGroup {
                for staleOrder in staleGroup.orders where staleOrder.status == .created || staleOrder.status == .placed {
                    _ = try? await repository.orders.cancelChildOrder(
                        orderId: staleOrder.id,
                        reason: "Payment retried or cancelled by user"
                    )
                }
                pendingGroup = nil
                batchSessionId = UUID().uuidString
            }

            try await repository.cart.pushToBackend()
            let cartMap = try await repository.orders.backendCartIdsByOutlet()

            let selections: [BatchCheckoutSlotSelection] = try cart.sections.map { section in
                guard let cartId = cartMap[section.outletId] ?? cartMap[""],
                      let slot = outletSlots[section.outletId]?.selectedSlot else {
                    throw AppError.message("Missing slot or synced cart for \(section.outletName).")
                }
                return BatchCheckoutSlotSelection(
                    cartId: cartId,
                    outletId: section.outletId,
                    pickupSlotId: slot.id,
                    specialInstructions: combinedInstructions.isEmpty ? nil : combinedInstructions
                )
            }

            // Hold all selected slots before batch order creation.
            try await repository.orders.reservePickupSlots(selections)

            let group = try await repository.orders.placeOrdersBatch(
                selections: selections,
                paymentMethod: paymentMethod,
                clientSessionId: batchSessionId,
                rewardRuleId: appliedRewardRuleId
            )

            guard let leadOrder = group.orders.first else {
                throw AppError.message("No child orders were returned for checkout.")
            }

            if paymentMethod == .payAtCounter {
                try? await repository.cart.clearCart()
                pendingGroup = nil
                completedCheckoutGroup = group
                flowState = .success(order: leadOrder)
                await logCheckoutCompleted(subtotal: group.total, orderCount: group.orders.count, groupId: group.id)
                return
            }

            pendingGroup = group
            pendingGroupVerification = nil
            flowState = .awaitingPayment(order: leadOrder)

            let details: RazorpayOrderDetails
            do {
                details = try await repository.payments.createRazorpayOrder(checkoutGroupId: group.id)
            } catch {
                flowState = .error(message: "Payment setup failed: \(error.localizedDescription)")
                return
            }

            armSheetTimeout(for: leadOrder.id)
            let sheetResult = await sheet.pay(
                keyId: details.keyId,
                amountPaise: details.amount,
                currency: details.currency,
                razorpayOrderId: details.razorpayOrderId,
                outletName: cart.isMultiOutlet ? "Crave (\(cart.outletCount) Stalls)" : cart.outletName,
                email: userEmail,
                phone: userPhone
            )
            disarmSheetTimeout()

            switch sheetResult {
            case .success(let paymentId, let rzOrderId, let signature):
                let request = GroupPaymentVerificationRequest(
                    checkoutGroupId: group.id,
                    razorpayOrderId: rzOrderId,
                    razorpayPaymentId: paymentId,
                    razorpaySignature: signature
                )
                pendingGroupVerification = (group, request)
                flowState = .verifying(order: leadOrder)
                try await verifyGroupPayment(group: group, request: request)

            case .cancelled:
                flowState = .paymentCancelled(orderId: leadOrder.id)

            case .failed(let message):
                flowState = .error(message: message)
            }
        } catch is CancellationError {
            flowState = .idle
        } catch {
            flowState = .error(message: error.localizedDescription)
        }
    }

    func cancelAwaitingPayment() {
        guard case .awaitingPayment(let order) = flowState else { return }
        disarmSheetTimeout()
        sheet.abandon()
        flowState = .paymentCancelled(orderId: order.id)
    }

    func logCheckoutAbandonedIfNeeded() async {
        if case .success = flowState { return }
        guard !loggedAbandonment, !cart.isEmpty else { return }
        loggedAbandonment = true
        await repository.cartIntelligence.logEvent(
            CartAnalyticsEventPayload(
                eventType: .checkoutAbandoned,
                checkoutGroupId: pendingGroup?.id,
                cartSubtotal: cart.subtotal,
                cartItemCount: cart.totalItems,
                outletCount: cart.outletCount
            )
        )
    }

    private func armSheetTimeout(for orderId: String) {
        disarmSheetTimeout()
        sheetTimeoutTask = Task { [weak self] in
            try? await Task.sleep(for: Self.sheetTimeout)
            guard let self, !Task.isCancelled else { return }
            guard case .awaitingPayment(let waiting) = self.flowState,
                  waiting.id == orderId else { return }
            self.sheet.abandon()
            self.flowState = .paymentCancelled(orderId: orderId)
        }
    }

    private func disarmSheetTimeout() {
        sheetTimeoutTask?.cancel()
        sheetTimeoutTask = nil
    }

    private func verifySinglePayment(order: Order, request: PaymentVerificationRequest) async throws {
        try await repository.payments.verifyRazorpayPayment(request)
        try? await repository.cart.clearCart()
        pendingOrderId = nil
        pendingVerification = nil
        flowState = .success(order: order)
        await logCheckoutCompleted(subtotal: order.total, orderCount: 1, groupId: order.checkoutGroupId)
    }

    private func verifyGroupPayment(group: CheckoutGroup, request: GroupPaymentVerificationRequest) async throws {
        try await repository.payments.verifyRazorpayGroupPayment(request)
        try? await repository.cart.clearCart()
        pendingGroup = nil
        pendingGroupVerification = nil
        completedCheckoutGroup = group
        if let lead = group.orders.first {
            flowState = .success(order: lead)
        }
        await logCheckoutCompleted(subtotal: group.total, orderCount: group.orders.count, groupId: group.id)
    }

    private func logCheckoutCompleted(subtotal: Double, orderCount: Int, groupId: String?) async {
        await repository.cartIntelligence.logEvent(
            CartAnalyticsEventPayload(
                eventType: .checkoutCompleted,
                checkoutGroupId: groupId,
                cartSubtotal: subtotal,
                cartItemCount: cart.totalItems,
                outletCount: orderCount
            )
        )
    }

    func retryVerification() async {
        if case .error = flowState, let pending = pendingVerification {
            flowState = .verifying(order: pending.order)
            do {
                try await verifySinglePayment(order: pending.order, request: pending.request)
            } catch is CancellationError {
                flowState = .idle
            } catch {
                flowState = .error(message: error.localizedDescription)
            }
            return
        }
        if case .error = flowState, let pendingGroupVerify = pendingGroupVerification,
           let lead = pendingGroupVerify.group.orders.first {
            flowState = .verifying(order: lead)
            do {
                try await verifyGroupPayment(group: pendingGroupVerify.group, request: pendingGroupVerify.request)
            } catch is CancellationError {
                flowState = .idle
            } catch {
                flowState = .error(message: error.localizedDescription)
            }
        }
    }

    func retryAfterError() async {
        if case .error = flowState, isPendingVerification {
            await retryVerification()
            return
        }
        if case .error = flowState { flowState = .idle }
        if case .paymentCancelled = flowState { flowState = .idle }
        await placeOrder()
    }
}
