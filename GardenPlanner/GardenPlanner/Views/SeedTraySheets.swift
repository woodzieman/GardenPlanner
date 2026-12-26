import SwiftData
import SwiftUI
import UIKit

// MARK: - Variety name picker (shared by cell editing and bulk fill)

/// A free-text variety field with optional plant-library suggestions.
/// Free text is the primary input — a seed packet may not be in the
/// bundled database — and tapping a suggestion fills the field in.
struct VarietyNamePicker: View {
    @Binding var varietyName: String
    @State private var varieties: [Variety] = []
    @State private var searchQuery = ""

    private var suggestions: [Variety] {
        let query = searchQuery.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return [] }
        return varieties.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Variety (e.g. Tomatoes)", text: $varietyName)
            Text("Tip: tap the microphone on the keyboard to dictate the variety by voice.")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("Search plant library…", text: $searchQuery)
                .textFieldStyle(.roundedBorder)
            if !searchQuery.isEmpty {
                if suggestions.isEmpty {
                    Text("No library match — you can still use a custom name above.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(suggestions.prefix(30)) { variety in
                        Button {
                            varietyName = variety.name
                            searchQuery = ""
                        } label: {
                            HStack {
                                Text(variety.name)
                                Spacer()
                                Text(variety.category.rawValue.capitalized)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .task {
            varieties = await PlantDatabaseService.shared.loadVarieties()
        }
    }
}

// MARK: - New tray

struct NewSeedTraySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SeedTrayType.sortOrder) private var types: [SeedTrayType]
    @Query(sort: \Garden.name) private var gardens: [Garden]
    @Query private var trays: [SeedTray]

    private enum Source: String, CaseIterable, Identifiable {
        case existing = "Existing type"
        case custom = "Custom type"
        var id: String { rawValue }
    }

    @State private var source: Source = .existing
    @State private var selectedTypeID: UUID?
    @State private var customName = ""
    @State private var customRows = 4
    @State private var customColumns = 4
    @State private var customLengthInches = 24.0
    @State private var customWidthInches = 24.0
    @State private var name = ""
    @State private var gardenID: UUID? = nil
    @State private var location = ""
    @State private var sowingDate = Date()
    @State private var notes = ""

    private var customIsValid: Bool {
        !customName.trimmingCharacters(in: .whitespaces).isEmpty
            && SeedTrayMath.isValidType(
                rows: customRows, columns: customColumns,
                lengthInches: customLengthInches, widthInches: customWidthInches
            )
    }

    private var canCreate: Bool {
        switch source {
        case .existing: selectedTypeID != nil
        case .custom: customIsValid
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Tray Type") {
                    Picker("Source", selection: $source) {
                        ForEach(Source.allCases) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    switch source {
                    case .existing:
                        if types.isEmpty {
                            Text(
                                "No tray types yet — add a custom type or restart the app to load the built-in presets."
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        ForEach(types) { type in
                            Button {
                                selectedTypeID = type.id
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(type.name)
                                        Text("\(type.gridLabel) · \(type.dimensionLabel) · \(type.cellSizeLabel)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if selectedTypeID == type.id {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(Color.gardenPrimary)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    case .custom:
                        TextField("Type name (e.g. 6 × 12 · 72 cells)", text: $customName)
                        Stepper(
                            "Rows: \(customRows)",
                            value: $customRows,
                            in: SeedTrayMath.minRows ... SeedTrayMath.maxRows
                        )
                        Stepper(
                            "Columns: \(customColumns)",
                            value: $customColumns,
                            in: SeedTrayMath.minColumns ... SeedTrayMath.maxColumns
                        )
                        Stepper(
                            "Length: \(Int(customLengthInches))″",
                            value: $customLengthInches,
                            in: SeedTrayMath.minDimensionInches ... SeedTrayMath.maxDimensionInches,
                            step: 1
                        )
                        Stepper(
                            "Width: \(Int(customWidthInches))″",
                            value: $customWidthInches,
                            in: SeedTrayMath.minDimensionInches ... SeedTrayMath.maxDimensionInches,
                            step: 1
                        )
                        Text(
                            "\(SeedTrayMath.totalCells(rows: customRows, columns: customColumns)) cells · \(SeedTrayMath.formatLength(customLengthInches / Double(max(1, customColumns)))) × \(SeedTrayMath.formatLength(customWidthInches / Double(max(1, customRows)))) cells"
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }

                Section("Tray") {
                    TextField("Name (optional)", text: $name)
                    Picker("Garden", selection: $gardenID) {
                        Text("No garden").tag(UUID?.none)
                        ForEach(gardens) { garden in
                            Text(garden.name).tag(UUID?.some(garden.id))
                        }
                    }
                    TextField("Location (e.g. South windowsill)", text: $location)
                    DatePicker("Sowing date", selection: $sowingDate, displayedComponents: [.date])
                    TextField("Notes (optional)", text: $notes)
                }
            }
            .navigationTitle("New Seed Tray")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if selectedTypeID == nil, let first = types.first {
                    selectedTypeID = first.id
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { createTray() }
                        .disabled(!canCreate)
                }
            }
        }
    }

    private func createTray() {
        let type: SeedTrayType
        switch source {
        case .existing:
            guard let selectedTypeID, let found = types.first(where: { $0.id == selectedTypeID }) else { return }
            type = found
        case .custom:
            guard customIsValid else { return }
            type = SeedTrayType(
                name: customName.trimmingCharacters(in: .whitespaces),
                rows: customRows, columns: customColumns,
                lengthInches: customLengthInches, widthInches: customWidthInches,
                sortOrder: types.count
            )
            modelContext.insert(type)
        }

        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        let displayName = trimmedName.isEmpty
            ? "\(type.name) #\(trays.count(where: { $0.type?.id == type.id }) + 1)"
            : trimmedName
        SeedTray.make(
            from: type, name: displayName, gardenID: gardenID,
            location: location.trimmingCharacters(in: .whitespaces),
            sowingDate: sowingDate, notes: notes,
            context: modelContext
        )
        dismiss()
    }
}

// MARK: - Edit tray details

struct EditSeedTraySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Garden.name) private var gardens: [Garden]

    let tray: SeedTray

    @State private var name: String
    @State private var gardenID: UUID?
    @State private var location: String
    @State private var sowingDate: Date
    @State private var notes: String

    init(tray: SeedTray) {
        self.tray = tray
        _name = State(initialValue: tray.name)
        _gardenID = State(initialValue: tray.gardenID)
        _location = State(initialValue: tray.location)
        _sowingDate = State(initialValue: tray.sowingDate ?? Date())
        _notes = State(initialValue: tray.notes)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Tray") {
                    TextField("Name", text: $name)
                    Picker("Garden", selection: $gardenID) {
                        Text("No garden").tag(UUID?.none)
                        ForEach(gardens) { garden in
                            Text(garden.name).tag(UUID?.some(garden.id))
                        }
                    }
                    TextField("Location", text: $location)
                    DatePicker("Sowing date", selection: $sowingDate, displayedComponents: [.date])
                    TextField("Notes (optional)", text: $notes)
                }
                Section {
                    Text(
                        "The tray's type — its rows × columns and cell size — is fixed when the tray is created. To change it, create a new tray from a different type."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Edit Tray")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                }
            }
        }
    }

    private func save() {
        tray.name = name.trimmingCharacters(in: .whitespaces)
        tray.gardenID = gardenID
        tray.location = location.trimmingCharacters(in: .whitespaces)
        tray.sowingDate = sowingDate
        tray.notes = notes
        try? modelContext.save()
        dismiss()
    }
}

// MARK: - Edit one cell

struct EditSeedCellSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let cell: SeedCell

    @State private var varietyName: String
    @State private var status: SeedCellStatus
    @State private var sowDate: Date
    @State private var germinatedDate: Date
    @State private var seedsSown: Int
    @State private var notes: String

    init(cell: SeedCell) {
        self.cell = cell
        _varietyName = State(initialValue: cell.varietyName)
        _status = State(initialValue: cell.status)
        _sowDate = State(initialValue: cell.sowDate ?? Date())
        _germinatedDate = State(initialValue: cell.germinatedDate ?? Date())
        _seedsSown = State(initialValue: max(1, cell.seedsSown))
        _notes = State(initialValue: cell.notes)
    }

    private var showsGerminatedDate: Bool {
        switch status {
        case .germinated, .seedling, .readyToTransplant, .transplanted: true
        case .empty, .sown, .failed: false
        }
    }

    private var canSave: Bool {
        status == .empty || !varietyName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Cell \(cell.positionLabel)") {
                    VarietyNamePicker(varietyName: $varietyName)
                    Picker("Status", selection: $status) {
                        ForEach(SeedCellStatus.allCases, id: \.self) { option in
                            Text(option.label).tag(option)
                        }
                    }
                    if status != .empty {
                        DatePicker("Sow date", selection: $sowDate, displayedComponents: [.date])
                        Stepper("Seeds sown: \(seedsSown)", value: $seedsSown, in: 1 ... 12)
                    }
                    if showsGerminatedDate {
                        DatePicker("Germinated", selection: $germinatedDate, displayedComponents: [.date])
                    }
                    TextField("Notes (optional)", text: $notes)
                }
                if !cell.isEmpty {
                    Section {
                        Button("Clear Cell", role: .destructive) {
                            cell.clear()
                            try? modelContext.save()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(cell.isEmpty ? "Sow Cell \(cell.positionLabel)" : cell.varietyName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!canSave)
                }
            }
        }
    }

    private func save() {
        if status == .empty {
            cell.clear()
        } else {
            cell.varietyName = varietyName.trimmingCharacters(in: .whitespaces)
            cell.status = status
            cell.sowDate = sowDate
            cell.germinatedDate = showsGerminatedDate ? germinatedDate : nil
            cell.seedsSown = seedsSown
            cell.notes = notes
        }
        try? modelContext.save()
        dismiss()
    }
}

// MARK: - Fill empty cells

struct FillEmptyCellsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let tray: SeedTray

    @State private var varietyName = ""
    @State private var sowDate = Date()
    @State private var seedsPerCell = 1

    private var emptyCells: [SeedCell] { tray.sortedCells.filter(\.isEmpty) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Fill \(emptyCells.count) empty cell\(emptyCells.count == 1 ? "" : "s")") {
                    VarietyNamePicker(varietyName: $varietyName)
                    DatePicker("Sow date", selection: $sowDate, displayedComponents: [.date])
                    Stepper("Seeds per cell: \(seedsPerCell)", value: $seedsPerCell, in: 1 ... 12)
                }
                Section {
                    Text("Only empty cells are filled — sown cells keep their variety and dates.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Fill Empty Cells")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sow \(emptyCells.count) Cells") { fill() }
                        .disabled(varietyName.trimmingCharacters(in: .whitespaces).isEmpty || emptyCells.isEmpty)
                }
            }
        }
    }

    private func fill() {
        for cell in emptyCells {
            cell.sow(
                varietyName: varietyName.trimmingCharacters(in: .whitespaces),
                date: sowDate,
                seedsSown: seedsPerCell
            )
        }
        try? modelContext.save()
        dismiss()
    }
}

