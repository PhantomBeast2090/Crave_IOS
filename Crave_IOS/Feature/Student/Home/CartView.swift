import SwiftUI

struct CartView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var viewModel: CartViewModel?
    @State private var showCheckout = false

    var body: some View {
        Group {
            if let viewModel {
                content(viewModel: viewModel)
            } else {
                GagLoadingView(message: "Loading cart…")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.screenBackground.ignoresSafeArea())
        // `.task` on the outer Group so branch swaps can't cancel the load.
        .task { await setupViewModel() }
        .onDisappear { viewModel?.stop() }
        .navigationTitle("Cart")
        .sheet(isPresented: $showCheckout) {
            if let viewModel, let cart = viewModel.cart {
                CheckoutView(
                    cart: cart,
                    appliedRewardRuleId: viewModel.rewardProgress?.activeTier?.id,
                    estimatedDiscount: viewModel.discountAmount
                )
            } else {
                // Narrow race (cart cleared between tap and sheet build):
                // loading fallback instead of a blank sheet.
                GagLoadingView(message: "Loading cart…")
            }
        }
        .alert("Cart updated", isPresented: legacyNoticeBinding) {
            Button("OK") { viewModel?.dismissLegacyNotice() }
        } message: {
            Text(viewModel?.legacyNotice ?? "")
        }
    }

    private var legacyNoticeBinding: Binding<Bool> {
        Binding(
            get: { viewModel?.legacyNotice != nil },
            set: { if !$0 { viewModel?.dismissLegacyNotice() } }
        )
    }

    private func setupViewModel() async {
        if viewModel == nil {
            viewModel = CartViewModel(
                cart: appState.repository.cart,
                intelligence: appState.repository.cartIntelligence
            )
        }
        // .task re-runs on reappear: resubscribe (start is idempotent).
        viewModel?.start()
    }

    @ViewBuilder
    private func content(viewModel: CartViewModel) -> some View {
        if viewModel.isEmpty {
            GagEmptyView(
                icon: "cart",
                title: "Your cart is empty",
                message: "Browse our outlets and add something delicious!"
            )
        } else if let cart = viewModel.cart {
            List {
                // 1. Multi-Outlet / Single-Outlet Market Tray Banner
                Section {
                    marketTrayBanner(cart)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                // 2. Server-Configurable Progressive Reward Bar
                if let progress = viewModel.rewardProgress {
                    Section {
                        CartRewardProgressCard(progress: progress, reduceMotion: reduceMotion)
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                // 3. Live Availability / Closed Outlet Blocker
                if let blocker = viewModel.blockingReason {
                    Section {
                        CravePanel(
                            background: GagColors.error.opacity(0.12),
                            borderColor: GagColors.error,
                            cornerRadius: GagShapes.radiusLarge,
                            padding: GagShapes.spacingM
                        ) {
                            HStack(spacing: GagShapes.spacingS) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(GagColors.error)
                                Text(blocker)
                                    .font(GagTypography.bodySmall)
                                    .foregroundStyle(GagColors.error)
                            }
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                // 4. Outlet-Grouped Cart Sections
                ForEach(cart.sections) { section in
                    Section {
                        outletHeader(section)
                        ForEach(section.items) { item in
                            CartItemRow(
                                item: item,
                                isOutletClosed: !section.isOutletOpen,
                                viewModel: viewModel
                            )
                        }
                    }
                }

                // 5. Contextual Add-On Discovery Carousel ("Make your meal complete")
                if !viewModel.recommendations.isEmpty {
                    Section {
                        CartDiscoveryCarousel(
                            recommendations: viewModel.recommendations,
                            addingIds: viewModel.addingRecommendationIds,
                            onAdd: { rec in
                                Task { await viewModel.addRecommendation(rec) }
                            }
                        )
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                // 6. Frequently Bought Together Combos
                if !viewModel.bundles.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                            Text("Frequently bought together")
                                .font(GagTypography.titleSmall)
                                .foregroundStyle(GagColors.onSurface)

                            ForEach(viewModel.bundles) { bundle in
                                CartBundleCard(
                                    bundle: bundle,
                                    isAdding: viewModel.addingBundleId == bundle.id,
                                    onAddBundle: {
                                        Task { await viewModel.addBundle(bundle) }
                                    }
                                )
                            }
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                // 7. Consolidated Summary Card
                Section {
                    CraveBrutalCard(padding: GagShapes.spacingL) {
                        VStack(spacing: GagShapes.spacingM) {
                            SummaryRow(label: "Item Subtotal", value: viewModel.subtotal)
                            if viewModel.discountAmount > 0 {
                                HStack {
                                    Text("Reward Savings (\(viewModel.rewardProgress?.activeTier?.code ?? "OFFER"))")
                                        .font(GagTypography.bodyMedium)
                                        .foregroundStyle(GagColors.success)
                                    Spacer()
                                    Text("-\(Formatters.price(viewModel.discountAmount))")
                                        .font(GagTypography.labelLarge)
                                        .monospacedDigit()
                                        .foregroundStyle(GagColors.success)
                                }
                            }
                            SummaryRow(label: "Campus Tax (5%)", value: viewModel.tax)
                            Divider()
                            SummaryRow(label: "Total Payable", value: viewModel.payableTotal, isTotal: true)
                            Text(
                                cart.isMultiOutlet
                                    ? "Unified checkout across \(cart.outletCount) stalls · prep ~\(cart.estimatedPrepMinutes) min"
                                    : "Estimated prep time ~\(cart.estimatedPrepMinutes) minutes"
                            )
                            .font(GagTypography.mono)
                            .foregroundStyle(GagColors.amberDark)
                        }
                    }
                    .padding(.vertical, GagShapes.spacingS)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(GagColors.background.ignoresSafeArea())
            .refreshable {
                await viewModel.sync()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Clear") {
                        Task { await viewModel.clearCart() }
                    }
                    .font(GagTypography.labelLarge)
                    .foregroundStyle(GagColors.error)
                }
            }
            .safeAreaInset(edge: .bottom) {
                bottomBar(viewModel: viewModel)
            }
        }
    }

    private func marketTrayBanner(_ cart: Cart) -> some View {
        CravePanel(
            background: GagColors.craveChartreuse.opacity(0.22),
            borderColor: GagColors.ink,
            cornerRadius: GagShapes.radiusLarge,
            padding: GagShapes.spacingM
        ) {
            HStack(spacing: GagShapes.spacingS) {
                Image(systemName: cart.isMultiOutlet ? "bag.fill.badge.plus" : "storefront.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(GagColors.brandOrange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(
                        cart.isMultiOutlet
                            ? "YOUR MARKET TRAY · \(cart.outletCount) STALLS"
                            : "YOUR MARKET TRAY · SINGLE STALL"
                    )
                    .font(GagTypography.eyebrow)
                    .foregroundStyle(GagColors.onSurfaceVariant)
                    Text(
                        cart.isMultiOutlet
                            ? "Mix items across stalls, select independent pickup slots, and pay in one checkout."
                            : "Ordering from \(cart.outletName.isEmpty ? "Stall" : cart.outletName). Add items from any stall anytime."
                    )
                    .font(GagTypography.bodySmall)
                    .foregroundStyle(GagColors.onSurface)
                }
            }
        }
    }

    private func outletHeader(_ section: CartOutletSection) -> some View {
        HStack(spacing: GagShapes.spacingS) {
            Image(systemName: "storefront")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(section.isOutletOpen ? GagColors.brandOrange : GagColors.error)
            Text(section.outletName.isEmpty ? "Campus Stall" : section.outletName)
                .font(GagTypography.titleSmall)
                .foregroundStyle(section.isOutletOpen ? GagColors.brandOrange : GagColors.error)
            if !section.isOutletOpen {
                Text("CLOSED")
                    .font(GagTypography.eyebrow)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(GagColors.error.opacity(0.15))
                    .foregroundStyle(GagColors.error)
                    .clipShape(Capsule())
            }
            Spacer()
            Text("\(section.totalItems) · \(Formatters.price(section.subtotal))")
                .font(GagTypography.labelSmall)
                .monospacedDigit()
                .foregroundStyle(GagColors.onSurfaceVariant)
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    @ViewBuilder
    private func bottomBar(viewModel: CartViewModel) -> some View {
        VStack(spacing: GagShapes.spacingS) {
            if let message = viewModel.errorMessage {
                Text(message)
                    .font(GagTypography.labelMedium)
                    .foregroundStyle(GagColors.error)
            }
            GagButton(
                title: viewModel.hasBlockingAvailabilityIssue
                    ? "Remove Unavailable Items"
                    : "Proceed to Checkout (\(Formatters.price(viewModel.payableTotal)))",
                isEnabled: !viewModel.hasBlockingAvailabilityIssue,
                accessibilityIdentifier: "proceedToCheckoutButton",
                action: {
                    Task { await viewModel.logCheckoutStarted() }
                    showCheckout = true
                }
            )
        }
        .padding(GagShapes.spacingL)
        .craveFloatingMaterial(radius: 0)
    }
}

// MARK: - Intelligent Cart Components

private struct CartRewardProgressCard: View {
    let progress: CartRewardProgress
    let reduceMotion: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: progress.activeTier != nil ? "sparkles" : "tag.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(progress.activeTier != nil ? GagColors.success : GagColors.brandOrange)
                Text(progress.headline)
                    .font(GagTypography.labelLarge)
                    .foregroundStyle(GagColors.onSurface)
                Spacer()
                if progress.unlockedDiscountAmount > 0 {
                    Text("-₹\(Int(round(progress.unlockedDiscountAmount)))")
                        .font(GagTypography.labelLarge)
                        .monospacedDigit()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(GagColors.success.opacity(0.16))
                        .foregroundStyle(GagColors.success)
                        .clipShape(Capsule())
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(GagColors.surfaceSubtle)
                    Capsule()
                        .fill(progress.activeTier != nil ? GagColors.success : GagColors.brandOrange)
                        .frame(width: max(8, geo.size.width * progress.progressFraction))
                        .animation(reduceMotion ? nil : .snappy(duration: 0.35), value: progress.progressFraction)
                }
            }
            .frame(height: 8)

            Text(progress.subheadline)
                .font(GagTypography.bodySmall)
                .foregroundStyle(GagColors.onSurfaceVariant)
        }
        .padding(GagShapes.spacingM)
        .craveSurface(level: .level1, radius: GagShapes.radiusCard, fill: GagColors.surfacePrimary)
        .accessibilityElement(children: .combine)
    }
}

private struct CartDiscoveryCarousel: View {
    let recommendations: [CartRecommendation]
    let addingIds: Set<String>
    let onAdd: (CartRecommendation) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingS) {
            HStack {
                Text("Make your meal complete")
                    .font(GagTypography.titleSmall)
                    .foregroundStyle(GagColors.onSurface)
                Spacer()
                Text("PAIRINGS")
                    .font(GagTypography.eyebrow)
                    .foregroundStyle(GagColors.brandOrange)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: GagShapes.spacingM) {
                    ForEach(recommendations) { rec in
                        discoveryCard(rec)
                    }
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 2)
            }
        }
    }

    private func discoveryCard(_ rec: CartRecommendation) -> some View {
        let isAdding = addingIds.contains(rec.foodItemId)
        return VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                CraveDishPhotoView(
                    imageUrl: rec.foodImageUrl,
                    dishName: rec.foodName,
                    category: rec.categoryName,
                    isVeg: rec.isVeg
                )
                .frame(width: 156, height: 96)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: GagShapes.radiusControl, style: .continuous))

                if !rec.isSameOutlet {
                    Text(rec.outletName)
                        .font(GagTypography.eyebrow)
                        .lineLimit(1)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(GagColors.surfacePrimary.opacity(0.95))
                        .foregroundStyle(GagColors.brandOrange)
                        .clipShape(Capsule())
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
                    onAdd(rec)
                } label: {
                    Group {
                        if isAdding {
                            ProgressView().controlSize(.small)
                        } else {
                            Text("+ Add")
                                .font(GagTypography.labelLarge)
                        }
                    }
                    .foregroundStyle(GagColors.inkFixed)
                    .padding(.horizontal, 12)
                    .frame(minWidth: 62, minHeight: 34)
                    .background(GagColors.craveChartreuse)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(GagColors.cardBorder, lineWidth: 1.25))
                }
                .buttonStyle(.plain)
                .disabled(isAdding)
                .accessibilityLabel("Add \(rec.foodName) for \(Formatters.price(rec.price))")
            }
        }
        .frame(width: 156)
        .padding(10)
        .craveSurface(level: .level1, radius: GagShapes.radiusCard, fill: GagColors.surfacePrimary)
    }
}

