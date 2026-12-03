import SwiftUI

/// Explicit − / + quantity control (Android QuantitySelector parity).
/// Chosen over SwiftUI Stepper: larger touch targets, visible state at the
/// limits, and stable accessibility for both users and UI tests.
struct QuantitySelector: View {
    let quantity: Int
    var min: Int = 1
    var max: Int = 10
    var onChange: (Int) -> Void

    var body: some View {
        HStack(spacing: GagShapes.spacingXS) {
            Button {
                onChange(Swift.max(min, quantity - 1))
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(quantity <= min ? GagColors.onSurfaceDim : GagColors.ink)
                    .frame(width: 34, height: 34)
                    .background(GagColors.surfaceVariant)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(quantity <= min ? GagColors.outline : GagColors.ink, lineWidth: 1.5)
                    )
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("decreaseQuantity")
            .accessibilityLabel("Decrease quantity")
            .disabled(quantity <= min)

            Text("\(quantity)")
                .font(GagTypography.mono)
                .foregroundStyle(GagColors.onSurface)
                .frame(minWidth: 26)
                .multilineTextAlignment(.center)
                .contentTransition(.numericText())
                .accessibilityIdentifier("quantityValue")

            Button {
                onChange(Swift.min(max, quantity + 1))
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(quantity >= max ? GagColors.onSurfaceDim : GagColors.ink)
                    .frame(width: 34, height: 34)
                    .background(GagColors.brandOrangeContainer)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(quantity >= max ? GagColors.outline : GagColors.ink, lineWidth: 1.5)
                    )
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("increaseQuantity")
            .accessibilityLabel("Increase quantity")
            .disabled(quantity >= max)
        }
        .sensoryFeedback(.selection, trigger: quantity)
    }
}
