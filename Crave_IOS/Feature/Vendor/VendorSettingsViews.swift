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
        // The list contract intentionally stays small; these fields retain
        // safe defaults until the full outlet DTO is requested.
        description = ""
        phone = ""
        daysOpen = Set(days)
    }

    func save() async {
        guard !isSaving else { return }
        guard !selectedOutletId.isEmpty else { return }
        guard let open = minutes(openTime), let close = minutes(closeTime), close > open else {
            message = "Closing time must be after opening time."
            return
        }
        guard phone.isEmpty || phone.allSatisfy({ $0.isNumber || "+ ()-".contains($0) }) else {
            message = "Enter a valid phone number or leave it empty."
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
        } catch { message = error.localizedDescription }
    }

    private func minutes(_ value: String) -> Int? {
        let parts = value.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]), (0...23).contains(h), (0...59).contains(m) else { return nil }
        return h * 60 + m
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
                    Section("Outlet") {
                        Toggle("Open for orders", isOn: $viewModel.isOpen)
                        TextField("Description", text: $viewModel.description, axis: .vertical)
                            .lineLimit(2...4)
                        TextField("Phone", text: $viewModel.phone)
                            .keyboardType(.phonePad)
                    }
                    Section("Hours") {
                        TextField("Opens (HH:mm)", text: $viewModel.openTime)
                        TextField("Closes (HH:mm)", text: $viewModel.closeTime)
                        ForEach(viewModel.allDays, id: \.self) { day in
                            Toggle(day, isOn: Binding(
                                get: { viewModel.daysOpen.contains(day) },
                                set: { if $0 { viewModel.daysOpen.insert(day) } else { viewModel.daysOpen.remove(day) } }
                            ))
                        }
                    }
                    if let message = viewModel.message {
                        Text(message)
                            .foregroundStyle(message == "Outlet saved." ? GagColors.success : GagColors.error)
                    }
                    Button(viewModel.isSaving ? "Saving…" : "Save outlet") {
                        Task { await viewModel.save() }
                    }
                    .disabled(viewModel.isSaving)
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
        .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() } } }
        .task {
            if case .loading = viewModel.state { await viewModel.load() }
        }
    }
}

struct VendorProfileView: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel: ProfileViewModel?
    @State private var name = ""
    @State private var phone = ""
    @State private var message: String?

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
                    }
                    if let message { Text(message).foregroundStyle(GagColors.error) }
                    Button(viewModel.isSaving ? "Saving…" : "Save") {
                        Task {
                            let ok = await viewModel.save(name: name.trimmingCharacters(in: .whitespacesAndNewlines), phone: phone.isEmpty ? nil : phone, registrationNumber: user.registrationNumber)
                            message = ok ? nil : viewModel.saveError
                        }
                    }
                    .disabled(viewModel.isSaving || name.trimmingCharacters(in: .whitespacesAndNewlines).count < 2)
                    Button("Sign Out", role: .destructive) { Task { await appState.signOut() } }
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
        guard !isBusy, let capacity = Int(capacityText), (1...500).contains(capacity) else {
            message = "Capacity must be between 1 and 500."
            return
        }
        isBusy = true
        defer { isBusy = false }
        do {
            if let editingSlot {
                try await repository.updateSlotCapacity(editingSlot, capacity: capacity)
            } else {
                guard startTime < endTime else {
                    message = "End time must be after start time."
                    return
                }
                try await repository.createSlot(outletId: selectedOutletId, date: dateString, startTime: startTime, endTime: endTime, capacity: capacity)
            }
            showingEditor = false
            message = editingSlot == nil ? "Slot added." : "Capacity updated."
            try await loadSlots()
        } catch {
            message = error.localizedDescription
            try? await loadSlots()
        }
    }

    func delete(_ slot: VendorPickupSlot) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            try await repository.deleteSlot(slot)
            message = "Slot removed."
            try await loadSlots()
        } catch { message = error.localizedDescription }
    }
}

struct VendorPickupSlotsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: VendorPickupSlotsViewModel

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
                                Task { await viewModel.delete(slot) }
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
            ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() } }
            ToolbarItem(placement: .topBarTrailing) { Button("Add", systemImage: "plus") { viewModel.newSlot() } }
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