private struct CartBundleCard: View {
    let bundle: CartBundle
    let isAdding: Bool
    let onAddBundle: () -> Void

    var body: some View {
        HStack(spacing: GagShapes.spacingM) {
            HStack(spacing: -14) {
                ForEach(bundle.items.prefix(3)) { item in
                    CraveDishPhotoView(
                        imageUrl: item.foodImageUrl,
                        dishName: item.foodName,
                        category: item.categoryName,
                        isVeg: item.isVeg
                    )
                    .frame(width: 44, height: 44)
                    .clipped()
                    .clipShape(Circle())
                    .overlay(Circle().stroke(GagColors.surfacePrimary, lineWidth: 2))
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(bundle.sourceLabel.uppercased())
                        .font(GagTypography.eyebrow)
                        .foregroundStyle(GagColors.brandOrange)
                }
                Text(bundle.items.map(\.foodName).joined(separator: " + "))
                    .font(GagTypography.labelLarge)
                    .foregroundStyle(GagColors.onSurface)
                    .lineLimit(2)
                Text(bundle.subtitle)
                    .font(GagTypography.bodySmall)
                    .foregroundStyle(GagColors.onSurfaceVariant)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 6) {
                Text(Formatters.price(bundle.totalPrice))
                    .font(GagTypography.labelLarge)
                    .monospacedDigit()
                    .foregroundStyle(GagColors.onSurface)
                Button(action: onAddBundle) {
                    Group {
                        if isAdding {
                            ProgressView().controlSize(.small)
                        } else {
                            Text("+ Combo")
                                .font(GagTypography.labelMedium)
                        }
                    }
                    .foregroundStyle(GagColors.inkFixed)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 34)
                    .background(GagColors.brandOrange)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(GagColors.cardBorder, lineWidth: 1.25))
                }
                .buttonStyle(.plain)
                .disabled(isAdding)
                .accessibilityLabel("Add combo for \(Formatters.price(bundle.totalPrice))")
            }
        }
        .padding(GagShapes.spacingM)
        .craveSurface(level: .level1, radius: GagShapes.radiusCard, fill: GagColors.surfacePrimary)
    }
}

