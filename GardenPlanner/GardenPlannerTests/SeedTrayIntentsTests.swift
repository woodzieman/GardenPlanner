@testable import GardenPlanner
import SwiftData
import XCTest

/// Voice/Siri intent service: the range math behind "start the first two
/// columns with tomatoes" and the create-by-type lookup. Intents are thin
/// wrappers over these, so the behavior Siri speaks back is what's tested.
final class SeedTrayIntentsTests: XCTestCase {
    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(
            for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
            SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
            HarvestRecord.self, PlanBlock.self,
            SeedTrayType.self, SeedTray.self, SeedCell.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
    }

    private func nineByNine(in context: ModelContext) -> SeedTray {
        let type = SeedTrayType(name: "1′ × 1′ · 9 × 9", rows: 9, columns: 9, lengthInches: 12, widthInches: 12)
        context.insert(type)
        return SeedTray.make(from: type, name: "Bench 1", context: context)
    }

    func testSowFirstTwoColumnsSowsAllRows() throws {
        let context = try ModelContext(makeContainer())
        let tray = nineByNine(in: context)

        let outcome = try SeedTrayIntentService.sowCells(
            trayID: tray.id, varietyName: "Tomatoes",
            firstColumn: 1, lastColumn: 2, context: context
        )

        XCTAssertEqual(outcome, SeedTrayIntentService.SowOutcome(sown: 18, skipped: 0))
        let columnsOneAndTwo = tray.sortedCells.filter { $0.column <= 1 }
        XCTAssertEqual(columnsOneAndTwo.count, 18)
        XCTAssertTrue(columnsOneAndTwo
            .allSatisfy { $0.status == .sown && $0.varietyName == "Tomatoes" && $0.seedsSown == 2 })
        XCTAssertTrue(tray.sortedCells.filter { $0.column > 1 }.allSatisfy(\.isEmpty))
    }

    func testSowPreservesExistingCells() throws {
        let context = try ModelContext(makeContainer())
        let tray = nineByNine(in: context)
        tray.sortedCells[0].sow(varietyName: "Basil") // R1·C1 already sown

        let outcome = try SeedTrayIntentService.sowCells(
            trayID: tray.id, varietyName: "Tomatoes",
            firstColumn: 1, lastColumn: 2, context: context
        )

        XCTAssertEqual(outcome.sown, 17)
        XCTAssertEqual(outcome.skipped, 1)
        XCTAssertEqual(tray.sortedCells[0].varietyName, "Basil")
    }

    func testSowRowRangeOnly() throws {
        let context = try ModelContext(makeContainer())
        let tray = nineByNine(in: context)

        let outcome = try SeedTrayIntentService.sowCells(
            trayID: tray.id, varietyName: "Lettuce",
            firstColumn: 1, lastColumn: 3, firstRow: 2, lastRow: 2, context: context
        )

        XCTAssertEqual(outcome.sown, 3) // one row × three columns
        XCTAssertTrue(tray.sortedCells.filter { $0.row == 1 && $0.column < 3 }.allSatisfy { $0.status == .sown })
        XCTAssertTrue(tray.sortedCells.filter { $0.row != 1 }.allSatisfy(\.isEmpty))
    }

    func testNormalizedRangeClampsAndSwaps() {
        XCTAssertEqual(SeedTrayIntentService.normalizedRange(first: 2, last: 1, upperBound: 9), 0 ... 1)
        XCTAssertEqual(SeedTrayIntentService.normalizedRange(first: 1, last: 99, upperBound: 4), 0 ... 3)
        XCTAssertEqual(SeedTrayIntentService.normalizedRange(first: -5, last: 0, upperBound: 4), 0 ... 0)
        XCTAssertNil(SeedTrayIntentService.normalizedRange(first: 1, last: 2, upperBound: 0))
    }

    func testMarkCellsSkipsEmpty() throws {
        let context = try ModelContext(makeContainer())
        let tray = nineByNine(in: context)
        _ = try SeedTrayIntentService.sowCells(
            trayID: tray.id, varietyName: "Basil",
            firstColumn: 1, lastColumn: 1, context: context
        )

        let outcome = try SeedTrayIntentService.markCells(
            trayID: tray.id, status: .germinated,
            firstColumn: 1, lastColumn: 2, context: context
        )

        XCTAssertEqual(outcome.updated, 9) // only column 1 was sown
        XCTAssertEqual(outcome.skipped, 9) // column 2 was empty
        XCTAssertTrue(tray.sortedCells.filter { $0.column == 0 }.allSatisfy { $0.status == .germinated })
    }

    func testCreateTrayResolvesPresetByName() throws {
        let context = try ModelContext(makeContainer())
        let tray = try SeedTrayIntentService.createTray(
            typeName: "1′ × 1′ · 9 × 9", location: "South windowsill", context: context
        )
        XCTAssertEqual(tray.sortedCells.count, 81)
        XCTAssertEqual(tray.location, "South windowsill")
        XCTAssertEqual(tray.name, "1′ × 1′ · 9 × 9 #1")
    }

    func testCreateTrayUnknownTypeThrowsWithOptions() throws {
        let context = try ModelContext(makeContainer())
        XCTAssertThrowsError(try SeedTrayIntentService.createTray(
            typeName: "32-cell megatray",
            context: context
        )) { error in
            XCTAssertTrue((error as? SeedTrayIntentError)?.message.contains("2′ × 2′ · 4 × 4") ?? false)
        }
    }

    func testSowUnknownTrayThrows() throws {
        let context = try ModelContext(makeContainer())
        XCTAssertThrowsError(try SeedTrayIntentService.sowCells(
            trayID: UUID(), varietyName: "Tomatoes",
            firstColumn: 1, lastColumn: 1, context: context
        ))
    }
}
