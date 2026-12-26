import CoreVideo
@testable import GardenPlanner
import simd
import XCTest

// MARK: - §3.2 serial collector + §9.4 map math

//
// The pure pieces of the scan pipeline, verifiable without a LiDAR device:
// the ARKit integration itself (session queues, scene-depth buffers from the
// sensor) is covered by the on-device pass in the TODO ("Blocked on you").

/// Lock-guarded recorder for collector progress callbacks.
private final class ProgressRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var _count = 0
    private var _lastFill: Double = 0
    private var _lastIsFull = false

    var count: Int { lock.lock(); defer { lock.unlock() }; return _count }
    var lastFill: Double { lock.lock(); defer { lock.unlock() }; return _lastFill }
    var lastIsFull: Bool { lock.lock(); defer { lock.unlock() }; return _lastIsFull }

    func record(_ fill: Double, _ isFull: Bool) {
        lock.lock(); _count += 1; _lastFill = fill; _lastIsFull = isFull; lock.unlock()
    }
}

/// Lock-guarded recorder for live-preview snapshots.
private final class LivePreviewRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var _last: LivePreviewSnapshot?

    var last: LivePreviewSnapshot? {
        lock.lock()
        defer { lock.unlock() }
        return _last
    }

    func record(_ snapshot: LivePreviewSnapshot) {
        lock.lock()
        _last = snapshot
        lock.unlock()
    }
}

final class PointCloudCollectorTests: XCTestCase {
    func testAddRespectsCapAndMarksFull() async {
        let collector = PointCloudCollector(maxPoints: 10, publishInterval: 100)
        await collector.add(Array(repeating: SIMD3<Float>(0, 0, 1), count: 8))
        var full = await collector.isFull
        XCTAssertFalse(full)

        // Over-cap batch: clamped to the room left, never exceeds maxPoints.
        await collector.add(Array(repeating: SIMD3<Float>(0, 0, 1), count: 50))
        full = await collector.isFull
        XCTAssertTrue(full)

        let points = await collector.drain()
        XCTAssertEqual(points.count, 10)
        let fraction = await collector.fillFraction
        XCTAssertEqual(fraction, 0, accuracy: 0.0001) // drain clears
    }

    func testDrainTakesEverythingOnceAndResetDiscards() async {
        let collector = PointCloudCollector(maxPoints: 100, publishInterval: 0)
        await collector.add([SIMD3<Float>(1, 2, 3)])
        let drained = await collector.drain()
        XCTAssertEqual(drained.count, 1)

        let second = await collector.drain()
        XCTAssertTrue(second.isEmpty)

        await collector.add([SIMD3<Float>(1, 2, 3)])
        await collector.reset()
        let after = await collector.drain()
        XCTAssertTrue(after.isEmpty)
        let fullAfterReset = await collector.isFull
        XCTAssertFalse(fullAfterReset)
    }

    func testProgressPublishingIsThrottled() async {
        let collector = PointCloudCollector(maxPoints: 1000, publishInterval: 100)
        let recorder = ProgressRecorder()
        await collector.setProgressHandler { recorder.record($0, $1) }

        // 20 batches inside one publish window -> exactly one snapshot.
        for _ in 0 ..< 20 {
            await collector.add([SIMD3<Float>(0, 0, 1)])
        }
        XCTAssertEqual(recorder.count, 1)
        XCTAssertEqual(recorder.lastFill, 1.0 / 1000.0, accuracy: 0.0001)

        // Hitting the cap forces a publish even inside the window.
        await collector.add(Array(repeating: SIMD3<Float>(0, 0, 1), count: 2000))
        XCTAssertEqual(recorder.count, 2)
        XCTAssertTrue(recorder.lastIsFull)
        XCTAssertEqual(recorder.lastFill, 1.0, accuracy: 0.0001)
    }

    func testZeroIntervalPublishesEveryBatch() async {
        let collector = PointCloudCollector(maxPoints: 100, publishInterval: 0)
        let recorder = ProgressRecorder()
        await collector.setProgressHandler { recorder.record($0, $1) }
        for _ in 0 ..< 5 {
            await collector.add([SIMD3<Float>(0, 0, 1)])
        }
        XCTAssertEqual(recorder.count, 5)
    }

