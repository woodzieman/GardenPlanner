import XCTest
import simd
import CoreVideo
@testable import GardenPlanner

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
        for _ in 0..<20 {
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
        for _ in 0..<5 {
            await collector.add([SIMD3<Float>(0, 0, 1)])
        }
        XCTAssertEqual(recorder.count, 5)
    }
}

// MARK: - Depth unprojection

final class DepthUnprojectionTests: XCTestCase {

    /// Synthetic scene-depth buffer (Float32 meters), same layout ARKit uses.
    private func makeDepthBuffer(width: Int, height: Int, fill: (Int, Int) -> Float) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault, width, height,
            kCVPixelFormatType_DepthFloat32,
            [kCVPixelBufferIOSurfacePropertiesKey: {}] as CFDictionary,
            &buffer
        )
        // fdep + IOSurface buffers cannot be allocated on the iOS simulator
        // (audit §B1). Skip instead of failing: the unprojection math is
        // verified against real scene depth on device, and a red suite here
        // would only ever be noise.
        try XCTSkipIf(status != kCVReturnSuccess,
                      "CVPixelBufferCreate returned \(status) — depth buffers unavailable on this simulator")
        let cvBuffer = buffer!
        CVPixelBufferLockBaseAddress(cvBuffer, [])
        let base = CVPixelBufferGetBaseAddress(cvBuffer)!.assumingMemoryBound(to: Float.self)
        let rowFloats = CVPixelBufferGetBytesPerRow(cvBuffer) / 4
        for y in 0..<height {
            for x in 0..<width {
                base[y * rowFloats + x] = fill(x, y)
            }
        }
        CVPixelBufferUnlockBaseAddress(cvBuffer, [])
        return cvBuffer
    }

    private func unproject(_ buffer: CVPixelBuffer, transform: simd_float4x4 = matrix_identity_float4x4) -> [SIMD3<Float>] {
        DepthUnprojection.worldPoints(
            depthMap: buffer,
            projectionMatrix: matrix_identity_float4x4,
            cameraTransform: transform
        )
    }

    func testUniformDepthMapsOntoSphereOfThatRadius() throws {
        // 32×32 at stride 32 -> stride 1: every pixel is sampled.
        let points = unproject(try makeDepthBuffer(width: 32, height: 32) { _, _ in 2.0 })
        XCTAssertEqual(points.count, 32 * 32)
        for p in points {
            XCTAssertEqual(simd_distance(p, SIMD3<Float>(0, 0, 0)), 2.0, accuracy: 0.001)
        }
    }

    func testOutOfRangeDepthSamplesAreSkipped() throws {
        let points = unproject(try makeDepthBuffer(width: 32, height: 32) { x, _ in
            x % 2 == 0 ? 0 : 2.0 // zeros are below minDepth
        })
        XCTAssertEqual(points.count, 32 * 16)
    }

    func testCameraTranslationMovesTheWholeCloud() throws {
        var transform = matrix_identity_float4x4
        transform.columns.3 = SIMD4<Float>(10, 0, 0, 1) // camera at x = 10
        let points = unproject(try makeDepthBuffer(width: 32, height: 32) { _, _ in 1.0 }, transform: transform)
        XCTAssertEqual(points.count, 32 * 32)
        let camera = SIMD3<Float>(10, 0, 0)
        for p in points {
            XCTAssertEqual(simd_distance(p, camera), 1.0, accuracy: 0.001)
        }
    }

    func testStrideReducesSampleCount() throws {
        // 256 wide -> stride 8 on both axes.
        let points = unproject(try makeDepthBuffer(width: 256, height: 256) { _, _ in 3.0 })
        XCTAssertEqual(points.count, 32 * 32)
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
        // negative z to land inside the bounds. dx = dz = 10/63 ≈ 0.1587,
        // and both (1.0, *, -1.0) and (1.05, *, -1.05) project into cell (6, 6).
        let pts = [
            SIMD3<Float>(1.0, 0.5, -1.0),
            SIMD3<Float>(1.05, 2.0, -1.05),
            SIMD3<Float>(9, -3, -9),   // below the plane: skipped
            SIMD3<Float>(50, 1, -50),  // projects outside the bounds: skipped
        ]
        let map = GardenMapBuilder.computeHeightmap(points: pts, groundPlane: plane, bounds: bounds)
        XCTAssertEqual(map.count, 64 * 64)
        // Max height of the two in-cell points wins.
        XCTAssertEqual(map[6 * 64 + 6], 2.0, accuracy: 0.001)
        XCTAssertEqual(map[0], 0) // untouched cell stays empty
        // Degenerate bounds -> empty heightmap, same guard as before the move.
        XCTAssertTrue(GardenMapBuilder.computeHeightmap(points: pts, groundPlane: plane, bounds: [SIMD2(0, 0), SIMD2(0, 0)]).isEmpty)
    }

    func testRansacFindsDominantGroundPlane() {
        // 900 near-coplanar ground points (±1 cm) + 100 points ~1 m above.
        var pts: [SIMD3<Float>] = []
        for i in 0..<900 {
            pts.append(SIMD3<Float>(Float(i % 30) * 0.1, Float((i * 37 % 100)) * 0.0001, Float(i / 30) * 0.1))
        }
        for i in 0..<100 {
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

    func testTooFewPointsThrowsNoGroundPlane() {
        XCTAssertThrowsError(try GardenMapBuilder.extractGroundPlane(points: [SIMD3<Float>(0, 0, 0), SIMD3<Float>(1, 0, 1)])) { error in
            XCTAssertEqual(error as? ScanError, .noGroundPlane)
        }
    }
}
