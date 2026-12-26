import Foundation
import SwiftData

// MARK: - Plan Block (Phase Three: plan-block / succession library)

//
// A `PlanBlock` is a curated, reusable planting recipe — a set of varieties with
// quantities (and optional replant counts for succession) — that users can apply
// to a garden zone. Applying one creates calendar-aware `PlantInstance` records,
// so the block inherits the indoor-start vs. direct-sow logic from the planting
// calendar. Stored as a SwiftData model so it syncs through the app's private
// CloudKit database along with everything else.
//
// The item list is serialized to a single CloudKit-safe `Data` blob (see
// `PlanBlockCodec`) rather than a relationship graph, keeping the synced graph
// shallow and avoiding per-item round-trips.

@Model
class PlanBlock: Identifiable {
    var id: UUID = UUID()
    // CloudKit requires every non-optional attribute to have a default value
    // (audit re-run 2026-12-16: the container failed validation without these).
    var name: String = ""
    var blurb: String = ""
    var icon: String = "" // SF Symbol name
    var difficulty: String = "" // e.g. "Easy" / "Moderate"
    // Serialized item list (CloudKit-safe blob).
    var itemsData: Data = Data()

    init(id: UUID = UUID(), name: String, blurb: String, icon: String, difficulty: String, items: [PlanBlockItem]) {
        self.id = id
        self.name = name
        self.blurb = blurb
        self.icon = icon
        self.difficulty = difficulty
        self.itemsData = PlanBlockCodec.encode(items) ?? Data()
    }

    /// The decoded item list.
    var items: [PlanBlockItem] {
        PlanBlockCodec.decode(itemsData) ?? []
    }

    /// Total number of plants across all items (including succession replants).
    var totalPlants: Int {
        items.reduce(0) { $0 + max(1, $1.quantity) * max(0, $1.replantCount + 1) }
    }

    // MARK: - Curated library

    /// Stable, deterministic UUIDs for the curated blocks (audit 2026-12-16 §3.3).
    /// Same identifiers on every install/device, so a library seeded locally and
    /// one arriving via CloudKit converge instead of duplicating.
    private static func curatedID(_ name: String) -> UUID {
        let table: [String: String] = [
            "Three Sisters": "dbecac4c-1cc0-5d42-a84e-0b381633413d",
            "Tomato Garden Block": "255bb813-41e1-518b-a15c-77466609a453",
            "Spring Lettuce Succession": "1eeb143e-d70c-5bb0-b9cf-16254408ccb4",
            "Root Cellar Mix": "daf0f015-5447-5d1b-9692-ac0ad5a594f0",
            "Salad Garden": "7375a07f-c8c0-5b08-915e-59db10041b59",
        ]
        return UUID(uuidString: table[name] ?? "") ?? UUID()
    }

    static func curatedLibrary() -> [PlanBlock] {
        [
            PlanBlock(
                id: curatedID("Three Sisters"),
                name: "Three Sisters",
                blurb: "The classic companion succession: corn shelters beans, beans fix nitrogen, squash shades the soil.",
                icon: "plant.3",
                difficulty: "Easy",
                items: [
                    PlanBlockItem(varietyName: "Sweet Corn", quantity: 6, replantCount: 1),
                    PlanBlockItem(varietyName: "Green Beans (Pole)", quantity: 6, replantCount: 0),
                    PlanBlockItem(varietyName: "Summer Squash (Zucchini)", quantity: 3, replantCount: 0),
                ]
            ),
            PlanBlock(
                id: curatedID("Tomato Garden Block"),
                name: "Tomato Garden Block",
                blurb: "Sun-loving tomatoes with companions that repel pests and improve flavor.",
                icon: "sun.max.fill",
                difficulty: "Moderate",
                items: [
                    PlanBlockItem(varietyName: "Tomatoes", quantity: 4, replantCount: 2),
                    PlanBlockItem(varietyName: "Basil", quantity: 3, replantCount: 0),
                    PlanBlockItem(varietyName: "Carrots", quantity: 8, replantCount: 1),
                    PlanBlockItem(varietyName: "Onions", quantity: 6, replantCount: 0),
                ]
            ),
            PlanBlock(
                id: curatedID("Spring Lettuce Succession"),
                name: "Spring Lettuce Succession",
                blurb: "Harvest lettuce and greens every few weeks by replanting in staggered batches.",
                icon: "leaf.fill",
                difficulty: "Easy",
                items: [
                    PlanBlockItem(varietyName: "Lettuce", quantity: 6, replantCount: 3),
                    PlanBlockItem(varietyName: "Spinach", quantity: 6, replantCount: 2),
                    PlanBlockItem(varietyName: "Radishes", quantity: 10, replantCount: 2),
                    PlanBlockItem(varietyName: "Kale", quantity: 4, replantCount: 0),
                ]
            ),
            PlanBlock(
                id: curatedID("Root Cellar Mix"),
                name: "Root Cellar Mix",
                blurb: "Hardy direct-sow roots that store well through winter.",
                icon: "carrot",
                difficulty: "Easy",
                items: [
                    PlanBlockItem(varietyName: "Carrots", quantity: 12, replantCount: 1),
                    PlanBlockItem(varietyName: "Beets", quantity: 10, replantCount: 0),
                    PlanBlockItem(varietyName: "Radishes", quantity: 12, replantCount: 2),
                    PlanBlockItem(varietyName: "Turnips", quantity: 8, replantCount: 0),
                    PlanBlockItem(varietyName: "Onions", quantity: 6, replantCount: 0),
                ]
            ),
            PlanBlock(
                id: curatedID("Salad Garden"),
                name: "Salad Garden",
                blurb: "Continuously harvest leafy greens and chard-family crops.",
                icon: "saladbowl",
                difficulty: "Easy",
                items: [
                    PlanBlockItem(varietyName: "Kale", quantity: 4, replantCount: 1),
                    PlanBlockItem(varietyName: "Swiss Chard", quantity: 4, replantCount: 1),
                    PlanBlockItem(varietyName: "Lettuce", quantity: 6, replantCount: 3),
                    PlanBlockItem(varietyName: "Radishes", quantity: 10, replantCount: 2),
                ]
            ),
        ]
    }

