import AppIntents
import Foundation
import SwiftData

// MARK: - Siri / Shortcuts for seed starting

//
// Voice dictation in the app needs no code — every TextField (variety names,
// locations, notes) already takes dictation from the keyboard mic. What
// needed building is *spoken* actions: "Siri, start the first two columns
// of the 9×9 tray with tomatoes." These App Intents cover that.
//
// The intents themselves are thin wrappers: all range math and store work
// lives in `SeedTrayIntentService` (testable with an in-memory container,
// the same split as ReminderEngine), and `perform()` just resolves the
// app's real container. Siri/Shortcuts phrase suggestions come from
// `GardenPlannerShortcuts` (the app's single AppShortcutsProvider — it also
// carries the seed-tray phrases); the user can also record any
// custom phrase in Shortcuts, e.g. "remember I started the first two
// columns with tomatoes" mapped to SowSeedCellsIntent.
//
// Columns/rows are 1-based in speech ("first two columns" = 1…2). Rows
// default to the whole tray when omitted.

// MARK: - Errors

struct SeedTrayIntentError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

// MARK: - Service (pure-ish: takes a context, no AppIntents runtime)

enum SeedTrayIntentService {
    struct SowOutcome: Equatable {
        let sown: Int
        let skipped: Int // cells in range that were already sown
    }

    struct MarkOutcome: Equatable {
        let updated: Int
        let skipped: Int // empty cells in range (nothing to mark)
    }

