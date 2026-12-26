import Foundation
import SwiftData

// MARK: - Seed starting: tray types, trays, and per-cell tracking
//
// Three levels, deliberately mirroring the rest of the app's SwiftData rules
// (see GardenModel.swift): every relationship is optional, to-many arrays are
// `[T]?` with an empty default, every non-optional attribute has a default,
// and mutations use read-modify-write assignment. That is what keeps the
// container valid for CloudKit.
//
//   SeedTrayType — a reusable physical tray *shape* (e.g. 2′ × 2′, 4 × 4).
//     The two built-in presets are the owner's trays; custom types are
//     user-created. A type never holds seedings itself.
//   SeedTray — one physical tray in use, linked to a type. Created with a
//     full grid of empty SeedCells (rows × columns).
//   SeedCell — one cell: row/column (0-based), what was sown there, and
//     where it is in the germination → transplant pipeline.
//
// Variety is stored by name (as PlantInstance does) rather than as a
// relationship: `Variety` is a non-persisted value type from plants.json,
// so a relationship to it cannot round-trip through SwiftData/CloudKit.

// MARK: - Cell status

enum SeedCellStatus: String, Codable, CaseIterable {
    case empty
    case sown
    case germinated
    case seedling
    case readyToTransplant
    case transplanted
    case failed

    var label: String {
        switch self {
        case .empty: return "Empty"
        case .sown: return "Sown"
        case .germinated: return "Germinated"
        case .seedling: return "Seedling"
        case .readyToTransplant: return "Ready to transplant"
        case .transplanted: return "Transplanted"
        case .failed: return "Failed"
        }
    }

    /// The cell has been sown at some point (including failed / transplanted).
    var wasSown: Bool { self != .empty }

    /// The seed came up — germination is a success from here on.
    var hasGerminated: Bool {
        switch self {
        case .germinated, .seedling, .readyToTransplant, .transplanted: return true
        case .empty, .sown, .failed: return false
        }
    }
}

// MARK: - Tray status (derived from cells, never stored)

enum SeedTrayStatus: String, Codable {
    case empty
    case sown
    case growing
    case ready
    case done

    var label: String {
        switch self {
        case .empty: return "Empty"
        case .sown: return "Sown — awaiting germination"
        case .growing: return "Growing"
        case .ready: return "Ready to transplant"
        case .done: return "Done"
        }
    }
}

// MARK: - Tray type (shape / preset)

@Model
class SeedTrayType: Identifiable {
    var id: UUID = UUID()
    var name: String = ""
    /// Rows run along the width, columns along the length.
    var rows: Int = 1
    var columns: Int = 1
    var lengthInches: Double = 12
    var widthInches: Double = 12
    /// Built-in presets ship with the app and can't be deleted (their stable
    /// IDs are what make first-run seeding idempotent across devices).
    var isBuiltIn: Bool = false
    var sortOrder: Int = 0

    // Inverse is declared on the to-one side (SeedTray.type), matching the
    // Garden/SurfaceZone pattern — declaring it here too is a circular
    // @Relationship macro reference.
    @Relationship(deleteRule: .nullify) var trays: [SeedTray]? = []

    init(
        id: UUID = UUID(),
        name: String,
        rows: Int,
        columns: Int,
        lengthInches: Double,
        widthInches: Double,
        isBuiltIn: Bool = false,
        sortOrder: Int = 0
    ) {
        self.id = id
        self.name = name
        self.rows = max(1, rows)
        self.columns = max(1, columns)
        self.lengthInches = max(0.5, lengthInches)
        self.widthInches = max(0.5, widthInches)
        self.isBuiltIn = isBuiltIn
        self.sortOrder = sortOrder
    }

    var totalCells: Int { max(1, rows) * max(1, columns) }

    /// Cell width along the length (columns share the length).
    var cellWidthInches: Double { lengthInches / Double(max(1, columns)) }
    /// Cell height along the width (rows share the width).
    var cellHeightInches: Double { widthInches / Double(max(1, rows)) }

    var dimensionLabel: String {
        "\(SeedTrayMath.formatLength(lengthInches)) × \(SeedTrayMath.formatLength(widthInches))"
    }

