import SwiftUI

/// Veg / non-veg indicator (Indian convention): green circle-in-square for
/// veg, red triangle-in-square for non-veg. Shape differs — never color-only.
/// VoiceOver announces the diet type.
struct VegIndicator: View {
    let isVeg: Bool
    var size: CGFloat = 14

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3)
                .stroke(isVeg ? GagColors.vegGreen : GagColors.nonVegRed, lineWidth: 1.5)
                .frame(width: size, height: size)
            if isVeg {
                Circle()
                    .fill(GagColors.vegGreen)
                    .frame(width: size * 0.45)
            } else {
                Triangle()
                    .fill(GagColors.nonVegRed)
                    .frame(width: size * 0.55, height: size * 0.5)
            }
        }
        .accessibilityLabel(isVeg ? "Vegetarian" : "Non-vegetarian")
    }
}

/// Upward triangle for the non-veg indicator.
private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// Food item card used in home feed, search results, outlet detail.
///
/// NOTE: this is a pure view — it must NOT wrap itself in a Button. Parent
/// screens place it inside a NavigationLink, and an inner Button swallows
/// taps so navigation never fires (previous root cause of unreachable food
/// detail). The quick-add control is a separate inner Button and stays
/// tappable inside the link.
struct FoodItemCard: View {
    let item: FoodItem
    var showOutletName: Bool = false
    var cartQuantity: Int = 0
    var onAddToCart: (() -> Void)? = nil
    var onDecrementFromCart: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: GagShapes.spacingM) {
            foodImage

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    VegIndicator(isVeg: item.isVeg)
                    Text(item.name)
                        .font(GagTypography.titleSmall)
                        .foregroundStyle(GagColors.onSurface)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                    if item.isPopular {
                        CraveStateBadge(text: "Popular", tint: GagColors.brandOrange)
                    }
                }

                if showOutletName && !item.outletName.isEmpty {
                    Text(item.outletName)
                        .font(GagTypography.labelSmall)
                        .foregroundStyle(GagColors.brandOrange)
                        .lineLimit(1)
                }

                if !item.description.isEmpty {
                    Text(item.description)
                        .font(GagTypography.bodySmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                        .lineLimit(2)
                }

                HStack(spacing: 8) {
                    Text(Formatters.price(item.price))
                        .font(GagTypography.mono)
                        .monospacedDigit()
                        .foregroundStyle(GagColors.onSurface)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .contentTransition(.numericText(value: item.price))

                    if item.rating > 0 {
                        HStack(spacing: 2) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(GagColors.amber)
                            Text(String(format: "%.1f", item.rating))
                                .font(GagTypography.labelSmall)
                                .foregroundStyle(GagColors.onSurfaceVariant)
                        }
                    }

                    if item.prepTimeMinutes > 0 {
                        Text("\(item.prepTimeMinutes) min")
                            .font(GagTypography.labelSmall)
                            .foregroundStyle(GagColors.onSurfaceDim)
                    }

                    Spacer(minLength: 0)

                    if let onAddToCart {
                        CraveAnimatedAddButton(
                            isAvailable: item.isAvailable,
                            compact: true,
                            quantity: cartQuantity,
                            itemName: item.name,
                            onAdd: onAddToCart,
                            onDecrement: onDecrementFromCart
                        )
                        .accessibilityLabel("Add \(item.name) to cart")
                    }
                }
            }
        }
        .padding(GagShapes.spacingM)
        .craveSurface(
            level: .level1,
            radius: GagShapes.radiusCard,
            fill: GagColors.surfacePrimary
        )
    }

    private var foodImage: some View {
        CraveDishPhotoView(item: item)
            .frame(width: 88, height: 88)
            .clipped()
            .clipShape(GagShapes.cornerRadius(GagShapes.radiusButton))
            .overlay(
                GagShapes.cornerRadius(GagShapes.radiusButton)
                    .strokeBorder(GagColors.cardBorder, lineWidth: 1.25)
            )
    }
}
