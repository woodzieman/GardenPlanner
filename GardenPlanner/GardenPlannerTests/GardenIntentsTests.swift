@testable import GardenPlanner
import SwiftData
import XCTest

/// Siri/voice integration beyond the seed tray: the whole-app digest,
/// fuzzy task matching for voice, harvest/journal logging, the deep-link
/// router behind "Open my …", and the drag-select grid math. Intents are
/// thin wrappers over these services, so the behavior Siri speaks back —
/// and the screen a deep link lands on — is what's tested here.
final class GardenIntentsTests: XCTestCase {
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

    // MARK: - Status digests

    func testStatusSummaryEmptyStore() throws {
        let context = try ModelContext(makeContainer())
        let summary = GardenIntentService.statusSummary(context: context)
        XCTAssertTrue(summary.contains("empty"), summary)
    }

    func testStatusSummaryCountsGardensTasksAndTrays() throws {
        let context = try ModelContext(makeContainer())
        let garden = Garden(name: "Back Yard")
        context.insert(garden)
        let instance = PlantInstance(varietyName: "Tomatoes")
        instance.garden = garden
        context.insert(instance)

        let yesterday = Calendar.current.date(byAdding: .day, value: -2, to: Date())!
        context.insert(TaskItem(title: "Fix the fence", dueDate: yesterday))
        context.insert(TaskItem(title: "Water the tomatoes", dueDate: Date()))

        _ = nineByNine(in: context)

        let summary = GardenIntentService.statusSummary(context: context)
        XCTAssertTrue(summary.contains("Back Yard"), summary)
        XCTAssertTrue(summary.contains("1 plant"), summary)
        XCTAssertTrue(summary.contains("1 overdue"), summary)
        XCTAssertTrue(summary.contains("1 due today"), summary)
        // The 9×9 tray contributes its sown-cell roll-up (nothing sown yet).
        XCTAssertTrue(summary.contains("0 cells sown"), summary)
    }

    func testStatusSummaryNothingDue() throws {
        let context = try ModelContext(makeContainer())
        let nextWeek = Calendar.current.date(byAdding: .day, value: 7, to: Date())!
        context.insert(TaskItem(title: "Prune roses", dueDate: nextWeek))
        let summary = GardenIntentService.statusSummary(context: context)
        XCTAssertTrue(summary.contains("nothing due"), summary)
    }

    func testTrayStatusSummaryEmpty() throws {
        let context = try ModelContext(makeContainer())
        let summary = GardenIntentService.trayStatusSummary(context: context)
        XCTAssertTrue(summary.contains("no seed trays"), summary)
    }

    func testTrayStatusSummaryPerTray() throws {
        let context = try ModelContext(makeContainer())
        let tray = nineByNine(in: context)
        tray.sortedCells[0].sow(varietyName: "Tomatoes")
        tray.sortedCells[0].status = .readyToTransplant
        try context.save()

        let summary = GardenIntentService.trayStatusSummary(context: context)
        XCTAssertTrue(summary.contains("Bench 1"), summary)
        XCTAssertTrue(summary.contains("1 of 81 cells sown"), summary)
        XCTAssertTrue(summary.contains("1 ready"), summary)
    }

    func testTrayStatusSummaryCapsAtFive() throws {
        let context = try ModelContext(makeContainer())
        for i in 1 ... 7 {
            let type = SeedTrayType(name: "Type \(i)", rows: 1, columns: 1, lengthInches: 6, widthInches: 6)
            context.insert(type)
            SeedTray.make(from: type, name: "Tray \(i)", context: context)
        }
        let summary = GardenIntentService.trayStatusSummary(context: context)
        XCTAssertTrue(summary.contains("2 more trays"), summary)
    }

    // MARK: - Tasks

    func testAddTaskTrimsAndDefaultsToToday() throws {
        let context = try ModelContext(makeContainer())
        let task = try GardenIntentService.addTask(title: "  Water the tomatoes  ", context: context)
        XCTAssertEqual(task.title, "Water the tomatoes")
        let today = Calendar.current.startOfDay(for: Date())
        XCTAssertEqual(Calendar.current.startOfDay(for: task.dueDate), today)
    }

