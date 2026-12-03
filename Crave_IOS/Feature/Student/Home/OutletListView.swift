import SwiftUI

/// Dedicated All Campus Outlets screen (Android `OutletListScreen` parity).
struct OutletListView: View {
    let outlets: [Outlet]
    @State private var searchQuery = ""
    @State private var openOnly = false
    @State private var showMap = false
    @State private var selectedMapOutletId: String?

    private var filteredOutlets: [Outlet] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return outlets.filter { outlet in
            if openOnly && !outlet.isOpen { return false }
            if q.isEmpty { return true }
            return outlet.name.lowercased().contains(q)
                || outlet.location.building.lowercased().contains(q)
                || outlet.description.lowercased().contains(q)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GagShapes.spacingM) {
                headerControls

                if filteredOutlets.isEmpty {
                    GagEmptyView(
                        icon: "storefront",
                        title: "No outlets match",
                        message: openOnly ? "No outlets are open right now. Try turning off the filter." : "Try a different outlet or building name."
                    )
                    .padding(.top, GagShapes.spacingXL)
                } else {
                    if showMap {
                        SpatialMarketMapCanvasView(
                            outlets: filteredOutlets,
                            selectedOutletId: $selectedMapOutletId
                        )
                    }
                    LazyVStack(spacing: GagShapes.spacingM) {
                        ForEach(filteredOutlets) { outlet in
                            NavigationLink {
                                OutletDetailView(outletId: outlet.id)
                            } label: {
                                outletRowCard(outlet)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("outletListCard")
                        }
                    }
                }
            }
            .padding(.horizontal, GagShapes.pagePadding)
            .padding(.vertical, GagShapes.spacingM)
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("All Outlets")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }

    private var headerControls: some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingM) {
            HStack(spacing: GagShapes.spacingS) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(GagColors.onSurfaceVariant)
                TextField("Search outlet or building…", text: $searchQuery)
                    .font(GagTypography.bodyMedium)
                    .foregroundStyle(GagColors.onSurface)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("outletListSearchField")
            }
            .padding(.horizontal, GagShapes.spacingM)
            .frame(height: 46)
            .background(GagColors.surface)
            .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
            .overlay(
                GagShapes.cornerRadius(GagShapes.radiusLarge)
                    .stroke(GagColors.ink, lineWidth: 1.5)
            )

            HStack {
                Text("\(filteredOutlets.count) OUTLET\(filteredOutlets.count == 1 ? "" : "S")")
                    .font(GagTypography.eyebrow)
                    .tracking(1.1)
                    .foregroundStyle(GagColors.onSurfaceVariant)

                Spacer()

                Button {
                    openOnly.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(openOnly ? Color(hex: 0xFFFDF9) : GagColors.success)
                            .frame(width: 8, height: 8)
                        Text("Open now")
                            .font(GagTypography.labelMedium)
                    }
                    .foregroundStyle(openOnly ? Color(hex: 0xFFFDF9) : GagColors.onSurface)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 34)
                    .background(openOnly ? GagColors.brandOrange : GagColors.surface)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(GagColors.ink, lineWidth: 1.5))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("outletListOpenFilter")
                .accessibilityAddTraits(openOnly ? .isSelected : [])
            }

            Picker("Layout", selection: $showMap) {
                Text("LIST").tag(false)
                Text("MAP").tag(true)
            }
            .pickerStyle(.segmented)
        }
    }

    private func outletRowCard(_ outlet: Outlet) -> some View {
        CraveBrutalCard(padding: GagShapes.spacingM) {
            HStack(spacing: GagShapes.spacingM) {
                Group {
                    if let urlString = outlet.imageUrl, let url = URL(string: urlString) {
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .success(let image):
                                image.resizable().scaledToFill()
                            default:
                                outletThumbPlaceholder
                            }
                        }
                    } else {
                        outletThumbPlaceholder
                    }
                }
                .frame(width: 82, height: 82)
                .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
                .overlay(
                    GagShapes.cornerRadius(GagShapes.radiusLarge)
                        .stroke(GagColors.ink, lineWidth: 1.5)
                )

                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .top, spacing: 8) {
                        Text(outlet.name)
                            .font(GagTypography.titleMedium)
                            .foregroundStyle(GagColors.onSurface)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        CraveStateBadge(
                            text: outlet.isOpen ? "Open" : "Closed",
                            tint: outlet.isOpen ? GagColors.success : GagColors.error
                        )
                    }

                    if !outlet.description.isEmpty {
                        Text(outlet.description)
                            .font(GagTypography.bodySmall)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                            .lineLimit(2)
                    }

                    HStack(spacing: GagShapes.spacingM) {
                        if !outlet.location.building.isEmpty {
                            Label(outlet.location.building, systemImage: "location.fill")
                        }
                        if outlet.rating > 0 {
                            Label(String(format: "%.1f", outlet.rating), systemImage: "star.fill")
                                .foregroundStyle(GagColors.amber)
                        }
                        Label(
                            "\(outlet.operatingHours.openTime)–\(outlet.operatingHours.closeTime)",
                            systemImage: "clock"
                        )
                    }
                    .font(GagTypography.labelSmall)
                    .foregroundStyle(GagColors.onSurfaceVariant)
                    .lineLimit(1)
                }
            }
        }
    }

    private var outletThumbPlaceholder: some View {
        ZStack {
            GagColors.surfaceVariant
            Image(systemName: "storefront")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(GagColors.onSurfaceDim)
        }
    }
}