    func testLivePreviewSnapshotCarriesDistanceAndFullCount() async {
        let collector = PointCloudCollector(
            maxPoints: 100,
            publishInterval: 100,
            livePreviewInterval: 0
        )
        let recorder = LivePreviewRecorder()
        await collector.setLivePreviewHandler { recorder.record($0) }
        await collector.add([SIMD3<Float>(0, 0, 1)], cameraDistance: 2)

        let snapshot = await recorder.last
        XCTAssertEqual(snapshot?.totalCount, 1)
        XCTAssertEqual(snapshot?.points.count, 1)
        XCTAssertEqual(snapshot?.cameraDistance, Float(2))
    }
}

// MARK: - Depth unprojection

final class DepthUnprojectionTests: XCTestCase {
    /// Synthetic scene-depth buffer (Float32 meters), same layout ARKit uses.
    ///
    /// Uses `OneComponent32Float` ('L00f') with no IOSurface properties — the
    /// bare 32-bit-float layout `DepthUnprojection.worldPoints` explicitly
    /// accepts and its own comment names as what the tests synthesize. The old
    /// helper asked for `DepthFloat32` ('fdep') *plus* IOSurface, the exact
    /// combination the iOS simulator cannot allocate, so all four unprojection
    /// tests skipped and the sphere mapping / out-of-range rejection / camera
    /// translation / stride logic had zero CI coverage (audit N1).
    private func makeDepthBuffer(width: Int, height: Int, fill: (Int, Int) -> Float) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault, width, height,
            kCVPixelFormatType_OneComponent32Float,
            nil,
            &buffer
        )
        // Still skips rather than fails, but only if this format genuinely
        // can't be allocated anywhere — 'L00f' allocates on the simulator.
        try XCTSkipIf(status != kCVReturnSuccess,
                      "CVPixelBufferCreate returned \(status) — depth buffers unavailable on this simulator")
        let cvBuffer = buffer!
        CVPixelBufferLockBaseAddress(cvBuffer, [])
        let base = CVPixelBufferGetBaseAddress(cvBuffer)!.assumingMemoryBound(to: Float.self)
        let rowFloats = CVPixelBufferGetBytesPerRow(cvBuffer) / 4
        for y in 0 ..< height {
            for x in 0 ..< width {
                base[y * rowFloats + x] = fill(x, y)
            }
        }
        CVPixelBufferUnlockBaseAddress(cvBuffer, [])
        return cvBuffer
    }

    private func unproject(_ buffer: CVPixelBuffer,
                           transform: simd_float4x4 = matrix_identity_float4x4) -> [SIMD3<Float>]
    {
        DepthUnprojection.worldPoints(
            depthMap: buffer,
            projectionMatrix: matrix_identity_float4x4,
            cameraTransform: transform
        )
    }

    /// Constant depth is a **plane**, not a sphere — so points off the optical
    /// axis are legitimately farther from the camera than the measured depth.
    ///
    /// This test originally asserted every point sat exactly 2.0 m from the
    /// origin. It only ever ran on a LiDAR device before (it skipped on the
    /// simulator — audit N1), and un-skipping it showed the premise was wrong:
    /// with an identity projection the reconstruction is
    /// `(-(2nx-1)z, -(1-2ny)z, -z)`, whose length is `z·√((2nx-1)² + (1-2ny)² + 1)`
    /// — 2.0 at the centre and 2√3 ≈ 3.464 at the corners, which is exactly the
    /// value the failure reported. The math was right; the assertion described
    /// orthographic projection. (A real perspective matrix is covered by
    /// `testPerspectiveMatrixRecoversMeasuredDepth` below.)
    func testUniformDepthLiesOnAPlaneAtThatDepth() throws {
        // 32×32 at stride 32 -> stride 1: every pixel is sampled.
        let depth: Float = 2.0
        let points = try unproject(makeDepthBuffer(width: 32, height: 32) { _, _ in depth })
        XCTAssertEqual(points.count, 32 * 32)

        // Never closer than the measured depth: the optical axis is the shortest
        // path to a plane of constant z.
        for p in points {
            XCTAssertGreaterThanOrEqual(simd_distance(p, .zero), depth - 0.001,
                                        "a point is nearer than the depth it came from")
        }

        // Bounded by the corner of the frame: z·√3 for a full [-1,1] NDC sweep.
        let maxAllowed = depth * sqrt(3)
        for p in points {
            XCTAssertLessThanOrEqual(simd_distance(p, .zero), maxAllowed + 0.001,
                                     "point is beyond the frame corner")
        }

        // The sample nearest the optical axis sits within a whisker of the depth.
        //
        // An earlier version looked for a point at *exactly* (0, 0, depth) and
        // could never find one: nx = x/(width-1), so an even-sized grid has no
        // pixel on the axis at all (x would have to be 15.5). Assert closeness.
        let nearest = points.map { simd_distance($0, SIMD3<Float>.zero) }.min() ?? .infinity
        XCTAssertEqual(nearest, depth, accuracy: depth * 0.01,
                       "the on-axis sample should sit at the measured depth")
    }

    func testOutOfRangeDepthSamplesAreSkipped() throws {
        let points = try unproject(makeDepthBuffer(width: 32, height: 32) { x, _ in
            x % 2 == 0 ? 0 : 2.0 // zeros are below minDepth
        })
        XCTAssertEqual(points.count, 32 * 16)
    }

    func testCameraTranslationMovesTheWholeCloud() throws {
        var transform = matrix_identity_float4x4
        transform.columns.3 = SIMD4<Float>(10, 0, 0, 1) // camera at x = 10
        let depth: Float = 1.0
        let points = try unproject(makeDepthBuffer(width: 32, height: 32) { _, _ in depth },
                                   transform: transform)
        XCTAssertEqual(points.count, 32 * 32)

        let camera = SIMD3<Float>(10, 0, 0)
        // Same plane-not-sphere reasoning as the uniform-depth test: every point
        // is at least `depth` from the camera, none beyond the frame corner, and
        // the whole cloud is translated by the camera offset (nothing collapses
        // back to the origin, which is what a dropped transform would do).
        for p in points {
            let d = simd_distance(p, camera)
            XCTAssertGreaterThanOrEqual(d, depth - 0.001)
            XCTAssertLessThanOrEqual(d, depth * sqrt(3) + 0.001)
            // Inclusive bounds: at the frame edge nx is exactly 1, so x lands
            // exactly on 9.0 (camera at 10, depth 1). A strict `>` failed on
            // that one boundary sample while the cloud was in fact correct.
            XCTAssertGreaterThanOrEqual(p.x, 9.0 - 0.001,
                                        "cloud must sit around the translated camera, not the origin")
            XCTAssertLessThanOrEqual(p.x, 11.0 + 0.001)
        }
    }

    /// Regression test for the real-hardware unprojection bug: the old
    /// clip-vector formula only produced sane points under an identity
    /// projection matrix. With a genuine perspective matrix it returned
    /// z ≈ 0.2 m for a 2 m depth and flipped/scales x and y at the corners.
    /// Every reconstructed point must sit at the measured forward depth
    /// (−z) and on the pixel's ray (x/y from the focal lengths).
    func testPerspectiveMatrixRecoversMeasuredDepth() throws {
        let f: Float = 1.5
        let aspect: Float = 16.0 / 9.0
        let near: Float = 0.1, far: Float = 10.0
        var p = simd_float4x4()
        p.columns.0 = SIMD4<Float>(f / aspect, 0, 0, 0)
        p.columns.1 = SIMD4<Float>(0, f, 0, 0)
        p.columns.2 = SIMD4<Float>(0, 0, (far + near) / (near - far), -1)
        p.columns.3 = SIMD4<Float>(0, 0, 2 * far * near / (near - far), 0)

        let depth: Float = 2.0
        let points = try DepthUnprojection.worldPoints(
            depthMap: makeDepthBuffer(width: 32, height: 32) { _, _ in depth },
            projectionMatrix: p,
            cameraTransform: matrix_identity_float4x4
        )
        XCTAssertEqual(points.count, 32 * 32)
        for point in points {
            XCTAssertEqual(point.z, -depth, accuracy: 0.001,
                           "forward depth must be the measured depth")
            XCTAssertLessThanOrEqual(abs(point.x), depth / (f / aspect) + 0.001)
            XCTAssertLessThanOrEqual(abs(point.y), depth / f + 0.001)
        }
        // The sample nearest the optical axis is near (0, 0, -depth).
        let nearest = points.min(by: { simd_distance($0, SIMD3<Float>(0, 0, -depth)) < simd_distance(
            $1,
            SIMD3<Float>(0, 0, -depth)
        ) })!
        XCTAssertLessThan(simd_distance(nearest, SIMD3<Float>(0, 0, -depth)), depth * 0.05)
    }

    func testStrideReducesSampleCount() throws {
        // 256 wide -> stride 8 on both axes.
        let points = try unproject(makeDepthBuffer(width: 256, height: 256) { _, _ in 3.0 })
        XCTAssertEqual(points.count, 32 * 32)
    }

    func testMedianCameraDistanceUsesCameraTranslation() throws {
        var transform = matrix_identity_float4x4
        transform.columns.3 = SIMD4<Float>(10, 0, 0, 1)
        let points = [
            SIMD3<Float>(9, 0, 0),
            SIMD3<Float>(11, 0, 0),
            SIMD3<Float>(10, 0, 2),
        ]
        let distance = try XCTUnwrap(DepthUnprojection.medianCameraDistance(
            points: points,
            cameraTransform: transform
        ))
        XCTAssertEqual(distance, 1, accuracy: 0.001)
    }
}

