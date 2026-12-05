import SwiftUI
import Observation

struct PostAddUpsellState: Identifiable, Sendable, Hashable {
    let id: String
    let addedItemName: String
    let recommendations: [CartRecommendation]

    init(addedItemName: String, recommendations: [CartRecommendation]) {
        self.id = "\(addedItemName)-\(recommendations.map(\.foodItemId).joined(separator: "-"))"
        self.addedItemName = addedItemName
        self.recommendations = recommendations
    }
}

/// Frequency-capped controller preventing repetitive interruptions after adds.
@MainActor
@Observable
final class PostAddUpsellController {
    var activeSheet: PostAddUpsellState?
    private(set) var addedIds: Set<String> = []
    private(set) var addingId: String?
    private(set) var promptsShownThisSession = 0
    private(set) var errorMessage: String?

    private var lastShownAt: Date?
    let maxPromptsPerSession: Int
    let cooldownSeconds: TimeInterval
    private let now: @Sendable () -> Date

    init(
        maxPromptsPerSession: Int = 2,
        cooldownSeconds: TimeInterval = 180,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.maxPromptsPerSession = maxPromptsPerSession
        self.cooldownSeconds = cooldownSeconds
        self.now = now
    }

    func shouldPresentPrompt(isFromUpsell: Bool = false) -> Bool {
        guard !isFromUpsell else { return false }
        guard promptsShownThisSession < maxPromptsPerSession else { return false }
        if let lastShownAt, now().timeIntervalSince(lastShownAt) < cooldownSeconds {
            return false
        }
        return true
    }

    func triggerIfEligible(
        addedItem: FoodItem,
        cart: Cart,
        intelligence: CartIntelligenceRepository,
        isFromUpsell: Bool = false
    ) async {
        guard shouldPresentPrompt(isFromUpsell: isFromUpsell) else { return }
        let recs = await intelligence.fetchRecommendations(for: cart, limit: 5)
        let eligible = recs.filter { $0.isAvailable && $0.isOutletOpen }
        guard !eligible.isEmpty else { return }

        promptsShownThisSession += 1
        lastShownAt = now()
        addedIds = []
        activeSheet = PostAddUpsellState(
            addedItemName: addedItem.name,
            recommendations: eligible
        )

        for rec in eligible {
            await intelligence.logEvent(
                CartAnalyticsEventPayload(
                    eventType: .recommendationImpression,
                    foodItemId: rec.foodItemId,
                    outletId: rec.outletId,
                    recommendationSource: "post_add_sheet:\(rec.source.rawValue)",
                    isRecommended: true,
                    cartSubtotal: cart.subtotal,
                    cartItemCount: cart.totalItems,
                    outletCount: cart.outletCount
                )
            )
        }
    }