    var gridLabel: String { "\(rows) × \(columns)" }

    var cellSizeLabel: String {
        if abs(cellWidthInches - cellHeightInches) < 0.05 {
            return "\(SeedTrayMath.formatLength(cellWidthInches)) cells"
        }
        return "\(SeedTrayMath.formatLength(cellWidthInches)) × \(SeedTrayMath.formatLength(cellHeightInches)) cells"
    }

    // MARK: - Built-in presets

    /// Stable, deterministic UUIDs for the built-in presets (same pattern as
    /// `PlanBlock.curatedID`), so a library seeded locally and one arriving
    /// via CloudKit converge instead of duplicating.
    private static func builtInID(_ name: String) -> UUID {
        let table: [String: String] = [
            "2′ × 2′ · 4 × 4": "A41C2D10-7E31-4B58-9C02-5F1A8E63D204",
            "1′ × 1′ · 9 × 9": "B52D3E21-8F42-4C69-AD13-6A2B9F74E315",
        ]
        return UUID(uuidString: table[name] ?? "") ?? UUID()
    }

    /// The owner's physical trays: a 2′ × 2′ tray with 16 large (6″) cells
    /// and 1′ × 1′ trays with 81 cells of ~1.3″. Custom sizes are added
    /// by the user from Tray Types.
    static func builtInPresets() -> [SeedTrayType] {
        [
            SeedTrayType(
                id: builtInID("2′ × 2′ · 4 × 4"),
                name: "2′ × 2′ · 4 × 4",
                rows: 4, columns: 4,
                lengthInches: 24, widthInches: 24,
                isBuiltIn: true, sortOrder: 0
            ),
            SeedTrayType(
                id: builtInID("1′ × 1′ · 9 × 9"),
                name: "1′ × 1′ · 9 × 9",
                rows: 9, columns: 9,
                lengthInches: 12, widthInches: 12,
                isBuiltIn: true, sortOrder: 1
            ),
        ]
    }

    /// Insert the built-in presets only when the store has none. Gating on
    /// the presence of a built-in (not a per-device flag, not an empty store)
    /// makes this idempotent AND CloudKit-aware: a second device that
    /// receives the synced presets seeds nothing, and a user who adds custom
    /// types before first launch still gets their presets.
    static func seedIfNeeded(_ context: ModelContext) {
        guard let existing = try? context.fetch(FetchDescriptor<SeedTrayType>()),
              !existing.contains(where: \.isBuiltIn) else { return }
        for preset in builtInPresets() { context.insert(preset) }
        try? context.save()
    }
}

// MARK: - Tray (one physical tray in use)

@Model
class SeedTray: Identifiable {
    var id: UUID = UUID()
    var name: String = ""
    /// Optional garden this tray feeds; plain UUID (like SeedRecord.gardenID)
    /// because trays are a cross-garden bench workflow, not owned by a garden.
    var gardenID: UUID? = nil
    /// Free-text bench / window / shelf label ("South windowsill", "Bench 2").
    var location: String = ""
    var sowingDate: Date? = nil
    var notes: String = ""
    var createdDate: Date = Date()

    // Inverse is declared on SeedCell.tray (see SeedTrayType.trays note).
    @Relationship(deleteRule: .cascade) var cells: [SeedCell]? = []
    @Relationship(inverse: \SeedTrayType.trays) var type: SeedTrayType?

    init(
        name: String = "",
        gardenID: UUID? = nil,
        location: String = "",
        sowingDate: Date? = nil,
        notes: String = "",
        id: UUID = UUID()
    ) {
        self.id = id
        self.name = name
        self.gardenID = gardenID
        self.location = location
        self.sowingDate = sowingDate
        self.notes = notes
        self.createdDate = Date()
        self.cells = []
    }

    /// Cells in row-major order (row 0 first, left to right).
    var sortedCells: [SeedCell] {
        (cells ?? []).sorted { ($0.row, $0.column) < ($1.row, $1.column) }
    }

