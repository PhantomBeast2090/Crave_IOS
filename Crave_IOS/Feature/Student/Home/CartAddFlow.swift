import SwiftUI

/// Shared add-to-cart path for every entry point (home/search lists, outlet
/// menu, favorites, food detail). Mirrors Android: the backend — and this
/// repository check — allows one outlet per cart, so a conflicting add asks
/// for explicit confirmation before the existing cart is cleared.
@MainActor
enum CartAddFlow {
    enum Outcome: Equatable {
        case added
        case conflict(existingOutletName: String)
        case cancelled
        case failed(message: String)
    }

    static func request(_ request: CartAddRequest, repository: CartRepository) async -> Outcome {
        do {
            _ = try await repository.addItem(request)
            return .added
        } catch CartError.differentOutlet(let name) {
            return .conflict(existingOutletName: name)
        } catch is CancellationError {
            return .cancelled
        } catch {
            return .failed(message: error.localizedDescription)
        }
    }

    static func confirmReplace(_ request: CartAddRequest, repository: CartRepository) async -> Outcome {
        do {
            _ = try await repository.replaceCart(with: request)
            return .added
        } catch is CancellationError {
            return .cancelled
        } catch {
            return .failed(message: error.localizedDescription)
        }
    }
}

extension View {
    /// Android's "Different Outlet" confirmation (same copy/actions).
    func cartOutletConflictAlert(
        isPresented: Binding<Bool>,
        onConfirm: @escaping () -> Void
    ) -> some View {
        alert("Different Outlet", isPresented: isPresented) {
            Button("Keep Cart", role: .cancel) {}
            Button("Clear & Add", role: .destructive, action: onConfirm)
        } message: {
            Text("Your cart contains items from a different outlet. Clear cart and add this instead?")
        }
    }

    /// Convenience for list screens that share a `QuickAddHelper`.
    func quickAddConflictAlert(_ helper: QuickAddHelper?) -> some View {
        cartOutletConflictAlert(
            isPresented: Binding(
                get: { helper?.pendingConflict != nil },
                set: { if !$0 { helper?.cancelConflict() } }
            ),
            onConfirm: { helper?.confirmConflict() }
        )
    }
}
