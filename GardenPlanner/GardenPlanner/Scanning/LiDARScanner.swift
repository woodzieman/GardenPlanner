import Foundation
import Observation
import Combine
import ARKit
import simd
import CoreLocation
import CoreVideo

/// LiDAR / ARKit garden capture and 2D-map processing.
///
/// Builds a point cloud from the ARKit scene-depth buffer (LiDAR on Pro
/// devices, stereo elsewhere) while the user walks the garden, extracts the
/// ground plane (RANSAC), and produces a 2D top-down boundary + heightmap.
///
/// Usage:
///   let scanner = LiDARScanner()
///   await scanner.startCapture()
///   // walk around the garden
///   await scanner.stopCapture()
///   let map = try await scanner.processToMap()
///
/// `@Observable` (audit §4.2/§8.1) — `ScanCaptureView` holds it as `@State`
/// and tracks only the properties it reads.
@MainActor
@Observable
final class LiDARScanner: NSObject {
    override init() {
        super.init()
    }
    var status: ScannerStatus = .idle
    var progress: Double = 0.0
    /// Published only once at the end of capture — avoids O(n) copy churn per frame.
    var pointCloud: [SIMD3<Float>] = []
    
    /// In-flight buffer; published to `pointCloud` on stopCapture().
    private var _bufferedPoints: [SIMD3<Float>] = []
    
    var heightmap: [Float] = []
    var groundPlane: Plane? = nil
    /// Ground orientation (tilt + compass aspect) derived from the fitted
    /// plane during processing; nil until a scan is processed.
    var groundOrientation: GroundOrientation? = nil
    var processedMap: GardenMap? = nil

    /// For non-depth devices, store the manual map polygon instead.
    var manualMapPolygon: [[Double]] = []

    var hasLiDAR: Bool = false
    var isDepthAvailable: Bool = false

    /// Battery saver: capture at a fixed low frame rate instead of the full
    /// sensor rate (the dominant battery cost). Point-cloud quality is
    /// unaffected — points accumulate over the walk and the depth buffer is
    /// already subsampled.
    var batterySaver = false

    var session: ARSession? = nil
    /// Retained for the lifetime of the AR session; the session holds it weakly.
    /// `@ObservationIgnored`: capture plumbing, not view state — and the
    /// `@Observable` macro can't wrap a `lazy` stored property anyway.
    @ObservationIgnored
    private lazy var sessionDelegate = LiDARSessionForwarder { [weak self] frame in
        Task { @MainActor in
            self?.handleFrame(frame)
        }
    }
    private var scanStartTime: Date? = nil
    private var isCapturing = false
    private var lastConfig: ARWorldTrackingConfiguration?
    private let maxPoints = 30_000

    // MARK: - Public API

    /// Start a new ARKit capture session. Call this before walking the garden.
    /// - Parameter arSession: Injectable session (the camera-preview view owns one);
    ///   defaults to a fresh `ARSession` when not supplied.
    @MainActor
    func startCapture(with arSession: ARSession? = nil) async {
        await checkCapabilities()

        let config = makeConfig()

        let newSession = arSession ?? ARSession()
        newSession.delegate = sessionDelegate
        newSession.run(config, options: [.resetTracking, .removeExistingAnchors])
        self.session = newSession
        self.lastConfig = config

        isCapturing = true
        scanStartTime = Date()
        status = .capturing
        progress = 0.0
#if DEBUG
        print("📸 Capture started at \(Self.timestamp()) (batterySaver: \(batterySaver))")
#endif
    }

    /// Build the tracking configuration, honoring the battery-saver rate.
    private func makeConfig() -> ARWorldTrackingConfiguration {
        let config = ARWorldTrackingConfiguration()
        config.worldAlignment = hasLiDAR ? .gravityAndHeading : .gravity
        if isDepthAvailable {
            config.frameSemantics = [.sceneDepth]
        }
        if batterySaver {
            // The iOS 27 SDK removed the session frame-rate knobs
            // (`preferredFrameRate` / `automaticallyConfigureFrameRate`) —
            // the capture rate is system-managed now (it drops on its own
            // under Low Power Mode). The remaining lever is the camera video
            // format: the smallest resolution × frame-rate the device
            // supports does the least per-frame tracking work.
            let formats = ARWorldTrackingConfiguration.supportedVideoFormats
            let cost = { (f: ARConfiguration.VideoFormat) -> Double in
                Double(f.imageResolution.width) * Double(f.imageResolution.height) * Double(f.framesPerSecond)
            }
            if let smallest = formats.min(by: { cost($0) < cost($1) }) {
                config.videoFormat = smallest
            }
        }
        return config
    }

