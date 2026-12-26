@testable import GardenPlanner
import SwiftData
import XCTest

/// Pre-conversion boundary editing (`ScanBoundaryEditorView` rules): the
/// geometry helpers in `ScanZoneFactory`, plus a zone built from an edited
/// boundary instead of the stored hull.
final class ScanBoundaryTests: XCTestCase {
    private let square: [[Double]] = [[0, 0], [10, 0], [10, 10], [0, 10]]

    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(
            for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
            SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
            HarvestRecord.self, PlanBlock.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
    }

    func testIsValidBoundaryRejectsDegenerateAndNonFinite() {
        XCTAssertTrue(ScanZoneFactory.isValidBoundary(square))
        XCTAssertFalse(ScanZoneFactory.isValidBoundary([[0, 0], [1, 1]]))
        XCTAssertFalse(ScanZoneFactory.isValidBoundary([[0, 0], [1, 0], [2, 0]]))
        XCTAssertFalse(ScanZoneFactory.isValidBoundary([[0, 0], [1, 0], [.nan, 1]]))
        XCTAssertFalse(ScanZoneFactory.isValidBoundary([[0, 0], [1, 0], [1]]))
    }

    func testAreaMatchesShoelace() {
        XCTAssertEqual(ScanZoneFactory.area(of: square), 100, accuracy: 0.001)
        XCTAssertEqual(ScanZoneFactory.area(of: [[0, 0], [1, 0]]), 0, accuracy: 0.001)
    }

    func testMovingVertexUpdatesOnlyThatVertex() {
        let moved = ScanZoneFactory.movingVertex(square, at: 1, to: [12, 0])
        XCTAssertEqual(moved, [[0, 0], [12, 0], [10, 10], [0, 10]])
        XCTAssertNil(ScanZoneFactory.movingVertex(square, at: 9, to: [0, 0]))
        XCTAssertNil(ScanZoneFactory.movingVertex(square, at: 0, to: [.infinity, 0]))
    }

    func testInsertingVertexLandsOnNearestEdge() {
        // Tap just inside the bottom edge (y=0): projection is (4, 0),
        // inserted between vertex 0 and vertex 1.
        let inserted = ScanZoneFactory.insertingVertex(onEdgeNearestTo: [4, 1], in: square)
        XCTAssertEqual(inserted?.count, 5)
        XCTAssertEqual(inserted?[1], [4, 0])
        // Tap beyond the corner clamps to the corner, not past the segment.
        let clamped = ScanZoneFactory.insertingVertex(onEdgeNearestTo: [-3, -3], in: square)
        XCTAssertTrue(clamped?.contains([0, 0]) ?? false)
    }

    func testRemovingVertexRequiresMoreThanThree() {
        XCTAssertNil(ScanZoneFactory.removingVertex(at: 0, from: [[0, 0], [1, 0], [1, 1]]))
        XCTAssertEqual(ScanZoneFactory.removingVertex(at: 1, from: square)?.count, 3)
        XCTAssertNil(ScanZoneFactory.removingVertex(at: 7, from: square))
    }

    func testNearestVertexRespectsTolerance() {
        XCTAssertEqual(ScanZoneFactory.nearestVertex(to: [0.2, 0.1], in: square, withinTolerance: 0.5), 0)
        XCTAssertNil(ScanZoneFactory.nearestVertex(to: [5, 5], in: square, withinTolerance: 0.5))
    }

    func testCreateZoneFromEditedBoundaryUsesEditedShape() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let garden = Garden(name: "Test")
        context.insert(garden)
        let scan = try Scan(heightmapData: Array(repeating: Float(0.5), count: 4),
                            boundary: square, gridCols: 2, gridRows: 2, cellSize: 10)
        garden.scans = [scan]
        context.insert(scan)
        try context.save()

        // Trim the yard to a 5 × 10 m rectangle before converting.
        let edited: [[Double]] = [[0, 0], [5, 0], [5, 10], [0, 10]]
        XCTAssertTrue(ScanZoneFactory.createZone(from: scan, boundary: edited, in: garden, context: context))
        XCTAssertEqual(garden.surfaceZones?.first?.polygonPoints, edited)
        XCTAssertEqual(garden.totalArea, 50, accuracy: 0.001)
    }

    func testCreateZoneFromEditedBoundaryRejectsDegenerate() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let garden = Garden(name: "Test")
        context.insert(garden)
        let scan = try Scan(heightmapData: [1, 1, 1, 1], boundary: square, gridCols: 2, gridRows: 2, cellSize: 10)
        garden.scans = [scan]
        context.insert(scan)
        try context.save()
        XCTAssertFalse(ScanZoneFactory.createZone(
            from: scan,
            boundary: [[0, 0], [1, 0], [2, 0]],
            in: garden,
            context: context
        ))
        XCTAssertTrue((garden.surfaceZones ?? []).isEmpty)
    }
}
