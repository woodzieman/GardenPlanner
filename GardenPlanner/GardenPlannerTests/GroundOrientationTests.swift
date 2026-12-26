@testable import GardenPlanner
import simd
import XCTest

/// Ground orientation from scans: plane fitting, compass aspect, sun geometry,
/// shade profiles, and Scan persistence of orientation data.
final class GroundOrientationTests: XCTestCase {
    // MARK: - Helpers

    /// Grid of points on the plane through the origin with the given normal.
    private func planePoints(normal: SIMD3<Float>, extent: Float = 2, step: Float = 0.25) -> [SIMD3<Float>] {
        let n = simd_normalize(normal)
        let helper = abs(n.y) < 0.9 ? SIMD3<Float>(0, 1, 0) : SIMD3<Float>(1, 0, 0)
        let u = simd_normalize(simd_cross(n, helper))
        let v = simd_cross(n, u)
        var pts: [SIMD3<Float>] = []
        var a = -extent
        while a <= extent {
            var b = -extent
            while b <= extent {
                pts.append(u * a + v * b)
                b += step
            }
            a += step
        }
        return pts
    }

    // MARK: - Plane fitting & orientation

    func testFitPlaneFlatGround() {
        let plane = GroundOrientationService.fitPlane(points: planePoints(normal: SIMD3(0, 1, 0)))
        XCTAssertEqual(Double(plane.normal.y), 1.0, accuracy: 0.01)
        let o = GroundOrientationService.orientation(plane: plane, hasNorthReference: true)
        XCTAssertLessThan(o.tiltDegrees, 0.5)
        XCTAssertNil(o.aspectDegrees) // flat → no aspect
        XCTAssertTrue(o.isFlat)
    }

    func testFitPlaneTiltedDescendingEast() {
        // Plane descending toward +X (east): normal leans east, (sin15, cos15, 0).
        let t = 15 * Double.pi / 180
        let expected = SIMD3<Float>(Float(sin(t)), Float(cos(t)), 0)
        let plane = GroundOrientationService.fitPlane(points: planePoints(normal: expected))
        XCTAssertEqual(Double(plane.normal.x), Double(expected.x), accuracy: 0.05)
        XCTAssertEqual(Double(plane.normal.y), Double(expected.y), accuracy: 0.05)
        let o = GroundOrientationService.orientation(plane: plane, hasNorthReference: true)
        XCTAssertEqual(o.tiltDegrees, 15, accuracy: 1.0)
        XCTAssertEqual(o.aspectDegrees ?? -1, 90, accuracy: 1.5) // downhill = east
        XCTAssertEqual(o.aspectCardinal, "E")
    }

    func testAspectSouthSlope() {
        // Descends toward +Z (south): normal (0, cos20, sin20).
        let t = 20 * Double.pi / 180
        let expected = SIMD3<Float>(0, Float(cos(t)), Float(sin(t)))
        let plane = GroundOrientationService.fitPlane(points: planePoints(normal: expected))
        let o = GroundOrientationService.orientation(plane: plane, hasNorthReference: true)
        XCTAssertEqual(o.tiltDegrees, 20, accuracy: 1.0)
        XCTAssertEqual(o.aspectDegrees ?? -1, 180, accuracy: 1.5)
        XCTAssertEqual(o.aspectCardinal, "S")
    }

    func testAspectNorthSlope() {
        // Descends toward −Z (north): normal (0, cos20, −sin20).
        let t = 20 * Double.pi / 180
        let expected = SIMD3<Float>(0, Float(cos(t)), -Float(sin(t)))
        let plane = GroundOrientationService.fitPlane(points: planePoints(normal: expected))
        let o = GroundOrientationService.orientation(plane: plane, hasNorthReference: true)
        XCTAssertEqual(o.tiltDegrees, 20, accuracy: 1.0)
        XCTAssertLessThan(o.aspectDegrees ?? 999, 1.5) // north ≈ 0°
        XCTAssertEqual(o.aspectCardinal, "N")
    }

    func testNoNorthReferenceGivesTiltOnly() {
        let t = 12 * Double.pi / 180
        let expected = SIMD3<Float>(Float(sin(t)), Float(cos(t)), 0)
        let plane = GroundOrientationService.fitPlane(points: planePoints(normal: expected))
        let o = GroundOrientationService.orientation(plane: plane, hasNorthReference: false)
        XCTAssertEqual(o.tiltDegrees, 12, accuracy: 1.0)
        XCTAssertNil(o.aspectDegrees)
        XCTAssertFalse(o.hasNorthReference)
    }