    /// Apply the battery saver, even mid-scan. Re-running with empty options
    /// updates the frame rate without losing tracking state.
    @MainActor
    func setBatterySaver(_ enabled: Bool) {
        guard enabled != batterySaver else { return }
        batterySaver = enabled
        guard isCapturing, let session else { return }
        let config = makeConfig()
        lastConfig = config
        session.run(config, options: [])
    }

    /// ARKit is foreground-only: the session pauses when the app backgrounds.
    /// The point cloud collected so far is safe; the rest resumes on return.
    @MainActor
    func pauseForBackground() {
        guard status == .capturing else { return }
        session?.pause()
        status = .paused
    }

    /// Resume a backgrounded capture without resetting tracking.
    @MainActor
    func resumeFromBackground() {
        guard status == .paused, let session, let config = lastConfig else { return }
        session.run(config, options: [])
        status = .capturing
#if DEBUG
        print("▶️ Capture resumed")
#endif
    }

    /// Stop the session without processing (user left the capture UI).
    /// The partial point cloud is discarded — otherwise a dismissed sheet
    /// would leave a running sensor session draining battery.
    @MainActor
    func cancelCapture() {
        guard isCapturing || status == .paused else { return }
        session?.pause()
        isCapturing = false
        status = .idle
    }

    /// Stop the capture session and kick off map post-processing.
    @MainActor
    func stopCapture() async {
        // Publish the buffered point cloud once at the end of capture.
        pointCloud = _bufferedPoints
        _bufferedPoints.removeAll()
        
        session?.pause()
        isCapturing = false
        if let start = scanStartTime {
            progress = min(1.0, Date().timeIntervalSince(start) / 60.0)
        }

        if !pointCloud.isEmpty {
            status = .processing
            do {
                _ = try await processToMap()
                status = .ready
            } catch {
                status = .error(message: "Processing error: \(error.localizedDescription)")
            }
        } else {
            status = .error(message: "No points captured. Walk around the garden and scan again.")
        }
    }

    /// Process the captured point cloud into a 2D top-down map + heightmap.
    func processToMap() async throws -> GardenMap {
        guard !pointCloud.isEmpty else {
            throw ScanError.noPointCloud
        }

#if DEBUG
        print("🔍 Processing \(pointCloud.count) points...")
#endif

        let groundPoints = try extractGroundPlane(points: pointCloud)
#if DEBUG
        print("  ✓ Ground inliers: \(groundPoints.count)")
#endif

        let plane = fitGroundPlane(points: groundPoints)
        groundPlane = plane
#if DEBUG
        print("  ✓ Ground plane normal \(plane.normal), offset \(plane.distance)")
#endif

        // Orientation of the ground in true-north coordinates when the session
        // ran `.gravityAndHeading` (LiDAR path); tilt-only otherwise.
        let northReference = lastConfig?.worldAlignment == .gravityAndHeading && headingAlignmentAvailable
        let orientation = GroundOrientationService.orientation(plane: plane, hasNorthReference: northReference)
        groundOrientation = orientation
#if DEBUG
        print("  ✓ Ground orientation: tilt \(String(format: "%.1f", orientation.tiltDegrees))°, aspect \(orientation.aspectDegrees.map { String(format: "%.0f°", $0) } ?? "n/a") (north ref: \(northReference))")
#endif

        let projected = projectTo2D(points: groundPoints, groundPlane: plane)
#if DEBUG
        print("  ✓ Projected \(projected.count) points to 2D")
#endif

        let boundary = computeBoundary(points2D: projected)
#if DEBUG
        print("  ✓ Boundary polygon: \(boundary.count) vertices")
#endif

        let heightData = computeHeightmap(points: pointCloud, groundPlane: plane, bounds: boundary)
        heightmap = heightData
#if DEBUG
        print("  ✓ Heightmap: \(heightData.count) samples")
#endif

        let map = GardenMap(
            boundary: boundary,
            heightmap: heightData,
            groundPlane: plane,
            orientation: orientation,
            scanDuration: scanDuration
        )
        processedMap = map
        return map
    }

