import SwiftUI

@MainActor
@Observable
final class VendorOutletSettingsViewModel {
    enum State { case loading, loaded, error(String) }
    private(set) var state: State = .loading
    private(set) var outlets: [VendorOutlet] = []
    var selectedOutletId = ""
    var isOpen = false
    var description = ""
    var phone = ""
    var openTime = "08:00"
    var closeTime = "22:00"
    var daysOpen: Set<String> = []
    var isSaving = false
    var message: String?

    private let repository: VendorCatalogRepository
    private let days = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    init(repository: VendorCatalogRepository) { self.repository = repository }
    var allDays: [String] { days }

    var selectedOutlet: VendorOutlet? {
        outlets.first { $0.id == selectedOutletId }
    }

    func load() async {
        do {
            outlets = try await repository.getMyOutlets()
            guard let first = outlets.first else {
                state = .error("No outlet is linked to your account yet.")
                return
            }
            select(first.id)
            state = .loaded
        } catch is CancellationError {
        } catch { state = .error(error.localizedDescription) }
    }

    func select(_ id: String) {
        guard let outlet = outlets.first(where: { $0.id == id }) else { return }
        selectedOutletId = id
        isOpen = outlet.isOpen
        // Prefill from the server row. Blanking these fields would overwrite
        // the outlet's description, phone and hours on the next save.
        description = outlet.description
        phone = outlet.phone
        openTime = outlet.openTime
        closeTime = outlet.closeTime
        daysOpen = Set(outlet.daysOpen)
    }

    func save() async {
        guard !isSaving else { return }
        guard !selectedOutletId.isEmpty else { return }
        if let error = VendorRules.validateHours(open: openTime, close: closeTime) {
            message = error
            return
        }
        if let error = VendorRules.validatePhone(phone) {
            message = error
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            try await repository.updateOutlet(
                outletId: selectedOutletId,
                isOpen: isOpen,
                description: description,
                phone: phone,
                openTime: openTime,
                closeTime: closeTime,
                daysOpen: days.filter { daysOpen.contains($0) }
            )
            message = "Outlet saved."
            // Keep the form as typed; refresh the list so a later switch uses
            // the server's values.
            if let refreshed = try? await repository.getMyOutlets() {
                outlets = refreshed
            }
        } catch { message = error.localizedDescription }
    }
}