    func testAddTaskEmptyThrows() throws {
        let context = try ModelContext(makeContainer())
        XCTAssertThrowsError(try GardenIntentService.addTask(title: "   ", context: context))
    }

    func testMatchTaskExactBeatsContains() throws {
        let waterBed = TaskItem(title: "Water beds")
        let waterTomatoes = TaskItem(title: "Water the tomatoes")
        let match = GardenIntentService.matchTask(query: "water the tomatoes", in: [waterBed, waterTomatoes])
        XCTAssertEqual(match?.id, waterTomatoes.id)
    }

    func testMatchTaskContainsPrefersShortest() throws {
        let short = TaskItem(title: "water tomatoes")
        let long = TaskItem(title: "water the tomato beds in the back garden")
        let match = GardenIntentService.matchTask(query: "water tomatoes", in: [long, short])
        XCTAssertEqual(match?.id, short.id)
    }

    func testMatchTaskWordOverlap() throws {
        let prune = TaskItem(title: "Prune the roses")
        let feed = TaskItem(title: "Feed the beans")
        let match = GardenIntentService.matchTask(query: "prune roses please", in: [feed, prune])
        XCTAssertEqual(match?.id, prune.id)
    }

    func testMatchTaskNoOverlapIsNil() throws {
        let prune = TaskItem(title: "Prune the roses")
        XCTAssertNil(GardenIntentService.matchTask(query: "water", in: [prune]))
        XCTAssertNil(GardenIntentService.matchTask(query: "  ", in: [prune]))
    }

    func testBestTaskMatchIgnoresCompleted() throws {
        let done = TaskItem(title: "Water the tomatoes", completed: true)
        let open = TaskItem(title: "Water the lettuce")
        let match = GardenIntentService.bestTaskMatch(query: "water the tomatoes", in: [done, open])
        // The completed task is an exact match, but bestTaskMatch only
        // considers open tasks — so it falls through to the open one.
        XCTAssertEqual(match?.id, open.id)
    }

    func testCompleteTaskMarksOpenTaskDone() throws {
        let context = try ModelContext(makeContainer())
        context.insert(TaskItem(title: "Water the tomatoes"))
        let outcome = try GardenIntentService.completeTask(matching: "water tomatoes", context: context)
        XCTAssertEqual(outcome.task.title, "Water the tomatoes")
        XCTAssertFalse(outcome.wasAlreadyComplete)
        XCTAssertTrue(outcome.task.completed)
    }

    func testCompleteTaskAlreadyDoneReportsInsteadOfThrowing() throws {
        let context = try ModelContext(makeContainer())
        context.insert(TaskItem(title: "Water the tomatoes", completed: true))
        let outcome = try GardenIntentService.completeTask(matching: "water the tomatoes", context: context)
        XCTAssertTrue(outcome.wasAlreadyComplete)
        // Still completed, and not re-saved as a fresh completion.
        XCTAssertTrue(outcome.task.completed)
    }

    func testCompleteTaskNoMatchThrows() throws {
        let context = try ModelContext(makeContainer())
        context.insert(TaskItem(title: "Prune the roses"))
        XCTAssertThrowsError(try GardenIntentService.completeTask(matching: "water the tomatoes", context: context))
    }

    func testCompleteTaskEmptyQueryThrows() throws {
        let context = try ModelContext(makeContainer())
        XCTAssertThrowsError(try GardenIntentService.completeTask(matching: "   ", context: context))
    }

    // MARK: - Harvest + journal

    func testLogHarvestStoresRecord() throws {
        let context = try ModelContext(makeContainer())
        let record = try GardenIntentService.logHarvest(
            plantName: "Basil",
            quantity: 3,
            notes: "  Pesto day ",
            context: context
        )
        XCTAssertEqual(record.plantName, "Basil")
        XCTAssertEqual(record.quantity, 3)
        XCTAssertEqual(record.notes, "  Pesto day ") // trimmed only when blank-checking; kept as given otherwise
    }

    func testLogHarvestClampsQuantityAndBlankNotes() throws {
        let context = try ModelContext(makeContainer())
        let record = try GardenIntentService.logHarvest(plantName: "Kale", quantity: 0, notes: "   ", context: context)
        XCTAssertEqual(record.quantity, 1)
        XCTAssertNil(record.notes)
    }

