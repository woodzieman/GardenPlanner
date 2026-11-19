import Foundation
import SwiftData

/// A fully self-contained, JSON-serializable snapshot of a `Garden`. Used for
/// export/import so a garden's layout (profile, zones, and plantings) can be
/// shared between devices or with a partner — no server, no backend; works
/// alongside CloudKit sync.
struct GardenExport: Codable {
    static let currentVersion = 1

    var version: Int = GardenExport.currentVersion
    var exportedAt: Date = Date()
    var name: String
    var details: String
    var location: String?
    var usdaZone: String
    var lastFrostDate: String?
    var firstFrostDate: String?
    var householdSize: Int
    var units: UnitSystem
    var zones: [ZoneExport]
    var plants: [PlantExport]

    /// Snapshot of a `SurfaceZone` for export/import.
    struct ZoneExport: Codable {
        var name: String?
        var surfaceType: SurfaceZoneType
        var polygonPoints: [[Double]]
        var elevation: Float
        var lightLevel: Double
        var wetness: WetnessLevel
        var soilType: SoilType?
        var windExposure: WindExposure?
        var notes: String
    }

    /// Snapshot of a `PlantInstance` for export/import.
    struct PlantExport: Codable {
        var varietyName: String
        var quantity: Int
        var plantedDate: Date?
        var status: PlantStatus
        var notes: String
        var rowNumber: Int?
        var squareRow: Int?
        var squareColumn: Int?
        var x: Double?
        var y: Double?
    }

    /// Build a snapshot from a live Garden.
    static func make(from garden: Garden) -> GardenExport {
        let profile = garden.profile ?? Profile()
        return GardenExport(
            name: garden.name,
            details: garden.details,
            location: profile.location,
            usdaZone: profile.usdaZone,
            lastFrostDate: profile.lastFrostDate,
            firstFrostDate: profile.firstFrostDate,
            householdSize: profile.householdSize,
            units: profile.units,
            zones: garden.surfaceZones.map(ZoneExport.init(from:)),
            plants: garden.plantInstances.map(PlantExport.init(from:))
        )
    }
}

extension GardenExport.ZoneExport {
    init(from zone: SurfaceZone) {
        self.init(
            name: zone.name,
            surfaceType: zone.surfaceType,
            polygonPoints: zone.polygonPoints,
            elevation: zone.elevation,
            lightLevel: zone.lightLevel,
            wetness: zone.wetness,
            soilType: zone.soilType,
            windExposure: zone.windExposure,
            notes: zone.notes
        )
    }
}

extension GardenExport.PlantExport {
    init(from plant: PlantInstance) {
        self.init(
            varietyName: plant.varietyName,
            quantity: plant.quantity,
            plantedDate: plant.plantedDate,
            status: plant.status,
            notes: plant.notes,
            rowNumber: plant.rowNumber,
            squareRow: plant.squareRow,
            squareColumn: plant.squareColumn,
            x: plant.x,
            y: plant.y
        )
    }
}

enum GardenExportService {
    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    /// Encode a garden to a JSON snapshot (`nil` on failure).
    static func encode(_ garden: Garden) -> Data? {
        try? encoder.encode(GardenExport.make(from: garden))
    }

    /// Decode a JSON snapshot (`nil` on failure).
    static func decode(_ data: Data) -> GardenExport? {
        try? decoder.decode(GardenExport.self, from: data)
    }

    /// Build a fresh, unattached Garden from a snapshot, ready to insert into
    /// the model context. Zones and plants are re-linked to it.
    static func makeGarden(from export: GardenExport) -> Garden {
        let garden = Garden(name: export.name, details: export.details)
        let profile = garden.profile ?? Profile()
        profile.location = export.location
        profile.usdaZone = export.usdaZone
        profile.lastFrostDate = export.lastFrostDate
        profile.firstFrostDate = export.firstFrostDate
        profile.householdSize = export.householdSize
        profile.units = export.units

        let zones = export.zones.map { zone -> SurfaceZone in
            SurfaceZone(
                name: zone.name,
                surfaceType: zone.surfaceType,
                polygonPoints: zone.polygonPoints,
                elevation: zone.elevation,
                lightLevel: zone.lightLevel,
                wetness: zone.wetness,
                soilType: zone.soilType,
                windExposure: zone.windExposure,
                notes: zone.notes
            )
        }
        for zone in zones { garden.surfaceZones.append(zone) }

        for item in export.plants {
            let plant = PlantInstance(
                varietyName: item.varietyName,
                quantity: item.quantity,
                plantedDate: item.plantedDate,
                status: item.status,
                notes: item.notes,
                rowNumber: item.rowNumber,
                squareRow: item.squareRow,
                squareColumn: item.squareColumn,
                x: item.x,
                y: item.y
            )
            // Link to the first plantable zone, if any, so placement survives.
            if let target = zones.first(where: { $0.isPlantable }) {
                plant.zone = target
            }
            garden.plantInstances.append(plant)
        }

        return garden
    }
}
