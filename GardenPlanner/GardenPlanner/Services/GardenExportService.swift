import Foundation
import SwiftData

/// A fully self-contained, JSON-serializable snapshot of a `Garden`. Used for
/// export/import so a garden's layout (profile, zones, and plantings) can be
/// shared between devices or with a partner — no server, no backend; works
/// alongside CloudKit sync.
struct GardenExport: Codable {
    static let currentVersion = 2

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
        /// Index into `zones` identifying the plant's zone, so multi-zone
        /// gardens survive an export/import round trip (audit §4.1).
        var zoneIndex: Int?
    }

    /// Build a snapshot from a live Garden.
    static func make(from garden: Garden) -> GardenExport {
        let profile = garden.profile ?? Profile()
        let zoneIDs = (garden.surfaceZones ?? []).map(\.id)
        return GardenExport(
            name: garden.name,
            details: garden.details,
            location: profile.location,
            usdaZone: profile.usdaZone,
            lastFrostDate: profile.lastFrostDate,
            firstFrostDate: profile.firstFrostDate,
            householdSize: profile.householdSize,
            units: profile.units,
            zones: (garden.surfaceZones ?? []).map(ZoneExport.init(from:)),
            plants: (garden.plantInstances ?? []).map { plant in
                PlantExport.init(from: plant, zoneIndex: plant.zone.flatMap { z in zoneIDs.firstIndex(of: z.id) })
            }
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
    init(from plant: PlantInstance, zoneIndex: Int? = nil) {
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
            y: plant.y,
            zoneIndex: zoneIndex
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
        garden.surfaceZones = (garden.surfaceZones ?? []) + zones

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
            // Relink to the zone recorded in the export; fall back to the first
            // plantable zone for legacy v1 exports (audit §4.1).
            if let idx = item.zoneIndex, zones.indices.contains(idx), zones[idx].isPlantable {
                plant.zone = zones[idx]
            } else if let target = zones.first(where: { $0.isPlantable }) {
                plant.zone = target
            }
            garden.plantInstances = (garden.plantInstances ?? []) + [plant]
        }

        return garden
    }
}
