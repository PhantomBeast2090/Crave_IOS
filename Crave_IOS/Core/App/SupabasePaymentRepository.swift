import Foundation
import Supabase

/// Razorpay edge-function calls. The public `key_id` is returned per-order by
/// the backend — no keys are stored in the app.
struct SupabasePaymentRepository: PaymentRepository, Sendable {
    private let client: SupabaseClient

    init(client: SupabaseClient = SupabaseClientProvider.shared) {
        self.client = client
    }

    var isOnlinePaymentConfigured: Bool { true }

    func createRazorpayOrder(orderId: String) async throws -> RazorpayOrderDetails {
        do {
            let details: RazorpayOrderDetails = try await client.functions.invoke(
                "create-razorpay-order",
                options: FunctionInvokeOptions(body: CreateRazorpayOrderRequest(orderId: orderId))
            )
            guard !details.keyId.isEmpty, !details.razorpayOrderId.isEmpty else {
                throw AppError.message("Online payment is not configured for this outlet yet.")
            }
            return details
        } catch let appError as AppError {
            throw appError
        } catch {
            print("❌ [Payment] create-razorpay-order failed: \(describeDecodingError(error))")
            throw AppError.message(
                Self.extractErrorMessage(from: error)
                    ?? "Couldn't start online payment. Please try again."
            )
        }
    }

    func verifyRazorpayPayment(_ request: PaymentVerificationRequest) async throws {
        struct VerifyResponse: Decodable, Sendable {
            let success: Bool
            let message: String?
            init(from decoder: any Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                success = (try? c.decodeIfPresent(Bool.self, forKey: .success)) ?? false
                message = try? c.decodeIfPresent(String.self, forKey: .message)
            }
            enum CodingKeys: String, CodingKey { case success, message }
        }
        do {
            let response: VerifyResponse = try await client.functions.invoke(
                "verify-razorpay-payment",
                options: FunctionInvokeOptions(body: request)
            )
            guard response.success else {
                throw AppError.message(response.message ?? "Payment verification failed.")
            }
        } catch let appError as AppError {
            throw appError
        } catch {
            print("❌ [Payment] verify-razorpay-payment failed: \(describeDecodingError(error))")
            throw AppError.message(
                Self.extractErrorMessage(from: error)
                    ?? "Payment verification failed. Your money is safe — contact support with your order ID."
            )
        }
    }

    // MARK: - Edge Function error extraction

    nonisolated static func extractErrorMessage(from error: Error) -> String? {
        if let functionsError = error as? FunctionsError {
            switch functionsError {
            case .httpError(let code, let data):
                return parseFunctionError(statusCode: code, data: data)
            case .relayError:
                return "Payment service is temporarily unreachable. Please try again."
            }
        }
        return parsePostgrestMessage(error)
    }

    nonisolated static func parseFunctionError(statusCode: Int, data: Data) -> String? {
        struct ErrorEnvelope: Decodable {
            let error: String?
            let message: String?
            let msg: String?
        }

        if !data.isEmpty, let decoded = try? JSONDecoder().decode(ErrorEnvelope.self, from: data) {
            for candidate in [decoded.error, decoded.message, decoded.msg] {
                if let trimmed = candidate?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !trimmed.isEmpty {
                    return trimmed
                }
            }
        }

        switch statusCode {
        case 401:
            return "Your session expired. Please sign in again and retry payment."
        case 404:
            return "Payment service is not deployed on the server yet. Please contact support."
        case 500...599:
            return "Payment server encountered an error (HTTP \(statusCode)). Please try again."
        default:
            return nil
        }
    }
}
