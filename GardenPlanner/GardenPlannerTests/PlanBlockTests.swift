import XCTest
import SwiftData
@testable import GardenPlanner

/// Plan-block codec, curated-library stability, seeding idempotency, and apply.
final class PlanBlockTests: XCTestCase {

    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(
            for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
            SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
            HarvestRecord.self, PlanBlock.self,
            // Tests must never opt into CloudKit: the app's non-optional
            // to-many relationships fail CloudKit's validation (HANDOFF top
            // priority), which would break every container the tests create.
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
    }

    // MARK: - Codec

    func testCodecRoundTrip() throws {
        let items = [
            PlanBlockItem(varietyName: "Lettuce", quantity: 6, replantCount: 3),
            PlanBlockItem(varietyName: "Radishes", quantity: 10),
        ]
        let data = try XCTUnwrap(PlanBlockCodec.encode(items))
        let decoded = try XCTUnwrap(PlanBlockCodec.decode(data))
        XCTAssertEqual(decoded.count, 2)
        XCTAssertEqual(decoded[0].varietyName, "Lettuce")
        XCTAssertEqual(decoded[0].quantity, 6)
        XCTAssertEqual(decoded[0].replantCount, 3)
        XCTAssertEqual(decoded[1].replantCount, 0)  // default
    }

    func testDecodeGarbageReturnsNil() {
        XCTAssertNil(PlanBlockCodec.decode(Data([0x00, 0x01, 0x02])))
    }

    // MARK: - Curated library

    func testCuratedLibraryStableAndUnique() {
        let first = PlanBlock.curatedLibrary()
        let second = PlanBlock.curatedLibrary()
        XCTAssertEqual(first.count, 5)
        XCTAssertEqual(Set(first.map(\.id)).count, 5)

        // Stable identifiers across calls — the property CloudKit convergence
        // relies on (audit §3.3).
        for a in first {
            guard let b = second.first(where: { $0.name == a.name }) else {
                XCTFail("block \(a.name) missing on second call")
                continue
            }
            XCTAssertEqual(a.id, b.id)
        }

        // Spot-check one known stable UUID (documents the deterministic table).
        XCTAssertEqual(
            first.first { $0.name == "Three Sisters" }?.id,
            UUID(uuidString: "dbecac4c-1cc0-5d42-a84e-0b381633413d")
        )
    }

    func testTotalPlantsCountsSuccessionReplants() {
        let block = PlanBlock(name: "t", blurb: "", icon: "x", difficulty: "Easy", items: [
            PlanBlockItem(varietyName: "Corn", quantity: 6, replantCount: 1),   // 6 × 2 = 12
            PlanBlockItem(varietyName: "Beans", quantity: 6, replantCount: 0),  // 6
            PlanBlockItem(varietyName: "Squash", quantity: 3, replantCount: 0), // 3
        ])
        XCTAssertEqual(block.totalPlants, 21)
    }

    // MARK: - Seeding

    func testSeedIfNeededIsIdempotent() throws {
        let container = try makeContainer()
        let context = ModelContext(container)

        PlanBlock.seedIfNeeded(context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<PlanBlock>()).count, 5)

        // Repeated calls (app relaunch, tab re-appear) must not duplicate.
        PlanBlock.seedIfNeeded(context)
        PlanBlock.seedIfNeeded(context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<PlanBlock>()).count, 5)
    }

    func testSeedIfNeededSkipsWhenStoreAlreadyHasBlocks() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        context.insert(PlanBlock(name: "Custom", blurb: "", icon: "x", difficulty: "Easy", items: []))
        try context.save()

        // Non-empty store → seed nothing. Simulates a second device that
        // already received the library through CloudKit (audit §3.3).
        PlanBlock.seedIfNeeded(context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<PlanBlock>()).count, 1)
    }

    // MARK: - Applying a block (uses the bundled plant database)

    @MainActor
    func testApplyCreatesPlantsInZone() throws {
        let container = try makeContainer()
        let context = ModelContext(container)

        let varieties = PlantDatabaseService.shared.loadVarietiesSync()
        guard let variety = varieties.first else {
            throw XCTSkip("bundled plant database unavailable")
        }

        let garden = Garden(name: "Test Garden")
        let zone = SurfaceZone(name: "Bed", surfaceType: .gardenBed)
        garden.surfaceZones = (garden.surfaceZones ?? []) + [zone]
        context.insert(garden)

        let block = PlanBlock(
            name: "Single", blurb: "", icon: "x", difficulty: "Easy",
            items: [PlanBlockItem(varietyName: variety.name, quantity: 2)]
        )
        let created = block.apply(to: zone, in: garden, context: context)

        XCTAssertEqual(created.count, 1)
        XCTAssertEqual(created.first?.varietyName, variety.name)
        XCTAssertEqual(created.first?.zone?.id, zone.id)
        XCTAssertEqual((garden.plantInstances ?? []).count, 1)
    }
}
