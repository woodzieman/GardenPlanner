import Foundation
import SwiftData

@Model
class Garden: Identifiable {
    // CloudKit does not support unique constraints; UUIDs are already globally unique.
    var id: UUID = UUID()
    var name: String = ""
    var details: String = ""   // 'description' is reserved by the SwiftData macro
    var createdDate: Date = Date()
    var lastScanDate: Date?
    
    // MARK: - Relationships
    
    // CloudKit requires ALL relationships to be optional (HANDOFF top priority,
    // fixed 2026-12-16): a non-optional [T] fails container validation with
    // "CloudKit integration requires that all relationships be optional".
    // To-many arrays are therefore declared [T]? with an empty-array default;
    // every reader must coalesce (`?? []`) and every mutation must use
    // read-modify-write assignment (in-place `?.append` is not reliably tracked).
    @Relationship(deleteRule: .cascade) var surfaceZones: [SurfaceZone]? = []
    @Relationship(deleteRule: .cascade) var plantInstances: [PlantInstance]? = []
    @Relationship(deleteRule: .cascade) var scans: [Scan]? = []
    // Plain (non-relationship) property; Profile fields are stored inline with the garden.
    // CloudKit does not support unique constraints; UUIDs are already globally unique.
    // Inverse lives on Profile.gardens (declaring it on both sides creates a
    // circular @Relationship macro reference).
    var profile: Profile?
    
    // MARK: - Computed
    
    var totalArea: Double {
        (surfaceZones ?? []).reduce(0) { $0 + $1.area }
    }
    
    var plantableZoneCount: Int {
        (surfaceZones ?? []).filter { $0.isPlantable }.count
    }
    
    var plantCount: Int {
        (plantInstances ?? []).count
    }

    /// Area of plantable zones only (beds/containers) — the number a
    /// gardener actually plans with. `totalArea` includes paths, lawns,
    /// and water, which inflated it.
    var plantableArea: Double {
        (surfaceZones ?? []).filter(\.isPlantable).reduce(0) { $0 + $1.area }
    }
    
    // MARK: - Initialization
    
    init(
        name: String,
        details: String = "",
        id: UUID = UUID()
    ) {
        self.id = id
        self.name = name
        self.details = details
        self.createdDate = Date()
        self.surfaceZones = []
        self.plantInstances = []
        self.scans = []
        self.profile = Profile()
    }
}

extension Garden {
    /// Compute planting dates for a variety in a specific zone.
    func computePlantingDates(for variety: Variety, in zone: SurfaceZone) -> PlantingWindow {
        let profile = self.profile ?? Profile()
        return PlantingWindow(
            variety: variety,
            usdaZone: profile.usdaZone,
            lastFrostDate: profile.lastFrostDate,
            firstFrostDate: profile.firstFrostDate,
            lightLevel: zone.lightLevel,
            zoneType: zone.surfaceType
        )
    }
    
    /// Get plants that have light/wetness mismatch warnings.
    /// (Zone-based: a plant is flagged when its variety's sun or moisture
    /// requirement doesn't match the zone's environment.)
    var flaggedPlants: [PlantInstance] {
        return (plantInstances ?? []).filter { plant in
            guard let zone = plant.zone, let variety = plant.variety else { return false }
            return !isValid(variety: variety, in: zone)
        }
    }
    
    private func isValid(variety: Variety, in zone: SurfaceZone) -> Bool {
        let sunMatch = variety.sunReq.approximates(lightLevel: zone.lightLevel)
        let moistureMatch = variety.moistureReq.approximates(wetness: zone.wetness.rawValue)
        return sunMatch && moistureMatch
    }
}
