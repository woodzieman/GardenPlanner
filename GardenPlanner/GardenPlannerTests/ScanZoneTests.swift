@testable import GardenPlanner
import simd
import SwiftData
import XCTest

/// Scan → garden-area conversion, plus the two processing fixes that sit
/// next to it (RANSAC on a minority ground plane, full-surface meshes).
final class ScanZoneTests: XCTestCase {
    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(
            for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
            SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
            HarvestRecord.self, PlanBlock.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
    }

    /// A 10 × 10 m square boundary in projected ground coordinates.
    private func squareScan() throws -> Scan {
        try Scan(
            heightmapData: Array(repeating: Float(0.5), count: 4),
            boundary: [[0, 0], [10, 0], [10, 10], [0, 10]],
            gridCols: 2, gridRows: 2, cellSize: 10
        )
    }

    func testMakeZonePreservesScanArea() throws {
        let zone = try XCTUnwrap(ScanZoneFactory.makeZone(from: squareScan()))
        XCTAssertEqual(zone.area, 100, accuracy: 0.001)
        XCTAssertEqual(zone.polygonPoints, [[0, 0], [10, 0], [10, 10], [0, 10]])
        XCTAssertTrue(zone.isPlantable)
        XCTAssertTrue(zone.notes.hasPrefix("From scan "))
    }

    func testMakeZoneRejectsDegenerateBoundaries() throws {
        XCTAssertNil(try ScanZoneFactory.makeZone(from: Scan(
            heightmapData: [1], boundary: [[0, 0], [1, 1]]
        )))
        XCTAssertNil(try ScanZoneFactory.makeZone(from: Scan(
            heightmapData: [1, 1, 1, 1], boundary: [[0, 0], [1, 0], [2, 0]],
            gridCols: 2, gridRows: 2, cellSize: 1
        )))
    }

    func testCreateZoneInsertsOnceAndCountsTowardGardenArea() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let garden = Garden(name: "Test")
        context.insert(garden)
        let scan = try squareScan()
        garden.scans = [scan]
        context.insert(scan)
        try context.save()

        XCTAssertTrue(ScanZoneFactory.createZone(from: scan, in: garden, context: context))
        XCTAssertEqual(garden.surfaceZones?.count, 1)
        XCTAssertEqual(garden.totalArea, 100, accuracy: 0.001)
        XCTAssertTrue(ScanZoneFactory.zoneExists(for: scan, in: garden))
        // Second attempt must not duplicate the zone.
        XCTAssertFalse(ScanZoneFactory.createZone(from: scan, in: garden, context: context))
        XCTAssertEqual(garden.surfaceZones?.count, 1)
    }

    func testMeshCoversGroundCellsNotJustBumps() {
        // One raised cell on a 3×3 grid: previously only that cell became a
        // vertex and no quad could form (mesh nil / isolated bump).
        var heights = Array(repeating: Float(0), count: 9)
        heights[4] = 1.0
        guard let mesh = ScanMesh.build(heights: heights, cols: 3, rows: 3, bounds: (0, 2, 0, 2)) else {
            return XCTFail("a mostly-flat grid with one bump should still build a surface")
        }
        XCTAssertEqual(mesh.vertexCount, 9)
        XCTAssertEqual(mesh.triangleCount, 8)
    }

    func testRansacFindsGroundWhenItIsAMinorityOfTheCloud() {
        // 300 ground points (±1 cm) vs 700 elevated points (walls/foliage
        // at ≥ 1 m). With 60 iterations a clean ground triple was a coin
        // flip; the fallback then fit a plane to one yard edge.
        var pts: [SIMD3<Float>] = []
        for i in 0 ..< 300 {
            pts.append(SIMD3<Float>(Float(i % 20) * 0.2, Float(i * 13 % 10) * 0.001, Float(i / 20) * 0.2))
        }
        for i in 0 ..< 700 {
            pts.append(SIMD3<Float>(Float(i % 35) * 0.3, 1.0 + Float(i % 7) * 0.3, Float(i / 35) * 0.25))
        }
        let inliers = try! GardenMapBuilder.extractGroundPlane(points: pts)
        XCTAssertGreaterThan(inliers.count, 200, "should recover most of the 300 ground points")
        let avgY = inliers.map(\.y).reduce(0, +) / Float(inliers.count)
        XCTAssertLessThan(abs(avgY), 0.05)
    }
}
