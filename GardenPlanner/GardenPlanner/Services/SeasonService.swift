import Foundation
import SwiftData

/// Season History feature: bucket gardens into "seasons" (by calendar year) and copy a
/// past season's zones + plants into the active garden ("restore last season").
///
/// A season is any garden's last-activity year (`lastScanDate` ?? `createdDate`). All
/// helpers use only value types + UUIDs, so this stays CloudKit-sync-safe.

enum SeasonService {

    // MARK: - Season snapshot (read-only aggregation)

    /// Aggregated, read-only view of one season.
    struct SeasonSnapshot: Identifiable, Equatable {
        /// The year that identifies this season.
        let year: Int
        /// Every garden active in that year.
        let gardens: [Garden]

        var id: Int { year }
        var seasonTitle: String { "\(year)" }

        var scanCount: Int { gardens.reduce(0) { $0 + ($1.scans ?? []).count } }
        var plantCount: Int { gardens.reduce(0) { $0 + ($1.plantInstances ?? []).count } }
        var plantableZoneCount: Int { gardens.reduce(0) { $0 + $1.plantableZoneCount } }
        var totalArea: Double { gardens.reduce(0) { $0 + $1.totalArea } }

        /// Latest activity across all gardens in the season.
        var latestDate: Date? {
            let dates = gardens.flatMap { garden in
                [garden.createdDate] + (garden.scans ?? []).map(\.capturedDate)
            }
            return dates.max()
        }
    }

    /// Season-over-season change (plant-count + area) versus the previous season.
    struct SeasonDelta: Equatable {
        var plantDelta: Int
        var areaDelta: Double
    }

    // MARK: - Grouping

    /// Bucket gardens into seasons (newest year first).
    static func seasons(from gardens: [Garden], calendar: Calendar = Calendar.current) -> [SeasonSnapshot] {
        let byYear = Dictionary(grouping: gardens) { garden in
            calendar.component(.year, from: garden.lastScanDate ?? garden.createdDate)
        }
        return byYear.keys.sorted(by: >).map { year in
            SeasonSnapshot(year: year, gardens: byYear[year] ?? [])
        }
    }

    // MARK: - Restore last season

    /// Copy every surface zone + plant instance from each garden in `season` into `target`,
    /// giving the copies fresh UUIDs and recording provenance (`restoredFromGardenID`) so
    /// re-running restore for the same season is a no-op (idempotent). Restored plants are
    /// re-linked to their restored zone when that zone was itself copied.
    ///
    /// Returns the number of zones + plants copied (0 when nothing new was added).
    @discardableResult
    static func restore(from season: SeasonSnapshot, into target: Garden, context: ModelContext) -> Int {
        // Provenance ids already present in target -> skip (idempotent restore).
        let existingZoneOrigins = Set((target.surfaceZones ?? []).compactMap(\.restoredFromGardenID))
        let existingPlantOrigins = Set((target.plantInstances ?? []).compactMap(\.restoredFromGardenID))

        // Map source-zone id -> new zone copy in target, to re-link restored plants.
        var zoneCopyByID: [UUID: SurfaceZone] = [:]

        var restoredCount = 0
        for source in season.gardens where source.id != target.id {
            for zone in (source.surfaceZones ?? []) where !existingZoneOrigins.contains(zone.id) {
                let copy = SurfaceZone(
                    name: zone.name,
                    surfaceType: zone.surfaceType,
                    polygonPoints: zone.polygonPoints,
                    elevation: zone.elevation,
                    lightLevel: zone.lightLevel,
                    wetness: zone.wetness,
                    soilType: zone.soilType,
                    windExposure: zone.windExposure,
                    notes: zone.notes,
                    id: UUID()
                )
                copy.restoredFromGardenID = zone.id
                target.surfaceZones = (target.surfaceZones ?? []) + [copy]
                zoneCopyByID[zone.id] = copy
                restoredCount += 1
            }
            for plant in (source.plantInstances ?? []) where !existingPlantOrigins.contains(plant.id) {
                let copy = PlantInstance(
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
                    id: UUID()
                )
                copy.restoredFromGardenID = plant.id
                // Re-link to the restored zone when the original plant's zone was itself restored.
                if let sourceZone = plant.zone, let copyOfZone = zoneCopyByID[sourceZone.id] {
                    copy.zone = copyOfZone
                }
                target.plantInstances = (target.plantInstances ?? []) + [copy]
                restoredCount += 1
            }
        }

        if restoredCount > 0 {
            try? context.save()
        }
        return restoredCount
    }

    /// Number of zones + plants that a restore would ADD (i.e. not already restored).
    /// Used to preview the action before the user confirms.
    static func restoreCount(for season: SeasonSnapshot, into target: Garden) -> Int {
        let existingZoneOrigins = Set((target.surfaceZones ?? []).compactMap(\.restoredFromGardenID))
        let existingPlantOrigins = Set((target.plantInstances ?? []).compactMap(\.restoredFromGardenID))
        var count = 0
        for source in season.gardens where source.id != target.id {
            for zone in (source.surfaceZones ?? []) where !existingZoneOrigins.contains(zone.id) {
                count += 1
            }
            for plant in (source.plantInstances ?? []) where !existingPlantOrigins.contains(plant.id) {
                count += 1
            }
        }
        return count
    }
}

extension SeasonService.SeasonSnapshot {
    /// Season-over-season delta versus the previous (older) season. `nil` for the earliest season.
    func delta(from previous: SeasonService.SeasonSnapshot?) -> SeasonService.SeasonDelta? {
        guard let previous else { return nil }
        return SeasonService.SeasonDelta(
            plantDelta: plantCount - previous.plantCount,
            areaDelta: totalArea - previous.totalArea
        )
    }
}
