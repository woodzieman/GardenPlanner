import XCTest
import SwiftData
import ARKit
import simd
import CoreVideo
@testable import GardenPlanner

/// The 2026-12-25 LiDAR improvement batch (TODO §6). Pure helpers are
/// tested directly; the few hardware-adjacent paths (depth buffers,
/// confidence maps) use the same synthetic `OneComponent32Float` layout
/// as `DepthUnprojectionTests` so they run on the simulator.
final class LiDARImprovementsTests: XCTestCase {

    // MARK: 1–10: capture / collector

    func testSampleStrideTargetsPointBudget() {
        XCTAssertEqual(DepthUnprojection.sampleStride(width: 256, height: 256), (8, 8))
        XCTAssertEqual(DepthUnprojection.sampleStride(width: 32, height: 32), (1, 1))
        XCTAssertEqual(DepthUnprojection.sampleStride(width: 100, height: 50), (3, 3))
        XCTAssertEqual(DepthUnprojection.sampleStride(width: 0, height: 32), (1, 1))
        XCTAssertEqual(DepthUnprojection.sampleStride(width: 32, height: 32, targetPoints: 0), (1, 1))
    }

    func testOnlyNormalTrackingIsUsable() {
        XCTAssertTrue(DepthUnprojection.isUsableTrackingState(.normal))
        XCTAssertFalse(DepthUnprojection.isUsableTrackingState(.limited))
        XCTAssertFalse(DepthUnprojection.isUsableTrackingState(.initializing))
        XCTAssertFalse(DepthUnprojection.isUsableTrackingState(.relocalizing))
    } // (ARTrackingState cases; Swift infers the enum from the helper)

    func testFrameThrottleEnforcesMinimumInterval() {
        let throttle = CaptureFrameThrottle(minInterval: 1.0 / 30.0)
        XCTAssertTrue(throttle.shouldProcess(now: 100.0))
        XCTAssertFalse(throttle.shouldProcess(now: 100.01))
        XCTAssertTrue(throttle.shouldProcess(now: 100.04))
        throttle.reset()
        XCTAssertTrue(throttle.shouldProcess(now: 100.04))
    }

    func testLivePreviewSamplingNeverExceedsCap() {
        let points = (0..<20_001).map { SIMD3<Float>(Float($0), 0, 0) }
        let sampled = PointCloudCollector.sampleForLivePreview(points, max: 20_000)
        XCTAssertLessThanOrEqual(sampled.count, 20_000)
        XCTAssertGreaterThan(sampled.count, 19_000)
        XCTAssertEqual(PointCloudCollector.sampleForLivePreview(Array(points.prefix(100)), max: 20_000).count, 100)
        XCTAssertEqual(PointCloudCollector.sampleForLivePreview(points, max: 0).count, points.count)
    }

    func testVoxelCellRejectsOverflowAndBadEdge() {
        XCTAssertNotNil(VoxelCell(SIMD3<Float>(1, 2, 3), edge: 0.05))
        XCTAssertNil(VoxelCell(SIMD3<Float>(1, 2, 3), edge: 0))
        XCTAssertNil(VoxelCell(SIMD3<Float>(1, 2, 3), edge: .nan))
        XCTAssertNil(VoxelCell(SIMD3<Float>(.nan, 0, 0), edge: 0.05))
        XCTAssertNil(VoxelCell(SIMD3<Float>(1e10, 0, 0), edge: 0.05))
    }

    func testCollectorDoesNotRecordDistanceForAllDuplicateBatch() async {
        let collector = PointCloudCollector(maxPoints: 10, voxelCellSize: 0.05)
        await collector.add([SIMD3<Float>(1, 0, 1)], cameraDistance: 2.0)
        // Same voxel again: no new point, so the distance must not move.
        await collector.add([SIMD3<Float>(1.01, 0.01, 1.01)], cameraDistance: 9.0)
        XCTAssertEqual(collector.currentCameraDistance ?? -1, 2.0, accuracy: 0.001)
        XCTAssertEqual(collector.points.count, 1)
    }

    // MARK: 11–20: math / mesh / orientation

