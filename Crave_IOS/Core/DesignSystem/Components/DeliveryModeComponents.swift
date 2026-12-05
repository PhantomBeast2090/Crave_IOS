import SwiftUI

// MARK: - Delivery / Pickup selector

/// Segmented Delivery · Pickup control, mirroring Android's
/// `DeliveryModeSelector` (`DeliveryModeComponents.kt`).
///
/// Selected: ink fill (near-black in light, warm white in dark) with the
/// inverse text colour. Unselected: muted text on the grouped surface.
struct DeliveryModeSelector: View {
    let mode: OrderingMode
    let onSelect: (OrderingMode) -> Void
    @Namespace private var modePillNamespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(OrderingMode.allCases) { option in
                modeTab(option)
            }
        }
        .padding(4)
        .background(GagColors.surfaceSubtle)
        .clipShape(GagShapes.cornerRadius(GagShapes.radiusButton))
        .overlay(
            GagShapes.cornerRadius(GagShapes.radiusButton)
                .strokeBorder(GagColors.cardBorder, lineWidth: 1.5)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Order type")
    }

    private func modeTab(_ option: OrderingMode) -> some View {
        let isSelected = option == mode
        return Button {
            onSelect(option)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: option.systemImage)
                    .font(.system(size: 14, weight: .semibold))
                    .accessibilityHidden(true)
                Text(option.title)
                    .font(GagTypography.labelLarge)
                    .fontWeight(isSelected ? .bold : .medium)
            }
            .foregroundStyle(isSelected ? GagColors.onSurface : GagColors.onSurfaceVariant)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background {
                if isSelected {
                    GagShapes.cornerRadius(GagShapes.radiusControl)
                        .fill(GagColors.surfaceElevated)
                        .overlay(
                            GagShapes.cornerRadius(GagShapes.radiusControl)
                                .strokeBorder(GagColors.cardBorder, lineWidth: 1.25)
                        )
                        .craveElevation(.level1)
                        .matchedGeometryEffect(id: "deliveryModePill", in: modePillNamespace)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(CraveTactileButtonStyle(pressedScale: 0.98))
        .sensoryFeedback(.selection, trigger: mode)
        .accessibilityIdentifier(
            option == .delivery ? "orderingModeDelivery" : "orderingModePickup"
        )
        .accessibilityLabel(option.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Hostel address banner

/// Compact address banner shown while Delivery is selected. Mirrors Android's
/// `HostelAddressBanner`: prompt when incomplete, summary + Change when saved.
/// The caller decides visibility (Android animates it away for pickup).
struct HostelAddressBanner: View {
    let address: HostelAddress
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "house")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(GagColors.cravePrimary)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text("Deliver to hostel")
                    .font(GagTypography.labelSmall)
                    .foregroundStyle(GagColors.craveMuted)

                Text(address.isComplete ? address.displaySummary : "Add hostel address")
                    .font(GagTypography.labelLarge)
                    .fontWeight(.semibold)
                    .foregroundStyle(
                        address.isComplete ? GagColors.craveInk : GagColors.cravePrimary
                    )
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)

            Spacer(minLength: GagShapes.spacingS)

            Button(address.isComplete ? "Change" : "Add", action: onEdit)
                .font(GagTypography.labelMedium)
                .fontWeight(.semibold)
                .foregroundStyle(GagColors.cravePrimary)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
                .accessibilityIdentifier("hostelAddressAction")
                .accessibilityLabel(address.isComplete ? "Change hostel address" : "Add hostel address")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .craveSurface(
            level: .level1,
            radius: GagShapes.radiusControl,
            fill: GagColors.surfacePrimary
        )
        .accessibilityIdentifier("hostelAddressBanner")
    }
}

// MARK: - Hostel address sheet

/// Hostel address editor. Same fields and copy as Android's
/// `HostelAddressDialog`; Save stays disabled until hostel, block and room
/// are non-empty. Values are trimmed before saving.
struct HostelAddressSheet: View {
    let address: HostelAddress
    let onSave: (HostelAddress) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var hostel: String
    @State private var block: String
    @State private var room: String
    @State private var notes: String

    init(address: HostelAddress, onSave: @escaping (HostelAddress) -> Void) {
        self.address = address
        self.onSave = onSave
        _hostel = State(initialValue: address.hostel)
        _block = State(initialValue: address.block)
        _room = State(initialValue: address.room)
        _notes = State(initialValue: address.notes)
    }

    private var draft: HostelAddress {
        HostelAddress(hostel: hostel, block: block, room: room, notes: notes)
    }

    private var isComplete: Bool { draft.isComplete }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                    Text("SRM KTR CAMPUS")
                        .font(GagTypography.eyebrow)
                        .tracking(1.2)
                        .foregroundStyle(GagColors.brandOrange)

                    GagTextField(
                        title: "Hostel Name",
                        text: $hostel,
                        placeholder: "e.g. Krishna Hostel",
                        autocapitalization: .words,
                        accessibilityIdentifier: "hostelNameField"
                    )

                    GagTextField(
                        title: "Block",
                        text: $block,
                        placeholder: "e.g. B Block",
                        autocapitalization: .words,
                        accessibilityIdentifier: "hostelBlockField"
                    )

                    GagTextField(
                        title: "Room Number",
                        text: $room,
                        placeholder: "e.g. 204",
                        autocapitalization: .words,
                        accessibilityIdentifier: "hostelRoomField"
                    )

                    GagTextField(
                        title: "Delivery Notes (optional)",
                        text: $notes,
                        placeholder: "e.g. Call on arrival",
                        autocapitalization: .sentences,
                        accessibilityIdentifier: "hostelNotesField"
                    )

                    Text("Hostel, block and room are required for delivery orders.")
                        .font(GagTypography.labelSmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                }
                .padding(GagShapes.spacingL)
            }
            .background(AppTheme.screenBackground)
            .navigationTitle("Hostel Delivery Address")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        onSave(draft.trimmed())
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!isComplete)
                    .accessibilityIdentifier("saveHostelAddressButton")
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(GagShapes.radiusSheet)
    }
}

#Preview("Selector") {
    VStack(spacing: 16) {
        DeliveryModeSelector(mode: .pickup) { _ in }
        DeliveryModeSelector(mode: .delivery) { _ in }
        HostelAddressBanner(address: HostelAddress(), onEdit: {})
        HostelAddressBanner(
            address: HostelAddress(hostel: "Krishna Hostel", block: "B Block", room: "204"),
            onEdit: {}
        )
    }
    .padding()
}

#Preview("Address sheet") {
    HostelAddressSheet(address: HostelAddress()) { _ in }
}