    // MARK: - Private helpers

    private func checkCapabilities() async {
        await MainActor.run {
            self.isDepthAvailable = ARWorldTrackingConfiguration.supportsFrameSemantics([.sceneDepth])
            self.hasLiDAR = ARWorldTrackingConfiguration.isSupported && self.isDepthAvailable
        }
    }

    private static func timestamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: Date())
    }

    private var scanDuration: TimeInterval {
        guard let start = scanStartTime else { return 0 }
        return Date().timeIntervalSince(start)
    }

    // MARK: - Ground plane (RANSAC)

    /// Find the dominant ground plane (normal ≈ up) via RANSAC.
    private func extractGroundPlane(points: [SIMD3<Float>]) throws -> [SIMD3<Float>] {
        guard points.count >= 3 else {
            throw ScanError.noGroundPlane
        }

        let iterations = 60
        let inlierThreshold: Float = 0.05 // 5 cm tolerance
        let up = simd_float3(0, 1, 0)

        var bestInliers: [SIMD3<Float>] = []
        var bestScore = 0

        for _ in 0..<iterations {
            guard let s1 = points.randomElement(),
                  let s2 = points.randomElement(),
                  let s3 = points.randomElement() else { break }

            let e1 = s2 - s1
            let e2 = s3 - s1
            let n = simd_length(simd_cross(e1, e2))
            guard n > 0.001 else { continue }
            let normal = simd_cross(e1, e2) / n

            // Prefer upward-facing planes (ground, not ceiling).
            let biased = normal.y < 0 ? -normal : normal
            let alignment = simd_dot(biased, up)

            var inliers: [SIMD3<Float>] = []
            for p in points {
                let d = abs(simd_dot(biased, p - s1))
                if d < inlierThreshold { inliers.append(p) }
            }

            let score = inliers.count
            if score > bestScore && alignment > 0.5 {
                bestInliers = inliers
                bestScore = score
            }
        }

        // If we couldn't find a confident ground plane, fall back to the lowest points.
        guard bestScore > points.count / 10 else {
#if DEBUG
            print("⚠ No confident ground plane; using lowest 20% of points")
#endif
            let sorted = points.sorted { $0.y < $1.y }
            return Array(sorted.prefix(max(1, points.count / 5)))
        }

        return bestInliers
    }

    /// Fit the ground plane through the inlier points — a true least-squares
    /// (PCA) fit, so tilted ground yields a tilted normal. (This was a stub
    /// that always returned normal = up, discarding all slope information.)
    private func fitGroundPlane(points: [SIMD3<Float>]) -> Plane {
        GroundOrientationService.fitPlane(points: points)
    }

    /// `.gravityAndHeading` alignment needs Location Services; when location
    /// is off or denied, ARKit silently degrades to gravity-only and the
    /// world's axes carry no compass information.
    private var headingAlignmentAvailable: Bool {
        guard CLLocationManager.locationServicesEnabled() else { return false }
        // Instance property (iOS 14+); the class method is deprecated.
        let status = CLLocationManager().authorizationStatus
        return status != .denied && status != .restricted
    }

    // MARK: - 2D projection

    /// Project 3D points onto the ground plane (top-down). Returns [x, z] pairs.
    private func projectTo2D(points: [SIMD3<Float>], groundPlane: Plane) -> [[Double]] {
        let normal = groundPlane.normal
        var right = simd_normalize(simd_cross(normal, simd_float3(1, 0, 0)))
        if simd_length(right) < 0.5 {
            right = simd_normalize(simd_cross(normal, simd_float3(0, 0, 1)))
        }
        let forward = simd_cross(right, normal)

        var projected: [[Double]] = []
        projected.reserveCapacity(points.count)
        for p in points {
            // Project the point down onto the plane first.
            let proj = p + (-(simd_dot(normal, p) + groundPlane.distance) * normal)
            let x = Double(simd_dot(right, proj))
            let z = Double(simd_dot(forward, proj))
            projected.append([x, z])
        }
        return projected
    }

    // MARK: - Boundary (convex hull, Graham scan)

    private func computeBoundary(points2D: [[Double]]) -> [[Double]] {
        guard points2D.count >= 3 else { return points2D }

        let origin = points2D.min { p1, p2 in
            p1[1] < p2[1] || (p1[1] == p2[1] && p1[0] < p2[0])
        }!

        let sorted = points2D.sorted { p1, p2 in
            let a1 = atan2(p1[1] - origin[1], p1[0] - origin[0])
            let a2 = atan2(p2[1] - origin[1], p2[0] - origin[0])
            return a1 < a2
        }

        var hull: [[Double]] = []
        for p in sorted {
            while hull.count > 1 {
                let a = hull[hull.count - 2]
                let b = hull[hull.count - 1]
                let cross = (b[0] - a[0]) * (p[1] - b[1]) - (b[1] - a[1]) * (p[0] - b[0])
                if cross <= 0 { hull.removeLast() } else { break }
            }
            hull.append(p)
        }
        return hull
    }

    // MARK: - Heightmap

    private func computeHeightmap(points: [SIMD3<Float>], groundPlane: Plane, bounds: [[Double]]) -> [Float] {
        guard !bounds.isEmpty else { return [] }

        var minX: Double = .infinity, maxX: Double = -.infinity
        var minZ: Double = .infinity, maxZ: Double = -.infinity
        for p in bounds {
            minX = min(minX, p[0]); maxX = max(maxX, p[0])
            minZ = min(minZ, p[1]); maxZ = max(maxZ, p[1])
        }
        guard maxX > minX, maxZ > minZ else { return [] }

        let gridSize = 64
        let dx = (maxX - minX) / Double(gridSize - 1)
        let dz = (maxZ - minZ) / Double(gridSize - 1)

        // Bucket points into grid cells, tracking the max height above the plane.
        var cells = Array(repeating: 0.0, count: gridSize * gridSize)
        for p in points {
            let h = Double(simd_dot(groundPlane.normal, p) + groundPlane.distance)
            guard h > 0 else { continue }
            let gx = Int((Double(p.x) - minX) / dx)
            let gz = Int((Double(p.y) - minZ) / dz)
            guard (0..<gridSize).contains(gx), (0..<gridSize).contains(gz) else { continue }
            let idx = gz * gridSize + gx
            cells[idx] = max(cells[idx], h)
        }

        return cells.map { Float($0) }
    }
}