    func testSeededRansacIsDeterministic() throws {
        var points: [SIMD3<Float>] = []
        for i in 0..<120 { points.append(SIMD3<Float>(Float(i % 12) * 0.5, 0, Float(i / 12) * 0.5)) }
        for i in 0..<80 { points.append(SIMD3<Float>(Float(i % 10), 1.5 + Float(i % 3) * 0.4, Float(i / 10))) }
        let first = try GardenMapBuilder.extractGroundPlane(points: points, seed: 42)
        let second = try GardenMapBuilder.extractGroundPlane(points: points, seed: 42)
        XCTAssertEqual(first, second)
        XCTAssertGreaterThan(first.count, 100)
    }

    func testScanErrorDescriptionsAreUserFacing() {
        for error in [ScanError.noPointCloud, .noGroundPlane, .noBoundary] {
            XCTAssertFalse(error.errorDescription?.isEmpty ?? true)
        }
        XCTAssertTrue(ScanError.noBoundary.errorDescription!.contains("area"))
    }

    func testSimplifyBoundaryDropsCollinearEdgePoints() {
        var hull: [SIMD2<Double>] = []
        for x in stride(from: 0.0, through: 10.0, by: 1.0) { hull.append(SIMD2(x, 0)) }
        hull.append(SIMD2(10, 10))
        for x in stride(from: 9.0, through: 0.0, by: -1.0) { hull.append(SIMD2(x, 10)) }
        hull.append(SIMD2(0, 5))
        let simplified = GardenMapBuilder.simplifyBoundary(hull, tolerance: 0.1)
        XCTAssertEqual(simplified, [SIMD2(0, 0), SIMD2(10, 0), SIMD2(10, 10), SIMD2(0, 10), SIMD2(0, 5)])
        XCTAssertEqual(GardenMapBuilder.simplifyBoundary(hull, tolerance: 0), hull)
    }

    func testProjectTo2DSkipsNonFinitePoints() {
        let plane = Plane(normal: SIMD3<Float>(0, 1, 0), distance: 0)
        let projected = GardenMapBuilder.projectTo2D(
            points: [SIMD3<Float>(1, 0, 1), SIMD3<Float>(.nan, 0, 1), SIMD3<Float>(2, 0, 2)],
            groundPlane: plane
        )
        XCTAssertEqual(projected.count, 2)
    }

    func testFitPlaneFallbackGoesThroughCentroid() {
        let plane = GroundOrientationService.fitPlane(points: [SIMD3<Float>(1, 5, 2)])
        XCTAssertEqual(plane.normal, SIMD3<Float>(0, 1, 0))
        XCTAssertEqual(plane.distance, -5, accuracy: 0.001)
        let empty = GroundOrientationService.fitPlane(points: [])
        XCTAssertEqual(empty.distance, 0, accuracy: 0.001)
    }

    func testColorScaleUsesPercentileNotMax() {
        XCTAssertEqual(ScanMesh.colorScale(for: (1...100).map { Float($0) }), 95, accuracy: 0.001)
        XCTAssertEqual(ScanMesh.colorScale(for: []), 1, accuracy: 0.001)
        XCTAssertEqual(ScanMesh.colorScale(for: [Float.nan, -1, 0]), 1, accuracy: 0.001)
    }

    func testPointInPolygonIgnoresMalformedVertices() {
        let square: [[Double]] = [[0, 0], [10, 0], [10, 10], [0, 10]]
        XCTAssertTrue(ScanMesh.pointInPolygon(5, 5, square))
        XCTAssertFalse(ScanMesh.pointInPolygon(15, 5, square))
        let dirty = [[0, 0], [10, 0], [10], [10, 10], [0, 10]]
        XCTAssertTrue(ScanMesh.pointInPolygon(5, 5, dirty))
        XCTAssertFalse(ScanMesh.pointInPolygon(15, 5, dirty))
    }

    func testLiveMeshBuilderHandlesWallBesideGround() {
        var points: [SIMD3<Float>] = []
        for x in 0..<6 { for z in 0..<6 { points.append(SIMD3<Float>(Float(x), 0, Float(z))) } }
        for y in 1..<4 { points.append(SIMD3<Float>(6, Float(y), 2)) } // fence post
        let mesh = LiveScanMeshBuilder.build(points: points, detail: .cm5)
        XCTAssertNotNil(mesh)
        XCTAssertGreaterThanOrEqual(mesh?.vertexCount ?? 0, 4)
    }

    // MARK: 21–22: persistence