struct VendorOutletSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: VendorOutletSettingsViewModel
    private let repository: VendorCatalogRepository

    init(repository: VendorCatalogRepository) {
        self.repository = repository
        _viewModel = State(initialValue: VendorOutletSettingsViewModel(repository: repository))
    }

    var body: some View {
        Group {
            switch viewModel.state {
            case .loading: GagLoadingView(message: "Loading outlet…")
            case .error(let error): GagErrorView(message: error) { Task { await viewModel.load() } }
            case .loaded:
                Form {
                    if viewModel.outlets.count > 1 {
                        Picker("Outlet", selection: $viewModel.selectedOutletId) {
                            ForEach(viewModel.outlets) { Text($0.name).tag($0.id) }
                        }
                        .onChange(of: viewModel.selectedOutletId) { _, id in viewModel.select(id) }
                    }
                    if let outlet = viewModel.selectedOutlet, !outlet.isActive {
                        Section {
                            Label(
                                "This outlet is inactive. Contact management to reactivate it.",
                                systemImage: "exclamationmark.triangle.fill"
                            )
                            .font(GagTypography.bodySmall)
                            .foregroundStyle(GagColors.error)
                        }
                    }
                    Section("Outlet") {
                        Toggle("Open for orders", isOn: $viewModel.isOpen)
                        Text("Your own open/closed switch. Separate from management suspension.")
                            .font(.caption)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                        TextField("Description", text: Binding(
                            get: { viewModel.description },
                            set: { viewModel.description = String($0.prefix(300)) }
                        ), axis: .vertical)
                            .lineLimit(2...4)
                        TextField("Phone", text: Binding(
                            get: { viewModel.phone },
                            set: { viewModel.phone = String($0.prefix(20)) }
                        ))
                            .keyboardType(.phonePad)
                        if let error = phoneError {
                            Text(error)
                                .font(.caption)
                                .foregroundStyle(GagColors.error)
                        }
                    }
                    Section("Hours") {
                        TextField("Opens (HH:mm)", text: Binding(
                            get: { viewModel.openTime },
                            set: { viewModel.openTime = String($0.prefix(5)) }
                        ))
                        TextField("Closes (HH:mm)", text: Binding(
                            get: { viewModel.closeTime },
                            set: { viewModel.closeTime = String($0.prefix(5)) }
                        ))
                        if let error = hoursError {
                            Text(error)
                                .font(.caption)
                                .foregroundStyle(GagColors.error)
                        }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 54), spacing: 6)], alignment: .leading, spacing: 6) {
                            ForEach(viewModel.allDays, id: \.self) { day in
                                Button {
                                    if viewModel.daysOpen.contains(day) {
                                        viewModel.daysOpen.remove(day)
                                    } else {
                                        viewModel.daysOpen.insert(day)
                                    }
                                } label: {
                                    Text(day)
                                        .font(GagTypography.labelMedium)
                                        .foregroundStyle(viewModel.daysOpen.contains(day) ? GagColors.onBrandOrangeContainer : GagColors.onSurface)
                                        .frame(maxWidth: .infinity, minHeight: 34)
                                        .background(viewModel.daysOpen.contains(day) ? GagColors.brandOrangeContainer : GagColors.surfaceVariant)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(viewModel.daysOpen.contains(day) ? .isSelected : [])
                            }
                        }
                    }
                    if let message = viewModel.message {
                        Text(message)
                            .foregroundStyle(message == "Outlet saved." ? GagColors.success : GagColors.error)
                    }
                    Button(viewModel.isSaving ? "Saving…" : "Save outlet") {
                        Task { await viewModel.save() }
                    }
                    .disabled(viewModel.isSaving || hoursError != nil || phoneError != nil)
                    Section("Pickup slots") {
                        NavigationLink {
                            VendorPickupSlotsView(repository: repository)
                        } label: {
                            Label("Manage pickup slots", systemImage: "calendar.badge.clock")
                        }
                    }
                }

            }
        }
        .navigationTitle("Outlet Settings")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if case .loading = viewModel.state { await viewModel.load() }
        }
    }

    private var hoursError: String? {
        VendorRules.validateHours(open: viewModel.openTime, close: viewModel.closeTime)
    }

    private var phoneError: String? {
        VendorRules.validatePhone(viewModel.phone)
    }
}

struct VendorProfileView: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel: ProfileViewModel?
    @State private var name = ""
    @State private var phone = ""
    @State private var message: String?
    @State private var isSuccess = false
    @State private var showSignOutConfirmation = false

    private var phoneError: String? {
        VendorRules.validatePhone(phone)
    }

    var body: some View {
        Group {
            if let viewModel, let user = viewModel.user {
                Form {
                    Section("Account") {
                        Text(user.email)
                        Text("Vendor account · email cannot be changed here")
                            .font(.caption)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                    }

                    Section("Profile") {
                        TextField("Name", text: $name)
                        TextField("Phone", text: $phone)
                            .keyboardType(.phonePad)
                        if let phoneError {
                            Text(phoneError)
                                .font(.caption)
                                .foregroundStyle(GagColors.error)
                        }
                    }
                    if let message {
                        Text(message)
                            .foregroundStyle(isSuccess ? GagColors.success : GagColors.error)
                    }
                    Button(viewModel.isSaving ? "Saving…" : "Save") {
                        Task {
                            let ok = await viewModel.save(
                                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                phone: phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                    ? nil
                                    : phone.trimmingCharacters(in: .whitespacesAndNewlines),
                                registrationNumber: user.registrationNumber
                            )
                            isSuccess = ok
                            message = ok ? "Profile saved." : viewModel.saveError
                        }
                    }
                    .disabled(
                        viewModel.isSaving
                            || name.trimmingCharacters(in: .whitespacesAndNewlines).count < 2
                            || phoneError != nil
                    )
                    Button("Sign Out", role: .destructive) { showSignOutConfirmation = true }
                }
                .confirmationDialog("Sign out of Crave?", isPresented: $showSignOutConfirmation, titleVisibility: .visible) {
                    Button("Sign Out", role: .destructive) {
                        Task { await appState.signOut() }
                    }
                    Button("Cancel", role: .cancel) {}
                }
            } else if let viewModel {
                switch viewModel.state {
                case .error(let error): GagErrorView(message: error) { Task { await viewModel.refresh() } }
                default: GagLoadingView(message: "Loading profile…")
                }
            } else {
                GagLoadingView(message: "Loading profile…")
            }
        }
        .navigationTitle("Profile")
        .task {
            guard viewModel == nil else { return }
            let vm = ProfileViewModel(appState: appState)
            viewModel = vm
            await vm.load()
            name = vm.user?.name ?? ""
            phone = vm.user?.phone ?? ""
        }
    }
}