struct CartItemRow: View {
    let item: CartItem
    var isOutletClosed: Bool = false
    let viewModel: CartViewModel

    private var isUnavailable: Bool { !item.isAvailable || isOutletClosed }

    var body: some View {
        HStack(spacing: GagShapes.spacingM) {
            CraveDishPhotoView(cartItem: item)
                .frame(width: 60, height: 60)
                .clipped()
                .clipShape(GagShapes.cornerRadius(GagShapes.radiusControl))
                .overlay(
                    GagShapes.cornerRadius(GagShapes.radiusControl)
                        .stroke(GagColors.cardBorder, lineWidth: 1.25)
                )
                .opacity(isUnavailable ? 0.55 : 1)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    VegIndicator(isVeg: item.isVeg)
                    Text(item.foodName)
                        .font(GagTypography.bodyMedium)
                        .foregroundStyle(GagColors.onSurface)
                        .lineLimit(1)
                    if isUnavailable {
                        Text(isOutletClosed ? "Closed" : "Unavailable")
                            .font(GagTypography.eyebrow)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(GagColors.error.opacity(0.15))
                            .foregroundStyle(GagColors.error)
                            .clipShape(Capsule())
                    }
                }

                ForEach(item.selectedCustomizations) { custom in
                    Text(customizationLabel(custom))
                        .font(GagTypography.bodySmall)
                        .foregroundStyle(GagColors.onSurfaceVariant)
                }

                HStack(spacing: 4) {
                    Text("\(Formatters.price(item.price)) × \(item.quantity)")
                        .font(GagTypography.labelMedium)
                        .monospacedDigit()
                        .foregroundStyle(GagColors.onSurfaceVariant)
                    Text(Formatters.price(item.itemTotal))
                        .font(GagTypography.labelLarge)
                        .monospacedDigit()
                        .foregroundStyle(GagColors.brandOrange)
                        .contentTransition(.numericText(value: item.itemTotal))
                }
            }
            .opacity(isUnavailable ? 0.65 : 1)

