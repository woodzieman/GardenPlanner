import Foundation
import SwiftData

/// Turns a saved `Scan` into an editable garden area.
///
/// Until now a scan was a dead end: `ScanCaptureView` persisted the
/// boundary + heightmap and told the user to "Edit it in the Layout
/// tab", but no code ever read a scan's boundary again — `Garden.totalArea`
/// only counted `SurfaceZone`s, so a scanned garden always reported 0 m²
/// and the Layout tab showed "No zones yet". The scan boundary *is* a
/// polygon in meters (projected ground coordinates), so it converts
/// directly into a `SurfaceZone`; the shoelace area is invariant under
/// the projector's rotation, so the zone's area matches the scan's.
enum ScanZoneFactory {
    /// Marker stored in the zone's `notes` so a second tap on "Make Zone"
    /// can find the zone this scan already produced instead of duplicating it.
    static func marker(for scan: Scan) -> String {
        "From scan \(scan.id.uuidString)"
    }

    /// Whether this scan has already been turned into a zone in `garden`.
    static func zoneExists(for scan: Scan, in garden: Garden) -> Bool {
        (garden.surfaceZones ?? []).contains { $0.notes.hasPrefix(marker(for: scan)) }
    }

    /// Build the zone for `scan`, or nil when the scan carries no usable
    /// boundary (fewer than 3 vertices, or zero area).
    static func makeZone(from scan: Scan) -> SurfaceZone? {
        guard let boundary = scan.boundary, boundary.count >= 3 else { return nil }
        let probe = SurfaceZone(polygonPoints: boundary)
        guard probe.area > 0 else { return nil }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        // Light level from the sun-exposure model when the scan was
        // compass-aligned; otherwise the neutral 50 the manual editor uses.
        let light: Double
        if let orientation = scan.groundOrientation, orientation.hasNorthReference {
            light = ShadeProfile.profile(orientation: orientation).sunIndex
        } else {
            light = 50
        }
        return SurfaceZone(
            name: "Scan \(formatter.string(from: scan.capturedDate))",
            surfaceType: .gardenBed,
            polygonPoints: boundary,
            elevation: 0,
            lightLevel: light,
            wetness: .moderate,
            notes: marker(for: scan) + " · \(probe.area.formatted(.number.precision(.fractionLength(1)))) m²"
        )
    }

    /// Create + persist the zone for `scan` in `garden`. Returns false
    /// (without inserting) when the scan has no usable boundary or a zone
    /// for it already exists.
    @discardableResult
    static func createZone(from scan: Scan, in garden: Garden, context: ModelContext) -> Bool {
        guard !zoneExists(for: scan, in: garden), let zone = makeZone(from: scan) else { return false }
        garden.surfaceZones = (garden.surfaceZones ?? []) + [zone]
        context.insert(zone)
        do {
            try context.save()
            return true
        } catch {
            garden.surfaceZones = (garden.surfaceZones ?? []).filter { $0.id != zone.id }
            context.delete(zone)
            return false
        }
    }
}