    /// Fetch a tray by ID, or throw a spoken-friendly error.
    static func tray(id: UUID, context: ModelContext) throws -> SeedTray {
        let trayID = id
        var descriptor = FetchDescriptor<SeedTray>(predicate: #Predicate<SeedTray> { $0.id == trayID })
        descriptor.fetchLimit = 1
        guard let tray = try context.fetch(descriptor).first else {
            throw SeedTrayIntentError(message: "I couldn't find that seed tray.")
        }
        return tray
    }

    /// Normalize a 1-based spoken range to a 0-based ClosedRange clamped to
    /// the grid, swapping reversed bounds ("columns two to one").
    /// Returns nil when the range has no overlap with the grid.
    static func normalizedRange(first: Int, last: Int, upperBound: Int) -> ClosedRange<Int>? {
        guard upperBound >= 1 else { return nil }
        let lo = min(max(1, first), upperBound)
        let hi = min(max(1, last), upperBound)
        let range = min(lo, hi) ... max(lo, hi)
        return (range.lowerBound - 1) ... (range.upperBound - 1)
    }

    /// Sow every *empty* cell in the column (and optional row) range.
    /// Existing sowings are preserved and counted as skipped.
    static func sowCells(
        trayID: UUID,
        varietyName: String,
        firstColumn: Int,
        lastColumn: Int,
        firstRow: Int? = nil,
        lastRow: Int? = nil,
        seedsPerCell: Int = 2,
        context: ModelContext
    ) throws -> SowOutcome {
        let variety = varietyName.trimmingCharacters(in: .whitespaces)
        guard !variety.isEmpty else {
            throw SeedTrayIntentError(message: "Which variety should I start?")
        }
        let tray = try tray(id: trayID, context: context)
        guard let columns = normalizedRange(first: firstColumn, last: lastColumn, upperBound: tray.columnCount) else {
            throw SeedTrayIntentError(message: "Those columns are outside this tray.")
        }
        let rows: ClosedRange<Int> = if let firstRow, let lastRow {
            normalizedRange(first: firstRow, last: lastRow, upperBound: tray.rowCount) ?? 0 ... max(
                0,
                tray.rowCount - 1
            )
        } else {
            0 ... max(0, tray.rowCount - 1)
        }

        let inRange = tray.sortedCells.filter { columns.contains($0.column) && rows.contains($0.row) }
        return try sow(cells: inRange, varietyName: variety, seedsPerCell: seedsPerCell, context: context)
    }

    /// Sow every *empty* cell in an arbitrary selection — the grid's
    /// drag-select hands over a set of cells rather than a rectangular
    /// column/row range. Existing sowings are preserved and counted as skipped.
    static func sow(
        cells: [SeedCell],
        varietyName: String,
        seedsPerCell: Int = 2,
        context: ModelContext
    ) throws -> SowOutcome {
        let variety = varietyName.trimmingCharacters(in: .whitespaces)
        guard !variety.isEmpty else {
            throw SeedTrayIntentError(message: "Which variety should I start?")
        }
        var sown = 0, skipped = 0
        for cell in cells {
            if cell.isEmpty {
                cell.sow(varietyName: variety, seedsSown: max(1, seedsPerCell))
                sown += 1
            } else {
                skipped += 1
            }
        }
        try context.save()
        return SowOutcome(sown: sown, skipped: skipped)
    }

    /// Move every non-empty cell in the range to a new status.
    static func markCells(
        trayID: UUID,
        status: SeedCellStatus,
        firstColumn: Int,
        lastColumn: Int,
        firstRow: Int? = nil,
        lastRow: Int? = nil,
        context: ModelContext
    ) throws -> MarkOutcome {
        let tray = try tray(id: trayID, context: context)
        guard let columns = normalizedRange(first: firstColumn, last: lastColumn, upperBound: tray.columnCount) else {
            throw SeedTrayIntentError(message: "Those columns are outside this tray.")
        }
        let rows: ClosedRange<Int> = if let firstRow, let lastRow {
            normalizedRange(first: firstRow, last: lastRow, upperBound: tray.rowCount) ?? 0 ... max(
                0,
                tray.rowCount - 1
            )
        } else {
            0 ... max(0, tray.rowCount - 1)
        }

        let inRange = tray.sortedCells.filter { columns.contains($0.column) && rows.contains($0.row) }
        return try mark(cells: inRange, status: status, context: context)
    }

    /// Move every non-empty cell in an arbitrary selection to a new status.
    static func mark(
        cells: [SeedCell],
        status: SeedCellStatus,
        context: ModelContext
    ) throws -> MarkOutcome {
        var updated = 0, skipped = 0
        for cell in cells {
            if cell.isEmpty {
                skipped += 1
            } else {
                cell.status = status
                updated += 1
            }
        }
        try context.save()
        return MarkOutcome(updated: updated, skipped: skipped)
    }

    /// Reset the selected cells to empty. Returns how many were cleared.
    @discardableResult
    static func clear(cells: [SeedCell], context: ModelContext) throws -> Int {
        var cleared = 0
        for cell in cells where !cell.isEmpty {
            cell.clear()
            cleared += 1
        }
        try context.save()
        return cleared
    }

    /// Create a tray from a type resolved by name (exact, then contains —
    /// case-insensitive). Built-in presets are seeded first, so a fresh
    /// install answers "9 by 9" style requests with the 1′ × 1′ type.
    static func createTray(
        typeName: String,
        name: String? = nil,
        location: String? = nil,
        context: ModelContext
    ) throws -> SeedTray {
        SeedTrayType.seedIfNeeded(context)
        let types = (try? context.fetch(FetchDescriptor<SeedTrayType>())) ?? []
        guard !types.isEmpty else {
            throw SeedTrayIntentError(message: "No tray types are set up yet.")
        }
        let query = typeName.trimmingCharacters(in: .whitespaces).lowercased()
        let resolved = types.first { $0.name.lowercased() == query }
            ?? types.first { $0.name.lowercased().contains(query) }
        guard let resolved else {
            let options = types.map(\.name).joined(separator: ", ")
            throw SeedTrayIntentError(
                message: "I don't have a tray type called \(typeName). Available types: \(options)."
            )
        }
        let displayName = name?.trimmingCharacters(in: .whitespaces) ?? ""
        let existingCount = (try? context.fetch(FetchDescriptor<SeedTray>()))?
            .count(where: { $0.type?.id == resolved.id }) ?? 0
        let tray = SeedTray.make(
            from: resolved,
            name: displayName.isEmpty ? "\(resolved.name) #\(existingCount + 1)" : displayName,
            location: location?.trimmingCharacters(in: .whitespaces) ?? "",
            context: context
        )
        return tray
    }

    /// All trays as Siri-facing entities, for the entity query.
    static func trayEntities(context: ModelContext) -> [SeedTrayEntity] {
        guard let trays = try? context.fetch(FetchDescriptor<SeedTray>()) else { return [] }
        return trays.map { tray in
            SeedTrayEntity(
                id: tray.id,
                name: tray.name.isEmpty ? (tray.type?.name ?? "Seed Tray") : tray.name,
                typeName: tray.type?.name ?? "Custom tray",
                gridLabel: tray.type.map { "\($0.rows) × \($0.columns)" } ?? "\(tray.rowCount) × \(tray.columnCount)"
            )
        }
    }
}

// MARK: - Entity + query (lets Siri pick a tray by name)

struct SeedTrayEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Seed Tray"
    static let defaultQuery = SeedTrayEntityQuery()