    /// Grid size from the type; falls back to the stored cells if the type
    /// was removed while trays still referenced it.
    var rowCount: Int { type?.rows ?? (sortedCells.map(\.row).max().map { $0 + 1 } ?? 0) }
    var columnCount: Int { type?.columns ?? (sortedCells.map(\.column).max().map { $0 + 1 } ?? 0) }
    var totalCells: Int { max(sortedCells.count, rowCount * columnCount) }

    var sownCount: Int { sortedCells.filter { $0.status.wasSown }.count }
    var germinatedCount: Int { sortedCells.filter { $0.status.hasGerminated }.count }
    var readyCount: Int { sortedCells.filter { $0.status == .readyToTransplant }.count }
    var transplantedCount: Int { sortedCells.filter { $0.status == .transplanted }.count }
    var failedCount: Int { sortedCells.filter { $0.status == .failed }.count }
    var emptyCount: Int { sortedCells.filter { $0.status == .empty }.count }

    /// Fraction of the grid that has ever been sown (0…1).
    var progress: Double {
        guard totalCells > 0 else { return 0 }
        return Double(sownCount) / Double(totalCells)
    }

    /// Germinated ÷ ever-sown. Nil when nothing has been sown yet — a 0%
    /// rate on an empty tray would read as a failure, not as "no data".
    var germinationRate: Double? {
        guard sownCount > 0 else { return nil }
        return Double(germinatedCount) / Double(sownCount)
    }

    /// Derived, never stored: a tray that is all empty is Empty; once every
    /// non-empty cell is transplanted or failed it is Done; Ready outranks
    /// Growing outranks Sown because that's the order of "what do I do next".
    var status: SeedTrayStatus {
        let active = sortedCells.filter { $0.status.wasSown }
        guard !active.isEmpty else { return .empty }
        guard !active.allSatisfy({ $0.status == .transplanted || $0.status == .failed }) else { return .done }
        if active.contains(where: { $0.status == .readyToTransplant }) { return .ready }
        if active.contains(where: { $0.status == .germinated || $0.status == .seedling }) { return .growing }
        return .sown
    }

    /// Create a tray from a type and pre-populate one empty cell per grid
    /// position, in row-major order. Inserts + saves; returns the tray.
    @discardableResult
    static func make(
        from type: SeedTrayType,
        name: String,
        gardenID: UUID? = nil,
        location: String = "",
        sowingDate: Date? = nil,
        notes: String = "",
        context: ModelContext
    ) -> SeedTray {
        let tray = SeedTray(name: name, gardenID: gardenID, location: location, sowingDate: sowingDate, notes: notes)
        tray.type = type
        context.insert(tray)

        var newCells: [SeedCell] = []
        for row in 0..<max(1, type.rows) {
            for column in 0..<max(1, type.columns) {
                let cell = SeedCell(row: row, column: column)
                cell.tray = tray
                context.insert(cell)
                newCells.append(cell)
            }
        }
        tray.cells = newCells
        try? context.save()
        return tray
    }
}

// MARK: - Cell

@Model
class SeedCell: Identifiable {
    var id: UUID = UUID()
    var row: Int = 0
    var column: Int = 0
    var varietyName: String = ""
    var status: SeedCellStatus = SeedCellStatus.empty
    var sowDate: Date? = nil
    var germinatedDate: Date? = nil
    var seedsSown: Int = 0
    var notes: String = ""

    @Relationship(inverse: \SeedTray.cells) var tray: SeedTray?

    init(id: UUID = UUID(), row: Int = 0, column: Int = 0) {
        self.id = id
        self.row = max(0, row)
        self.column = max(0, column)
    }

    /// 1-based position for people: "R3 · C5".
    var positionLabel: String { "R\(row + 1) · C\(column + 1)" }

    var isEmpty: Bool { status == .empty }

    /// Sow this cell. Sets the status and (by default) today's date; callers
    /// editing an existing sowing keep their recorded date.
    func sow(varietyName: String, date: Date = Date(), seedsSown: Int = 1) {
        self.varietyName = varietyName
        self.status = .sown
        self.sowDate = date
        self.seedsSown = max(1, seedsSown)
    }

    /// Reset the cell to a blank, never-sown state.
    func clear() {
        varietyName = ""
        status = .empty
        sowDate = nil
        germinatedDate = nil
        seedsSown = 0
        notes = ""
    }
}