// MARK: - Pickup slot management

@MainActor
@Observable
final class VendorPickupSlotsViewModel {
    enum State { case loading, loaded, error(String) }
    private(set) var state: State = .loading
    private(set) var outlets: [VendorOutlet] = []
    private(set) var slots: [VendorPickupSlot] = []
    var selectedOutletId = ""
    var selectedDate = Date()
    var showingEditor = false
    var editingSlot: VendorPickupSlot?
    var startTime = "12:00"
    var endTime = "12:30"
    var capacityText = "20"
    var message: String?
    var isBusy = false

    private let repository: VendorCatalogRepository
    private let calendar = Calendar(identifier: .gregorian)
    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone(identifier: "Asia/Kolkata")
        return formatter
    }()

    init(repository: VendorCatalogRepository) { self.repository = repository }
    var dateString: String { dateFormatter.string(from: selectedDate) }

    func load() async {
        do {
            outlets = try await repository.getMyOutlets()
            guard let first = outlets.first else {
                state = .error("No outlet is linked to your account yet.")
                return
            }
            selectedOutletId = first.id
            try await loadSlots()
        } catch is CancellationError {
        } catch { state = .error(error.localizedDescription) }
    }

    func loadSlots() async throws {
        guard !selectedOutletId.isEmpty else { return }
        slots = try await repository.getSlots(outletId: selectedOutletId, date: dateString)
        state = .loaded
    }

    func selectOutlet(_ id: String) {
        selectedOutletId = id
        Task { do { try await loadSlots() } catch { message = error.localizedDescription } }
    }

    func selectDate(_ date: Date) {
        selectedDate = date
        Task { do { try await loadSlots() } catch { message = error.localizedDescription } }
    }

    func newSlot() {
        editingSlot = nil
        startTime = "12:00"
        endTime = "12:30"
        capacityText = "20"
        showingEditor = true
    }

    func edit(_ slot: VendorPickupSlot) {
        editingSlot = slot
        startTime = slot.startTime
        endTime = slot.endTime
        capacityText = String(slot.capacity)
        showingEditor = true
    }

    func save() async {
        guard !isBusy else { return }
        let trimmedCapacity = capacityText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let capacity = Int(trimmedCapacity) else {
            message = "Capacity must be between 1 and \(VendorRules.maxSlotCapacity)."
            return
        }
        if let editingSlot {
            if let error = VendorRules.validateCapacityChange(editingSlot, newCapacity: capacity) {
                message = error
                return
            }
        } else if let error = VendorRules.validateNewSlot(
            date: dateString,
            startTime: startTime,
            endTime: endTime,
            capacity: capacity,
            existing: slots
        ) {
            message = error
            return
        }
        isBusy = true
        defer { isBusy = false }
        do {
            if let editingSlot {
                try await repository.updateSlotCapacity(editingSlot, capacity: capacity)
            } else {
                try await repository.createSlot(outletId: selectedOutletId, date: dateString, startTime: startTime, endTime: endTime, capacity: capacity)
            }
            showingEditor = false
            message = editingSlot == nil ? "Slot added" : "Capacity updated"
            try await loadSlots()
        } catch {
            message = error.localizedDescription
            try? await loadSlots()
        }
    }

    func delete(_ slot: VendorPickupSlot) async {
        guard !isBusy else { return }
        if let error = VendorRules.canDeleteSlot(slot) {
            message = error
            return
        }
        isBusy = true
        defer { isBusy = false }
        do {
            try await repository.deleteSlot(slot)
            message = "Slot removed"
            try await loadSlots()
        } catch { message = error.localizedDescription }
    }
}