    var id: UUID
    var name: String
    var typeName: String
    var gridLabel: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(typeName) · \(gridLabel)")
    }
}

struct SeedTrayEntityQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [SeedTrayEntity] {
        let context = await ModelContext(GardenPlannerApp.modelContainer)
        return SeedTrayIntentService.trayEntities(context: context)
            .filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [SeedTrayEntity] {
        let context = await ModelContext(GardenPlannerApp.modelContainer)
        return SeedTrayIntentService.trayEntities(context: context)
    }

    func entities(matching string: String) async throws -> [SeedTrayEntity] {
        let context = await ModelContext(GardenPlannerApp.modelContainer)
        return SeedTrayIntentService.trayEntities(context: context)
            .filter {
                $0.name.localizedCaseInsensitiveContains(string) || $0.typeName
                    .localizedCaseInsensitiveContains(string)
            }
    }
}

// MARK: - Status enum for Siri

enum SeedCellStatusIntent: String, AppEnum {
    case sown
    case germinated
    case seedling
    case readyToTransplant
    case transplanted
    case failed

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Cell Status"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .sown: "Sown",
        .germinated: "Germinated",
        .seedling: "Seedling",
        .readyToTransplant: "Ready to transplant",
        .transplanted: "Transplanted",
        .failed: "Failed",
    ]

    var cellStatus: SeedCellStatus {
        switch self {
        case .sown: .sown
        case .germinated: .germinated
        case .seedling: .seedling
        case .readyToTransplant: .readyToTransplant
        case .transplanted: .transplanted
        case .failed: .failed
        }
    }
}

// MARK: - Intents

struct SowSeedCellsIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Seeds in Tray"
    static let description =
        IntentDescription(
            "Sow a range of columns (and optional rows) in a seed tray — for example, the first two columns of a 9 × 9 tray with tomatoes. Only empty cells are sown; existing sowings are left alone."
        )

    @Parameter(title: "Tray", description: "The seed tray to sow in.")
    var tray: SeedTrayEntity

    @Parameter(title: "Variety", description: "What to sow, for example Tomatoes, Basil, or Lettuce.")
    var varietyName: String

    @Parameter(title: "First column", description: "First column to sow, counting from 1 at the left.")
    var firstColumn: Int

    @Parameter(title: "Last column", description: "Last column to sow, counting from 1 at the left.")
    var lastColumn: Int

    @Parameter(
        title: "First row",
        description: "Optional first row (counting from 1 at the top). Leave unset to sow every row."
    )
    var firstRow: Int?

    @Parameter(title: "Last row", description: "Optional last row. Leave unset to sow every row.")
    var lastRow: Int?

    @Parameter(title: "Seeds per cell", description: "How many seeds to put in each cell.", default: 2)
    var seedsPerCell: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Sow \(\.$varietyName) in columns \(\.$firstColumn) to \(\.$lastColumn)")
    }

    func perform() async throws -> some IntentResult {
        let context = await ModelContext(GardenPlannerApp.modelContainer)
        let outcome = try SeedTrayIntentService.sowCells(
            trayID: tray.id, varietyName: varietyName,
            firstColumn: firstColumn, lastColumn: lastColumn,
            firstRow: firstRow, lastRow: lastRow,
            seedsPerCell: seedsPerCell, context: context
        )
        if outcome.sown == 0 {
            return .result(
                dialog: "No empty cells in columns \(firstColumn) to \(lastColumn) of \(tray.name) — nothing was changed."
            )
        }
        return .result(
            dialog: "Started \(varietyName) in columns \(firstColumn) to \(lastColumn) of \(tray.name) — \(outcome.sown) cell\(outcome.sown == 1 ? "" : "s") sown\(outcome.skipped > 0 ? ", \(outcome.skipped) already-sown cell\(outcome.skipped == 1 ? "" : "s") left alone" : "")."
        )
    }
}

