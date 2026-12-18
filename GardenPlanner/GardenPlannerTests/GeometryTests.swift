import XCTest
import simd
@testable import GardenPlanner

/// Shoelace areas, CloudKit geometry blobs, scan bounds, and unit formatting.
final class GeometryTests: XCTestCase {

    // MARK: - SurfaceZone.area (shoelace formula)

    func testZoneAreaSquare() {
        let zone = SurfaceZone(polygonPoints: [[0, 0], [2, 0], [2, 2], [0, 2]])
        XCTAssertEqual(zone.area, 4.0, accuracy: 1e-9)
    }

    func testZoneAreaTriangle() {
        let zone = SurfaceZone(polygonPoints: [[0, 0], [4, 0], [0, 3]])
        XCTAssertEqual(zone.area, 6.0, accuracy: 1e-9)
    }

    func testZoneAreaDegenerate() {
        XCTAssertEqual(SurfaceZone().area, 0)
        XCTAssertEqual(SurfaceZone(polygonPoints: [[0, 0], [1, 1]]).area, 0)
    }

    func testZoneAreaWindingOrderIndependent() {
        let cw: [[Double]] = [[0, 0], [0, 2], [2, 2], [2, 0]]
        let ccw: [[Double]] = [[0, 0], [2, 0], [2, 2], [0, 2]]
        XCTAssertEqual(
            SurfaceZone(polygonPoints: cw).area,
            SurfaceZone(polygonPoints: ccw).area,
            accuracy: 1e-9
        )
    }

    // MARK: - Scan boundary area + CloudKit geometry blob

    func testScanBoundaryAreaRoundTripsThroughBlob() throws {
        let scan = try Scan(heightmapData: [1, 2, 3, 4], boundary: [[0, 0], [3, 0], [3, 4], [0, 4]])
        XCTAssertEqual(try XCTUnwrap(scan.boundaryArea), 12.0, accuracy: 1e-9)
        // Geometry survives the CloudKit-safe Data blob encode/decode.
        XCTAssertEqual(scan.heightmap, [1, 2, 3, 4])
        XCTAssertEqual(scan.boundary?.count, 4)
    }

    func testScanBoundaryAreaNilWhenMissingOrDegenerate() throws {
        XCTAssertNil(try Scan().boundaryArea)
        XCTAssertNil(try Scan(heightmapData: [1], boundary: [[0, 0], [1, 1]]).boundaryArea)
    }

    func testCloudKitGeometryRoundTrip() throws {
        let hm: [Float] = [0.5, -1.25, 3, 0]
        let bd: [[Double]] = [[0, 0], [1, 0], [0.5, 1]]
        let data = try CloudKitGeometry.encode(heightmap: hm, boundary: bd)
        XCTAssertEqual(CloudKitGeometry.heightmap(from: data), hm)
        XCTAssertEqual(CloudKitGeometry.boundary(from: data), bd)
    }

    // MARK: - GardenMap bounds

    func testGardenMapBounds() {
        let map = GardenMap(
            boundary: [[0, 0], [3, 1], [-2, 4]],
            heightmap: [],
            groundPlane: Plane(normal: simd_float3(0, 1, 0), distance: 0),
            scanDuration: 12
        )
        let b = map.bounds
        XCTAssertEqual(b.minX, -2)
        XCTAssertEqual(b.maxX, 3)
        XCTAssertEqual(b.minZ, 0)
        XCTAssertEqual(b.maxZ, 4)
    }

    // MARK: - Unit formatting (audit §4.2)

    func testUnitAreaFormatting() {
        XCTAssertEqual(UnitSystem.metric.areaString(10), "10.0 m²")
        XCTAssertEqual(UnitSystem.imperial.areaString(10), "108 ft²") // 107.639 → 108
        XCTAssertEqual(UnitSystem.metric.areaString(0), "0.0 m²")
    }

    func testUnitLengthFormatting() {
        XCTAssertEqual(UnitSystem.metric.lengthString(10), "10 m")
        XCTAssertEqual(UnitSystem.imperial.lengthString(10), "33 ft") // 32.8 → 33
    }
}