    func testDegenerateCloudFallsBackToHorizontal() {
        // Collinear points — no unique plane; fallback must be horizontal.
        let pts: [SIMD3<Float>] = [SIMD3(0, 0, 0), SIMD3(1, 0, 0), SIMD3(2, 0, 0)]
        let plane = GroundOrientationService.fitPlane(points: pts)
        XCTAssertEqual(Double(plane.normal.y), 1.0, accuracy: 0.01)
    }

    func testSmallestEigenvector() {
        let m = simd_float3x3(rows: [SIMD3<Float>(1, 0, 0), SIMD3<Float>(0, 2, 0), SIMD3<Float>(0, 0, 3)])
        let v = GroundOrientationService.smallestEigenvector(of: m)
        let nv = v ?? SIMD3<Float>(0, 0, 0)
        // Smallest eigenvalue is 1 → x-axis (sign arbitrary).
        XCTAssertEqual(abs(nv.x), 1.0, accuracy: 0.01)
        XCTAssertEqual(nv.y, 0.0, accuracy: 0.01)
        XCTAssertEqual(nv.z, 0.0, accuracy: 0.01)
        // Isotropic matrix → no preferred direction.
        XCTAssertNil(GroundOrientationService.smallestEigenvector(of: matrix_identity_float3x3 * 2))
    }

    // MARK: - Cardinal compass

    func testCardinalNames() {
        XCTAssertEqual(CardinalCompass.name(forDegrees: 0), "N")
        XCTAssertEqual(CardinalCompass.name(forDegrees: 350), "N")
        XCTAssertEqual(CardinalCompass.name(forDegrees: 90), "E")
        XCTAssertEqual(CardinalCompass.name(forDegrees: 158), "SSE")
        XCTAssertEqual(CardinalCompass.name(forDegrees: 270), "W")
        XCTAssertEqual(CardinalCompass.name(forDegrees: 315), "NW")
    }

    // MARK: - Sun geometry

    func testEquinoxNoonAltitude() {
        // 39°N, equinox: noon altitude = 90 − 39 = 51°, sun due south.
        let (alt, az) = SunGeometry.altitudeAzimuth(latitude: 39, dayOfYear: 80, solarHour: 12)
        XCTAssertEqual(alt, 51, accuracy: 1.0)
        XCTAssertEqual(az, 180, accuracy: 2.0)
    }

    func testSolsticeNoonAltitudes() {
        let (summer, _) = SunGeometry.altitudeAzimuth(
            latitude: 39,
            dayOfYear: SunGeometry.summerSolsticeDay,
            solarHour: 12
        )
        let (winter, _) = SunGeometry.altitudeAzimuth(
            latitude: 39,
            dayOfYear: SunGeometry.winterSolsticeDay,
            solarHour: 12
        )
        XCTAssertEqual(summer, 74.4, accuracy: 1.5)
        XCTAssertEqual(winter, 27.6, accuracy: 1.5)
    }

    func testEquinoxSunriseIsEast() {
        let morning = SunGeometry.sunVector(latitude: 39, dayOfYear: 80, solarHour: 6)
        XCTAssertEqual(morning.x, 1.0, accuracy: 0.05) // east = +X
        XCTAssertEqual(morning.y, 0.0, accuracy: 0.05) // on the horizon
    }

    func testWinterSunComesFromTheSouth() {
        let noon = SunGeometry.sunVector(latitude: 39, dayOfYear: SunGeometry.winterSolsticeDay, solarHour: 12)
        XCTAssertGreaterThan(noon.z, 0.5) // +Z = south
        XCTAssertLessThan(abs(noon.x), 0.05)
    }

    func testFlatGroundIsFullExposure() {
        let idx = SunGeometry.sunIndex(
            latitude: 39,
            dayOfYear: SunGeometry.summerSolsticeDay,
            normal: simd_double3(0, 1, 0)
        )
        XCTAssertEqual(idx, 100, accuracy: 0.5) // normalized against flat open ground
    }