// MARK: - Map math

final class GardenMapMathTests: XCTestCase {
    func testBoundaryOfSquareIsItsFourCorners() {
        let pts: [SIMD2<Double>] = [SIMD2(0, 0), SIMD2(10, 0), SIMD2(10, 10), SIMD2(0, 10), SIMD2(5, 5)]
        let hull = GardenMapBuilder.computeBoundary(points2D: pts)
        XCTAssertEqual(hull.count, 4)
        let asSet = Set(hull.map { "\($0.x),\($0.y)" })
        XCTAssertEqual(asSet, Set(["0.0,0.0", "10.0,0.0", "10.0,10.0", "0.0,10.0"]))
    }

    func testBoundaryPassesThroughUnderThreePoints() {
        let pts: [SIMD2<Double>] = [SIMD2(0, 0), SIMD2(1, 1)]
        XCTAssertEqual(GardenMapBuilder.computeBoundary(points2D: pts), pts)
    }

    func testFlatPlaneProjectionIsAxial() {
        // Documents the exact basis the refactored (moved, unchanged) math
        // produces: for normal (0,1,0) the hull basis is right=(0,0,-1),
        // forward=(1,0,0), so world (x, 0, z) maps to 2D (-z, x).
        let plane = Plane(normal: simd_float3(0, 1, 0), distance: 0)
        let projected = GardenMapBuilder.projectTo2D(
            points: [SIMD3<Float>(1, 0, 2), SIMD3<Float>(-3, 0, 4)],
            groundPlane: plane
        )
        XCTAssertEqual(projected.count, 2)
        XCTAssertEqual(projected[0].x, -2, accuracy: 0.001)
        XCTAssertEqual(projected[0].y, 1, accuracy: 0.001)
        XCTAssertEqual(projected[1].x, -4, accuracy: 0.001)
        XCTAssertEqual(projected[1].y, -3, accuracy: 0.001)
    }

