import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class FoodDetailViewModel {
    enum State: Equatable {
        case idle
        case loading
        case loaded(FoodItem)
        case error(message: String)
    }
    
    private(set) var state: State = .idle
    /// Inline reviews section. Kept separate from `state` so a reviews failure
    /// never hides a successfully loaded dish (Android parity).
    private(set) var reviewsState: ReviewsState = .idle
    private let repository: AppRepository
    let foodId: String

    /// Android shows the first 20 reviews on food detail (no "see all").
    static let reviewLimit = 20

    init(foodId: String, repository: AppRepository) {
        self.foodId = foodId
        self.repository = repository
    }
    
    func load() async {
        guard case .idle = state else { return }
        state = .loading
        
        do {
            let item = try await repository.food.getFoodById(foodId)
            state = .loaded(item)
            // Non-fatal: the dish is already visible while reviews load.
            await loadReviews()
        } catch is CancellationError {
            // Task was cancelled (e.g. view re-rendered mid-load).
            // Reset so a retry can run; never surface this as an error.
            state = .idle
        } catch {
            state = .error(message: error.localizedDescription)
        }
    }

    /// Visible reviews only — the RPC filters `is_visible` server-side.
    func loadReviews() async {
        reviewsState = .loading
        do {
            let page = try await repository.reviews.getFoodReviews(
                foodItemId: foodId,
                limit: Self.reviewLimit,
                offset: 0
            )
            reviewsState = .loaded(page.reviews.map(\.display))
        } catch is CancellationError {
            reviewsState = .idle
        } catch {
            // Never block the dish on reviews (Android: "Reviews are
            // temporarily unavailable.").
            reviewsState = .error(message: "Reviews are temporarily unavailable.")
        }
    }
    
    func refresh() async {
        state = .idle
        await load()
    }
    
    func toggleFavorite() async {
        guard case .loaded(var item) = state else { return }
        do {
            let newStatus = try await repository.food.toggleFavorite(foodItemId: item.id)
            item.isFavorite = newStatus
            state = .loaded(item)
            favoriteToken += 1
        } catch is CancellationError {
        } catch {
            addError = "Couldn't update favorite. Check your connection and try again."
        }
    }

    // MARK: - Customization + cart
    //
    // Pricing, validation, and conflict handling live here (not in the View)
    // so they are unit-testable. Mirrors Android FoodDetailViewModel.

    var quantity = 1
    /// Haptic triggers (incremented; views observe via sensoryFeedback).
    /// Haptics are non-visual feedback and stay on under Reduce Motion.
    var addFeedbackToken = 0
    var favoriteToken = 0
    /// variantId -> selected options (multi-select supported via maxSelections).
    var selectedOptions: [String: [CustomizationOption]] = [:]
    var showAddedToCart = false
    var addError: String?
    var isAdding = false
    var navigateToCart = false
    /// Add request waiting on the outlet-conflict confirmation.
    private(set) var pendingConflict: CartAddRequest?
    private var toastTask: Task<Void, Never>?

    func selected(for variantId: String) -> [CustomizationOption] {
        selectedOptions[variantId] ?? []
    }

    func toggleOption(variant: FoodCustomization, option: CustomizationOption) {
        var current = selectedOptions[variant.id] ?? []
        if let index = current.firstIndex(where: { $0.id == option.id }) {
            current.remove(at: index)
        } else if variant.maxSelections <= 1 {
            current = [option]
        } else if current.count < variant.maxSelections {
            current.append(option)
        } else {
            return // cap reached — extra taps are ignored (Android parity)
        }
        if current.isEmpty {
            selectedOptions.removeValue(forKey: variant.id)
        } else {
            selectedOptions[variant.id] = current
        }
    }

    func canAddToCart(_ item: FoodItem) -> Bool {
        guard item.isAvailable else { return false }
        return missingRequiredNames(item).isEmpty
    }

    func missingRequiredNames(_ item: FoodItem) -> [String] {
        item.customizations
            .filter { $0.isRequired && (selectedOptions[$0.id] ?? []).isEmpty }
            .map { $0.name }
    }

    func computedPrice(_ item: FoodItem) -> Double {
        let extras = selectedOptions.values.flatMap { $0 }.reduce(0) { $0 + $1.extraPrice }
        return item.price + extras
    }

    func selectedCustomizations(_ item: FoodItem) -> [SelectedCustomization] {
        item.customizations.flatMap { variant in
            (selectedOptions[variant.id] ?? []).map { option in
                SelectedCustomization(
                    customizationId: variant.id,
                    customizationName: variant.name,
                    optionId: option.id,
                    optionName: option.name,
                    extraPrice: option.extraPrice
                )
            }
        }
    }

    func addToCart(_ item: FoodItem) {
        guard canAddToCart(item), !isAdding else { return }
        let request = CartAddRequest(
            foodItem: item,
            outletName: item.outletName,
            quantity: quantity,
            customizations: selectedCustomizations(item),
            specialInstructions: nil
        )
        Task { [weak self] in
            guard let self else { return }
            self.isAdding = true
            defer { self.isAdding = false }
            switch await CartAddFlow.request(request, repository: self.repository.cart) {
            case .added:
                self.schedulePostAdd()
            case .conflict:
                self.pendingConflict = request
            case .cancelled:
                break
            case .failed(let message):
                self.addError = message
            }
        }
    }

    /// User confirmed clearing the existing outlet's cart.
    func confirmConflict() {
        guard let request = pendingConflict, !isAdding else { return }
        clearConflict()
        Task { [weak self] in
            guard let self else { return }
            self.isAdding = true
            defer { self.isAdding = false }
            switch await CartAddFlow.confirmReplace(request, repository: self.repository.cart) {
            case .added:
                self.schedulePostAdd()
            case .cancelled:
                break
            case .failed(let message):
                self.addError = message
            case .conflict:
                // `replaceCart` clears first, so a second conflict can't occur.
                self.pendingConflict = request
            }
        }
    }

    func cancelConflict() {
        clearConflict()
    }

    private func clearConflict() {
        pendingConflict = nil
    }

    /// Cancel a pending toast→Cart navigation (view disappeared). Prevents a
    /// surprise push to Cart after the user already navigated away.
    func cancelPendingNavigation() {
        toastTask?.cancel()
        toastTask = nil
        showAddedToCart = false
    }

    private func schedulePostAdd() {
        toastTask?.cancel()
        addFeedbackToken += 1
        withAnimation { showAddedToCart = true }
        toastTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(1.2))
            } catch {
                return // cancelled: view went away, stay put
            }
            guard let self else { return }
            withAnimation { self.showAddedToCart = false }
            self.navigateToCart = true
        }
    }
}