            Spacer()

            VStack(alignment: .trailing, spacing: 6) {
                Button {
                    Task { await viewModel.removeItem(item) }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 15))
                        .foregroundStyle(GagColors.error)
                        .frame(minWidth: 44, minHeight: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove \(item.foodName) from cart")

                if !isUnavailable {
                    QuantitySelector(quantity: item.quantity, min: 1, max: CartMath.maxQuantity) { newValue in
                        Task { await viewModel.updateQuantity(item, quantity: newValue) }
                    }
                    .sensoryFeedback(.impact(weight: .light), trigger: item.quantity)
                }
            }
        }
        .padding(GagShapes.spacingM)
        .craveSurface(
            level: .level1,
            radius: GagShapes.radiusCard,
            fill: GagColors.surfacePrimary
        )
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private func customizationLabel(_ custom: SelectedCustomization) -> String {
        if custom.extraPrice > 0 {
            return "\(custom.optionName) (+\(Formatters.price(custom.extraPrice)))"
        }
        return custom.optionName
    }
}

struct SummaryRow: View {
    let label: String
    let value: Double
    var isTotal: Bool = false

    var body: some View {
        HStack {
            Text(label)
                .font(isTotal ? GagTypography.titleMedium : GagTypography.bodyMedium)
                .foregroundStyle(isTotal ? GagColors.onSurface : GagColors.onSurfaceVariant)
            Spacer()
            Text(Formatters.price(value))
                .font(isTotal ? GagTypography.titleMedium : GagTypography.bodyMedium)
                .monospacedDigit()
                .foregroundStyle(GagColors.onSurface)
                .contentTransition(.numericText(value: value))
        }
    }
}