    func testHeightmapBucketsMaxHeightAbovePlane() {
        let plane = Plane(normal: simd_float3(0, 1, 0), distance: 0)
        let bounds: [SIMD2<Double>] = [SIMD2(0, 0), SIMD2(10, 0), SIMD2(10, 10), SIMD2(0, 10)]
        // GroundProjector maps world (x, y, z) -> 2D (-z, x) for an up-facing
        // plane (see testFlatPlaneProjectionIsAxial), so the points sit at
        // negative z to land inside the bounds. At cellSize 1.0 the grid is
        // 11×11 nodes with dx = dz = 1.0, and both (1.0, *, -1.0) and
        // (1.05, *, -1.05) project into cell (1, 1).
        let pts = [
            SIMD3<Float>(1.0, 0.5, -1.0),
            SIMD3<Float>(1.05, 2.0, -1.05),
            SIMD3<Float>(9, -3, -9), // below the plane: skipped
            SIMD3<Float>(50, 1, -50), // projects outside the bounds: skipped
        ]
        let grid = GardenMapBuilder.computeHeightmap(
            points: pts, groundPlane: plane, bounds: bounds, cellSize: 1.0
        )
        XCTAssertEqual(grid.cols, 11)
        XCTAssertEqual(grid.rows, 11)
        XCTAssertEqual(grid.heights.count, 11 * 11)
        XCTAssertEqual(grid.cellSize, 1.0, accuracy: 1e-9)
        // Max height of the two in-cell points wins.
        XCTAssertEqual(grid.heights[1 * 11 + 1], 2.0, accuracy: 0.001)
        XCTAssertEqual(grid.heights[0], 0) // untouched cell stays empty
        // Degenerate bounds -> empty heightmap, same guard as before the move.
        XCTAssertTrue(GardenMapBuilder.computeHeightmap(
            points: pts, groundPlane: plane, bounds: [SIMD2(0, 0), SIMD2(0, 0)]
        ).heights.isEmpty)
    }

