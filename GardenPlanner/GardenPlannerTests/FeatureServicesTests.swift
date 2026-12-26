@testable import GardenPlanner
import SwiftData
import XCTest

/// Coverage for the 2026-12-16 feature batch: rotation groups, per-bed
/// watering levels, the garden health score core, and pollinator lookups.
final class FeatureServicesTests: XCTestCase {
    // MARK: - Helpers

    private func variety(
        _ name: String,
        family: String = "",
        category: PlantCategory = .vegetable
    ) -> Variety {
        Variety(
            name: name, family: family, category: category,
            spacing: 20, depth: 2, daysToMature: 60,
            sunReq: .fullSun, moistureReq: .moderate,
            frostTolerance: .hardy, waterNeed: .moderate,
            sowOffset: 0, transplantOffset: 0,
            harvestWindow: 60, sfgPerSquare: 1
        )
    }

    // MARK: - Rotation groups

    func testRotationGroupFromCategory() {
        XCTAssertEqual(RotationPlannerService.group(for: variety("Peas", category: .legume)), .legumes)
        XCTAssertEqual(
            RotationPlannerService.group(for: variety("Kale", family: "Brassicaceae", category: .brassica)),
            .heavyGreens
        )
        XCTAssertEqual(RotationPlannerService.group(for: variety("Lettuce", category: .leafyGreen)), .heavyGreens)
        XCTAssertEqual(
            RotationPlannerService.group(for: variety("Tomatoes", family: "Solanaceae", category: .nightshade)),
            .fruiting
        )
        XCTAssertEqual(
            RotationPlannerService.group(for: variety("Cucumbers", family: "Cucurbitaceae", category: .gourd)),
            .fruiting
        )
        XCTAssertEqual(
            RotationPlannerService.group(for: variety("Carrots", family: "Apiaceae", category: .root)),
            .rootsAlliums
        )
        XCTAssertEqual(
            RotationPlannerService.group(for: variety("Onions", family: "Amaryllidaceae", category: .allium)),
            .rootsAlliums
        )
    }

    func testRotationGroupFamilyFallback() {
        // Category .other with a recognizable family still maps.
        XCTAssertEqual(
            RotationPlannerService.group(for: variety("Sweet Corn", family: "Poaceae", category: .other)),
            .fruiting
        )
        // Flowers and perennials opt out of rotation.
        XCTAssertEqual(
            RotationPlannerService.group(for: variety("Lavender", family: "Lamiaceae", category: .herb)),
            .none
        )
    }

    func testRotationCycleOrder() {
        XCTAssertEqual(RotationGroup.legumes.next, .heavyGreens)
        XCTAssertEqual(RotationGroup.heavyGreens.next, .fruiting)
        XCTAssertEqual(RotationGroup.fruiting.next, .rootsAlliums)
        XCTAssertEqual(RotationGroup.rootsAlliums.next, .legumes)
    }

    func testSuggestNextUsesDominantGroup() {
        XCTAssertEqual(RotationPlannerService.suggestNext(for: [.fruiting, .fruiting, .legumes]), .rootsAlliums)
        XCTAssertEqual(RotationPlannerService.suggestNext(for: [.legumes]), .heavyGreens)
        // Perennial-only or empty bed restarts the cycle with nitrogen fixers.
        XCTAssertEqual(RotationPlannerService.suggestNext(for: [.none]), .legumes)
        XCTAssertEqual(RotationPlannerService.suggestNext(for: []), .legumes)
    }

    func testExampleVarietiesForGroup() {
        let db = [
            variety("Peas (Green/Snap)", family: "Fabaceae", category: .legume),
            variety("Green Beans (Bush)", family: "Fabaceae", category: .legume),
            variety("Tomatoes", family: "Solanaceae", category: .nightshade),
        ]
        let examples = RotationPlannerService.exampleVarieties(for: .legumes, in: db)
        XCTAssertEqual(examples, ["Green Beans (Bush)", "Peas (Green/Snap)"])
    }

    // MARK: - Watering levels

    func testZoneLevelRainSkips() {
        // Big rain wins over plant needs…
        let level = WateringPlanService.zoneLevel(
            need: .veryHigh, wetness: .moderate, rain3d: 25, maxTemp: 35, minHumidity: 20
        )
        XCTAssertEqual(level, .skip)
        // …but a dry bed still gets one nudge up (mirrors WeatherService's
        // per-plant rule: a drained bed may want a soak even after rain).
        let dryNudge = WateringPlanService.zoneLevel(
            need: .veryHigh, wetness: .dry, rain3d: 25, maxTemp: 35, minHumidity: 20
        )
        XCTAssertEqual(dryNudge, .normal)
    }

    func testZoneLevelHotDryUrgentForThirsty() {
        let level = WateringPlanService.zoneLevel(
            need: .veryHigh, wetness: .moderate, rain3d: 1, maxTemp: 30, minHumidity: 40
        )
        XCTAssertEqual(level, .urgent)
    }

    func testZoneLevelWetnessAdjusts() {
        // A saturated bed steps an urgent verdict down one notch.
        let saturated = WateringPlanService.zoneLevel(
            need: .high, wetness: .saturated, rain3d: 1, maxTemp: 30, minHumidity: 40
        )
        XCTAssertEqual(saturated, .normal)
        // A dry bed with low-need plants steps up to normal.
        let dry = WateringPlanService.zoneLevel(
            need: .low, wetness: .dry, rain3d: 1, maxTemp: 15, minHumidity: 60
        )
        XCTAssertEqual(dry, .normal)
    }

