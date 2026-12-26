@testable import GardenPlanner
import simd
import SwiftData
import XCTest

/// Regression tests for the 2026-12-24 fifty-improvements batch
/// (see `IMPROVEMENTS_2026-12-24.md`). Each test pins one small hardening
/// that previously failed silently.
final class ImprovementsTests: XCTestCase {
    private func makeVariety(name: String = "Test Crop", category: PlantCategory = .vegetable,
                             family: String = "Testaceae", frostTolerance: FrostTolerance = .tender) -> Variety
    {
        Variety(name: name, family: family, category: category, spacing: 30, depth: 2,
                daysToMature: 60, sunReq: .fullSun, moistureReq: .moderate,
                frostTolerance: frostTolerance, waterNeed: .moderate, sowOffset: 45,
                transplantOffset: 0, harvestWindow: 30, sfgPerSquare: 4)
    }

    // MARK: - Scan / geometry hardening

    func testGroundProjectorNormalizesNonUnitNormal() {
        let plane = Plane(normal: simd_float3(0, 2, 0), distance: 0)
        let projector = GroundProjector(plane: plane)
        XCTAssertEqual(simd_length(projector.plane.normal), 1, accuracy: 0.001)
        XCTAssertEqual(projector.height(of: SIMD3<Float>(0, 1.5, 0)), 1.5, accuracy: 0.001)
    }

    func testFitPlaneIgnoresNonFinitePoints() {
        var pts: [SIMD3<Float>] = []
        for i in 0 ..< 20 {
            pts.append(SIMD3<Float>(Float(i) * 0.1, 0, Float(i % 4) * 0.1))
        }
        pts.append(SIMD3<Float>(.nan, 5, 0))
        pts.append(SIMD3<Float>(0, .infinity, 0))
        let plane = GroundOrientationService.fitPlane(points: pts)
        XCTAssertTrue(plane.normal.y > 0.99)
    }

    func testComputeBoundaryDeduplicatesPoints() {
        let pts: [SIMD2<Double>] = [SIMD2(0, 0), SIMD2(10, 0), SIMD2(10, 10), SIMD2(0, 10), SIMD2(0, 0), SIMD2(10, 0)]
        XCTAssertEqual(GardenMapBuilder.computeBoundary(points2D: pts).count, 4)
    }

    func testHeightmapSkipsNonFinitePoints() {
        let plane = Plane(normal: simd_float3(0, 1, 0), distance: 0)
        let bounds: [SIMD2<Double>] = [SIMD2(0, 0), SIMD2(2, 0), SIMD2(2, 2), SIMD2(0, 2)]
        let grid = GardenMapBuilder.computeHeightmap(
            points: [SIMD3<Float>(.nan, 5, 0), SIMD3<Float>(1, 1, -1)],
            groundPlane: plane, bounds: bounds, cellSize: 1.0
        )
        XCTAssertEqual(grid.heights.max() ?? 0, 1, accuracy: 0.001)
    }

    func testScanMeshRejectsNonFiniteHeights() {
        XCTAssertNil(ScanMesh.build(heights: [1, .nan, 1, 1], cols: 2, rows: 2, bounds: (0, 1, 0, 1)))
    }

    func testCloudKitGeometryRejectsGridCountMismatch() throws {
        // Header claims 3×3 but only 4 samples follow.
        var data = Data(Array("GPSG".utf8)); data.append(1)
        func u32(_ v: UInt32) { for i in 0 ..< 4 {
            data.append(UInt8((v >> (8 * i)) & 0xFF))
        } }
        func dbl(_ v: Double) {
            var b = v.bitPattern.littleEndian; withUnsafeBytes(of: &b) { data.append(contentsOf: $0) }
        }
        u32(3); u32(3); dbl(0.05); u32(4)
        for _ in 0 ..< 4 {
            var f: Float = 1; withUnsafeBytes(of: &f) { data.append(contentsOf: $0) }
        }
        u32(0)
        XCTAssertNil(CloudKitGeometry.decode(data))
    }

    // MARK: - Data safety

    func testSurfaceZoneAreaIgnoresMalformedPoints() {
        let zone = SurfaceZone(polygonPoints: [[0, 0], [10, 0], [10], [10, 10], [0, 10]])
        XCTAssertEqual(zone.area, 100, accuracy: 0.001)
    }

    func testGardenPlantableAreaExcludesPathsAndLawn() {
        let garden = Garden(name: "T")
        garden.surfaceZones = [
            SurfaceZone(surfaceType: .gardenBed, polygonPoints: [[0, 0], [10, 0], [10, 10], [0, 10]]),
            SurfaceZone(surfaceType: .path, polygonPoints: [[0, 0], [10, 0], [10, 10], [0, 10]]),
        ]
        XCTAssertEqual(garden.totalArea, 200, accuracy: 0.001)
        XCTAssertEqual(garden.plantableArea, 100, accuracy: 0.001)
    }