    func testScanDetailCellSizesSpanTenCmToOneCm() {
        XCTAssertEqual(ScanDetail.cm10.cellSize, 0.10, accuracy: 1e-9)
        XCTAssertEqual(ScanDetail.cm5.cellSize, 0.05, accuracy: 1e-9)
        XCTAssertEqual(ScanDetail.cm2.cellSize, 0.02, accuracy: 1e-9)
        XCTAssertEqual(ScanDetail.cm1.cellSize, 0.01, accuracy: 1e-9)
        XCTAssertEqual(ScanDetail.allCases.count, 4)
        // Picker labels read as centimeters.
        XCTAssertEqual(ScanDetail.cm1.label, "1 cm")
        XCTAssertEqual(ScanDetail.cm10.label, "10 cm")
        let range = ScanDetail.cm1.recommendedDistanceRange
        XCTAssertEqual(range.min, 0.1, accuracy: 1e-9)
        XCTAssertEqual(range.max, 0.4, accuracy: 1e-9)
        XCTAssertTrue(ScanDetail.cm5.distanceGuide.contains("Recommended"))
    }

    func testHeightmapHonorsRequestedCellSize() {
        let plane = Plane(normal: simd_float3(0, 1, 0), distance: 0)
        let bounds: [SIMD2<Double>] = [SIMD2(0, 0), SIMD2(2, 0), SIMD2(2, 2), SIMD2(0, 2)]
        // 2 m across at 10 cm → ceil(2 / 0.1) + 1 = 21 nodes per axis.
        let grid = GardenMapBuilder.computeHeightmap(
            points: [], groundPlane: plane, bounds: bounds, cellSize: 0.10
        )
        XCTAssertEqual(grid.cols, 21)
        XCTAssertEqual(grid.rows, 21)
        XCTAssertEqual(grid.heights.count, 21 * 21)
        XCTAssertEqual(grid.cellSize, 0.10, accuracy: 1e-9)
    }

    func testHeightmapClampsToCloudKitBudget() {
        let plane = Plane(normal: simd_float3(0, 1, 0), distance: 0)
        // 50 m × 50 m at 1 cm would be 5001 × 5001 ≈ 25M cells — the budget
        // clamp must coarsen it instead of blowing the record size.
        let bounds: [SIMD2<Double>] = [SIMD2(0, 0), SIMD2(50, 0), SIMD2(50, 50), SIMD2(0, 50)]
        let grid = GardenMapBuilder.computeHeightmap(
            points: [], groundPlane: plane, bounds: bounds, cellSize: 0.01
        )
        XCTAssertLessThanOrEqual(grid.heights.count, GardenMapBuilder.maxGridSamples)
        XCTAssertGreaterThan(grid.cellSize, 0.01) // coarsened, as documented
        XCTAssertGreaterThanOrEqual(grid.cols, 2)
        XCTAssertGreaterThanOrEqual(grid.rows, 2)
    }

