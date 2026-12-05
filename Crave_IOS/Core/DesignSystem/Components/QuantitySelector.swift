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
        HStack(spacing: 4) {
            Button {
                onChange(Swift.max(min, quantity - 1))
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(quantity <= min ? GagColors.onSurfaceDim : GagColors.onSurface)
                    .frame(width: 32, height: 32)
                    .background(GagColors.surfaceElevated)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(GagColors.cardBorder, lineWidth: 1))
                    .craveElevation(.level1)
                    .frame(minWidth: 40, minHeight: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(CraveTactileButtonStyle(pressedScale: 0.90))
            .accessibilityIdentifier("decreaseQuantity")
            .accessibilityLabel("Decrease quantity")
            .disabled(quantity <= min)

            Text("\(quantity)")
                .font(GagTypography.mono)
                .monospacedDigit()
                .foregroundStyle(GagColors.onSurface)
                .frame(minWidth: 24)
                .multilineTextAlignment(.center)
                .contentTransition(.numericText(value: Double(quantity)))
                .accessibilityIdentifier("quantityValue")

            Button {
                onChange(Swift.min(max, quantity + 1))
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(quantity >= max ? GagColors.onSurfaceDim : Color(hex: 0xFFFDF9))
                    .frame(width: 32, height: 32)
                    .background(quantity >= max ? GagColors.surfaceVariant : GagColors.brandOrange)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(GagColors.cardBorder, lineWidth: 1))
                    .craveElevation(quantity >= max ? .level0 : .level1, tint: GagColors.brandOrange)
                    .frame(minWidth: 40, minHeight: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(CraveTactileButtonStyle(pressedScale: 0.90))
            .accessibilityIdentifier("increaseQuantity")
            .accessibilityLabel("Increase quantity")
            .disabled(quantity >= max)
        }
        .padding(.horizontal, 4)
        .background(GagColors.surfaceSubtle)
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(GagColors.cardBorder, lineWidth: 1.25))
        .sensoryFeedback(.selection, trigger: quantity)
    }
}
