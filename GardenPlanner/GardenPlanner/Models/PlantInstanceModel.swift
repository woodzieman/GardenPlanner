import Foundation
import SwiftData

@Model
class PlantInstance: Identifiable {
    // CloudKit does not support unique constraints; UUIDs are already globally unique.
    var id: UUID = UUID()
    var varietyName: String = ""
    var quantity: Int = 1
    var plantedDate: Date?
    var status: PlantStatus = PlantStatus.planted  // fully qualified: @Model macro rejects shorthand enum defaults
    var notes: String = ""
    var rowNumber: Int?
    var squareRow: Int?     // SFG square coordinates (tuples aren't persistable)
    var squareColumn: Int?
    var x: Double?   // 2D position on map
    var y: Double?

    var restoredFromGardenID: UUID?  // Set when this plant was copied by "restore last season".
    
    // MARK: - Relationships
    
    @Relationship(inverse: \SurfaceZone.plantInstances) var zone: SurfaceZone?
    @Relationship(inverse: \Garden.plantInstances) var garden: Garden?
    var variety: Variety?
    
    // MARK: - Computed
    
    var harvestDate: Date? {
        guard let variety = variety, let plantedDate = plantedDate else { return nil }
        let calendar = Calendar.current
        return calendar.date(byAdding: .day, value: variety.daysToMature, to: plantedDate)
    }
    
    var transplantDate: Date? {
        guard let variety = variety else { return nil }
        // Direct-sow crops go straight into the garden — no transplant step.
        guard variety.sowMethod == .indoorStart, let plantedDate = plantedDate else { return nil }
        let calendar = Calendar.current
        // `transplantOffset` is signed relative to the frost dates (v2.1.0+):
        // positive lands after the anchor frost, so the back-cast from the
        // recorded planting date adds it. The old subtraction predated the
        // signed convention.
        return calendar.date(byAdding: .day, value: variety.transplantOffset, to: plantedDate)
    }
    
    var sowDate: Date? {
        guard let variety = variety, let plantedDate = plantedDate else { return nil }
        let calendar = Calendar.current
        if variety.sowMethod == .indoorStart {
            return calendar.date(byAdding: .day, value: -variety.sowOffset, to: plantedDate)
        }
        // Direct-sow: sowing *was* planting — one event, one date.
        //
        // This used to add `variety.directSowBuffer` to `plantedDate`, but that
        // offset is frost-relative (negative for hardy crops, i.e. before the
        // anchor frost), so it answered a different question: "when should this
        // have gone in the ground relative to frost?" applied to a date that is
        // already the planting date. A hardy crop sown on its ideal date
        // displayed a sow date 60 days earlier than itself.
        //
        // Returning the planting date is both correct and informative: it says
        // this crop went straight into the soil rather than being transplanted.
        return plantedDate
    }
    
    var daysUntilHarvest: Int? {
        guard let harvestDate = harvestDate else { return nil }
        // Positive interval = harvest is in the future.
        return max(0, Int(harvestDate.timeIntervalSinceNow.days))
    }
    
    var isWarning: Bool {
        guard let zone = zone, let variety = variety else { return false }
        let sunMatch = variety.sunReq.approximates(lightLevel: zone.lightLevel)
        let moistureMatch = variety.moistureReq.approximates(wetness: zone.wetness.rawValue)
        return !(sunMatch && moistureMatch)
    }
    
    // MARK: - Initialization
    
    init(
        varietyName: String,
        quantity: Int = 1,
        plantedDate: Date? = nil,
        status: PlantStatus = PlantStatus.planted,
        notes: String = "",
        rowNumber: Int? = nil,
        squareRow: Int? = nil,
        squareColumn: Int? = nil,
        x: Double? = nil,
        y: Double? = nil,
        id: UUID = UUID()
    ) {
        self.id = id
        self.varietyName = varietyName
        // A quantity of 0 or less means "no plants" and breaks every
        // count/area downstream; a planted instance has at least one.
        self.quantity = max(1, quantity)
        self.plantedDate = plantedDate
        self.status = status
        self.notes = notes
        self.rowNumber = rowNumber
        self.squareRow = squareRow
        self.squareColumn = squareColumn
        self.x = x
        self.y = y
        self.restoredFromGardenID = nil
    }
}

enum PlantStatus: String, Codable {
    case planted = "Planted"
    case germinating = "Germinating"
    case seedling = "Seedling"
    case transplanted = "Transplanted"
    case maturing = "Maturing"
    case harvesting = "Harvesting"
    case dead = "Dead"
    case harvested = "Harvested"
}
