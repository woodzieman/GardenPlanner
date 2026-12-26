@testable import GardenPlanner
import SwiftData
import XCTest

/// Seed-tray presets, grid math, validation, cell lifecycle, and persistence
/// (cascade delete, idempotent preset seeding).
final class SeedTrayTests: XCTestCase {
    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(
            for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
            SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
            HarvestRecord.self, PlanBlock.self,
            SeedTrayType.self, SeedTray.self, SeedCell.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
    }

    // MARK: - Built-in presets (the owner's trays)

    func testBuiltInPresetsAreTheTwoPhysicalTrays() {
        let presets = SeedTrayType.builtInPresets()
        XCTAssertEqual(presets.count, 2)
        XCTAssertTrue(presets.allSatisfy(\.isBuiltIn))

        let large = presets.first { $0.name == "2′ × 2′ · 4 × 4" }
        XCTAssertNotNil(large)
        XCTAssertEqual(large?.rows, 4)
        XCTAssertEqual(large?.columns, 4)
        XCTAssertEqual(large?.totalCells, 16)
        XCTAssertEqual(large?.lengthInches, 24)
        XCTAssertEqual(large?.widthInches, 24)
        XCTAssertEqual(large?.cellWidthInches ?? -1, 6.0, accuracy: 0.0001) // 24″ ÷ 4
        XCTAssertEqual(large?.cellHeightInches ?? -1, 6.0, accuracy: 0.0001)

        let small = presets.first { $0.name == "1′ × 1′ · 9 × 9" }
        XCTAssertNotNil(small)
        XCTAssertEqual(small?.rows, 9)
        XCTAssertEqual(small?.columns, 9)
        XCTAssertEqual(small?.totalCells, 81)
        XCTAssertEqual(small?.lengthInches, 12)
        XCTAssertEqual(small?.widthInches, 12)
        XCTAssertEqual(small?.cellWidthInches ?? -1, 12.0 / 9.0, accuracy: 0.0001)
        XCTAssertEqual(small?.cellHeightInches ?? -1, 12.0 / 9.0, accuracy: 0.0001)
    }

    func testBuiltInPresetIDsAreStable() {
        let first = SeedTrayType.builtInPresets()
        let second = SeedTrayType.builtInPresets()
        XCTAssertEqual(first.map(\.id), second.map(\.id))
        XCTAssertEqual(Set(first.map(\.id)).count, 2)
        XCTAssertEqual(
            first.first { $0.name == "2′ × 2′ · 4 × 4" }?.id,
            UUID(uuidString: "A41C2D10-7E31-4B58-9C02-5F1A8E63D204")
        )
        XCTAssertEqual(
            first.first { $0.name == "1′ × 1′ · 9 × 9" }?.id,
            UUID(uuidString: "B52D3E21-8F42-4C69-AD13-6A2B9F74E315")
        )
    }

    func testSeedIfNeededIsIdempotent() throws {
        let context = try ModelContext(makeContainer())
        SeedTrayType.seedIfNeeded(context)
        SeedTrayType.seedIfNeeded(context)
        let types = try context.fetch(FetchDescriptor<SeedTrayType>())
        XCTAssertEqual(types.count, 2)
        XCTAssertTrue(types.allSatisfy(\.isBuiltIn))
    }