    func testSouthSlopeBeatsNorthInWinter() {
        let t = 25 * Double.pi / 180
        let south = simd_double3(0, cos(t), sin(t)) // faces the low winter sun
        let flat = simd_double3(0, 1, 0)
        let north = simd_double3(0, cos(t), -sin(t))
        // Uncapped physics: at winter noon the sun vector hits the
        // south-facing slope hardest and the north-facing slope least.
        let sun = SunGeometry.sunVector(latitude: 39, dayOfYear: SunGeometry.winterSolsticeDay, solarHour: 12)
        XCTAssertGreaterThan(simd_dot(sun, south), simd_dot(sun, flat))
        XCTAssertGreaterThan(simd_dot(sun, flat), simd_dot(sun, north))

        // Daily indices: flat ground IS the 100 reference; a south-facing
        // slope saturates the cap, a north-facing slope stays strictly below.
        let winterSouth = SunGeometry.sunIndex(latitude: 39, dayOfYear: SunGeometry.winterSolsticeDay, normal: south)
        let winterFlat = SunGeometry.sunIndex(latitude: 39, dayOfYear: SunGeometry.winterSolsticeDay, normal: flat)
        let winterNorth = SunGeometry.sunIndex(latitude: 39, dayOfYear: SunGeometry.winterSolsticeDay, normal: north)
        XCTAssertGreaterThanOrEqual(winterSouth, winterFlat)
        XCTAssertLessThan(winterNorth, winterFlat)
    }

    func testEastSlopeHasMoreMorningSun() {
        let t = 25 * Double.pi / 180
        let east = simd_double3(sin(t), cos(t), 0)
        let west = simd_double3(-sin(t), cos(t), 0)
        let morningEast = SunGeometry.exposure(latitude: 39, dayOfYear: 80, from: 5, to: 11, normal: east)
        let morningWest = SunGeometry.exposure(latitude: 39, dayOfYear: 80, from: 5, to: 11, normal: west)
        XCTAssertGreaterThan(morningEast, morningWest)
    }

    func testLightLabelBands() {
        XCTAssertEqual(SurfaceZone.lightLabel(for: 10), "Shade")
        XCTAssertEqual(SurfaceZone.lightLabel(for: 40), "Partial Shade")
        XCTAssertEqual(SurfaceZone.lightLabel(for: 60), "Partial Sun")
        XCTAssertEqual(SurfaceZone.lightLabel(for: 90), "Full Sun")
    }

    func testShadeProfileForSouthFacingSlope() {
        let t = 20 * Double.pi / 180
        let o = GroundOrientation(tiltDegrees: 20, aspectDegrees: 180, hasNorthReference: true,
                                  normal: [0, cos(t), sin(t)])
        let p = ShadeProfile.profile(orientation: o, latitude: 39, date: Date())
        XCTAssertEqual(p.label, SurfaceZone.lightLabel(for: p.sunIndex))
        XCTAssertGreaterThanOrEqual(p.sunIndex, 0)
        XCTAssertLessThanOrEqual(p.sunIndex, 100)
        XCTAssertNotEqual(p.label, "Shade") // a south-facing Kansas slope is never full shade
        // Winter sun should beat summer sun on a south-facing slope at this latitude.
        XCTAssertGreaterThan(p.winterSunIndex, p.summerSunIndex)
    }

    // MARK: - Scan persistence

    func testScanRoundTripsOrientation() throws {
        let o = GroundOrientation(tiltDegrees: 8.5, aspectDegrees: 202.5, hasNorthReference: true,
                                  normal: [0.1, 0.99, -0.38])
        // Two samples is not a perfect square, so the grid resolution has to be
        // stated explicitly — `encode` refuses to guess one (audit §A7). This
        // also exercises the explicit-resolution path every real scan uses.
        let scan = try Scan(heightmapData: [0.1, 0.2], boundary: [[0, 0], [1, 0], [1, 1]],
                            gridCols: 2, gridRows: 1, orientation: o)
        let decoded = try XCTUnwrap(scan.groundOrientation)
        XCTAssertEqual(decoded.tiltDegrees, 8.5)
        XCTAssertEqual(decoded.aspectDegrees ?? -1, 202.5)
        XCTAssertTrue(decoded.hasNorthReference)
        XCTAssertEqual(decoded.normal.count, 3)
        XCTAssertEqual(scan.heightmap?.count, 2) // geometry untouched
        XCTAssertEqual(scan.boundary?.count, 3)
    }

    func testScanWithoutOrientation() throws {
        let scan = try Scan(heightmapData: [0.1], boundary: [[0, 0], [1, 0], [1, 1]])
        XCTAssertNil(scan.groundOrientation)
    }

    func testOrientationIsPlistCodable() throws {
        let o = GroundOrientation(tiltDegrees: 3, aspectDegrees: nil, hasNorthReference: false, normal: [0, 1, 0])
        let data = try PropertyListEncoder().encode(o)
        let decoded = try PropertyListDecoder().decode(GroundOrientation.self, from: data)
        XCTAssertEqual(decoded, o)
    }
}