    func testPerimeterOfPolygon() {
        let zone = SurfaceZone(name: "Test bed")
        zone.polygonPoints = [[0, 0], [3, 0], [3, 4], [0, 4]]
        XCTAssertEqual(WateringPlanService.perimeter(zone) ?? 0, 14, accuracy: 0.001)
    }

    // MARK: - Garden health score

    @MainActor
    func testPerfectGardenScores100() {
        let report = GardenHealthService.score(.init())
        XCTAssertEqual(report.score, 100)
        XCTAssertEqual(report.grade, "A+")
        XCTAssertTrue(report.components.allSatisfy(\.isClean))
    }

    @MainActor
    func testPenaltiesAccumulateAndClamp() {
        var inputs = GardenHealthService.Inputs()
        // More mismatches than the 30-point cap allows.
        inputs.mismatches = (0 ..< 5).map { ("Plant \($0)", "wants full sun") }
        let report = GardenHealthService.score(inputs)
        XCTAssertEqual(report.score, 70) // 100 - 30 (capped)
        XCTAssertEqual(report.grade, "C")
    }

    @MainActor
    func testGradeBoundaries() {
        XCTAssertEqual(GardenHealthService.grade(for: 96), "A+")
        XCTAssertEqual(GardenHealthService.grade(for: 90), "A")
        XCTAssertEqual(GardenHealthService.grade(for: 80), "B")
        XCTAssertEqual(GardenHealthService.grade(for: 65), "C")
        XCTAssertEqual(GardenHealthService.grade(for: 50), "D")
        XCTAssertEqual(GardenHealthService.grade(for: 10), "F")
        XCTAssertEqual(GardenHealthService.grade(for: 0), "F")
    }

    // MARK: - Pollinator service

    func testPollinatorLookupAndRangeText() {
        let borage = PollinatorService.info(for: "Borage")
        XCTAssertNotNil(borage)
        XCTAssertEqual(borage?.value, 3)
        XCTAssertEqual(PollinatorService.bloomRangeText([6, 7, 8, 9]), "Jun–Sep")
        XCTAssertEqual(PollinatorService.bloomRangeText([3, 4, 9]), "Mar–Apr, Sep")
        XCTAssertEqual(PollinatorService.bloomRangeText([7]), "Jul")
        XCTAssertEqual(PollinatorService.bloomRangeText([]), "—")
    }

    func testPollinatorFriendlyFallback() {
        // Curated plant → friendly.
        XCTAssertTrue(PollinatorService.isPollinatorFriendly(variety("Bee Balm", category: .flower)))
        // Unknown flower/herb → friendly by category heuristic.
        XCTAssertTrue(PollinatorService.isPollinatorFriendly(variety("Unknown Bloom", category: .flower)))
        XCTAssertTrue(PollinatorService.isPollinatorFriendly(variety("Unknown Herb", category: .herb)))
        // Unknown vegetable → not friendly.
        XCTAssertFalse(PollinatorService.isPollinatorFriendly(variety("Mystery Veg", category: .vegetable)))
    }

    func testMonthlyBloomChart() {
        let db = [variety("Borage", category: .herb), variety("Tomatoes", category: .nightshade)]
        let chart = PollinatorService.monthlyBloom(db)
        // Borage blooms Jun–Sep; tomatoes Jun–Aug (buzz-pollinated).
        XCTAssertEqual(chart[6]?.count, 2)
        XCTAssertEqual(chart[9]?.count, 1)
        XCTAssertEqual(chart[1]?.count, 0)
    }

    // MARK: - Journal photo persistence

    @MainActor
    func testJournalEntryPhotoRoundTrip() throws {
        let container = try ModelContainer(
            for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
            SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
            HarvestRecord.self, PlanBlock.self,
            // Tests must never opt into CloudKit (see PlanBlockTests note).
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = container.mainContext
        let photo = Data([0xFF, 0xD8, 0xFF, 0xE0]) // tiny JPEG-ish blob
        let entry = JournalEntry(date: Date(), note: "First bloom", plantName: "Tomatoes", photoData: photo)
        context.insert(entry)
        try context.save()

        let fetched = try context.fetch(FetchDescriptor<JournalEntry>())
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.photoData, photo)
    }

    // MARK: - Garden persistence (TestFlight report 2026-12-17)

    /// "When I make a garden it isn't saved." Mirrors the AddGardenSheet flow —
    /// insert → explicit save → a fresh container over the same on-disk store →
    /// the garden and its profile must still be there. Disk-backed on purpose:
    /// an in-memory container cannot lose data, which is the bug class here.
    @MainActor
    func testGardenCreationPersistsToDisk() throws {
        let config = ModelConfiguration("gp-persistence-\(UUID().uuidString)", cloudKitDatabase: .none)

        // First "launch": create the garden exactly like AddGardenSheet does.
        let container = try ModelContainer(
            for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
            SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
            HarvestRecord.self, PlanBlock.self,
            configurations: config
        )
        let garden = Garden(name: "TestFlight Garden", details: "saved via the explicit-save path")
        container.mainContext.insert(garden)
        try container.mainContext.save()

        // Second "launch": reopen the store and confirm the garden survived.
        let reopened = try ModelContainer(
            for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
            SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
            HarvestRecord.self, PlanBlock.self,
            configurations: config
        )
        let fetched = try reopened.mainContext.fetch(FetchDescriptor<Garden>())
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.name, "TestFlight Garden")
        XCTAssertNotNil(fetched.first?.profile, "Garden.init attaches a profile; it must survive the save")
        XCTAssertEqual(fetched.first?.surfaceZones?.count ?? -1, 0)
    }
}
