import SwiftUI

/// Inline reviews section used by food detail and outlet detail (mirrors
/// Android's `FoodReviewsSection` / outlet reviews block).
///
/// The server decides visibility and ordering; this view only renders what it
/// receives and never fabricates reviews.
struct ReviewsSectionView: View {
    let rating: Double
    let totalReviews: Int
    let state: ReviewsState
    var emptyMessage: String = "Be the first to review this after ordering!"

    var body: some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            VStack(alignment: .leading, spacing: 2) {
                Text("What people say")
                    .font(GagTypography.labelSmall)
                    .foregroundStyle(GagColors.brandOrange)
                Text("Reviews")
                    .font(GagTypography.titleMedium)
                    .foregroundStyle(GagColors.onSurface)
            }

            summary
            content
        }
    }

    private var summary: some View {
        HStack(spacing: GagShapes.spacingM) {
            if totalReviews > 0 {
                Text(String(format: "%.1f", rating))
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(GagColors.onSurface)
                VStack(alignment: .leading, spacing: 4) {
                    StarRatingView(rating: Int(rating), size: 16)
                    Text("\(totalReviews) review\(totalReviews == 1 ? "" : "s")")
                        .font(GagTypography.bodySmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                }
            } else {
                Text("No reviews yet")
                    .font(GagTypography.titleSmall)
                    .foregroundStyle(GagColors.onSurfaceVariant)
            }
            Spacer(minLength: 0)
        }
        .padding(GagShapes.spacingM)
        .background(GagColors.surface)
        .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
        .overlay(
            GagShapes.cornerRadius(GagShapes.radiusLarge)
                .stroke(GagColors.outlineVariant, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .idle, .loading:
            HStack(spacing: GagShapes.spacingS) {
                ProgressView().tint(GagColors.brandOrange)
                Text("Loading reviews…")
                    .font(GagTypography.bodyMedium)
                    .foregroundStyle(GagColors.onSurfaceVariant)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, GagShapes.spacingM)

        case .error(let message):
            VStack(spacing: GagShapes.spacingS) {
                Text(message)
                    .font(GagTypography.bodyMedium)
                    .foregroundStyle(GagColors.error)
                    .multilineTextAlignment(.center)
                Text("Pull to refresh to try again.")
                    .font(GagTypography.labelSmall)
                    .foregroundStyle(GagColors.onSurfaceVariant)
            }
            .frame(maxWidth: .infinity)

        case .loaded(let reviews):
            if reviews.isEmpty {
                Text(emptyMessage)
                    .font(GagTypography.bodyMedium)
                    .foregroundStyle(GagColors.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, GagShapes.spacingS)
            } else {
                VStack(spacing: GagShapes.spacingM) {
                    ForEach(reviews) { review in
                        ReviewCardView(review: review)
                    }
                }
            }
        }
    }
}

/// One review card: author, stars, relative date, text (or an explicit note
/// that the student rated without writing), and the vendor's reply.
struct ReviewCardView: View {
    let review: ReviewDisplay

    var body: some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingS) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(review.author)
                        .font(GagTypography.titleSmall)
                        .foregroundStyle(GagColors.onSurface)
                    StarRatingView(rating: review.rating)
                }
                Spacer()
                Text(review.dateLabel)
                    .font(GagTypography.labelSmall)
                    .foregroundStyle(GagColors.onSurfaceVariant)
            }

            if let text = review.text {
                Text(text)
                    .font(GagTypography.bodyMedium)
                    .foregroundStyle(GagColors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Rated without a written review.")
                    .font(GagTypography.bodyMedium)
                    .italic()
                    .foregroundStyle(GagColors.onSurfaceVariant)
            }

            if let reply = review.vendorReply {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Vendor reply")
                        .font(GagTypography.labelSmall)
                        .foregroundStyle(GagColors.brandOrange)
                    Text(reply)
                        .font(GagTypography.bodySmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(GagShapes.spacingS)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(GagColors.surfaceVariant)
                .clipShape(GagShapes.cornerRadius(GagShapes.radiusMedium))
            }
        }
        .padding(GagShapes.spacingM)
        .background(GagColors.surface)
        .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
        .overlay(
            GagShapes.cornerRadius(GagShapes.radiusLarge)
                .stroke(GagColors.outlineVariant, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }
}