    func testLogHarvestEmptyPlantThrows() throws {
        let context = try ModelContext(makeContainer())
        XCTAssertThrowsError(try GardenIntentService.logHarvest(plantName: "  ", quantity: 1, context: context))
    }

    func testAddJournalEntryStoresNote() throws {
        let context = try ModelContext(makeContainer())
        let entry = try GardenIntentService.addJournalEntry(
            note: "The tomatoes set fruit today.",
            plantName: "Tomatoes",
            context: context
        )
        XCTAssertEqual(entry.note, "The tomatoes set fruit today.")
        XCTAssertEqual(entry.plantName, "Tomatoes")
    }

    func testAddJournalEntryBlankPlantBecomesNil() throws {
        let context = try ModelContext(makeContainer())
        let entry = try GardenIntentService.addJournalEntry(note: "Frosts coming.", plantName: "  ", context: context)
        XCTAssertNil(entry.plantName)
    }

    func testAddJournalEntryEmptyThrows() throws {
        let context = try ModelContext(makeContainer())
        XCTAssertThrowsError(try GardenIntentService.addJournalEntry(note: "   ", context: context))
    }

    // MARK: - Entities

    func testGardenEntitiesMapCounts() throws {
        let context = try ModelContext(makeContainer())
        let garden = Garden(name: "Front Bed")
        context.insert(garden)
        let zone = SurfaceZone(name: "Bed 1", surfaceType: .gardenBed)
        zone.garden = garden
        context.insert(zone)
        let instance = PlantInstance(varietyName: "Peppers")
        instance.garden = garden
        context.insert(instance)

        let entities = GardenIntentService.gardenEntities(context: context)
        XCTAssertEqual(entities.count, 1)
        XCTAssertEqual(entities.first?.name, "Front Bed")
        XCTAssertEqual(entities.first?.plantCount, 1)
        XCTAssertEqual(entities.first?.zoneCount, 1)
    }

    // MARK: - Set-based tray actions (drag-select bulk operations)

    func testSowSelectionSowsOnlyEmptyCells() throws {
        let context = try ModelContext(makeContainer())
        let tray = nineByNine(in: context)
        let cells = Array(tray.sortedCells.prefix(10))
        cells[0].sow(varietyName: "Existing")
        try context.save()

        let outcome = try SeedTrayIntentService.sow(
            cells: cells,
            varietyName: "Basil",
            seedsPerCell: 3,
            context: context
        )
        XCTAssertEqual(outcome.sown, 9)
        XCTAssertEqual(outcome.skipped, 1)
        XCTAssertEqual(cells[0].varietyName, "Existing") // untouched
        XCTAssertEqual(cells[1].varietyName, "Basil")
        XCTAssertEqual(cells[1].seedsSown, 3)
    }

    func testSowSelectionEmptyVarietyThrows() throws {
        let context = try ModelContext(makeContainer())
        let tray = nineByNine(in: context)
        XCTAssertThrowsError(try SeedTrayIntentService.sow(
            cells: Array(tray.sortedCells.prefix(2)),
            varietyName: " ",
            context: context
        ))
    }

    func testMarkSelectionSkipsEmptyCells() throws {
        let context = try ModelContext(makeContainer())
        let tray = nineByNine(in: context)
        let cells = Array(tray.sortedCells.prefix(5))
        cells[0].sow(varietyName: "Tomatoes")
        try context.save()

        let outcome = try SeedTrayIntentService.mark(cells: cells, status: .germinated, context: context)
        XCTAssertEqual(outcome.updated, 1)
        XCTAssertEqual(outcome.skipped, 4)
        XCTAssertEqual(cells[0].status, .germinated)
        XCTAssertEqual(cells[1].status, .empty) // skipped, stays empty
    }

    func testClearSelectionResetsCells() throws {
        let context = try ModelContext(makeContainer())
        let tray = nineByNine(in: context)
        let cells = Array(tray.sortedCells.prefix(4))
        for cell in cells {
            cell.sow(varietyName: "Lettuce")
        }
        try context.save()

        let cleared = try SeedTrayIntentService.clear(cells: cells, context: context)
        XCTAssertEqual(cleared, 4)
        XCTAssertTrue(cells.allSatisfy(\.isEmpty))
    }

