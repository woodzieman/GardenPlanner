import SwiftUI
import SwiftData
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
        }
        .sheet(item: $cellToEdit) { cell in
            EditSeedCellSheet(cell: cell)
        }
        .sheet(isPresented: $showingFill) { FillEmptyCellsSheet(tray: tray) }
        .sheet(isPresented: $showingEditTray) { EditSeedTraySheet(tray: tray) }
        .confirmationDialog("Clear all cells in this tray?", isPresented: $showClearConfirm) {
            Button("Clear Tray", role: .destructive) {
                for cell in tray.sortedCells { cell.clear() }
                try? modelContext.save()
                UINotificationFeedbackGenerator().notificationOccurred(.warning)
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Every cell returns to empty. The tray and its type stay.")
        }
        .confirmationDialog("Delete this tray?", isPresented: $showDeleteConfirm) {
            Button("Delete", role: .destructive) {
                modelContext.delete(tray)
                try? modelContext.save()
                dismiss()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This deletes the tray and every cell in it. This cannot be undone.")
        }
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

    private func infoRow(_ label: String, _ value: String) -> some View {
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
                LazyVGrid(columns: gridColumns, spacing: 6) {
                    ForEach(tray.sortedCells) { cell in
                        Button {
                            cellToEdit = cell
                        } label: {
                            SeedCellTile(cell: cell)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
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
        .accessibilityLabel(cellAccessLabel)
    }

    private var cellAccessLabel: String {
        if cell.isEmpty {
            return "Row \(cell.row + 1), column \(cell.column + 1), empty. Tap to sow."
        }
        return "Row \(cell.row + 1), column \(cell.column + 1), \(cell.varietyName), \(cell.status.label)."
    }
}

extension SeedCellStatus {
    var tileColor: Color {
        switch self {
        case .empty: return .secondary
        case .sown: return Color.gardenWarning
        case .germinated: return Color.gardenPrimary
        case .seedling: return Color.gardenSecondary
        case .readyToTransplant: return Color.gardenSuccess
        case .transplanted: return Color.gardenInfo
        case .failed: return Color.gardenError
        }
    }
}