// MARK: - Sow selected cells (drag-select bulk action)

/// Sows an arbitrary selection of cells (from the tray grid's drag-select).
/// Empty cells get the variety; already-sown cells keep theirs — same
/// semantics as `FillEmptyCellsSheet`, but for a hand-picked set.
struct SowSelectionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let cells: [SeedCell]

    @State private var varietyName = ""
    @State private var seedsPerCell = 2

    private var emptyCount: Int { cells.filter(\.isEmpty).count }

    var body: some View {
        NavigationStack {
            Form {
                Section("Sow \(cells.count) selected cell\(cells.count == 1 ? "" : "s")") {
                    VarietyNamePicker(varietyName: $varietyName)
                    Stepper("Seeds per cell: \(seedsPerCell)", value: $seedsPerCell, in: 1 ... 12)
                }
                Section {
                    Text(
                        "Only the \(emptyCount) empty cell\(emptyCount == 1 ? "" : "s") in the selection are sown — sown cells keep their variety and dates."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Sow Selection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sow \(emptyCount) Cell\(emptyCount == 1 ? "" : "s")") { sow() }
                        .disabled(varietyName.trimmingCharacters(in: .whitespaces).isEmpty || emptyCount == 0)
                }
            }
        }
    }

    private func sow() {
        _ = try? SeedTrayIntentService.sow(
            cells: cells,
            varietyName: varietyName,
            seedsPerCell: seedsPerCell,
            context: modelContext
        )
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

// MARK: - Tray types management

struct TrayTypesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SeedTrayType.sortOrder) private var types: [SeedTrayType]
    @Query private var trays: [SeedTray]

    @State private var showingNewType = false
    @State private var typeToEdit: SeedTrayType?
    @State private var showInUseAlert = false

    var body: some View {
        NavigationStack {
            List {
                Section("Tray Types") {
                    ForEach(types) { type in
                        if type.isBuiltIn {
                            typeRow(type)
                        } else {
                            Button {
                                typeToEdit = type
                            } label: {
                                typeRow(type)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Edit…") { typeToEdit = type }
                                Button("Delete…", role: .destructive) {
                                    if (type.trays ?? []).isEmpty {
                                        delete(type)
                                    } else {
                                        showInUseAlert = true
                                    }
                                }
                            }
                        }
                    }
                }
                Section {
                    Text(
                        "Built-in types match the trays on hand. Custom types let you track any cell count — 6-packs, 72-cell flats, whatever you pick up next."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Tray Types")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        showingNewType = true
                    } label: {
                        Label("Add Tray Type", systemImage: "plus")
                    }
                    .accessibilityLabel("Add a custom tray type")
                }
            }
            .sheet(isPresented: $showingNewType) { TrayTypeFormSheet(type: nil) }
            .sheet(item: $typeToEdit) { type in TrayTypeFormSheet(type: type) }
            .alert("Tray type is in use", isPresented: $showInUseAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Delete the trays using this type first, then you can remove the type.")
            }
        }
    }

    private func typeRow(_ type: SeedTrayType) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "square.grid.3x3")
                .foregroundStyle(Color.gardenPrimary)
            VStack(alignment: .leading, spacing: 2) {
                Text(type.name).fontWeight(.medium)
                Text("\(type.gridLabel) · \(type.dimensionLabel) · \(type.cellSizeLabel)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(trays.count(where: { $0.type?.id == type.id })) in use")
                .font(.caption)
                .foregroundStyle(.secondary)
            if type.isBuiltIn {
                Text("Built-in")
                    .font(.caption2)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.gardenPrimary.opacity(0.12), in: Capsule())
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func delete(_ type: SeedTrayType) {
        modelContext.delete(type)
        try? modelContext.save()
    }
}

