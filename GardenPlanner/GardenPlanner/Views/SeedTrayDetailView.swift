import SwiftData
import SwiftUI
import UIKit

/// One physical tray: header facts, a tappable cell grid, and bulk actions.
/// Tapping a cell opens `EditSeedCellSheet`; bulk actions cover the two
/// things gardeners actually do to a whole tray at once — sow it and
/// transplant it.
struct SeedTrayDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Garden.name) private var gardens: [Garden]

    let tray: SeedTray

    @State private var cellToEdit: SeedCell?
    @State private var showingFill = false
    @State private var showingEditTray = false
    @State private var showClearConfirm = false
    @State private var showDeleteConfirm = false

    // Drag-select (rows × columns at once). See `TrayGridSelection` for the
    // pure rect math; the view only does hit-testing and action dispatch.
    @State private var isSelecting = false
    @State private var selectedCellIDs: Set<UUID> = []
    @State private var selectionAnchor: SeedCell?
    @State private var cellFrames: [UUID: CGRect] = [:]
    @State private var showingSowSelection = false
    @State private var showClearSelectionConfirm = false

    private var gridColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 6), count: max(1, tray.columnCount))
    }

    private var gardenName: String? {
        guard let id = tray.gardenID else { return nil }
        return gardens.first { $0.id == id }?.name
    }

    var body: some View {
        List {
            headerSection
            progressSection
            gridSection
            bulkSection
        }
        .navigationTitle(tray.name.isEmpty ? (tray.type?.name ?? "Seed Tray") : tray.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button {
                    showingEditTray = true
                } label: {
                    Label("Edit Tray", systemImage: "pencil")
                }
                .accessibilityLabel("Edit tray details")
            }
            ToolbarItem(placement: .destructiveAction) {
                Button {
                    showDeleteConfirm = true
                } label: {
                    Label("Delete Tray", systemImage: "trash")
                }
                .accessibilityLabel("Delete this tray")
            }
            ToolbarItem(placement: .automatic) {
                Button(isSelecting ? "Done" : "Select") {
                    if isSelecting {
                        exitSelection()
                    } else {
                        isSelecting = true
                    }
                }
                .accessibilityLabel(isSelecting ? "Exit selection mode" : "Select cells by dragging")
            }
        }
        .sheet(item: $cellToEdit) { cell in
            EditSeedCellSheet(cell: cell)
        }
        .sheet(isPresented: $showingFill) { FillEmptyCellsSheet(tray: tray) }
        .sheet(isPresented: $showingEditTray) { EditSeedTraySheet(tray: tray) }
        .sheet(isPresented: $showingSowSelection) { SowSelectionSheet(cells: selectedCells) }
        .confirmationDialog(
            "Clear \(selectedCellIDs.count) selected cell\(selectedCellIDs.count == 1 ? "" : "s")?",
            isPresented: $showClearSelectionConfirm
        ) {
            Button("Clear Cells", role: .destructive) { clearSelectedCells() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Selected cells return to empty.")
        }
        .confirmationDialog("Clear all cells in this tray?", isPresented: $showClearConfirm) {
            Button("Clear Tray", role: .destructive) {
                for cell in tray.sortedCells {
                    cell.clear()
                }
                try? modelContext.save()
                UINotificationFeedbackGenerator().notificationOccurred(.warning)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every cell returns to empty. The tray and its type stay.")
        }
        .confirmationDialog("Delete this tray?", isPresented: $showDeleteConfirm) {
            Button("Delete", role: .destructive) {
                modelContext.delete(tray)
                try? modelContext.save()
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes the tray and every cell in it. This cannot be undone.")
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isSelecting {
                selectionActionBar
            }
        }
    }

    // MARK: - Drag selection

    private var selectedCells: [SeedCell] {
        tray.sortedCells.filter { selectedCellIDs.contains($0.id) }
    }

    private func cellAt(_ point: CGPoint) -> SeedCell? {
        tray.sortedCells.first { cellFrames[$0.id]?.contains(point) ?? false }
    }

    private func toggleCell(_ cell: SeedCell) {
        if selectedCellIDs.contains(cell.id) {
            selectedCellIDs.remove(cell.id)
        } else {
            selectedCellIDs.insert(cell.id)
        }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    /// Drag across the grid: everything inside the rect from the anchor cell
    /// to the cell under the finger becomes the selection (replaces any
    /// tap-toggled picks, matching Files-style range selection).
    private func extendSelection(to cell: SeedCell) {
        guard let anchor = selectionAnchor else { return }
        let rect = TrayGridSelection.rectangle(anchor: anchor, current: cell)
        let inRect = Set(TrayGridSelection.cells(in: rect, from: tray.sortedCells).map(\.id))
        if inRect != selectedCellIDs {
            selectedCellIDs = inRect
            UISelectionFeedbackGenerator().selectionChanged()
        }
    }

    private func exitSelection() {
        isSelecting = false
        selectedCellIDs = []
        selectionAnchor = nil
    }

    private func markSelectedCells(_ status: SeedCellStatus) {
        _ = try? SeedTrayIntentService.mark(cells: selectedCells, status: status, context: modelContext)
        selectedCellIDs = []
        selectionAnchor = nil
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func clearSelectedCells() {
        _ = try? SeedTrayIntentService.clear(cells: selectedCells, context: modelContext)
        selectedCellIDs = []
        selectionAnchor = nil
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    @ViewBuilder
    private var gridContent: some View {
        let grid = LazyVGrid(columns: gridColumns, spacing: 6) {
            ForEach(tray.sortedCells) { cell in
                cellView(cell)
                    .background(
                        GeometryReader { proxy in
                            Color.clear.preference(
                                key: CellFramePreferenceKey.self,
                                value: [cell.id: proxy.frame(in: .named("trayGrid"))]
                            )
                        }
                    )
            }
        }
        .padding(.vertical, 4)
        .coordinateSpace(name: "trayGrid")
        .onPreferenceChange(CellFramePreferenceKey.self) { cellFrames = $0 }

        if isSelecting {
            grid.highPriorityGesture(
                DragGesture(minimumDistance: 8, coordinateSpace: .named("trayGrid"))
                    .onChanged { value in
                        guard let cell = cellAt(value.location) else { return }
                        if selectionAnchor == nil { selectionAnchor = cell }
                        extendSelection(to: cell)
                    }
                    .onEnded { _ in
                        selectionAnchor = nil
                    }
            )
        } else {
            grid
        }
    }

    @ViewBuilder
    private func cellView(_ cell: SeedCell) -> some View {
        if isSelecting {
            SeedCellTile(cell: cell, isSelected: selectedCellIDs.contains(cell.id))
                .onTapGesture { toggleCell(cell) }
                .accessibilityAddTraits(selectedCellIDs.contains(cell.id) ? .isSelected : [])
        } else {
            Button {
                cellToEdit = cell
            } label: {
                SeedCellTile(cell: cell)
            }
            .buttonStyle(.plain)
        }
    }

    private var selectionActionBar: some View {
        VStack(spacing: 8) {
            Text(
                "\(selectedCellIDs.count) cell\(selectedCellIDs.count == 1 ? "" : "s") selected — drag across the grid to select rows and columns, or tap cells individually."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                Button("Sow…") { showingSowSelection = true }
                    .disabled(selectedCellIDs.isEmpty)
                Menu("Mark…") {
                    ForEach([
                        SeedCellStatus.sown, .germinated, .seedling,
                        .readyToTransplant, .transplanted, .failed,
                    ], id: \.self) { status in
                        Button(status.label) { markSelectedCells(status) }
                            .disabled(selectedCellIDs.isEmpty)
                    }
                }
                Button("Clear…", role: .destructive) { showClearSelectionConfirm = true }
                    .disabled(selectedCellIDs.isEmpty)
                Spacer()
                Button("Select All") {
                    selectedCellIDs = Set(tray.sortedCells.map(\.id))
                    UISelectionFeedbackGenerator().selectionChanged()
                }
                .font(.footnote)
            }
            .font(.footnote)
        }
        .padding()
        .background(.bar)
    }

    private var headerSection: some View {
        Section("Tray") {
            if let type = tray.type {
                infoRow("Type", "\(type.name) · \(type.gridLabel) · \(type.cellSizeLabel)")
            }
            if !tray.location.isEmpty {
                infoRow("Location", tray.location)
            }
            if let gardenName {
                infoRow("Garden", gardenName)
            }
            if let sowingDate = tray.sowingDate {
                infoRow("Sowing date", sowingDate.formatted(date: .long, time: .omitted))
            }
            infoRow("Status", tray.status.label)
            if !tray.notes.isEmpty {
                infoRow("Notes", tray.notes)
            }
        }
    }

    private func infoRow(_ label: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .multilineTextAlignment(.trailing)
        }
    }

    private var progressSection: some View {
        Section {
            ProgressView(value: tray.progress)
            HStack {
                Text("\(tray.sownCount) of \(tray.totalCells) cells sown")
                Spacer()
                Text("\(tray.germinatedCount) germinated")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            if let rate = tray.germinationRate {
                HStack {
                    Text("Germination rate")
                    Spacer()
                    Text("\(Int((rate * 100).rounded()))%")
                        .fontWeight(.semibold)
                }
                .font(.caption)
            }
            if tray.failedCount > 0 {
                Text("\(tray.failedCount) failed")
                    .font(.caption)
                    .foregroundStyle(Color.gardenError)
            }
        }
    }

    private var gridSection: some View {
        Section("Cells · \(tray.rowCount) rows × \(tray.columnCount) columns") {
            if tray.sortedCells.isEmpty {
                Text("This tray has no cells yet.")
                    .foregroundStyle(.secondary)
            } else {
                gridContent
            }
        }
    }

    private var bulkSection: some View {
        Section("Bulk Actions") {
            Button {
                showingFill = true
            } label: {
                Label("Fill Empty Cells…", systemImage: "plus.square.on.square")
            }
            .disabled(tray.emptyCount == 0)

            Button {
                for cell in tray.sortedCells where cell.status == .readyToTransplant {
                    cell.status = .transplanted
                }
                try? modelContext.save()
            } label: {
                Label("Transplant All Ready (\(tray.readyCount))", systemImage: "arrow.up.to.line")
            }
            .disabled(tray.readyCount == 0)

            Button(role: .destructive) {
                showClearConfirm = true
            } label: {
                Label("Clear All Cells", systemImage: "eraser")
            }
            .disabled(tray.sownCount == 0)
        }
        .accessibilityLabel("Bulk actions for the whole tray")
    }
}

// MARK: - Cell tile

struct SeedCellTile: View {
    let cell: SeedCell
    var isSelected: Bool = false

    var body: some View {
        VStack(spacing: 2) {
            if cell.isEmpty {
                Image(systemName: "plus")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                Text(cell.varietyName.isEmpty ? "—" : cell.varietyName)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(cell.status.label)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(cell.positionLabel)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 48)
        .padding(4)
        .background(cell.status.tileColor.opacity(cell.isEmpty ? 0.08 : 0.22), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(cell.status.tileColor.opacity(0.45), lineWidth: 1)
        )
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.accentColor, lineWidth: 2.5)
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
                    // View-based background (a filled disc behind the glyph);
                    // the `in:` form takes a ShapeStyle, not a View. Explicit
                    // `Color.background`: a bare `.background` inside `fill(_:)`
                    // is ambiguous between this asset color and SwiftUI's
                    // hierarchical ShapeStyle.
                    .background(Circle().fill(Color.background).padding(1))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(2)
            }
        }
        .accessibilityLabel(cellAccessLabel)
        .accessibilityValue(isSelected ? "Selected" : "")
    }

    private var cellAccessLabel: String {
        if cell.isEmpty {
            return "Row \(cell.row + 1), column \(cell.column + 1), empty. Tap to sow."
        }
        return "Row \(cell.row + 1), column \(cell.column + 1), \(cell.varietyName), \(cell.status.label)."
    }
}

// MARK: - Drag-select support

/// Collects each cell's frame (in the grid's named coordinate space) so the
/// drag gesture can hit-test which cell is under the finger.
private struct CellFramePreferenceKey: PreferenceKey {
    // Computed, not stored: Swift 6 rejects a mutable `static var` as
    // nonisolated shared mutable state (#MutableGlobalVariable). The
    // protocol only requires a getter.
    static var defaultValue: [UUID: CGRect] { [:] }
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

/// Pure rect math behind drag-selecting rows × columns, extracted so it can
/// be unit-tested without a view hierarchy.
enum TrayGridSelection {
    struct Rect: Equatable {
        var rows: ClosedRange<Int>
        var columns: ClosedRange<Int>
    }

    /// The smallest rect covering both cells, regardless of drag direction.
    static func rectangle(anchor: SeedCell, current: SeedCell) -> Rect {
        Rect(
            rows: min(anchor.row, current.row) ... max(anchor.row, current.row),
            columns: min(anchor.column, current.column) ... max(anchor.column, current.column)
        )
    }

    static func cells(in rect: Rect, from cells: [SeedCell]) -> [SeedCell] {
        cells.filter {
            rect.rows.contains($0.row) && rect.columns.contains($0.column)
        }
    }
}

extension SeedCellStatus {
    var tileColor: Color {
        switch self {
        case .empty: .secondary
        case .sown: Color.gardenWarning
        case .germinated: Color.gardenPrimary
        case .seedling: Color.gardenSecondary
        case .readyToTransplant: Color.gardenSuccess
        case .transplanted: Color.gardenInfo
        case .failed: Color.gardenError
        }
    }
}
