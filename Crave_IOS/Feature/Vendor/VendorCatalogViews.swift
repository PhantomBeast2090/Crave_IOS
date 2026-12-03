import SwiftUI
import Observation

@MainActor
@Observable
final class VendorFoodEditorViewModel {
    enum State { case loading, loaded, error(String) }
    private(set) var state: State = .loading
    private(set) var outlets: [VendorOutlet] = []
    private(set) var categories: [FoodCategory] = []
    var draft = VendorFoodDraft()
    var validationError: String?
    var showErrors = false
    var isSaving = false
    var didSave = false

    var errors: VendorRules.FoodErrors {
        VendorRules.validateFood(draft)
    }

    private let repository: VendorCatalogRepository
    private let foodId: String?

    init(repository: VendorCatalogRepository, foodId: String? = nil) {
        self.repository = repository
        self.foodId = foodId
    }

    func load() async {
        do {
            async let outletTask = repository.getMyOutlets()
            async let categoryTask = repository.getCategories()
            outlets = try await outletTask
            categories = try await categoryTask
            guard !outlets.isEmpty else {
                state = .error("No outlet is linked to your account yet.")
                return
            }
            if let foodId {
                draft = try await repository.getFood(foodId)
            } else {
                draft.outletId = outlets[0].id
            }
            state = .loaded
        } catch is CancellationError {
        } catch {
            state = .error(error.localizedDescription)
        }
    }

    func save() async {
        guard !isSaving else { return }
        showErrors = true
        let errors = VendorRules.validateFood(draft)
        guard !errors.any else {
            validationError = nil
            return
        }
        isSaving = true
        validationError = nil
        defer { isSaving = false }
        do {
            _ = try await repository.saveFood(draft)
            didSave = true
        } catch {
            validationError = error.localizedDescription
        }
    }
}

struct VendorFoodEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: VendorFoodEditorViewModel
    private let onSaved: (() -> Void)?

    init(repository: VendorCatalogRepository, foodId: String? = nil, onSaved: (() -> Void)? = nil) {
        self.onSaved = onSaved
        _viewModel = State(initialValue: VendorFoodEditorViewModel(repository: repository, foodId: foodId))
    }

    var body: some View {
        Group {
            switch viewModel.state {
            case .loading: GagLoadingView(message: "Loading item…")
            case .error(let message):
                GagErrorView(message: message) { Task { await viewModel.load() } }
            case .loaded:
                Form {
                    if viewModel.outlets.count > 1 && viewModel.draft.id == nil {
                        Section("Outlet") {
                            Picker("Outlet", selection: $viewModel.draft.outletId) {
                                ForEach(viewModel.outlets) { Text($0.name).tag($0.id) }
                            }
                        }
                    }
                    Section("Details") {
                        TextField("Name", text: $viewModel.draft.name)
                        fieldError(viewModel.errors.name)
                        TextField("Description", text: $viewModel.draft.description, axis: .vertical)
                            .lineLimit(2...5)
                        fieldError(viewModel.errors.description)
                        TextField("Price (₹)", text: $viewModel.draft.priceText)
                            .keyboardType(.decimalPad)
                        fieldError(viewModel.errors.price)
                        TextField("Preparation minutes", text: $viewModel.draft.prepTimeText)
                            .keyboardType(.numberPad)
                        fieldError(viewModel.errors.prep)
                        Picker("Category", selection: $viewModel.draft.categoryId) {
                            Text("Choose category").tag("")
                            ForEach(viewModel.categories) { category in
                                Text("\(category.emoji) \(category.name)".trimmingCharacters(in: .whitespaces))
                                    .tag(category.id)
                            }
                        }
                        fieldError(viewModel.errors.category)
                        TextField("Image URL (optional)", text: $viewModel.draft.imageUrl)
                            .keyboardType(.URL)
                        fieldError(viewModel.errors.image)
                    }
                    Section {
                        Toggle("Vegetarian", isOn: $viewModel.draft.isVeg)
                        Toggle("Available to order", isOn: $viewModel.draft.isAvailable)
                    }
                    if let validationError = viewModel.validationError {
                        Text(validationError).foregroundStyle(GagColors.error)
                    }
                    Section {
                        Button(viewModel.draft.id == nil ? "Create item" : "Save changes") {
                            Task { await viewModel.save() }
                        }
                        .disabled(viewModel.isSaving)
                    }
                }
            }
        }
        .navigationTitle(viewModel.draft.id == nil ? "Add item" : "Edit item")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if case .loading = viewModel.state { await viewModel.load() }
        }
        .onChange(of: viewModel.didSave) { _, saved in
            if saved {
                onSaved?()
                dismiss()
            }
        }
    }

    @ViewBuilder
    private func fieldError(_ message: String?) -> some View {
        if viewModel.showErrors, let message {
            Text(message)
                .font(.caption)
                .foregroundStyle(GagColors.error)
        }
    }
}

@MainActor
@Observable
final class VendorInventoryViewModel {
    enum Filter: Hashable { case all, attention, out }
    private(set) var state: LoadState = .loading
    private(set) var rows: [VendorInventoryRow] = []
    var filter: Filter = .all
    var editing: VendorInventoryRow?
    var quantityText = ""
    var lowThresholdText = ""
    var actionError: String?
    var message: String?
    var isBusy = false

