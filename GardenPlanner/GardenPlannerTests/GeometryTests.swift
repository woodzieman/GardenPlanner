@testable import GardenPlanner
import simd
import XCTest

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

    // MARK: - Mesh detail (2026-12-17): grid metadata + Scan.buildMesh()

    func testCloudKitGeometryGridMetadataRoundTrip() throws {
        // A NON-square grid + cell size survive the compact blob — the legacy
        // plist format could only store a square guess (squareRoot of count).
        let hm: [Float] = (0 ..< 6).map { Float($0) } // 3×2
        let bd: [[Double]] = [[0, 0], [2, 0], [2, 1], [0, 1]]
        let data = try CloudKitGeometry.encode(heightmap: hm, boundary: bd, cols: 3, rows: 2, cellSize: 0.025)
        XCTAssertEqual(CloudKitGeometry.heightmap(from: data), hm)
        XCTAssertEqual(CloudKitGeometry.boundary(from: data), bd)
        let info = try XCTUnwrap(CloudKitGeometry.gridInfo(from: data))
        XCTAssertEqual(info.cols, 3)
        XCTAssertEqual(info.rows, 2)
        XCTAssertEqual(try XCTUnwrap(info.cellSize), 0.025, accuracy: 1e-12)
    }

    func testCloudKitGeometryLegacyBlobStillDecodes() throws {
        // Scans saved before the compact format used a property-list bundle
        // with no grid metadata — those must keep decoding (square edge
        // derived from the count, cellSize nil).
        struct LegacyBundle: Codable {
            let heightmap: [Float]
            let boundary: [[Double]]
        }
        let hm: [Float] = [1, 2, 3, 4]
        let bd: [[Double]] = [[0, 0], [1, 0], [1, 1], [0, 1]]
        let legacy = try PropertyListEncoder().encode(LegacyBundle(heightmap: hm, boundary: bd))
        XCTAssertEqual(CloudKitGeometry.heightmap(from: legacy), hm)
        XCTAssertEqual(CloudKitGeometry.boundary(from: legacy), bd)
        let info = try XCTUnwrap(CloudKitGeometry.gridInfo(from: legacy))
        XCTAssertEqual(info.cols, 2) // 4 samples → square edge 2
        XCTAssertEqual(info.rows, 2)
        XCTAssertNil(info.cellSize)
    }

    func testCloudKitGeometryRejectsMismatchedGrid() {
        // A non-square sample count without explicit cols/rows can't be
        // resolved — it must throw rather than silently guess (§A7 spirit).
        XCTAssertThrowsError(
            try CloudKitGeometry.encode(heightmap: [1, 2, 3], boundary: [[0, 0], [1, 0], [1, 1]])
        ) { error in
            XCTAssertEqual(error as? CloudKitGeometry.GeometryError, .gridSizeMismatch)
        }
    }

    func testScanBuildsMeshFromStoredGrid() throws {
        // 4×4 grid over a 3×3 m hull, one raised cell → all 3×3 cells are
        // inside the hull → 18 triangles; grid metadata round-trips.
        var hm: [Float] = Array(repeating: 0.2, count: 16)
        hm[5] = 1.0 // row 1, col 1
        let bd: [[Double]] = [[0, 0], [3, 0], [3, 3], [0, 3]]
        let scan = try Scan(heightmapData: hm, boundary: bd, gridCols: 4, gridRows: 4, cellSize: 1.0)
        XCTAssertEqual(scan.gridCols, 4)
        XCTAssertEqual(scan.gridRows, 4)
        XCTAssertEqual(try XCTUnwrap(scan.gridCellSize), 1.0, accuracy: 1e-12)
        let mesh = try XCTUnwrap(scan.buildMesh())
        XCTAssertEqual(mesh.triangleCount, 18)
        XCTAssertEqual(mesh.vertexCount, 16)
        XCTAssertTrue(mesh.vertices.allSatisfy { $0.y >= 0.2 })
    }

    func testScanBuildsMeshForLegacySquareGrid() throws {
        // Legacy scan (saved without grid metadata): the square grid still
        // builds a mesh, and the cell size stays unknown (nil).
        let scan = try Scan(heightmapData: [1, 2, 3, 4], boundary: [[0, 0], [3, 0], [3, 4], [0, 4]])
        XCTAssertNil(scan.gridCellSize)
        let mesh = try XCTUnwrap(scan.buildMesh())
        XCTAssertEqual(mesh.triangleCount, 2) // one cell
    }

    func testScanMeshNilWhenNoGeometryOrNoData() throws {
        XCTAssertNil(try Scan().buildMesh())
        // All-zero heights: nothing above the ground plane → no mesh.
        let scan = try Scan(
            heightmapData: [0, 0, 0, 0],
            boundary: [[0, 0], [1, 0], [1, 1], [0, 1]],
            gridCols: 2,
            gridRows: 2
        )
        XCTAssertNil(scan.buildMesh())
    }

    // MARK: - GardenMap bounds

    func testGardenMapBounds() {
        let map = GardenMap(
            boundary: [[0, 0], [3, 1], [-2, 4]],
            heightmap: [],
            groundPlane: Plane(normal: simd_float3(0, 1, 0), distance: 0),
            scanDuration: 12,
            gridCols: 0,
            gridRows: 0,
            cellSize: 0
        )
        let b = map.bounds
        XCTAssertEqual(b.minX, -2)
        XCTAssertEqual(b.maxX, 3)
        XCTAssertEqual(b.minZ, 0)
        XCTAssertEqual(b.maxZ, 4)
    }

    func testGardenMapIgnoresMalformedBoundary() {
        let map = GardenMap(
            boundary: [[0, 0], [3, 0], [3], [3, 3], [0, 3], [.nan, 1]],
            heightmap: [],
            groundPlane: Plane(normal: simd_float3(0, 1, 0), distance: 0),
            scanDuration: 0,
            gridCols: 0,
            gridRows: 0,
            cellSize: 0
        )
        XCTAssertEqual(map.boundary.count, 4)
        XCTAssertEqual(map.approximateArea, 9, accuracy: 1e-9)
        XCTAssertEqual(map.bounds.minX, 0)
        XCTAssertEqual(map.bounds.maxX, 3)
        XCTAssertEqual(map.bounds.minZ, 0)
        XCTAssertEqual(map.bounds.maxZ, 3)
    }

    func testMalformedBoundaryIsRejectedAndMeshClipIsSafe() throws {
        let boundary = [[0, 0], [1, 0], [1], [1, 1], [0, 1], [.nan, 0]]
        XCTAssertThrowsError(try Scan(
            heightmapData: [1, 1, 1, 1],
            boundary: boundary,
            gridCols: 2, gridRows: 2, cellSize: 1
        )) { error in
            XCTAssertEqual(error as? CloudKitGeometry.GeometryError, .malformedBoundary)
        }

        // Decoded legacy data can still contain malformed vertices; the mesh
        // clip must ignore them rather than corrupt the polygon.
        let mesh = try XCTUnwrap(ScanMesh.build(
            heights: [1, 1, 1, 1], cols: 2, rows: 2,
            bounds: (0, 1, 0, 1), boundary: boundary
        ))
        XCTAssertEqual(mesh.triangleCount, 2)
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