    func testEncodeRejectsNonFiniteHeightmap() {
        XCTAssertThrowsError(try CloudKitGeometry.encode(
            heightmap: [1, .nan, 1], boundary: [[0, 0], [1, 0], [1, 1]], cols: 3, rows: 1, cellSize: 1
        )) { error in
            XCTAssertEqual(error as? CloudKitGeometry.GeometryError, .nonFiniteHeightmap)
        }
    }

    func testEncodeDecodeRoundTripStillWorks() throws {
        let data = try CloudKitGeometry.encode(
            heightmap: [0, 1, 2, 3], boundary: [[0, 0], [2, 0], [2, 2]], cols: 2, rows: 2, cellSize: 1
        )
        XCTAssertEqual(CloudKitGeometry.heightmap(from: data), [0, 1, 2, 3])
        XCTAssertEqual(CloudKitGeometry.boundary(from: data), [[0, 0], [2, 0], [2, 2]])
    }

    // MARK: Depth confidence (1)

    private func makeDepthBuffer(width: Int, height: Int, fill: @escaping (Int, Int) -> Float) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(kCFAllocatorDefault, width, height,
                                         kCVPixelFormatType_OneComponent32Float, nil, &buffer)
        try XCTSkipIf(status != kCVReturnSuccess, "depth buffers unavailable on this simulator")
        let cvBuffer = buffer!
        CVPixelBufferLockBaseAddress(cvBuffer, [])
        let base = CVPixelBufferGetBaseAddress(cvBuffer)!.assumingMemoryBound(to: Float.self)
        let rowFloats = CVPixelBufferGetBytesPerRow(cvBuffer) / 4
        for y in 0..<height { for x in 0..<width { base[y * rowFloats + x] = fill(x, y) } }
        CVPixelBufferUnlockBaseAddress(cvBuffer, [])
        return cvBuffer
    }

    // Tuples aren't Hashable, so the low-confidence set uses a named pair.
    private struct Pixel: Hashable { let x: Int; let y: Int }

    private func makeConfidenceBuffer(width: Int, height: Int, lowAt: Set<Pixel>) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(kCFAllocatorDefault, width, height,
                                         kCVPixelFormatType_OneComponent8, nil, &buffer)
        try XCTSkipIf(status != kCVReturnSuccess, "confidence buffers unavailable on this simulator")
        let cvBuffer = buffer!
        CVPixelBufferLockBaseAddress(cvBuffer, [])
        let base = CVPixelBufferGetBaseAddress(cvBuffer)!.assumingMemoryBound(to: UInt8.self)
        let rowBytes = CVPixelBufferGetBytesPerRow(cvBuffer)
        for y in 0..<height { for x in 0..<width { base[y * rowBytes + x] = 2 } }
        for pixel in lowAt { base[pixel.y * rowBytes + pixel.x] = 0 }
        CVPixelBufferUnlockBaseAddress(cvBuffer, [])
        return cvBuffer
    }

    func testLowConfidencePixelsAreDropped() throws {
        let depth = try makeDepthBuffer(width: 32, height: 32) { _, _ in 2.0 }
        let confidence = try makeConfidenceBuffer(width: 32, height: 32, lowAt: [Pixel(x: 0, y: 0), Pixel(x: 31, y: 31)])
        let without = DepthUnprojection.worldPoints(
            depthMap: depth, projectionMatrix: matrix_identity_float4x4,
            cameraTransform: matrix_identity_float4x4
        )
        let with = DepthUnprojection.worldPoints(
            depthMap: depth, projectionMatrix: matrix_identity_float4x4,
            cameraTransform: matrix_identity_float4x4, confidenceMap: confidence
        )
        XCTAssertEqual(without.count, 32 * 32)
        XCTAssertEqual(with.count, 32 * 32 - 2)
    }

    func testMedianCameraDistanceSamplesLargeClouds() {
        var transform = matrix_identity_float4x4
        transform.columns.3 = SIMD4<Float>(0, 0, 0, 1)
        var points = (0..<1000).map { SIMD3<Float>(1, 0, 0) }
        points.append(SIMD3<Float>(100, 0, 0)) // outlier must not move the median
        XCTAssertEqual(DepthUnprojection.medianCameraDistance(points: points, cameraTransform: transform) ?? -1, 1, accuracy: 0.001)
    }
}