    // MARK: - Drag-select grid math

    func testGridRectCoversBothDirections() {
        let anchor = SeedCell(row: 3, column: 5)
        let downRight = SeedCell(row: 6, column: 8)
        let upLeft = SeedCell(row: 1, column: 2)

        let rectDR = TrayGridSelection.rectangle(anchor: anchor, current: downRight)
        XCTAssertEqual(rectDR.rows, 3 ... 6)
        XCTAssertEqual(rectDR.columns, 5 ... 8)

        // Dragging up-left from the same anchor covers the same rows/cols
        // span as far as the finger travelled — rect math is direction-free.
        let rectUL = TrayGridSelection.rectangle(anchor: anchor, current: upLeft)
        XCTAssertEqual(rectUL.rows, 1 ... 3)
        XCTAssertEqual(rectUL.columns, 2 ... 5)
    }

    func testGridRectSingleCell() {
        let cell = SeedCell(row: 2, column: 2)
        let rect = TrayGridSelection.rectangle(anchor: cell, current: cell)
        XCTAssertEqual(rect.rows, 2 ... 2)
        XCTAssertEqual(rect.columns, 2 ... 2)
    }

    func testGridCellsInRectFiltersRowsAndColumns() throws {
        let context = try ModelContext(makeContainer())
        let tray = nineByNine(in: context)
        let rect = TrayGridSelection.Rect(rows: 1 ... 2, columns: 3 ... 4)
        let inRect = TrayGridSelection.cells(in: rect, from: tray.sortedCells)
        XCTAssertEqual(inRect.count, 4)
        XCTAssertTrue(inRect.allSatisfy { (1 ... 2).contains($0.row) && (3 ... 4).contains($0.column) })
    }

    // MARK: - Deep links

    func testDeepLinkParseRoundTripsIndexerIdentifiers() {
        let trayID = UUID()
        let gardenID = UUID()
        XCTAssertEqual(
            DeepLinkTarget.parse("\(SpotlightIndexer.trayPrefix)\(trayID.uuidString)"),
            .seedTray(trayID)
        )
        XCTAssertEqual(
            DeepLinkTarget.parse("\(SpotlightIndexer.gardenPrefix)\(gardenID.uuidString)"),
            .garden(gardenID)
        )
    }

    func testDeepLinkParseRejectsGarbage() {
        XCTAssertNil(DeepLinkTarget.parse("seedtray-not-a-uuid"))
        XCTAssertNil(DeepLinkTarget.parse("garden-"))
        XCTAssertNil(DeepLinkTarget.parse("random-identifier"))
        XCTAssertNil(DeepLinkTarget.parse(""))
    }

    @MainActor
    func testDeepLinkRouterTabAndIDPairing() {
        let router = DeepLinkRouter.shared
        defer {
            router.consumeTab()
            router.consumeTray()
            router.consumeGarden()
        }

        let trayID = UUID()
        router.openSeedTray(trayID)
        XCTAssertEqual(router.pendingTab, "seeds")
        XCTAssertEqual(router.pendingTrayID, trayID)
        XCTAssertNil(router.pendingGardenID) // tray link never carries a garden

        XCTAssertEqual(router.consumeTray(), trayID)
        XCTAssertNil(router.pendingTrayID) // consumed exactly once

        let gardenID = UUID()
        router.openGarden(gardenID)
        XCTAssertEqual(router.pendingTab, "garden")
        XCTAssertEqual(router.pendingGardenID, gardenID)
        XCTAssertNil(router.pendingTrayID) // garden link replaces any stale tray id
    }

    func testSpotlightIdentifiersUseRouterPrefixes() {
        // The indexer's prefixes and the router's parser must agree —
        // this is the contract Spotlight taps rely on.
        let id = UUID()
        XCTAssertNotNil(DeepLinkTarget.parse("\(SpotlightIndexer.trayPrefix)\(id.uuidString)"))
        XCTAssertNotNil(DeepLinkTarget.parse("\(SpotlightIndexer.gardenPrefix)\(id.uuidString)"))
    }
}