struct TrayTypeFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let type: SeedTrayType?

    @State private var name: String
    @State private var rows: Int
    @State private var columns: Int
    @State private var lengthInches: Double
    @State private var widthInches: Double
    @State private var showDeleteConfirm = false

    init(type: SeedTrayType?) {
        self.type = type
        _name = State(initialValue: type?.name ?? "")
        _rows = State(initialValue: type?.rows ?? 4)
        _columns = State(initialValue: type?.columns ?? 4)
        _lengthInches = State(initialValue: type?.lengthInches ?? 24)
        _widthInches = State(initialValue: type?.widthInches ?? 24)
    }

    private var isEditing: Bool { type != nil }
    private var inUse: Bool { !(type?.trays ?? []).isEmpty }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && SeedTrayMath.isValidType(
                rows: rows,
                columns: columns,
                lengthInches: lengthInches,
                widthInches: widthInches
            )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Tray Type") {
                    TextField("Name (e.g. 6 × 12 · 72 cells)", text: $name)
                    Stepper("Rows: \(rows)", value: $rows, in: SeedTrayMath.minRows ... SeedTrayMath.maxRows)
                    Stepper(
                        "Columns: \(columns)",
                        value: $columns,
                        in: SeedTrayMath.minColumns ... SeedTrayMath.maxColumns
                    )
                    Stepper(
                        "Length: \(Int(lengthInches))″",
                        value: $lengthInches,
                        in: SeedTrayMath.minDimensionInches ... SeedTrayMath.maxDimensionInches,
                        step: 1
                    )
                    Stepper(
                        "Width: \(Int(widthInches))″",
                        value: $widthInches,
                        in: SeedTrayMath.minDimensionInches ... SeedTrayMath.maxDimensionInches,
                        step: 1
                    )
                    Text(
                        "\(SeedTrayMath.totalCells(rows: rows, columns: columns)) cells · \(SeedTrayMath.formatLength(lengthInches / Double(max(1, columns)))) × \(SeedTrayMath.formatLength(widthInches / Double(max(1, rows)))) cells"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                if isEditing, inUse {
                    Section {
                        Text(
                            "This type is in use. Changing rows or columns only affects new trays — existing trays keep their grid."
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
                if isEditing, type?.isBuiltIn != true {
                    Section {
                        Button("Delete Tray Type", role: .destructive) { showDeleteConfirm = true }
                    }
                }
            }
            .navigationTitle(isEditing ? "Edit Tray Type" : "New Tray Type")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Save" : "Create") { save() }
                        .disabled(!canSave)
                }
            }
            .confirmationDialog("Delete this tray type?", isPresented: $showDeleteConfirm) {
                Button("Delete", role: .destructive) {
                    if let type, !inUse {
                        modelContext.delete(type)
                        try? modelContext.save()
                    }
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Trays already created from this type are not affected.")
            }
        }
    }

    private func save() {
        if let type {
            type.name = name.trimmingCharacters(in: .whitespaces)
            type.rows = rows
            type.columns = columns
            type.lengthInches = lengthInches
            type.widthInches = widthInches
        } else {
            modelContext.insert(SeedTrayType(
                name: name.trimmingCharacters(in: .whitespaces),
                rows: rows, columns: columns,
                lengthInches: lengthInches, widthInches: widthInches,
                sortOrder: 100
            ))
        }
        try? modelContext.save()
        dismiss()
    }
}