// MARK: - ARSessionDelegate: accumulate a point cloud from the scene-depth buffer

/// Nonisolated forwarder for `ARSession` callbacks.
///
/// `ARSession` delivers frames on its own session queue, while `LiDARScanner`
/// owns `@Published` state and sensor work and is therefore `@MainActor`-isolated.
/// Keeping the `ARSessionDelegate` conformance on this plain class — instead of
/// on the actor-isolated scanner — keeps the protocol requirements nonisolated;
/// frames are handed to the scanner explicitly on the main actor.
final class LiDARSessionForwarder: NSObject, ARSessionDelegate {
    private let onFrame: @Sendable (ARFrame) -> Void

    init(onFrame: @escaping @Sendable (ARFrame) -> Void) {
        self.onFrame = onFrame
        super.init()
    }

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        onFrame(frame)
    }
}

extension LiDARScanner {
    /// Main-actor entry point for an AR frame delivered by ARSession.
    func handleFrame(_ frame: ARFrame) {
        guard isCapturing,
              let depth = frame.sceneDepth else { return }

        accumulatePoints(from: depth.depthMap, camera: frame.camera)
    }

    /// Convert a scene-depth CVPixelBuffer (Float32 meters) into world-space points.
    private func accumulatePoints(from depthMap: CVPixelBuffer, camera: ARCamera) {
        let width = CVPixelBufferGetWidth(depthMap)
        let height = CVPixelBufferGetHeight(depthMap)
        guard let base = CVPixelBufferGetBaseAddress(depthMap) else { return }
        let rowBytes = CVPixelBufferGetBytesPerRow(depthMap)
        guard width > 0, height > 0, rowBytes >= width * 4 else { return }

        let basePtr = base.assumingMemoryBound(to: Float.self)
        let projection = camera.projectionMatrix
        let inverseProjection = projection.inverse
        let cameraTransform = camera.transform

        var new: [SIMD3<Float>] = []
        new.reserveCapacity(256)

        let strideY = max(1, height / 32)
        let strideX = max(1, width / 32)

        for y in Swift.stride(from: 0, to: height, by: strideY) {
            for x in Swift.stride(from: 0, to: width, by: strideX) {
                let z = basePtr[y * (rowBytes / 4) + x]
                guard z.isFinite, z > 0.03, z < 25 else { continue }

                // Normalized device coordinates (buffer origin is top-left,
                // projection matrix origin is bottom-left).
                let ndcX = (2 * Float(x) / Float(width)) - 1
                let ndcY = 1 - (2 * Float(y) / Float(height))
                let clip = SIMD4<Float>(ndcX, ndcY, -1, 1)

                // Unproject to a ray direction in camera space.
                let dirCam = inverseProjection * clip
                let dirCam3 = SIMD3<Float>(dirCam.x, dirCam.y, dirCam.z)
                let len = simd_length(dirCam3)
                guard len > 0.0001 else { continue }
                let dirCamNorm = dirCam3 / len

                // Transform the ray into the world and advance it by the measured depth.
                let worldRay4 = cameraTransform * SIMD4<Float>(dirCamNorm.x, dirCamNorm.y, dirCamNorm.z, 0)
                let worldRay3 = SIMD3<Float>(worldRay4.x, worldRay4.y, worldRay4.z)
                let worldLen = simd_length(worldRay3)
                guard worldLen > 0.0001 else { continue }
                let dirWorld = worldRay3 / worldLen
                let origin = cameraTransform.columns.3
                let origin3 = SIMD3<Float>(origin.x, origin.y, origin.z)
                new.append(origin3 + dirWorld * z)
            }
        }

        guard !new.isEmpty else { return }

        Task { @MainActor in
            if self._bufferedPoints.count < self.maxPoints {
                self._bufferedPoints.append(contentsOf: new)
            } else if self.status == .capturing {
                // Point cloud full — notify user and transition to processing.
                self.status = .pointCloudFull
            }
            self.progress = min(1.0, Double(self._bufferedPoints.count) / Double(self.maxPoints))
        }
    }
}

