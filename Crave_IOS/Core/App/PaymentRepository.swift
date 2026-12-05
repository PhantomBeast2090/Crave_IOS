import Foundation

// MARK: - Payment Repository Protocol (mirrors Android PaymentRepository)

protocol PaymentRepository: Sendable {
    /// Invoke `create-razorpay-order` for a backend order id.
    func createRazorpayOrder(orderId: String) async throws -> RazorpayOrderDetails

    /// Invoke `create-razorpay-order` for a parent multi-outlet `checkout_group_id`.
    func createRazorpayOrder(checkoutGroupId: String) async throws -> RazorpayOrderDetails

    /// Invoke `verify-razorpay-payment` after the Razorpay sheet succeeds.
    /// Server verification is authoritative — never trust the sheet alone.
    func verifyRazorpayPayment(_ request: PaymentVerificationRequest) async throws

    /// Invoke `verify-razorpay-payment` for a parent multi-outlet `checkout_group_id`.
    func verifyRazorpayGroupPayment(_ request: GroupPaymentVerificationRequest) async throws

    /// Invoke `initiate-refund` Edge Function for an online-paid cancelled/rejected child order.
    func initiateRefund(orderId: String, reason: String) async throws -> RefundResult

    /// Razorpay public key id. Nil when the backend hasn't been configured
    /// with one — the UI must then hide/disable ONLINE payment explicitly
    /// instead of fabricating credentials.
    var isOnlinePaymentConfigured: Bool { get }
}

extension PaymentRepository {
    func createRazorpayOrder(checkoutGroupId: String) async throws -> RazorpayOrderDetails {
        try await createRazorpayOrder(orderId: checkoutGroupId)
    }

    func verifyRazorpayGroupPayment(_ request: GroupPaymentVerificationRequest) async throws {
        try await verifyRazorpayPayment(
            PaymentVerificationRequest(
                orderId: request.checkoutGroupId,
                razorpayOrderId: request.razorpayOrderId,
                razorpayPaymentId: request.razorpayPaymentId,
                razorpaySignature: request.razorpaySignature
            )
        )
    }

    func initiateRefund(orderId: String, reason: String) async throws -> RefundResult {
        RefundResult(razorpayRefundId: nil, status: "PENDING")
    }
}

// MARK: - Razorpay sheet result ( maps the native SDK callback )

nonisolated enum RazorpaySheetResult: Sendable, Equatable {
    case success(paymentId: String, orderId: String, signature: String)
    case cancelled
    case failed(message: String)
}

// MARK: - Payment sheet provider (seam for testing)

/// Presents the Razorpay sheet. Production: `RazorpayService.shared`.
/// Tests inject a fake — the VM must never touch the native SDK directly.
@MainActor
protocol PaymentSheetProvider {
    func pay(
        keyId: String,
        amountPaise: Int,
        currency: String,
        razorpayOrderId: String,
        outletName: String,
        email: String?,
        phone: String?
    ) async -> RazorpaySheetResult

    /// Abandon a sheet wait that will never complete (timeout, user cancel).
    /// Drops the stale continuation so a later payment starts clean; a late
    /// native callback resolves to `.cancelled` instead of leaking.
    func abandon()
}

extension PaymentSheetProvider {
    func pay(
        keyId: String,
        amountPaise: Int,
        razorpayOrderId: String,
        outletName: String,
        email: String?
    ) async -> RazorpaySheetResult {
        await pay(
            keyId: keyId,
            amountPaise: amountPaise,
            currency: "INR",
            razorpayOrderId: razorpayOrderId,
            outletName: outletName,
            email: email,
            phone: nil
        )
    }
}
