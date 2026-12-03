import Foundation
import Razorpay
import UIKit

/// Native Razorpay sheet bridge (mirrors Android's RazorpayManager +
/// `com.razorpay.Checkout` flow).
///
/// Flow: backend `create-razorpay-order` -> server returns `key_id` (public)
/// and `razorpay_order_id` -> native `RazorpayCheckout` sheet opens above the
/// active `UIViewController` -> result maps to `RazorpaySheetResult`.
/// Server-side `verify-razorpay-payment` remains authoritative; this sheet
/// result alone never marks payment success.
@MainActor
final class RazorpayService: NSObject, RazorpayPaymentCompletionProtocolWithData, PaymentSheetProvider {
    static let shared = RazorpayService()

    private var checkout: RazorpayCheckout?
    private var activeRazorpayOrderId: String?
    private var continuation: CheckedContinuation<RazorpaySheetResult, Never>?

    /// Open the Razorpay sheet. Exactly one sheet at a time.
    func pay(
        keyId: String,
        amountPaise: Int,
        currency: String = "INR",
        razorpayOrderId: String,
        outletName: String,
        email: String?,
        phone: String? = nil
    ) async -> RazorpaySheetResult {
        let trimmedKey = keyId.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedOrderId = razorpayOrderId.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedKey.isEmpty, !trimmedOrderId.isEmpty else {
            return .failed(message: "Invalid Razorpay payment configuration. Please try again.")
        }
        guard amountPaise > 0 else {
            return .failed(message: "Order amount must be greater than zero.")
        }
        guard let presenter = Self.topViewController() else {
            return .failed(message: "Unable to open Razorpay checkout right now. Please try again.")
        }

        // Drop any stale continuation instead of leaking it.
        if let pending = continuation {
            checkout?.close()
            checkout = nil
            activeRazorpayOrderId = nil
            continuation = nil
            pending.resume(returning: .cancelled)
        }

        return await withCheckedContinuation { cont in
            let payload = Self.makePayload(
                amountPaise: amountPaise,
                currency: currency,
                razorpayOrderId: trimmedOrderId,
                outletName: outletName,
                email: email,
                phone: phone
            )
            // Create a fresh RazorpayCheckout instance per payment attempt so
            // key changes and `andDelegateWithData:` are always respected.
            let instance = RazorpayCheckout.initWithKey(trimmedKey, andDelegateWithData: self)
            self.continuation = cont
            self.activeRazorpayOrderId = trimmedOrderId
            self.checkout = instance
            instance.open(payload, displayController: presenter)
        }
    }

    // MARK: - Payload & Result Mapping (tested directly without SDK UI)

    nonisolated static func makePayload(
        amountPaise: Int,
        currency: String,
        razorpayOrderId: String,
        outletName: String,
        email: String?,
        phone: String?
    ) -> [AnyHashable: Any] {
        let trimmedCurrency = currency.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedOutlet = outletName.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedCurrency = trimmedCurrency.isEmpty ? "INR" : trimmedCurrency
        let description = trimmedOutlet.isEmpty ? "Food Pre-order" : "Order from \(trimmedOutlet)"

        var payload: [AnyHashable: Any] = [
            "amount": amountPaise,
            "currency": resolvedCurrency,
            "description": description,
            "order_id": razorpayOrderId,
            "name": "Crave",
            "theme": ["color": "#FF5C35"],
            "retry": ["enabled": true, "max_count": 3],
        ]

        var prefill: [String: String] = [:]
        if let email = nonEmptyTrimmed(email) {
            prefill["email"] = email
        }
        if let phone = nonEmptyTrimmed(phone) {
            prefill["contact"] = phone
        }
        if !prefill.isEmpty {
            payload["prefill"] = prefill
        }

        if !trimmedOutlet.isEmpty {
            payload["notes"] = ["outlet": trimmedOutlet]
        }

        return payload
    }

    nonisolated static func mapSuccess(
        paymentId: String,
        response: [AnyHashable: Any]?,
        activeOrderId: String?
    ) -> RazorpaySheetResult {
        let resolvedPaymentId = nonEmptyTrimmed(response?["razorpay_payment_id"] as? String)
            ?? nonEmptyTrimmed(paymentId)
        guard let resolvedPaymentId else {
            return .failed(message: "Payment response was missing a payment ID.")
        }

        let resolvedOrderId = nonEmptyTrimmed(response?["razorpay_order_id"] as? String)
            ?? nonEmptyTrimmed(activeOrderId)
        guard let resolvedOrderId else {
            return .failed(message: "Payment response was missing an order ID.")
        }

        guard let resolvedSignature = nonEmptyTrimmed(response?["razorpay_signature"] as? String) else {
            return .failed(message: "Payment verification signature was missing. Please contact support if money was debited.")
        }

        return .success(
            paymentId: resolvedPaymentId,
            orderId: resolvedOrderId,
            signature: resolvedSignature
        )
    }

    nonisolated static func mapError(code: Int32, description: String) -> RazorpaySheetResult {
        let trimmed = description.trimmingCharacters(in: .whitespacesAndNewlines)
        if code == 0 || trimmed.localizedCaseInsensitiveContains("cancel") {
            return .cancelled
        }
        return .failed(message: trimmed.isEmpty ? "Payment failed (code \(code))." : trimmed)
    }

    private nonisolated static func nonEmptyTrimmed(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    // MARK: - Presenter lookup

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        let window = activeScene?.windows.first(where: \.isKeyWindow) ?? activeScene?.windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }

    // MARK: - RazorpayPaymentCompletionProtocolWithData

    func onPaymentSuccess(_ payment_id: String, andData response: [AnyHashable: Any]?) {
        let fallbackOrderId = activeRazorpayOrderId
        guard let cont = takeContinuation() else { return }
        cont.resume(returning: Self.mapSuccess(
            paymentId: payment_id,
            response: response,
            activeOrderId: fallbackOrderId
        ))
    }

    func onPaymentError(_ code: Int32, description str: String, andData response: [AnyHashable: Any]?) {
        guard let cont = takeContinuation() else { return }
        cont.resume(returning: Self.mapError(code: code, description: str))
    }

    private func takeContinuation() -> CheckedContinuation<RazorpaySheetResult, Never>? {
        let cont = continuation
        continuation = nil
        checkout = nil
        activeRazorpayOrderId = nil
        return cont
    }

    /// Abandon a sheet wait that will never complete (timeout, user cancel).
    /// Attempts to close the native sheet cleanly and resolves any waiting
    /// continuation as `.cancelled` so the state machine remains consistent.
    func abandon() {
        checkout?.close()
        takeContinuation()?.resume(returning: .cancelled)
    }
}