    @discardableResult
    func oneTapAdd(
        _ rec: CartRecommendation,
        cartRepository: CartRepository,
        intelligence: CartIntelligenceRepository,
        cart: Cart?
    ) async -> Bool {
        guard addingId == nil else { return false }
        addingId = rec.foodItemId
        errorMessage = nil
        defer { addingId = nil }

        await intelligence.logEvent(
            CartAnalyticsEventPayload(
                eventType: .recommendationClicked,
                foodItemId: rec.foodItemId,
                outletId: rec.outletId,
                recommendationSource: "post_add_sheet:\(rec.source.rawValue)",
                isRecommended: true,
                cartSubtotal: cart?.subtotal,
                cartItemCount: cart?.totalItems,
                outletCount: cart?.outletCount
            )
        )

        do {
            let updated = try await cartRepository.addItem(
                CartAddRequest(
                    foodItem: rec.toFoodItem(),
                    outletName: rec.outletName
                )
            )
            addedIds.insert(rec.foodItemId)
            await intelligence.logEvent(
                CartAnalyticsEventPayload(
                    eventType: .recommendationAdded,
                    foodItemId: rec.foodItemId,
                    outletId: rec.outletId,
                    recommendationSource: "post_add_sheet:\(rec.source.rawValue)",
                    isRecommended: true,
                    cartSubtotal: updated.subtotal,
                    cartItemCount: updated.totalItems,
                    outletCount: updated.outletCount
                )
            )
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func dismiss() {
        activeSheet = nil
    }
}

struct PostAddUpsellSheet: View {
    let state: PostAddUpsellState
    let controller: PostAddUpsellController
    let onAdd: (CartRecommendation) async -> Void
    let onViewCart: () -> Void
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            HStack(spacing: GagShapes.spacingS) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(GagColors.success)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Added to your tray")
                        .font(GagTypography.eyebrow)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                    Text(state.addedItemName)
                        .font(GagTypography.titleMedium)
                        .foregroundStyle(GagColors.onSurface)
                        .lineLimit(1)
                }
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(GagColors.onSurface)
                        .frame(width: 44, height: 44)
                        .background(GagColors.surfaceSubtle)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(GagColors.cardBorder, lineWidth: 1.25))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss add-ons sheet")
            }

            Text("Make your meal complete")
                .font(GagTypography.titleSmall)
                .foregroundStyle(GagColors.onSurface)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: GagShapes.spacingM) {
                    ForEach(state.recommendations) { rec in
                        upsellCard(rec)
                    }
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 2)
            }

            if let error = controller.errorMessage {
                Text(error)
                    .font(GagTypography.labelSmall)
                    .foregroundStyle(GagColors.error)
            }

            HStack(spacing: GagShapes.spacingM) {
                Button(action: onDismiss) {
                    Text("Continue")
                        .font(GagTypography.labelLarge)
                        .foregroundStyle(GagColors.onSurface)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(GagColors.surfaceSubtle)
                        .clipShape(RoundedRectangle(cornerRadius: GagShapes.radiusControl, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: GagShapes.radiusControl, style: .continuous)
                                .stroke(GagColors.cardBorder, lineWidth: 1.25)
                        )
                }
                .buttonStyle(.plain)

                GagButton(title: "View Tray →", action: {
                    onDismiss()
                    onViewCart()
                })
            }
        }
        .padding(GagShapes.spacingL)
        .background(GagColors.background.ignoresSafeArea())
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: controller.addedIds)
    }

    @ViewBuilder
    private func upsellCard(_ rec: CartRecommendation) -> some View {
        let isAdded = controller.addedIds.contains(rec.foodItemId)
        let isAdding = controller.addingId == rec.foodItemId
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                CraveDishPhotoView(
                    imageUrl: rec.foodImageUrl,
                    dishName: rec.foodName,
                    category: rec.categoryName,
                    isVeg: rec.isVeg
                )
                .frame(width: 148, height: 92)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: GagShapes.radiusControl, style: .continuous))

                if !rec.isSameOutlet {
                    Text(rec.outletName)
                        .font(GagTypography.eyebrow)
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(GagColors.surfacePrimary.opacity(0.95))
                        .foregroundStyle(GagColors.brandOrange)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(GagColors.cardBorder, lineWidth: 1))
                        .padding(6)
                }
            }

            HStack(spacing: 4) {
                VegIndicator(isVeg: rec.isVeg)
                Text(rec.foodName)
                    .font(GagTypography.labelLarge)
                    .foregroundStyle(GagColors.onSurface)
                    .lineLimit(1)
            }

            Text(rec.displayReason)
                .font(GagTypography.bodySmall)
                .foregroundStyle(GagColors.onSurfaceVariant)
                .lineLimit(1)

            HStack {
                Text(Formatters.price(rec.price))
                    .font(GagTypography.labelLarge)
                    .monospacedDigit()
                    .foregroundStyle(GagColors.onSurface)
                Spacer()
                Button {
                    Task { await onAdd(rec) }
                } label: {
                    Group {
                        if isAdding {
                            ProgressView().controlSize(.small)
                        } else if isAdded {
                            Label("Added", systemImage: "checkmark")
                                .font(GagTypography.labelMedium)
                        } else {
                            Text("+ Add")
                                .font(GagTypography.labelLarge)
                        }
                    }
                    .foregroundStyle(isAdded ? GagColors.success : GagColors.inkFixed)
                    .padding(.horizontal, 12)
                    .frame(minWidth: 64, minHeight: 34)
                    .background(isAdded ? GagColors.craveChartreuse.opacity(0.35) : GagColors.brandOrange)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(GagColors.cardBorder, lineWidth: 1.25))
                }
                .buttonStyle(.plain)
                .disabled(isAdded || isAdding)
                .accessibilityLabel(isAdded ? "\(rec.foodName) added" : "Add \(rec.foodName) for \(Formatters.price(rec.price))")
            }
        }
        .frame(width: 148)
        .padding(10)
        .craveSurface(level: .level1, radius: GagShapes.radiusCard, fill: GagColors.surfacePrimary)
    }
}

private struct CravePostAddUpsellModifier: ViewModifier {
    @Environment(AppState.self) private var appState
    @State private var latestCart: Cart?
    let onViewCart: () -> Void

    func body(content: Content) -> some View {
        content
            .task {
                latestCart = await appState.repository.cart.currentCart()
                for await cart in appState.repository.cart.observeCart() {
                    latestCart = cart
                }
            }
            .sheet(
                item: Binding(
                    get: { appState.postAddUpsell.activeSheet },
                    set: { appState.postAddUpsell.activeSheet = $0 }
                )
            ) { state in
                PostAddUpsellSheet(
                    state: state,
                    controller: appState.postAddUpsell,
                    onAdd: { rec in
                        _ = await appState.postAddUpsell.oneTapAdd(
                            rec,
                            cartRepository: appState.repository.cart,
                            intelligence: appState.repository.cartIntelligence,
                            cart: latestCart
                        )
                    },
                    onViewCart: onViewCart,
                    onDismiss: { appState.postAddUpsell.dismiss() }
                )
            }
    }
}

extension View {
    func cravePostAddUpsellSheet(onViewCart: @escaping () -> Void) -> some View {
        modifier(CravePostAddUpsellModifier(onViewCart: onViewCart))
    }
}