    /// Insert the curated library into the store.
    static func seed(_ context: ModelContext) {
        for block in curatedLibrary() {
            context.insert(block)
        }
        try? context.save()
    }

    /// Seed the library only when the store has no plan blocks at all.
    ///
    /// Gating on store contents (instead of a per-device `@AppStorage` flag)
    /// makes seeding idempotent AND CloudKit-aware (audit 2026-12-16 §3.3):
    /// a second device that receives the synced library sees a non-empty
    /// store and seeds nothing, so blocks are never duplicated. Curated
    /// blocks carry stable UUIDs (see `curatedLibrary`) so even a race
    /// between two first-run devices converges instead of duplicating.
    static func seedIfNeeded(_ context: ModelContext) {
        // Gate on an EMPTY store — not an ID filter — so a store that already
        // has blocks (received via CloudKit, or user-created) is left alone and
        // deleted curated blocks are never resurrected (caught by
        // testSeedIfNeededSkipsWhenStoreAlreadyHasBlocks).
        guard let existing = try? context.fetch(FetchDescriptor<PlanBlock>()),
              existing.isEmpty else { return }
        for block in curatedLibrary() {
            context.insert(block)
        }
        try? context.save()
    }
}

// MARK: - Plan Block Item

struct PlanBlockItem: Codable, Identifiable {
    var id: String { varietyName }
    var varietyName: String
    var quantity: Int
    /// Succession replantings after the first planting (0 = single crop).
    var replantCount: Int = 0
}

// MARK: - Serialization (CloudKit-safe blob)

enum PlanBlockCodec {
    static func encode(_ items: [PlanBlockItem]) -> Data? {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try? encoder.encode(items)
    }

    static func decode(_ data: Data) -> [PlanBlockItem]? {
        try? PropertyListDecoder().decode([PlanBlockItem].self, from: data)
    }
}

// MARK: - Applying a plan block

extension PlanBlock {
    /// Apply this block to a garden zone, creating calendar-aware
    /// `PlantInstance` records (honoring indoor-start vs. direct-sow) and
    /// returning the plants created (skipping varieties not found in the DB).
    @discardableResult
    @MainActor
    func apply(to zone: SurfaceZone, in garden: Garden, context: ModelContext) -> [PlantInstance] {
        let varieties = PlantDatabaseService.shared.loadVarietiesSync()
        var created: [PlantInstance] = []

        // One shared planted date for the whole block, computed from the
        // garden's frost profile and each variety's sowing method.
        let plantedDate = appropriatePlantedDate(for: zone, garden: garden, varieties: varieties)

        for item in items {
            guard let variety = varieties.first(where: { $0.name == item.varietyName }) else { continue }

            let plant = PlantInstance(
                varietyName: variety.name,
                quantity: item.quantity,
                plantedDate: plantedDate,
                status: .planted
            )
            plant.variety = variety
            plant.zone = zone
            garden.plantInstances = (garden.plantInstances ?? []) + [plant]
            context.insert(plant)
            created.append(plant)
        }
        return created
    }

    /// The date the crops should go into the ground, computed from the
    // garden's frost profile + each variety's sowing method. For indoor-start
    // crops, plant at the transplant date; for direct-sow, plant at the sowing
    // date. The earliest across the block drives the whole block's timing.
    @MainActor
    private func appropriatePlantedDate(for zone: SurfaceZone, garden: Garden, varieties: [Variety]) -> Date? {
        let windows = items.compactMap { item -> PlantingWindow? in
            guard let variety = varieties.first(where: { $0.name == item.varietyName }) else { return nil }
            return garden.computePlantingDates(for: variety, in: zone)
        }
        guard !windows.isEmpty else { return nil }

        // The "go in the ground" date for each variety: indoor-start crops
        // transplant, direct-sow crops sow. The earliest drives the block.
        let groundDates = windows.compactMap { window -> Date? in
            window.variety.sowMethod == .indoorStart ? window.transplantDate : window.sowDate
        }
        return groundDates.min()
    }
}

// MARK: - Scan boundary area (used by the season rescan diff)

extension Scan {
    /// Area (square meters) of the convex-hull boundary polygon, via the
    // shoelace formula. Synced through `geometryData`; nil when a scan has no
    // decoded boundary or too few points to enclose an area.
    var boundaryArea: Double? {
        guard let boundary, boundary.count >= 3 else { return nil }
        var sum = 0.0
        for i in 0 ..< boundary.count {
            let j = (i + 1) % boundary.count
            sum += boundary[i][0] * boundary[j][1] - boundary[j][0] * boundary[i][1]
        }
        return abs(sum) / 2.0
    }

    /// Absolute change in boundary area since the previous (older) scan, or nil
    // when there aren't two scans with boundaries to compare.
    var areaDeltaSincePrevious: Double? {
        guard let area = boundaryArea else { return nil }
        guard let previous = (garden?.scans ?? [])
            .filter({ $0.capturedDate < capturedDate && $0.boundaryArea != nil })
            .max(by: { $0.capturedDate < $1.capturedDate }) else { return nil }
        return abs(area - (previous.boundaryArea ?? 0))
    }
}