    func testPlantInstanceQuantityClampsToAtLeastOne() {
        XCTAssertEqual(PlantInstance(varietyName: "Tomato", quantity: 0).quantity, 1)
        XCTAssertEqual(PlantInstance(varietyName: "Tomato", quantity: -3).quantity, 1)
    }

    func testTaskItemTrimsTitleAndReportsOverdue() {
        let task = TaskItem(title: "  Water beds  ", dueDate: Date().addingTimeInterval(-86400))
        XCTAssertEqual(task.title, "Water beds")
        XCTAssertTrue(task.isOverdue)
        XCTAssertFalse(TaskItem(title: "x", dueDate: Date().addingTimeInterval(-86400), completed: true).isOverdue)
    }

    func testProfileIsValidRequiresParseableZone() {
        let profile = Profile(usdaZone: "abc")
        XCTAssertFalse(profile.isValid)
        profile.usdaZone = "5b"
        XCTAssertTrue(profile.isValid)
    }

    @MainActor
    func testSearchRanksPrefixMatchesFirst() {
        let results = PlantDatabaseService.shared.search(query: "tom")
        guard let first = results.first else { return XCTFail("expected tomato matches") }
        XCTAssertTrue(first.name.lowercased().hasPrefix("tom"))
    }

    @MainActor
    func testCompanionVarietiesCaseInsensitive() throws {
        let all = PlantDatabaseService.shared.loadVarietiesSync()
        guard let target = all.first(where: { !$0.antagonists.isEmpty }) else { return }
        let found = PlantDatabaseService.shared.companionVarieties(named: target.name.lowercased())
        XCTAssertFalse(found.isEmpty)
        XCTAssertTrue(found.allSatisfy { $0.name.caseInsensitiveCompare(target.name) != .orderedSame })
        XCTAssertFalse(found.contains(where: { $0.name.caseInsensitiveCompare(target.name) == .orderedSame }))
    }

    func testWateringPerimeterIgnoresMalformedPoints() {
        let zone = SurfaceZone(polygonPoints: [[0, 0], [3, 0], [3], [3, 4], [0, 4]])
        XCTAssertEqual(WateringPlanService.perimeter(zone) ?? 0, 14, accuracy: 0.001)
    }

    // MARK: - Planning / dates

    func testRotationSuggestNextBreaksTiesByCycleOrder() {
        // One fruiting + one legumes: tie -> legumes dominant -> heavy greens.
        XCTAssertEqual(RotationPlannerService.suggestNext(for: [.fruiting, .legumes]), .heavyGreens)
        XCTAssertEqual(RotationPlannerService.suggestNext(for: [.rootsAlliums, .rootsAlliums, .fruiting]), .legumes)
    }

    func testRotationGroupFamilyIsCaseInsensitive() {
        XCTAssertEqual(RotationPlannerService.group(for: makeVariety(category: .other, family: "fabaceae")), .legumes)
        XCTAssertEqual(
            RotationPlannerService.group(for: makeVariety(category: .other, family: "SOLANACEAE")),
            .fruiting
        )
    }

    func testParseFrostDateAcceptsReversedAndAbbreviatedForms() {
        let cal = Calendar.current
        XCTAssertNotNil(FrostDateService.parseFrostDate("15 Apr", calendar: cal))
        XCTAssertNotNil(FrostDateService.parseFrostDate("sept 15", calendar: cal))
        XCTAssertNotNil(FrostDateService.parseFrostDate("APR 15", calendar: cal))
        XCTAssertNil(FrostDateService.parseFrostDate("Apr 32", calendar: cal))
    }

    func testPlantingAlertsDeduplicateRepeatedVarieties() {
        let v = makeVariety(name: "Dup Crop", frostTolerance: .hardy)
        let alerts = WeatherService.plantingAlerts(
            frostDates: (last: "Apr 15", first: "Oct 15"), usdaZone: "5",
            varieties: [v, v, v]
        )
        XCTAssertEqual(Set(alerts).count, alerts.count)
    }

    // MARK: - Reminders / forecast

    @MainActor
    func testScheduledTriggersDeduplicatesReminderIDs() {
        let calendar = Calendar.current
        let now = Date()
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        func reminder(_ id: String) -> GardenReminder {
            GardenReminder(id: id, kind: .frostProtection, title: "t", detail: "d",
                           date: tomorrow, crop: "tomato", notifiesOn: tomorrow)
        }
        let plan = ReminderScheduler.scheduledTriggers(
            reminders: [reminder("dup"), reminder("dup")], now: now, calendar: calendar
        )
        XCTAssertEqual(plan.map(\.id), ["dup"])
    }

    @MainActor
    func testForecastStoreFutureCacheReadsAsJustNow() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("cache.json")
        let blob = ForecastStore.CacheBlob(location: "Kansas", days: [], fetchedAt: Date().addingTimeInterval(3600))
        try JSONEncoder().encode(blob).write(to: url)
        let store = ForecastStore(cacheFileURL: url)
        XCTAssertEqual(store.lastUpdatedCopy, "updated just now")
    }
}