// MARK: - Supporting types

enum ScannerStatus: Equatable {
    case idle
    case capturing
    case paused
    case pointCloudFull  // max points reached; finishing scan
    case processing
    case ready
    case error(message: String)
}

struct Plane {
    let normal: simd_float3
    let distance: Float
}

struct GardenMap {
    let boundary: [[Double]] // convex hull in 2D
    let heightmap: [Float]   // grid of heights (row-major)
    let groundPlane: Plane
    /// Ground orientation in world/north coordinates (nil when unavailable).
    var orientation: GroundOrientation? = nil
    let scanDuration: TimeInterval

    var bounds: (minX: Double, maxX: Double, minZ: Double, maxZ: Double) {
        guard !boundary.isEmpty else { return (0, 0, 0, 0) }
        var minX: Double = .infinity, maxX: Double = -.infinity
        var minZ: Double = .infinity, maxZ: Double = -.infinity
        for p in boundary {
            minX = min(minX, p[0]); maxX = max(maxX, p[0])
            minZ = min(minZ, p[1]); maxZ = max(maxZ, p[1])
        }
        return (minX, maxX, minZ, maxZ)
    }

    var approximateArea: Double {
        guard boundary.count >= 3 else { return 0 }
        var sum = 0.0
        for i in 0..<boundary.count {
            let j = (i + 1) % boundary.count
            sum += boundary[i][0] * boundary[j][1]
            sum -= boundary[j][0] * boundary[i][1]
        }
        return abs(sum) / 2.0
    }
}

enum ScanError: Error {
    case noPointCloud
    case noGroundPlane
    case noBoundary
}
