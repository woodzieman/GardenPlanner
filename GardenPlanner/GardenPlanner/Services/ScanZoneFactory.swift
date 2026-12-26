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

    /// Build the zone for `scan` from its stored boundary, or nil when the
    /// scan carries no usable boundary (fewer than 3 vertices, or zero area).
    static func makeZone(from scan: Scan) -> SurfaceZone? {
        guard let boundary = scan.boundary else { return nil }
        return makeZone(from: scan, boundary: boundary)
    }

    /// Build the zone for `scan` from an edited boundary (see
    /// `ScanBoundaryEditorView`). The caller is responsible for the edit
    /// being valid; the same guards as the stored-boundary path apply.
    static func makeZone(from scan: Scan, boundary: [[Double]]) -> SurfaceZone? {
        guard isValidBoundary(boundary) else { return nil }
        let probe = SurfaceZone(polygonPoints: boundary)
        guard probe.area > 0 else { return nil }
        let formatter = DateFormatter()
        // Include the time: two scans on the same day used to produce
        // identically named zones, indistinguishable in the Layout tab.
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        // Light level from the sun-exposure model when the scan was
        // compass-aligned; otherwise the neutral 50 the manual editor uses.
        let light: Double = if let orientation = scan.groundOrientation, orientation.hasNorthReference {
            ShadeProfile.profile(orientation: orientation).sunIndex
        } else {
            50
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
        guard let boundary = scan.boundary else { return false }
        return createZone(from: scan, boundary: boundary, in: garden, context: context)
    }

    /// Create + persist a zone from an edited boundary. Same dedupe and
    /// rollback rules as the stored-boundary path.
    @discardableResult
    static func createZone(from scan: Scan, boundary: [[Double]], in garden: Garden, context: ModelContext) -> Bool {
        guard !zoneExists(for: scan, in: garden),
              let zone = makeZone(from: scan, boundary: boundary) else { return false }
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

    // MARK: - Boundary editing (pre-conversion)

    /// A boundary is usable as a zone when it has at least 3 well-formed
    /// (finite, two-coordinate) vertices and non-zero shoelace area — the
    /// same guards `makeZone` has always applied, exposed so the editor
    /// can disable “Make Zone” the moment an edit breaks the shape.
    static func isValidBoundary(_ points: [[Double]]) -> Bool {
        guard points.count >= 3 else { return false }
        guard points.allSatisfy({ $0.count >= 2 && $0[0].isFinite && $0[1].isFinite }) else { return false }
        return area(of: points) > 0
    }

    /// Shoelace area in square meters (0 for degenerate input).
    static func area(of points: [[Double]]) -> Double {
        let valid = points.filter { $0.count >= 2 && $0[0].isFinite && $0[1].isFinite }
        guard valid.count >= 3 else { return 0 }
        var sum = 0.0
        for i in 0 ..< valid.count {
            let j = (i + 1) % valid.count
            sum += valid[i][0] * valid[j][1] - valid[j][0] * valid[i][1]
        }
        return abs(sum) / 2.0
    }

    /// Move one vertex, or nil when the index is out of range or the new
    /// position is non-finite (a drag can land anywhere).
    static func movingVertex(_ points: [[Double]], at index: Int, to newPosition: [Double]) -> [[Double]]? {
        guard points.indices.contains(index), newPosition.count >= 2,
              newPosition[0].isFinite, newPosition[1].isFinite else { return nil }
        var copy = points
        copy[index] = [newPosition[0], newPosition[1]]
        return copy
    }

    /// Insert a vertex on the edge nearest to `point`, at the point's
    /// projection onto that edge (clamped to the segment). Tap-to-add in
    /// the editor: the new vertex lands where the user tapped, not on a
    /// midpoint they didn't choose.
    static func insertingVertex(onEdgeNearestTo point: [Double], in points: [[Double]]) -> [[Double]]? {
        guard points.count >= 3, point.count >= 2, point[0].isFinite, point[1].isFinite,
              points.allSatisfy({ $0.count >= 2 && $0[0].isFinite && $0[1].isFinite }) else { return nil }
        var best: (edge: Int, position: [Double], distance: Double)?
        for i in 0 ..< points.count {
            let a = points[i], b = points[(i + 1) % points.count]
            let (projected, distance) = closestOnSegment(point: point, a: a, b: b)
            if best == nil || distance < best!.distance {
                best = (i, projected, distance)
            }
        }
        guard let best else { return nil }
        var copy = points
        copy.insert(best.position, at: best.edge + 1)
        return copy
    }

    /// Remove one vertex, or nil when that would leave fewer than 3
    /// (a 2-vertex “polygon” has no area and is not a zone).
    static func removingVertex(at index: Int, from points: [[Double]]) -> [[Double]]? {
        guard points.count > 3, points.indices.contains(index) else { return nil }
        var copy = points
        copy.remove(at: index)
        return copy
    }

    /// Index of the vertex nearest to `point`, when within `tolerance`
    /// meters (the editor converts its point tolerance to meters first).
    static func nearestVertex(to point: [Double], in points: [[Double]], withinTolerance tolerance: Double) -> Int? {
        guard point.count >= 2, point[0].isFinite, point[1].isFinite else { return nil }
        var best: (index: Int, distance: Double)?
        for (index, vertex) in points.enumerated() where vertex.count >= 2 {
            let d = hypot(vertex[0] - point[0], vertex[1] - point[1])
            if best == nil || d < best!.distance { best = (index, d) }
        }
        guard let best, best.distance <= tolerance else { return nil }
        return best.index
    }

    private static func closestOnSegment(point: [Double], a: [Double],
                                         b: [Double]) -> (position: [Double], distance: Double)
    {
        let dx = b[0] - a[0], dy = b[1] - a[1]
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else { return (a, hypot(point[0] - a[0], point[1] - a[1])) }
        let t = min(max(((point[0] - a[0]) * dx + (point[1] - a[1]) * dy) / lengthSquared, 0), 1)
        let projected = [a[0] + t * dx, a[1] + t * dy]
        return (projected, hypot(point[0] - projected[0], point[1] - projected[1]))
    }
}