    func testSeedIfNeededSkipsWhenBuiltInsAlreadySynced() throws {
        let context = try ModelContext(makeContainer())
        // A second device receiving the synced presets must not re-seed.
        for preset in SeedTrayType.builtInPresets() {
            context.insert(preset)
        }
        try context.save()
        SeedTrayType.seedIfNeeded(context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SeedTrayType>()).count, 2)
    }

    func testSeedIfNeededStillAddsPresetsWhenCustomTypesExist() throws {
        let context = try ModelContext(makeContainer())
        context.insert(SeedTrayType(name: "6-pack", rows: 2, columns: 3, lengthInches: 6, widthInches: 4))
        try context.save()
        SeedTrayType.seedIfNeeded(context)
        let types = try context.fetch(FetchDescriptor<SeedTrayType>())
        XCTAssertEqual(types.count, 3)
        XCTAssertEqual(types.filter(\.isBuiltIn).count, 2)
    }

    // MARK: - Math / validation

    func testIsValidTypeBoundaries() {
        XCTAssertTrue(SeedTrayMath.isValidType(rows: 1, columns: 1, lengthInches: 1, widthInches: 1))
        XCTAssertTrue(SeedTrayMath.isValidType(rows: 24, columns: 24, lengthInches: 48, widthInches: 48))
        XCTAssertFalse(SeedTrayMath.isValidType(rows: 0, columns: 4, lengthInches: 24, widthInches: 24))
        XCTAssertFalse(SeedTrayMath.isValidType(rows: 4, columns: 25, lengthInches: 24, widthInches: 24))
        XCTAssertFalse(SeedTrayMath.isValidType(rows: 4, columns: 4, lengthInches: 0, widthInches: 24))
        XCTAssertFalse(SeedTrayMath.isValidType(rows: 4, columns: 4, lengthInches: 24, widthInches: 49))
        XCTAssertFalse(SeedTrayMath.isValidType(rows: 4, columns: 4, lengthInches: 24, widthInches: -1))
    }

    func testFlatIndexRoundTrips() {
        XCTAssertEqual(SeedTrayMath.flatIndex(row: 0, column: 0, columns: 9), 0)
        XCTAssertEqual(SeedTrayMath.flatIndex(row: 2, column: 5, columns: 9), 23)
        XCTAssertNil(SeedTrayMath.flatIndex(row: 0, column: 9, columns: 9))
        XCTAssertNil(SeedTrayMath.flatIndex(row: -1, column: 0, columns: 9))
        let position = SeedTrayMath.position(atFlatIndex: 23, columns: 9)
        XCTAssertEqual(position?.row, 2)
        XCTAssertEqual(position?.column, 5)
        XCTAssertNil(SeedTrayMath.position(atFlatIndex: -1, columns: 9))
        XCTAssertNil(SeedTrayMath.position(atFlatIndex: 0, columns: 0))
    }

    func testTraysNeededRoundsUp() {
        XCTAssertEqual(SeedTrayMath.traysNeeded(seedlings: 0, cellsPerTray: 16), 0)
        XCTAssertEqual(SeedTrayMath.traysNeeded(seedlings: 16, cellsPerTray: 16), 1)
        XCTAssertEqual(SeedTrayMath.traysNeeded(seedlings: 17, cellsPerTray: 16), 2)
        XCTAssertEqual(SeedTrayMath.traysNeeded(seedlings: 81, cellsPerTray: 81), 1)
        XCTAssertEqual(SeedTrayMath.traysNeeded(seedlings: 82, cellsPerTray: 81), 2)
        XCTAssertEqual(SeedTrayMath.traysNeeded(seedlings: 10, cellsPerTray: 0), 0)
    }

    func testFormatLength() {
        XCTAssertEqual(SeedTrayMath.formatLength(24), "2′")
        XCTAssertEqual(SeedTrayMath.formatLength(12), "1′")
        XCTAssertEqual(SeedTrayMath.formatLength(18), "1′ 6″")
        XCTAssertEqual(SeedTrayMath.formatLength(6), "6″")
        XCTAssertEqual(SeedTrayMath.formatLength(12.0 / 9.0), "1.3″")
        XCTAssertEqual(SeedTrayMath.formatLength(2), "2″")
    }

    // MARK: - Tray creation and cell lifecycle

    func testMakePrepopulatesRowMajorEmptyCells() throws {
        let context = try ModelContext(makeContainer())
        let type = SeedTrayType(name: "1′ × 1′ · 9 × 9", rows: 9, columns: 9, lengthInches: 12, widthInches: 12)
        context.insert(type)
        let tray = SeedTray.make(from: type, name: "Test tray", context: context)

        XCTAssertEqual(tray.sortedCells.count, 81)
        XCTAssertEqual(tray.totalCells, 81)
        XCTAssertTrue(tray.sortedCells.allSatisfy(\.isEmpty))
        XCTAssertEqual(tray.status, .empty)
        XCTAssertEqual(tray.progress, 0)
        XCTAssertNil(tray.germinationRate)
        // Row-major: first cell R1·C1, last R9·C9, and positions are unique.
        XCTAssertEqual(tray.sortedCells.first?.positionLabel, "R1 · C1")
        XCTAssertEqual(tray.sortedCells.last?.positionLabel, "R9 · C9")
        XCTAssertEqual(Set(tray.sortedCells.map { "\($0.row),\($0.column)" }).count, 81)
        XCTAssertTrue(tray.sortedCells.allSatisfy { $0.tray === tray })
    }

    func testMakeForLargeTrayHasSixteenCells() throws {
        let context = try ModelContext(makeContainer())
        let type = SeedTrayType(name: "2′ × 2′ · 4 × 4", rows: 4, columns: 4, lengthInches: 24, widthInches: 24)
        context.insert(type)
        let tray = SeedTray.make(from: type, name: "Big", context: context)
        XCTAssertEqual(tray.sortedCells.count, 16)
        XCTAssertEqual(tray.rowCount, 4)
        XCTAssertEqual(tray.columnCount, 4)
    }

    func testSowAndStatusProgressionDrivesTrayStatus() throws {
        let context = try ModelContext(makeContainer())
        let type = SeedTrayType(name: "4 × 4", rows: 4, columns: 4, lengthInches: 24, widthInches: 24)
        context.insert(type)
        let tray = SeedTray.make(from: type, name: "T", context: context)
        let cells = tray.sortedCells

        cells[0].sow(varietyName: "Tomatoes", seedsSown: 2)
        XCTAssertEqual(cells[0].status, .sown)
        XCTAssertEqual(cells[0].seedsSown, 2)
        XCTAssertEqual(tray.status, .sown)
        XCTAssertEqual(tray.sownCount, 1)
        XCTAssertEqual(tray.progress, 1.0 / 16.0, accuracy: 0.0001)
        XCTAssertEqual(tray.germinationRate ?? -1, 0, accuracy: 0.0001) // sown but nothing up yet

        cells[0].status = .germinated
        XCTAssertEqual(tray.status, .growing)
        XCTAssertEqual(tray.germinationRate ?? -1, 1.0, accuracy: 0.0001)

        cells[0].status = .readyToTransplant
        XCTAssertEqual(tray.status, .ready)
        XCTAssertEqual(tray.readyCount, 1)

        cells[0].status = .transplanted
        XCTAssertEqual(tray.status, .done)
    }

    func testGerminationRateCountsFailuresAsSown() throws {
        let context = try ModelContext(makeContainer())
        let type = SeedTrayType(name: "2 × 2", rows: 2, columns: 2, lengthInches: 12, widthInches: 12)
        context.insert(type)
        let tray = SeedTray.make(from: type, name: "T", context: context)
        let cells = tray.sortedCells
        cells[0].sow(varietyName: "Basil")
        cells[0].status = .seedling
        cells[1].sow(varietyName: "Basil")
        cells[1].status = .failed
        cells[2].sow(varietyName: "Basil") // still just sown
        // 3 ever sown, 1 germinated → 1/3. The untouched cell doesn't count.
        XCTAssertEqual(tray.sownCount, 3)
        XCTAssertEqual(tray.germinatedCount, 1)
        XCTAssertEqual(tray.germinationRate ?? -1, 1.0 / 3.0, accuracy: 0.0001)
    }

    func testClearResetsCellToEmpty() {
        let cell = SeedCell(row: 1, column: 2)
        cell.sow(varietyName: "Kale", seedsSown: 3)
        cell.status = .seedling
        cell.notes = "leggy"
        cell.clear()
        XCTAssertTrue(cell.isEmpty)
        XCTAssertEqual(cell.varietyName, "")
        XCTAssertNil(cell.sowDate)
        XCTAssertNil(cell.germinatedDate)
        XCTAssertEqual(cell.seedsSown, 0)
        XCTAssertEqual(cell.notes, "")
    }

    func testDeletingTrayCascadesCells() throws {
        let context = try ModelContext(makeContainer())
        let type = SeedTrayType(name: "4 × 4", rows: 4, columns: 4, lengthInches: 24, widthInches: 24)
        context.insert(type)
        let tray = SeedTray.make(from: type, name: "Doomed", context: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SeedCell>()).count, 16)

        context.delete(tray)
        try context.save()
        XCTAssertEqual(try context.fetch(FetchDescriptor<SeedCell>()).count, 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SeedTray>()).count, 0)
        // The type survives — it's a shape, not a tray.
        XCTAssertEqual(try context.fetch(FetchDescriptor<SeedTrayType>()).count, 1)
    }

    func testNonSquareTypeCellSizesDifferByAxis() {
        let type = SeedTrayType(name: "6 × 12", rows: 6, columns: 12, lengthInches: 24, widthInches: 12)
        XCTAssertEqual(type.totalCells, 72)
        XCTAssertEqual(type.cellWidthInches, 2.0) // length ÷ columns
        XCTAssertEqual(type.cellHeightInches, 2.0) // width ÷ rows
        XCTAssertEqual(type.cellSizeLabel, "2″ cells")

        let rectangle = SeedTrayType(name: "odd", rows: 4, columns: 8, lengthInches: 24, widthInches: 12)
        XCTAssertEqual(rectangle.cellWidthInches, 3.0)
        XCTAssertEqual(rectangle.cellHeightInches, 3.0)
    }
}
