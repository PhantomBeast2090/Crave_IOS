import Foundation
import Observation

/// Checkout state machine (mirrors Android CheckoutViewModel + CheckoutScreen).
///
/// One cart = one outlet, so there is exactly one pickup slot and one order.
/// The backend remains authoritative for price, tax, slot capacity and payment
/// verification:
///
/// place_order → create-razorpay-order → sheet → verify-razorpay-payment →
/// success. The cart is cleared only after verified payment (or immediately
/// for pay-at-counter); failed/cancelled payments keep both order and cart.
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

    // MARK: - Slot state

    private(set) var availableDates: [PickupDateOption]
    private(set) var selectedDate: String
    private(set) var slotsState: SlotsState = .idle
    private(set) var slots: [PickupSlot] = []
    private(set) var selectedSlot: PickupSlot?

    // MARK: - Flow state

    private(set) var flowState: FlowState = .idle
    /// Android defaults to ONLINE; PAY_AT_COUNTER is still accepted by the backend.
    var paymentMethod: PaymentMethod = .online

    // MARK: - Delivery context (client-only; Android DataStore parity)

    /// Delivery or pickup. Captured at init from `OrderingModeStore`; Checkout
    /// has no selector (Android parity), but the address sheet can update the
    /// address while checkout is open.
    private(set) var orderingMode: OrderingMode
    private(set) var hostelAddress: HostelAddress
    /// Optional "special instructions" free text (Android section 03).
    var specialInstructions = ""

    let cart: Cart
    private let repository: AppRepository
    private let sheet: any PaymentSheetProvider
    private let userEmail: String?
    private var userPhone: String?
    private let now: @Sendable () -> Date

    /// Sheet waits have no intrinsic timeout: if the native sheet is killed
    /// or its delegate never fires, abandon the wait so the user isn't stuck.
    /// Razorpay UPI/bank flows can legitimately take minutes, hence 300s.
    private static let sheetTimeout: Duration = .seconds(300)
    private let slotTimeout: Duration
    private var sheetTimeoutTask: Task<Void, Never>?

    /// Order placed but payment not yet verified (retry cancels it first,
    /// mirroring Android's stale-order cancellation).
    private var pendingOrderId: String?
    /// Sheet succeeded but server verification has not (yet). Retained so a
    /// verify-timeout/network-loss can be retried as a re-verify of the SAME
    /// order — cancelling here could cancel an order the server already
    /// captured payment for.
    private var pendingVerification: (order: Order, request: PaymentVerificationRequest)?

    nonisolated static let istTimeZone = TimeZone(identifier: "Asia/Kolkata") ?? .current

    init(
        cart: Cart,
        repository: AppRepository,
        userEmail: String? = nil,
        userPhone: String? = nil,
        sheet: (any PaymentSheetProvider)? = nil,
        now: @escaping @Sendable () -> Date = { Date() },
        slotTimeout: Duration = .seconds(15),
        orderingMode: OrderingMode = .pickup,
        hostelAddress: HostelAddress = HostelAddress()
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
        let dates = Self.dateOptions(now: now())
        self.availableDates = dates
        self.selectedDate = dates.first?.value ?? Self.isoDate(now(), timeZone: Self.istTimeZone)
    }

    // MARK: - Delivery context

    var isDelivery: Bool { orderingMode == .delivery }

    /// Delivery requires hostel + block + room before placing. Mirrors
    /// Android's `orderingMode == DELIVERY && !hostelAddress.isComplete`.
    var needsHostelAddress: Bool { isDelivery && !hostelAddress.isComplete }

    /// Delivery instructions + free-text note, composed exactly like Android's
    /// checkout (`"<address> | <note>"`); pickup sends only the free text.
    var combinedInstructions: String {
        guard isDelivery else {
            return specialInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return hostelAddress.combinedInstructions(with: specialInstructions)
    }

    /// Primary CTA copy — Android's precedence: missing address, then slot.
    var placeOrderButtonTitle: String {
        if needsHostelAddress { return "Add Hostel Address" }
        if selectedSlot == nil { return "Select a Pickup Slot" }
        return "Place Order"
    }

    func updateOrderingMode(_ mode: OrderingMode) {
        orderingMode = mode
    }

    func updateHostelAddress(_ address: HostelAddress) {
        hostelAddress = address
    }

    func updateUserPhone(_ phone: String?) {
        userPhone = phone
    }

    var isPendingVerification: Bool { pendingVerification != nil }
    var pendingVerificationOrderId: String? { pendingVerification?.order.id }

    var canPlaceOrder: Bool {
        guard !cart.isEmpty, let slot = selectedSlot, slot.date == selectedDate else { return false }
        guard !needsHostelAddress else { return false }
        switch flowState {
        case .placing, .verifying, .awaitingPayment: return false
        default: return true
        }
    }

    // MARK: - Dates & slots (4 days, IST filtering, stale-response guard)

    /// Today + the next three days, in IST — the same window Android shows.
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

    /// Minutes since midnight for a backend "HH:mm[:ss]" time string.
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

    /// Expired slots are hidden for today (IST). Future dates are untouched;
    /// times that cannot be parsed are dropped rather than shown as valid.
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

    /// First non-full slot, with Android's 15-minute lead time for today.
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

    func loadSlots() async {
        let requested = selectedDate
        slotsState = .loading
        let orders = repository.orders
        let timeout = slotTimeout
        do {
            let fetched = try await Self.fetchSlots(
                orders: orders,
                outletId: cart.outletId,
                date: requested,
                timeout: timeout
            )
            // Discard a response that arrived after the user changed dates.
            guard requested == selectedDate else { return }
            let valid = Self.validSlots(fetched, date: requested, now: now())
            slots = valid
            slotsState = valid.isEmpty ? .empty : .loaded(valid)
            if selectedSlot == nil,
               let first = Self.defaultSlot(in: valid, date: requested, now: now()) {
                selectedSlot = first
            }
        } catch is CancellationError {
            guard requested == selectedDate else { return }
            slotsState = .idle
        } catch {
            guard requested == selectedDate else { return }
            slotsState = .error(message: error.localizedDescription)
        }
    }

    func retrySlots() async {
        slotsState = .idle
        await loadSlots()
    }

    func selectDate(_ date: String) async {
        guard date != selectedDate else { return }
        selectedDate = date
        selectedSlot = nil
        slots = []
        slotsState = .idle
        await loadSlots()
    }

    func selectSlot(_ slot: PickupSlot) {
        guard slot.isSelectable, slot.date == selectedDate else { return }
        selectedSlot = slot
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

    // MARK: - Placement

    func placeOrder() async {
        guard !cart.isEmpty else { return }
        guard let slot = selectedSlot else { return }
        // Defensive: never submit a slot from a different date.
        guard slot.date == selectedDate else {
            selectedSlot = nil
            flowState = .error(message: "Please select a pickup slot for the selected date.")
            return
        }
        // Retry is only allowed from terminal failure states.
        switch flowState {
        case .idle, .error, .paymentCancelled: break
        default: return
        }
        // A verify-stage failure must re-verify the SAME order — even via the
        // main button. Cancelling here could cancel captured payment.
        if case .error = flowState, pendingVerification != nil {
            await retryVerification()
            return
        }
        // Android blocks placement until the delivery address is complete.
        // The CTA normally opens the address sheet first; this guards direct
        // calls (e.g. retry paths) and keeps the backend call impossible.
        if needsHostelAddress {
            flowState = .error(message: "Please add your hostel delivery address before placing the order.")
            return
        }

        flowState = .placing
        do {
            // Cancel a stale order from a previous failed attempt first.
            // Best-effort by design (Android does the same): if the cancel
            // fails, the stale order lingers server-side but the new placement
            // still proceeds.
            if let stale = pendingOrderId {
                _ = try? await repository.orders.cancelOrder(
                    orderId: stale,
                    reason: "Payment retried or cancelled by user"
                )
                pendingOrderId = nil
            }

            // Authoritative backend sync before placing (never blind-submit).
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
                return
            }

            pendingOrderId = order.id
            pendingVerification = nil // fresh order, previous verify context is stale
            flowState = .awaitingPayment(order: order)

            let details: RazorpayOrderDetails
            do {
                details = try await repository.payments.createRazorpayOrder(orderId: order.id)
            } catch {
                // Order is kept (unpaid); retry cancels it first (Android parity).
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
                try await verifyPayment(order: order, request: request)

            case .cancelled:
                // Order remains, cart intact — user can retry or pay later.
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

    /// User escape hatch while waiting on the sheet: abandon the wait and
    /// keep the order + cart intact for a later retry.
    func cancelAwaitingPayment() {
        guard case .awaitingPayment(let order) = flowState else { return }
        disarmSheetTimeout()
        sheet.abandon()
        flowState = .paymentCancelled(orderId: order.id)
    }

    private func armSheetTimeout(for orderId: String) {
        disarmSheetTimeout()
        sheetTimeoutTask = Task { [weak self] in
            try? await Task.sleep(for: Self.sheetTimeout)
            guard let self, !Task.isCancelled else { return }
            // Only fire if still waiting on the same order; a completed sheet
            // disarms first, and a late delegate resolves to `.cancelled`.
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

    /// Server-side verification + post-payment cleanup. Throws on failure so
    /// the caller lands in `.error` WITH `pendingVerification` retained for
    /// an idempotent re-verify retry.
    private func verifyPayment(order: Order, request: PaymentVerificationRequest) async throws {
        try await repository.payments.verifyRazorpayPayment(request)
        try? await repository.cart.clearCart()
        pendingOrderId = nil
        pendingVerification = nil
        flowState = .success(order: order)
    }

    /// Re-verify the same order after a verify-stage failure (timeout,
    /// network loss, backend error). Never cancels: the server may already
    /// have captured payment.
    func retryVerification() async {
        guard case .error = flowState, let pending = pendingVerification else { return }
        flowState = .verifying(order: pending.order)
        do {
            try await verifyPayment(order: pending.order, request: pending.request)
        } catch is CancellationError {
            flowState = .idle
        } catch {
            flowState = .error(message: error.localizedDescription)
        }
    }

    func retryAfterError() async {
        // A verify-stage failure retries verification of the same order;
        // anything earlier re-places (cancelling the stale order first).
        if case .error = flowState, pendingVerification != nil {
            await retryVerification()
            return
        }
        if case .error = flowState { flowState = .idle }
        if case .paymentCancelled = flowState { flowState = .idle }
        await placeOrder()
    }
}
