import SwiftUI

/// Vendor menu management (mirrors Android VendorMenuScreen + the
/// backend-supported price update): availability switch + price editing.
struct VendorMenuView: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel: VendorMenuViewModel?
    @State private var editingItem: FoodItem?
    @State private var editedPrice = ""

    var body: some View {
        Group {
            if let viewModel {
                content(viewModel: viewModel)
            } else {
                GagLoadingView(message: "Loading menu…")
            }
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("Manage Menu")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink {
                    VendorInventoryView(repository: appState.repository.vendorCatalog)
                } label: {
                    Image(systemName: "shippingbox")
                }
                .accessibilityLabel("Inventory")
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    VendorFoodEditorView(repository: appState.repository.vendorCatalog) {
                        Task { await viewModel?.refresh() }
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add item")
            }
        }
        .task { await setupViewModel() }
        .sheet(item: $editingItem) { item in
            NavigationStack {
                Form {
                    Section("Price for \(item.name)") {
                        HStack {
                            Text("₹")
                            TextField("Price", text: $editedPrice)
                                .keyboardType(.decimalPad)
                        }
                    }
                    Section {
                        let parsedPrice = VendorRules.parsePrice(editedPrice)
                        Button("Save Price") {
                            Task {
                                if let price = parsedPrice,
                                   await viewModel?.updatePrice(item, price: price) == true {
                                    editingItem = nil
                                }
                            }
                        }
                        .disabled(parsedPrice == nil)
                        if parsedPrice == nil && !editedPrice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text("Enter a valid price up to ₹\(Int(VendorRules.maxPrice)) (max 2 decimals).")
                                .font(GagTypography.labelSmall)
                                .foregroundStyle(GagColors.error)
                        }
                        // updatePrice surfaces failures on the VM; the sheet
                        // must show them (the list behind is not visible).
                        if let actionError = viewModel?.actionError {
                            Text(actionError)
                                .font(GagTypography.labelMedium)
                                .foregroundStyle(GagColors.error)
                        }
                    }
                }
                .navigationTitle("Edit Price")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Cancel") { editingItem = nil }
                    }
                }
                .onAppear {
                    editedPrice = String(format: "%.2f", item.price)
                }
            }
        }
    }

    private func setupViewModel() async {
        guard viewModel == nil else { return }
        let vm = VendorMenuViewModel(repository: appState.repository.food)
        self.viewModel = vm
        await vm.load()
    }

    @ViewBuilder
    private func content(viewModel: VendorMenuViewModel) -> some View {
        switch viewModel.state {
        case .idle, .loading:
            GagLoadingView(message: "Loading menu…")
        case .error(let message):
            GagErrorView(message: message) {
                Task { await viewModel.refresh() }
            }
            .padding(.horizontal, GagShapes.spacingL)
        case .loaded(let items):
            if items.isEmpty {
                GagEmptyView(icon: "menucard", title: "No menu items found.", message: "")
                    .padding(.top, 120)
            } else {
                ScrollView {
                    LazyVStack(spacing: GagShapes.spacingM) {
                        HStack {
                            NavigationLink {
                                VendorFoodEditorView(repository: appState.repository.vendorCatalog) {
                                    Task { await viewModel.refresh() }
                                }
                            } label: {
                                Label("Add item", systemImage: "plus")
                            }
                            Spacer()
                            NavigationLink {
                                VendorInventoryView(repository: appState.repository.vendorCatalog)
                            } label: {
                                Label("Inventory", systemImage: "shippingbox")
                            }
                        }
                        if let actionError = viewModel.actionError {
                            Text(actionError)
                                .font(GagTypography.labelMedium)
                                .foregroundStyle(GagColors.error)
                        }
                        ForEach(items) { item in
                            menuRow(item, viewModel: viewModel)
                        }
                    }
                    .padding(GagShapes.spacingL)
                }
                .refreshable { await viewModel.refresh() }
            }
        }
    }

    private func menuRow(_ item: FoodItem, viewModel: VendorMenuViewModel) -> some View {
        HStack(spacing: GagShapes.spacingM) {
            NavigationLink {
                VendorFoodEditorView(
                    repository: appState.repository.vendorCatalog,
                    foodId: item.id
                ) {
                    Task { await viewModel.refresh() }
                }
            } label: {
                HStack(spacing: GagShapes.spacingM) {
                    CraveDishPhotoView(item: item)
                        .frame(width: 48, height: 48)
                        .clipped()
                        .clipShape(GagShapes.cornerRadius(GagShapes.radiusMedium))
                        .overlay(
                            GagShapes.cornerRadius(GagShapes.radiusMedium)
                                .stroke(GagColors.ink, lineWidth: 1)
                        )

                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name)
                            .font(GagTypography.bodyMedium)
                            .foregroundStyle(GagColors.onSurface)
                        Text("\(Formatters.price(item.price)) · \(item.category)")
                            .font(GagTypography.labelSmall)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                        Text(item.isAvailable ? "Available" : "Out of Stock")
                            .font(GagTypography.labelMedium)
                            .foregroundStyle(item.isAvailable ? GagColors.success : GagColors.error)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if viewModel.updatingItemId == item.id {
                ProgressView().tint(GagColors.brandOrange)
            } else {
                Button {
                    editingItem = item
                } label: {
                    Image(systemName: "indianrupeesign.circle")
                        .font(.system(size: 20))
                        .foregroundStyle(GagColors.brandOrange)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit price for \(item.name)")
                Button {
                    Task { await viewModel.toggleDiet(item) }
                } label: {
                    VegIndicator(isVeg: item.isVeg)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.isVeg ? "Mark \(item.name) non-vegetarian" : "Mark \(item.name) vegetarian")
                Toggle("", isOn: Binding(
                    get: { item.isAvailable },
                    set: { _ in Task { await viewModel.toggleAvailability(item) } }
                ))
                .labelsHidden()
                .tint(GagColors.success)
            }
        }
        .padding(GagShapes.spacingM)
        .background(GagColors.surface)
        .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
        .overlay(
            GagShapes.cornerRadius(GagShapes.radiusLarge)
                .stroke(GagColors.ink, lineWidth: 1.5)
        )
    }
}

#Preview {
    NavigationStack { VendorMenuView() }
        .environment(AppState())
}