struct MarkSeedCellsIntent: AppIntent {
    static let title: LocalizedStringResource = "Update Seed Tray Cells"
    static let description =
        IntentDescription(
            "Move a range of cells in a seed tray to a new status — for example, mark columns 1 to 2 as germinated, or the whole tray as ready to transplant."
        )

    @Parameter(title: "Tray", description: "The seed tray to update.")
    var tray: SeedTrayEntity

    @Parameter(title: "Status", description: "The new status for the cells in range.")
    var status: SeedCellStatusIntent

    @Parameter(title: "First column", description: "First column, counting from 1 at the left.")
    var firstColumn: Int

    @Parameter(title: "Last column", description: "Last column, counting from 1 at the left.")
    var lastColumn: Int

    @Parameter(title: "First row", description: "Optional first row. Leave unset to update every row.")
    var firstRow: Int?

    @Parameter(title: "Last row", description: "Optional last row. Leave unset to update every row.")
    var lastRow: Int?

    static var parameterSummary: some ParameterSummary {
        Summary("Mark columns \(\.$firstColumn) to \(\.$lastColumn) with a new status")
    }

    func perform() async throws -> some IntentResult {
        let context = await ModelContext(GardenPlannerApp.modelContainer)
        let outcome = try SeedTrayIntentService.markCells(
            trayID: tray.id, status: status.cellStatus,
            firstColumn: firstColumn, lastColumn: lastColumn,
            firstRow: firstRow, lastRow: lastRow, context: context
        )
        return .result(
            dialog: "Updated \(outcome.updated) cell\(outcome.updated == 1 ? "" : "s") in \(tray.name) to \(status.cellStatus.label).\(outcome.skipped > 0 ? " \(outcome.skipped) empty cell\(outcome.skipped == 1 ? "" : "s") skipped." : "")"
        )
    }
}

struct CreateSeedTrayIntent: AppIntent {
    static let title: LocalizedStringResource = "New Seed Tray"
    static let description =
        IntentDescription(
            "Create a new seed tray from one of your tray types — for example, a new 9 × 9 tray on the south windowsill."
        )

    @Parameter(
        title: "Tray type",
        description: "The tray type to use, for example “2′ × 2′ · 4 × 4” or “1′ × 1′ · 9 × 9”."
    )
    var typeName: String

    @Parameter(title: "Name", description: "Optional name for this tray.")
    var name: String?

    @Parameter(title: "Location", description: "Optional bench, window, or shelf label.")
    var location: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Create a new \(\.$typeName) tray")
    }

    func perform() async throws -> some IntentResult {
        let context = await ModelContext(GardenPlannerApp.modelContainer)
        let tray = try SeedTrayIntentService.createTray(
            typeName: typeName,
            name: name,
            location: location,
            context: context
        )
        return .result(dialog: "New tray created: \(tray.name), \(tray.totalCells) empty cells.")
    }
}

// MARK: - Suggested phrases (Shortcuts / Siri discovery)

//
// The App Intents metadata processor allows at most ONE
// `AppShortcutsProvider` per target (a second one is a halting error),
// so the seed-tray phrases — SowSeedCells, MarkSeedCells, CreateSeedTray —
// live in `GardenPlannerShortcuts` in GardenIntents.swift alongside the
// rest of the app's shortcuts.