struct VendorPickupSlotsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: VendorPickupSlotsViewModel
    @State private var slotToDelete: VendorPickupSlot?

    init(repository: VendorCatalogRepository) {
        _viewModel = State(initialValue: VendorPickupSlotsViewModel(repository: repository))
    }

    var body: some View {
        Group {
            switch viewModel.state {
            case .loading: GagLoadingView(message: "Loading pickup slots…")
            case .error(let error): GagErrorView(message: error) { Task { await viewModel.load() } }
            case .loaded:
                List {
                    if viewModel.outlets.count > 1 {
                        Picker("Outlet", selection: $viewModel.selectedOutletId) {
                            ForEach(viewModel.outlets) { Text($0.name).tag($0.id) }
                        }
                        .onChange(of: viewModel.selectedOutletId) { _, id in viewModel.selectOutlet(id) }
                    }
                    DatePicker("Date", selection: Binding(
                        get: { viewModel.selectedDate },
                        set: { viewModel.selectDate($0) }
                    ), in: Date()..., displayedComponents: .date)
                    ForEach(viewModel.slots) { slot in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(slot.startTime)–\(slot.endTime)").font(.headline)
                                Text("\(slot.bookedCount)/\(slot.capacity) booked · \(slot.remaining) remaining")
                                    .font(.caption)
                                    .foregroundStyle(slot.status == .full ? GagColors.error : GagColors.onSurfaceVariant)
                            }
                            Spacer()
                            Button("Capacity") { viewModel.edit(slot) }
                                .disabled(slot.isPast || viewModel.isBusy)
                            Button(role: .destructive) {
                                slotToDelete = slot
                            } label: { Image(systemName: "trash") }
                            .disabled(slot.isPast || slot.bookedCount > 0 || viewModel.isBusy)
                        }
                    }
                    if viewModel.slots.isEmpty {
                        Text("No slots for this day yet.")
                            .foregroundStyle(GagColors.onSurfaceVariant)
                    }
                }
                .refreshable { try? await viewModel.loadSlots() }
            }
        }
        .navigationTitle("Pickup Slots")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("Add", systemImage: "plus") { viewModel.newSlot() } }
        }
        .confirmationDialog(
            "Delete this pickup slot?",
            isPresented: Binding(
                get: { slotToDelete != nil },
                set: { if !$0 { slotToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete Slot", role: .destructive) {
                if let slot = slotToDelete {
                    slotToDelete = nil
                    Task { await viewModel.delete(slot) }
                }
            }
            Button("Cancel", role: .cancel) { slotToDelete = nil }
        }
        .task {
            if case .loading = viewModel.state { await viewModel.load() }
        }
        .sheet(isPresented: $viewModel.showingEditor) {
            NavigationStack {
                Form {
                    if viewModel.editingSlot == nil {
                        TextField("Start (HH:mm)", text: $viewModel.startTime)
                        TextField("End (HH:mm)", text: $viewModel.endTime)
                    } else {
                        Text("\(viewModel.editingSlot?.startTime ?? "")–\(viewModel.editingSlot?.endTime ?? "")")
                    }
                    TextField("Capacity", text: $viewModel.capacityText)
                        .keyboardType(.numberPad)
                }
                .navigationTitle(viewModel.editingSlot == nil ? "Add Slot" : "Change Capacity")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { viewModel.showingEditor = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { Task { await viewModel.save() } }
                            .disabled(viewModel.isBusy)
                    }
                }
            }
            .presentationDetents([.medium])
        }
        .alert("Pickup slot", isPresented: Binding(
            get: { viewModel.message != nil },
            set: { if !$0 { viewModel.message = nil } }
        )) {
            Button("OK") { viewModel.message = nil }
        } message: {
            Text(viewModel.message ?? "")
        }
    }
}