    enum LoadState { case loading, loaded, error(String) }
    private let repository: VendorCatalogRepository

    init(repository: VendorCatalogRepository) { self.repository = repository }

    var visibleRows: [VendorInventoryRow] {
        switch filter {
        case .all: rows
        case .attention: rows.filter { $0.status == .low || $0.status == .outOfStock || $0.status == .notTracked }
        case .out: rows.filter { $0.status == .outOfStock }
        }
    }

    func load() async {
        do {
            rows = try await repository.getInventory()
            state = .loaded
        } catch is CancellationError {
        } catch {
            state = rows.isEmpty ? .error(error.localizedDescription) : .loaded
            actionError = error.localizedDescription
        }
    }

    func beginEdit(_ row: VendorInventoryRow) {
        editing = row
        quantityText = row.quantity >= 100_000 ? "" : String(row.quantity)
        lowThresholdText = String(row.lowStockThreshold)
        actionError = nil
    }

    func saveEdit() async {
        guard let row = editing, !isBusy else { return }
        let trimmedQty = quantityText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLow = lowThresholdText.trimmingCharacters(in: .whitespacesAndNewlines)
        if let error = VendorRules.validateStock(trimmedQty) {
            actionError = error
            return
        }
        if let error = VendorRules.validateLowThreshold(trimmedLow) {
            actionError = error
            return
        }
        guard let quantity = Int(trimmedQty), let low = Int(trimmedLow) else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            try await repository.setStock(
                inventoryId: row.inventoryId,
                expectedQuantity: row.quantity,
                newQuantity: quantity,
                lowStockThreshold: low
            )
            editing = nil
            actionError = nil
            message = "Stock updated"
            await load()
        } catch {
            actionError = error.localizedDescription
            await load()
        }
    }

    func toggleAvailability(_ row: VendorInventoryRow) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            try await repository.setFoodAvailability(foodId: row.foodItemId, available: !row.isAvailable)
            await load()
        } catch {
            actionError = error.localizedDescription
        }
    }
}

struct VendorInventoryView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: VendorInventoryViewModel

    init(repository: VendorCatalogRepository) {
        _viewModel = State(initialValue: VendorInventoryViewModel(repository: repository))
    }

    var body: some View {
        Group {
            switch viewModel.state {
            case .loading: GagLoadingView(message: "Loading inventory…")
            case .error(let message):
                GagErrorView(message: message) { Task { await viewModel.load() } }
            case .loaded:
                List {
                    Picker("Filter", selection: $viewModel.filter) {
                        Text("All").tag(VendorInventoryViewModel.Filter.all)
                        Text("Needs attention").tag(VendorInventoryViewModel.Filter.attention)
                        Text("Out of stock").tag(VendorInventoryViewModel.Filter.out)
                    }
                    if let message = viewModel.message {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(GagColors.success)
                    }
                    if let actionError = viewModel.actionError, viewModel.editing == nil {
                        Text(actionError)
                            .font(.caption)
                            .foregroundStyle(GagColors.error)
                    }
                    ForEach(viewModel.visibleRows) { row in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(row.foodName).font(.headline)
                                Text(stockLabel(row))
                                    .font(.subheadline)
                                    .foregroundStyle(stockColor(row))
                                if !row.isAvailable { Text("Hidden from students").font(.caption) }
                            }
                            Spacer()
                            Button("Edit") { viewModel.beginEdit(row) }
                            Toggle("", isOn: Binding(
                                get: { row.isAvailable },
                                set: { _ in Task { await viewModel.toggleAvailability(row) } }
                            ))
                            .labelsHidden()
                        }
                    }
                }
                .overlay {
                    if viewModel.visibleRows.isEmpty {
                        GagEmptyView(icon: "shippingbox", title: "No inventory items", message: "Add menu items first.")
                    }
                }
            }
        }
        .navigationTitle("Inventory")
        .refreshable { await viewModel.load() }
        .task {
            if case .loading = viewModel.state { await viewModel.load() }
        }
        .alert("Edit stock", isPresented: Binding(
            get: { viewModel.editing != nil },
            set: { if !$0 { viewModel.editing = nil } }
        )) {
            TextField("Quantity", text: $viewModel.quantityText).keyboardType(.numberPad)
            TextField("Warn at", text: $viewModel.lowThresholdText).keyboardType(.numberPad)
            Button("Save") { Task { await viewModel.saveEdit() } }
            Button("Cancel", role: .cancel) { viewModel.editing = nil }
        } message: {
            Text(viewModel.actionError ?? "Stock saves use compare-and-set so an order cannot be overwritten accidentally.")
        }
    }

    private func stockLabel(_ row: VendorInventoryRow) -> String {
        switch row.status {
        case .outOfStock: "Out of stock"
        case .low: "Low: \(row.quantity) left"
        case .ok: "\(row.quantity) in stock"
        case .notTracked: "Not tracked (unlimited)"
        }
    }

    private func stockColor(_ row: VendorInventoryRow) -> Color {
        switch row.status {
        case .outOfStock: GagColors.error
        case .low: GagColors.warning
        case .ok, .notTracked: GagColors.onSurfaceVariant
        }
    }
}