    func testScanMeshBuildsUpwardFacingTriangles() {
        // 3×3 flat grid at height 1 over a 2×2 m area → 4 quads → 8 triangles.
        let heights: [Float] = Array(repeating: 1.0, count: 9)
        guard let mesh = ScanMesh.build(heights: heights, cols: 3, rows: 3, bounds: (0, 2, 0, 2)) else {
            return XCTFail("flat grid should build")
        }
        XCTAssertEqual(mesh.vertexCount, 9)
        XCTAssertEqual(mesh.triangleCount, 8)
        // Every triangle faces up (+y): the edge cross product has y > 0.
        for t in 0 ..< (mesh.indices.count / 3) {
            let a = mesh.vertices[Int(mesh.indices[t * 3])]
            let b = mesh.vertices[Int(mesh.indices[t * 3 + 1])]
            let c = mesh.vertices[Int(mesh.indices[t * 3 + 2])]
            XCTAssertGreaterThan(simd_cross(b - a, c - a).y, 0)
        }
        // Flat ground → all normals straight up; indices in range.
        XCTAssertTrue(mesh.normals.allSatisfy { $0.y > 0.99 })
        XCTAssertTrue(mesh.indices.allSatisfy { Int($0) < mesh.vertexCount })
        // Vertex positions land on the grid: node (gx, gz) → (gx, h, gz).
        XCTAssertEqual(mesh.vertices[4], SIMD3<Float>(1, 1, 1))
    }

    func testScanMeshClipsToBoundary() {
        // 5×5 grid over 4×4 m; keep only cells inside the [1,3]×[1,3] hull.
        let heights: [Float] = Array(repeating: 0.5, count: 25)
        let hull: [[Double]] = [[1, 1], [3, 1], [3, 3], [1, 3]]
        guard let mesh = ScanMesh.build(
            heights: heights, cols: 5, rows: 5, bounds: (0, 4, 0, 4), boundary: hull
        ) else {
            return XCTFail("clipped grid should build")
        }
        // Cell centers are 0.5, 1.5, 2.5, 3.5 → only (1.5/2.5, 1.5/2.5) are
        // inside → 2×2 cells → 8 triangles.
        XCTAssertEqual(mesh.triangleCount, 8)
    }

    func testScanMeshNilWithoutUsableData() {
        // No cell above the plane → no mesh.
        XCTAssertNil(ScanMesh.build(heights: [0, 0, 0, 0], cols: 2, rows: 2, bounds: (0, 1, 0, 1)))
        // Mismatched dimensions never build.
        XCTAssertNil(ScanMesh.build(heights: [1, 1, 1], cols: 2, rows: 2, bounds: (0, 1, 0, 1)))
        // Degenerate bounds never build.
        XCTAssertNil(ScanMesh.build(heights: [1, 1, 1, 1], cols: 2, rows: 2, bounds: (0, 0, 0, 0)))
    }

    func testScanMeshPointInPolygon() {
        let square: [[Double]] = [[0, 0], [2, 0], [2, 2], [0, 2]]
        XCTAssertTrue(ScanMesh.pointInPolygon(1, 1, square))
        XCTAssertFalse(ScanMesh.pointInPolygon(2.5, 1, square))
        XCTAssertFalse(ScanMesh.pointInPolygon(-0.5, -0.5, square))
        // Winding-agnostic: the same square clockwise still contains (1, 1).
        let cw: [[Double]] = [[0, 0], [0, 2], [2, 2], [2, 0]]
        XCTAssertTrue(ScanMesh.pointInPolygon(1, 1, cw))
    }

