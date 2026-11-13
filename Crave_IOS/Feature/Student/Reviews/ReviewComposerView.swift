import SwiftUI

/// Snapshot of an existing review, used to prefill the composer in edit mode.
struct ExistingReviewSnapshot: Sendable, Hashable {
    let id: String
    let rating: Int
    let text: String?
}

/// What the composer is reviewing. Only reached from a picked-up order, so the
/// backend purchase trigger always has the ids it needs.
enum ReviewComposerTarget: Identifiable, Sendable, Hashable {
    case food(
        orderId: String,
        orderItemId: String,
        foodItemId: String,
        foodName: String,
        existing: ExistingReviewSnapshot?
    )
    case outlet(
        outletId: String,
        orderId: String,
        outletName: String,
        existing: ExistingReviewSnapshot?
    )

    var id: String {
        switch self {
        case .food(_, let orderItemId, _, _, let existing):
            return "food-\(orderItemId)-\(existing?.id ?? "new")"
        case .outlet(_, let orderId, _, let existing):
            return "outlet-\(orderId)-\(existing?.id ?? "new")"
        }
    }

    var existing: ExistingReviewSnapshot? {
        switch self {
        case .food(_, _, _, _, let existing), .outlet(_, _, _, let existing):
            return existing
        }
    }

    var eyebrow: String {
        if existing != nil { return "EDIT REVIEW" }
        switch self {
        case .food: return "RATE YOUR FOOD"
        case .outlet: return "RATE YOUR OUTLET"
        }
    }

    var subject: String {
        switch self {
        case .food(_, _, _, let foodName, _): return foodName
        case .outlet(_, _, let outletName, _): return outletName
        }
    }

    var prompt: String {
        switch self {
        case .food: return "How was the food?"
        case .outlet: return "How was your experience?"
        }
    }
}

// MARK: - View model

@MainActor
@Observable
final class ReviewComposerViewModel {
    let target: ReviewComposerTarget
    var rating: Int
    var text: String
    private(set) var isSubmitting = false
    private(set) var errorMessage: String?

    private let repository: AppRepository

    init(target: ReviewComposerTarget, repository: AppRepository) {
        self.target = target
        self.repository = repository
        self.rating = target.existing?.rating ?? 0
        self.text = target.existing?.text ?? ""
    }

    var isEditing: Bool { target.existing != nil }
    var canSubmit: Bool { rating > 0 && !isSubmitting }

    /// Returns true when the server accepted the create/update.
    @discardableResult
    func submit() async -> Bool {
        guard !isSubmitting else { return false }
        let normalized = ReviewRules.normalizedText(text)
        if let validation = ReviewRules.validate(rating: rating, text: normalized ?? "") {
            errorMessage = validation
            return false
        }

        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        do {
            switch target {
            case .food(let orderId, let orderItemId, let foodItemId, _, let existing):
                if let existing {
                    try await repository.reviews.updateFoodReview(
                        reviewId: existing.id, rating: rating, reviewText: normalized
                    )
                } else {
                    try await repository.reviews.createFoodReview(
                        orderId: orderId,
                        orderItemId: orderItemId,
                        foodItemId: foodItemId,
                        rating: rating,
                        reviewText: normalized
                    )
                }
            case .outlet(let outletId, let orderId, _, let existing):
                if let existing {
                    try await repository.reviews.updateOutletReview(
                        reviewId: existing.id, rating: rating, reviewText: normalized
                    )
                } else {
                    try await repository.reviews.createOutletReview(
                        outletId: outletId,
                        orderId: orderId,
                        rating: rating,
                        reviewText: normalized
                    )
                }
            }
            return true
        } catch is CancellationError {
            return false
        } catch {
            // Never surface raw backend errors (Android parity).
            errorMessage = isEditing ? "Unable to update your review." : "Unable to submit your review."
            print("❌ [Reviews] submit failed: \(error)")
            return false
        }
    }
}

// MARK: - View

struct ReviewComposerView: View {
    let target: ReviewComposerTarget
    let onSaved: () -> Void

    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: ReviewComposerViewModel?
    @FocusState private var textFocused: Bool

    var body: some View {
        NavigationStack {
            Group {
                if let viewModel {
                    content(viewModel: viewModel)
                } else {
                    GagLoadingView(message: "Preparing review…")
                }
            }
            .background(AppTheme.screenBackground)
            .navigationTitle(viewModel?.isEditing == true ? "Edit Review" : "Write a Review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
            .task {
                if viewModel == nil {
                    viewModel = ReviewComposerViewModel(
                        target: target,
                        repository: appState.repository
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func content(viewModel: ReviewComposerViewModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                    Text(target.eyebrow)
                        .font(GagTypography.labelSmall)
                        .foregroundStyle(GagColors.brandOrange)
                    Text(target.prompt)
                        .font(GagTypography.titleLarge)
                        .foregroundStyle(GagColors.onSurface)
                    Text(target.subject)
                        .font(GagTypography.bodyMedium)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                }

                VStack(spacing: GagShapes.spacingS) {
                    StarRatingPicker(rating: Binding(
                        get: { viewModel.rating },
                        set: { viewModel.rating = $0 }
                    ))
                    .accessibilityIdentifier("reviewRatingPicker")

                    Text(viewModel.rating == 0 ? "Tap to rate" : "\(viewModel.rating) of 5")
                        .font(GagTypography.labelMedium)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                }
                .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                    Text("Tell us more (optional)")
                        .font(GagTypography.titleSmall)
                        .foregroundStyle(GagColors.onSurface)

                    TextEditor(text: Binding(
                        get: { viewModel.text },
                        set: { newValue in
                            // Hard cap matches the DB CHECK (2000 chars).
                            if newValue.count <= ReviewRules.maxTextLength {
                                viewModel.text = newValue
                            }
                        }
                    ))
                    .focused($textFocused)
                    .frame(minHeight: 120)
                    .scrollContentBackground(.hidden)
                    .padding(GagShapes.spacingS)
                    .background(GagColors.surface)
                    .clipShape(GagShapes.cornerRadius(GagShapes.radiusMedium))
                    .overlay(
                        GagShapes.cornerRadius(GagShapes.radiusMedium)
                            .stroke(GagColors.outlineVariant, lineWidth: 1)
                    )
                    .overlay(alignment: .topLeading) {
                        if viewModel.text.isEmpty {
                            Text("Write your review…")
                                .font(GagTypography.bodyMedium)
                                .foregroundStyle(GagColors.onSurfaceDim)
                                .padding(.horizontal, GagShapes.spacingM)
                                .padding(.vertical, GagShapes.spacingM)
                                .allowsHitTesting(false)
                        }
                    }
                    .accessibilityIdentifier("reviewTextEditor")
                    .accessibilityLabel("Your review")

                    Text("\(viewModel.text.count) / \(ReviewRules.maxTextLength)")
                        .font(GagTypography.labelSmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }

                if let error = viewModel.errorMessage {
                    Text(error)
                        .font(GagTypography.labelMedium)
                        .foregroundStyle(GagColors.error)
                }

                GagButton(
                    title: viewModel.isSubmitting
                        ? "Submitting…"
                        : (viewModel.isEditing ? "Update Review" : "Submit Review"),
                    isLoading: viewModel.isSubmitting,
                    isEnabled: viewModel.canSubmit,
                    accessibilityIdentifier: "submitReviewButton"
                ) {
                    Task {
                        if await viewModel.submit() {
                            onSaved()
                            dismiss()
                        }
                    }
                }
            }
            .padding(GagShapes.spacingL)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}