    func testRansacFindsDominantGroundPlane() {
        // 900 near-coplanar ground points (±1 cm) + 100 points ~1 m above.
        var pts: [SIMD3<Float>] = []
        for i in 0 ..< 900 {
            pts.append(SIMD3<Float>(Float(i % 30) * 0.1, Float(i * 37 % 100) * 0.0001, Float(i / 30) * 0.1))
        }
        for i in 0 ..< 100 {
            pts.append(SIMD3<Float>(Float(i) * 0.3, 1.0 + Float(i % 5) * 0.2, Float(i) * 0.2))
        }
        // RANSAC samples randomly (unseeded), but with a 90% dominant plane
        // the chance of 60 iterations all missing it is ~1e-34. The lowest-20%
        // fallback would return exactly 200 points, so the count separates
        // "found the plane" from "fell back".
        let inliers = try! GardenMapBuilder.extractGroundPlane(points: pts)
        XCTAssertGreaterThan(inliers.count, 400)
        let avgY = inliers.map(\.y).reduce(0, +) / Float(inliers.count)
        XCTAssertLessThan(abs(avgY), 0.05)
    }

    func testComputeBoundaryIgnoresNonFinitePoints() {
        let pts: [SIMD2<Double>] = [
            SIMD2(0, 0), SIMD2(10, 0), SIMD2(10, 10), SIMD2(0, 10),
            SIMD2(.nan, 5), SIMD2(5, .infinity),
        ]
        XCTAssertEqual(GardenMapBuilder.computeBoundary(points2D: pts).count, 4)
    }

    func testHeightmapIgnoresNonFiniteBounds() {
        let plane = Plane(normal: simd_float3(0, 1, 0), distance: 0)
        let bounds: [SIMD2<Double>] = [
            SIMD2(0, 0), SIMD2(2, 0), SIMD2(2, 2), SIMD2(0, 2),
            SIMD2(.nan, 1), SIMD2(1, .infinity),
        ]
        let grid = GardenMapBuilder.computeHeightmap(
            points: [], groundPlane: plane, bounds: bounds, cellSize: 1.0
        )
        XCTAssertEqual(grid.cols, 3)
        XCTAssertEqual(grid.rows, 3)
        XCTAssertEqual(grid.heights.count, 9)
        XCTAssertTrue(GardenMapBuilder.computeHeightmap(
            points: [], groundPlane: plane, bounds: bounds, cellSize: .nan
        ).heights.isEmpty)
    }

    func testScanMeshRejectsNonFiniteBounds() {
        let heights: [Float] = [1, 1, 1, 1]
        XCTAssertNil(ScanMesh.build(
            heights: heights, cols: 2, rows: 2, bounds: (0, .infinity, 0, 1)
        ))
        XCTAssertNil(ScanMesh.build(
            heights: heights, cols: 2, rows: 2, bounds: (.nan, 1, 0, 1)
        ))
    }

    func testPipelineRejectsDegenerateBoundary() {
        let points = [
            SIMD3<Float>(0, 0, 0), SIMD3<Float>(1, 0, 0), SIMD3<Float>(2, 0, 0),
        ]
        XCTAssertThrowsError(try GardenMapPipeline.process(points: points, hasNorthReference: false)) { error in
            XCTAssertEqual(error as? ScanError, .noBoundary)
        }
    }

    func testTooFewPointsThrowsNoGroundPlane() {
        XCTAssertThrowsError(try GardenMapBuilder.extractGroundPlane(points: [
            SIMD3<Float>(0, 0, 0),
            SIMD3<Float>(1, 0, 1),
        ])) { error in
            XCTAssertEqual(error as? ScanError, .noGroundPlane)
        }
    }

    func testLiveMeshBuilderBuildsFlatPartialCloud() {
        let points = [
            SIMD3<Float>(0, 0, 0),
            SIMD3<Float>(1, 0, 0),
            SIMD3<Float>(0, 0, 1),
            SIMD3<Float>(1, 0, 1),
        ]
        guard let mesh = LiveScanMeshBuilder.build(points: points, detail: .cm5) else {
            return XCTFail("flat partial cloud should produce a provisional mesh")
        }
        XCTAssertGreaterThan(mesh.triangleCount, 0)
    }

    func testLiveMeshBuilderRejectsTooFewPoints() {
        XCTAssertNil(LiveScanMeshBuilder.build(
            points: [SIMD3<Float>(0, 0, 0), SIMD3<Float>(1, 0, 1)],
            detail: .cm5
        ))
    }
}
