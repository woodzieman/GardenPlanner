import ARKit
import CoreVideo
import Foundation
import os
import simd

// MARK: - Capture gate

/// One-shot latch between "start" and "stop": opened by `startCapture`,
/// closed exactly once by `stopCapture`/`cancelCapture`.
///
/// ARKit delivers frames on its own delegate queue. Without a latch, a frame
/// can be mid-`Task { await collector.add(...) }` when stop fires, so its
/// points land in the collector *after* the cloud was published —
/// `pointCloud` and the actor then disagree, and the next capture inherits a
/// dirty accumulator (the §3.2 "stale scan" class of bug).
///
/// Thread-safe via `os_unfair_lock` (NOT `NSLock` — `unfairLock.lock()` can
/// deadlock when re-entered on some paths). Non-isolated `@unchecked
/// Sendable` so the ARKit delegate callbacks and the collector actor can
/// both touch it without tripping Swift 6 strict-concurrency isolation.
final class CaptureGate: @unchecked Sendable {
    private let lock = os_unfair_lock_t.allocate(capacity: 1)
    /// Named `latched`, not `open`: a stored `open` collides with the
    /// `open()` method below and Swift rejects the redeclaration.
    private var latched = false

    init() {
        lock.initialize(to: os_unfair_lock())
    }

    deinit {
        lock.deinitialize(count: 1)
    }

    func open() {
        os_unfair_lock_lock(lock)
        latched = true
        os_unfair_lock_unlock(lock)
    }

    /// Idempotent; returns whether this call actually flipped it closed.
    @discardableResult
    func close() -> Bool {
        os_unfair_lock_lock(lock)
        defer { os_unfair_lock_unlock(lock) }
        guard latched else { return false }
        latched = false
        return true
    }

    var isOpen: Bool {
        os_unfair_lock_lock(lock)
        defer { os_unfair_lock_unlock(lock) }
        return latched
    }
}

// MARK: - Frame throttle

/// Minimum-interval gate for per-frame unprojection. ARKit delivers up to
/// 60 frames/s, but unprojecting every one on the delegate queue starves
/// tracking before the coalescing slot ever gets a chance to help. 30 Hz
/// (15 Hz in battery-saver mode) still over-samples a walking pace by an
/// order of magnitude. Thread-safe like `CaptureGate`: `processFrame` runs
/// on ARKit's delegate queue while the interval is set from the main actor.
final class CaptureFrameThrottle: @unchecked Sendable {
    private let lock = NSLock()
    private var minInterval: TimeInterval
    private var lastAccepted: TimeInterval?

    init(minInterval: TimeInterval = 1.0 / 30.0) {
        self.minInterval = minInterval
    }

    func setInterval(_ interval: TimeInterval) {
        lock.lock()
        minInterval = interval
        lastAccepted = nil
        lock.unlock()
    }

    func reset() {
        lock.lock()
        lastAccepted = nil
        lock.unlock()
    }

    /// True when `now` (monotonic, e.g. `ProcessInfo.processInfo.systemUptime`)
    /// is at least the interval past the last accepted frame.
    func shouldProcess(now: TimeInterval) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let last = lastAccepted else {
            lastAccepted = now
            return true
        }
        guard now - last >= minInterval else { return false }
        lastAccepted = now
        return true
    }
}

// MARK: - Coalescing frame slot (audit §C2)

/// Bounded hand-off between the ARSession delegate queue and the serial
/// collector.
///
/// The pre-audit pipeline spawned an unstructured `Task` per frame — ~60
/// allocations a second, no cancellation handle, and no backpressure, so a
/// slow collector grew an unbounded queue of pending appends. Frames are
/// interchangeable for a point cloud, so when the collector is behind the
/// newest frame simply REPLACES the pending one: bounded memory, bounded
/// latency, and dropping the oldest frame costs coverage density, never
/// correctness. The collector additionally re-checks `CaptureGate` inside
/// `add` (audit §C2's in-flight-Task race).
final class CoalescingFrameSlot: @unchecked Sendable {
    private let lock = NSLock()
    private var pending: [SIMD3<Float>]?
    private var pendingCameraDistance: Float?

    func replace(with points: [SIMD3<Float>], cameraDistance: Float? = nil) {
        lock.lock()
        pending = points
        pendingCameraDistance = cameraDistance
        lock.unlock()
    }

    /// Take the newest pending batch, if any.
    func take() -> [SIMD3<Float>]? {
        lock.lock()
        defer { lock.unlock() }
        let next = pending
        pending = nil
        pendingCameraDistance = nil
        return next
    }

    /// Take the newest batch together with its estimated surface distance.
    /// The pump uses this form so the distance and points stay paired.
    func takeWithDistance() -> (points: [SIMD3<Float>], cameraDistance: Float?)? {
        lock.lock()
        defer { lock.unlock() }
        guard let next = pending else { return nil }
        let distance = pendingCameraDistance
        pending = nil
        pendingCameraDistance = nil
        return (next, distance)
    }
}

/// A throttled snapshot for the provisional live preview. `totalCount` is the
/// full accumulator count; `points` is the snapshot used to build the mesh.
struct LivePreviewSnapshot: Sendable {
    let points: [SIMD3<Float>]
    let totalCount: Int
    let cameraDistance: Float?
    let fill: Double
    let isFull: Bool
}

// MARK: - Collector

/// Serializes the per-frame world-space point append.
///
/// A `Task`-per-frame pipeline races: two frames' appends can interleave and
/// produce a torn count, or a stop-triggered `Task` can read `points` while
/// another is mid-append. Routing every append through one actor makes the
/// accumulator single-writer by construction, and its `isFull` latch is the
/// one place the point budget is enforced.
///
/// 2026-12-17 audit remediation:
/// - §A1: `defaultMaxPoints` raised 30k → 300k (30k filled in under a second
///   of walking at the default stride, so a scan could never cover a
///   garden), plus optional voxel dedup so re-walked ground doesn't re-append
///   the same surface (§F4).
/// - §C2: the optional `gate` is re-checked INSIDE `add`, on the actor's
///   executor — an append that begins after `stopCapture` closed the gate is
///   dropped, and one already executing completes before the drain (actor
///   serialization), so nothing can land in the collector after the cloud is
///   published.
actor PointCloudCollector {
    /// Hard cap on stored points so ARKit can't balloon memory mid-scan.
    /// Raised from 30 000 (audit §A1): at the default stride a full depth
    /// frame contributes ~1 000 points, so 30k filled in under a second of
    /// walking. 300k ≈ 3.6 MB of `SIMD3<Float>` — with voxel dedup below,
    /// minutes of continuous walking on a full LiDAR device, long enough to
    /// cover a garden.
    static let defaultMaxPoints = 300_000
    /// Voxel edge (meters) for spatial dedup (audit §A1/§F4): at most one
    /// point per ~5 cm cell survives, so walking back over already-scanned
    /// ground doesn't re-append the same surface and the cap fills with
    /// coverage, not duplicates. 0 disables dedup.
    static let defaultVoxelCellSize: Float = 0.05
    /// Throttles `onProgress` to at most one call per interval. The collector
    /// is an actor; calling the handler directly would run it on the actor
    /// executor, so `LiDARScanner` hands over a `@MainActor`-hop wrapper
    /// instead.
    static let defaultPublishInterval: TimeInterval = 0.25
    /// Live mesh construction is deliberately slower than the progress bar:
    /// one snapshot per second avoids rebuilding SceneKit geometry every frame.
    static let defaultLivePreviewInterval: TimeInterval = 1.0
    /// The provisional mesh uses a bounded, evenly strided sample. The final
    /// drain and persisted scan still use the complete accumulator.
    static let maxLivePreviewPoints = 20000

    private(set) var points: [SIMD3<Float>] = []
    private(set) var isFull = false
    private(set) var currentCameraDistance: Float?

    private let maxPoints: Int
    private let publishInterval: TimeInterval
    private let livePreviewInterval: TimeInterval
    private let voxelCellSize: Float
    /// Occupied voxel cells for dedup — touched only on the actor's executor,
    /// so no extra locking is needed.
    private var seenVoxels: Set<VoxelCell> = []
    /// Capture latch, re-checked inside `add` (audit §C2).
    private let gate: CaptureGate?
    private var lastPublish: TimeInterval = 0
    private var lastLivePreviewPublish: TimeInterval = 0

    var onProgress: (@Sendable (Double, Bool) -> Void)?
    var onLivePreview: (@Sendable (LivePreviewSnapshot) -> Void)?

    init(maxPoints: Int = PointCloudCollector.defaultMaxPoints,
         publishInterval: TimeInterval = PointCloudCollector.defaultPublishInterval,
         voxelCellSize: Float = 0,
         gate: CaptureGate? = nil,
         livePreviewInterval: TimeInterval = PointCloudCollector.defaultLivePreviewInterval)
    {
        self.maxPoints = maxPoints
        self.publishInterval = publishInterval
        self.livePreviewInterval = livePreviewInterval
        self.voxelCellSize = voxelCellSize
        self.gate = gate
    }

    /// Wire up the progress callback. Must be called before the first `add`
    /// so a fresh scan starts from zero, not from a stale fraction.
    func setProgressHandler(_ handler: (@Sendable (Double, Bool) -> Void)?) {
        onProgress = handler
    }

    /// Wire up the provisional mesh/distance snapshot callback.
    func setLivePreviewHandler(_ handler: (@Sendable (LivePreviewSnapshot) -> Void)?) {
        onLivePreview = handler
    }

    /// Append one frame's world-space points. Honors `isFull` and the capture
    /// gate, then throttles the progress and live-preview publishes.
    func add(_ batch: [SIMD3<Float>], cameraDistance: Float? = nil) {
        guard !batch.isEmpty else { return }
        guard !isFull else { return }
        // Gate re-checked INSIDE the actor (audit §C2): an append that
        // starts after `stopCapture` closed the gate is dropped; one already
        // executing completes before the drain, so no point can land in the
        // collector after the cloud is published.
        if let gate, !gate.isOpen { return }
        var appendedAny = false
        for p in batch {
            guard p.x.isFinite, p.y.isFinite, p.z.isFinite else { continue }
            guard points.count < maxPoints else { break }
            if voxelCellSize > 0 {
                // A nil cell (non-finite edge / out-of-Int32-range coordinate)
                // must not collapse every bad point into cell 0 — skip it.
                guard let cell = VoxelCell(p, edge: voxelCellSize),
                      !seenVoxels.contains(cell) else { continue }
                seenVoxels.insert(cell)
            }
            points.append(p)
            appendedAny = true
        }
        // Only record the distance when the batch actually contributed —
        // an all-duplicate/all-invalid frame shouldn't move the film's
        // readout to a surface that wasn't captured.
        if appendedAny { currentCameraDistance = cameraDistance }

        if points.count >= maxPoints {
            isFull = true
            publish(force: true)
        } else {
            publish(force: false)
        }
    }

    /// Reset for a fresh scan, clearing every latch. Called by `startCapture`.
    func reset() {
        points.removeAll(keepingCapacity: true)
        isFull = false
        seenVoxels.removeAll(keepingCapacity: false)
        currentCameraDistance = nil
        lastPublish = 0
        lastLivePreviewPublish = 0
    }

    /// Return the accumulated points and clear — the stop-capture handoff.
    func drain() -> [SIMD3<Float>] {
        defer { reset() }
        return points
    }

    /// Fill fraction (0...1) of the point budget.
    var fillFraction: Double {
        guard maxPoints > 0 else { return 0 }
        return min(1.0, Double(points.count) / Double(maxPoints))
    }

    /// Evenly-strided sample of at most `max` points for the provisional
    /// live mesh. The step is `ceil(count / max)`, not floor division — the
    /// old `points.count / max` returned step 1 for counts just above the
    /// cap, handing back *more* than `max` points (and the mesh build
    /// that was supposed to stay cheap). Pure and testable.
    static func sampleForLivePreview(_ points: [SIMD3<Float>], max limit: Int) -> [SIMD3<Float>] {
        guard limit > 0, points.count > limit else { return points }
        let step = Swift.max(1, Int((Double(points.count) / Double(limit)).rounded(.up)))
        var sampled: [SIMD3<Float>] = []
        sampled.reserveCapacity((points.count + step - 1) / step)
        for index in Swift.stride(from: 0, to: points.count, by: step) {
            sampled.append(points[index])
        }
        return sampled
    }

    private func publish(force: Bool) {
        let now = ProcessInfo.processInfo.systemUptime
        if force || (now - lastPublish) >= publishInterval {
            lastPublish = now
            onProgress?(fillFraction, isFull)
        }
        if force || (now - lastLivePreviewPublish) >= livePreviewInterval {
            lastLivePreviewPublish = now
            let previewPoints = Self.sampleForLivePreview(points, max: Self.maxLivePreviewPoints)
            onLivePreview?(LivePreviewSnapshot(
                points: previewPoints,
                totalCount: points.count,
                cameraDistance: currentCameraDistance,
                fill: fillFraction,
                isFull: isFull
            ))
        }
    }
}

// MARK: - Voxel cell

/// Quantized voxel key: at most one point per `edge`-meter cube (audit §F4).
/// First point seen in a cell wins, so re-walked ground doesn't re-append the
/// same surface and the point budget fills with coverage instead of
/// duplicates.
struct VoxelCell: Hashable {
    let x: Int32
    let y: Int32
    let z: Int32

    /// Failable: returns nil for a non-positive/non-finite edge or a
    /// coordinate outside safe Int32 range, instead of collapsing every
    /// such point into the (0, 0, 0) cell where they'd silently dedup
    /// each other away.
    init?(_ p: SIMD3<Float>, edge: Float) {
        guard edge.isFinite, edge > 0,
              let x = Self.quantized(p.x, edge),
              let y = Self.quantized(p.y, edge),
              let z = Self.quantized(p.z, edge) else { return nil }
        self.x = x
        self.y = y
        self.z = z
    }

    /// Nearest-cell quantization. Garden-scale scans stay many orders of
    /// magnitude inside Int32 at 5 cm (±107 000 km); the guard is belt and
    /// suspenders so a pathological input can never trap the conversion.
    private static func quantized(_ v: Float, _ edge: Float) -> Int32? {
        guard v.isFinite else { return nil }
        let r = (v / edge).rounded()
        guard r.isFinite, abs(r) <= 2_000_000_000 else { return nil }
        return Int32(r)
    }
}

// MARK: - Depth unprojection

/// Turns a scene-depth `CVPixelBuffer` into world-space points using the
/// camera's projection matrix (the ARKit `unprojectPoint` math, hand-rolled
/// so it stays unit-testable without an `ARFrame`).
enum DepthUnprojection {
    /// Depth plausibility window in meters. LiDAR depth beyond ~6 m is
    /// mostly noise and stereo depth degrades faster still, but the buffer
    /// can legitimately report a distant fence/house — 25 m keeps real
    /// surfaces while rejecting sentinel values. Named so the window is a
    /// single decision, not two magic numbers buried in the pixel loop.
    static let minDepthMeters: Float = 0.001
    static let maxDepthMeters: Float = 25
    /// Per-frame point budget: a full frame at stride 1 is ~500k pixels;
    /// unprojecting all of them on the delegate queue starves tracking.
    /// 1024/frame still fills the 300k budget in ~5 minutes of walking.
    static let targetPointsPerFrame = 1024
    /// Cap on the distance samples used for the film's median readout —
    /// sorting a whole frame's distances every frame was pure overhead for
    /// a display number.
    static let medianSampleLimit = 512

    /// Pixel stride for a `width × height` buffer aiming at `targetPoints`
    /// samples, uniform on both axes so the frame's aspect ratio (and the
    /// unprojection's NDC mapping) is preserved.
    static func sampleStride(width: Int, height: Int, targetPoints: Int = targetPointsPerFrame) -> (x: Int, y: Int) {
        guard width > 0, height > 0, targetPoints > 0 else { return (1, 1) }
        let step = max(1, Int((Double(width * height) / Double(targetPoints)).squareRoot().rounded(.up)))
        return (step, step)
    }

    /// Only `normal` tracking produces trustworthy world coordinates;
    /// limited/relocalizing/initializing frames place points in a world
    /// that hasn't settled yet, poisoning the cloud before RANSAC sees it.
    static func isUsableTrackingState(_ state: ARCamera.TrackingState) -> Bool {
        state == .normal
    }

    /// Estimated distance from the camera to the sampled surfaces. The median
    /// is less sensitive to a few nearby walls or outliers than a single
    /// depth sample, and gives the capture film a useful live readout.
    static func medianCameraDistance(
        points: [SIMD3<Float>],
        cameraTransform: simd_float4x4
    ) -> Float? {
        let translation = cameraTransform.columns.3
        guard translation.x.isFinite, translation.y.isFinite,
              translation.z.isFinite, translation.w.isFinite else { return nil }
        let camera = SIMD3<Float>(translation.x, translation.y, translation.z)
        // Evenly-spaced sample when the frame is large — a median over
        // ≤512 samples reads the same to the film's one-decimal display.
        let step = points.count > medianSampleLimit
            ? max(1, Int((Double(points.count) / Double(medianSampleLimit)).rounded(.up))) : 1
        let distances = Swift.stride(from: 0, to: points.count, by: step)
            .map { simd_distance(points[$0], camera) }
            .filter(\.isFinite)
            .sorted()
        guard !distances.isEmpty else { return nil }
        return distances[distances.count / 2]
    }

    /// Unproject depth pixels into world coordinates.
    ///
    /// `cameraTransform` is `frame.camera.transform` — the camera-to-world
    /// matrix — applied AFTER building the camera-space point, matching
    /// `ARCamera.unprojectPoint`.
    ///
    /// Stride sampling: when the buffer is wider than `width`, only every
    /// `stride`-th pixel is read to keep the per-frame point count bounded.
    ///
    /// 2026-12-17 audit remediation (§C3): the base address is now read under
    /// `CVPixelBufferLockBaseAddress(.readOnly)` (as ARKit's own samples do),
    /// the pixel format is guarded instead of assumed, and the row stride is
    /// derived from `MemoryLayout<Float>` rather than a hard-coded 4 bytes.
    static func worldPoints(depthMap: CVPixelBuffer,
                            projectionMatrix: simd_float4x4,
                            cameraTransform: simd_float4x4,
                            confidenceMap: CVPixelBuffer? = nil) -> [SIMD3<Float>]
    {
        // Depth is 32-bit float meters; fail loudly (empty batch) on a format
        // change rather than reading garbage. 'fdep' is what ARKit scene
        // depth delivers; 'L00f' is the bare 32-bit-float layout the unit
        // tests synthesize (the 'fdep' + IOSurface combination fails to
        // allocate on the iOS 27 simulator — audit §B1).
        func columnsFinite(_ m: simd_float4x4) -> Bool {
            [m.columns.0, m.columns.1, m.columns.2, m.columns.3]
                .allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite && $0.w.isFinite }
        }
        guard columnsFinite(projectionMatrix), columnsFinite(cameraTransform) else { return [] }
        let inverseProjection = projectionMatrix.inverse
        guard columnsFinite(inverseProjection) else { return [] }
        let format = CVPixelBufferGetPixelFormatType(depthMap)
        guard format == kCVPixelFormatType_DepthFloat32
            || format == kCVPixelFormatType_OneComponent32Float else { return [] }

        let width = CVPixelBufferGetWidth(depthMap)
        let height = CVPixelBufferGetHeight(depthMap)

        // Lock read-only around the pixel access (audit §C3). Install the
        // unlock defer immediately after a successful lock so a missing base
        // address cannot leave the buffer locked.
        guard CVPixelBufferLockBaseAddress(depthMap, .readOnly) == kCVReturnSuccess else { return [] }
        defer { CVPixelBufferUnlockBaseAddress(depthMap, .readOnly) }
        // Depth confidence (CVDepthMapConfidence: 0 = low, 1 = medium,
        // 2 = high): low-confidence pixels are the stereo/LiDAR guesses at
        // glass, dark surfaces and grazing angles. Drop only the `0` tier —
        // medium is usable and still common on textured ground. A
        // confidence buffer in an unexpected format is ignored (all usable)
        // rather than discarding the frame.
        // UnsafeMutablePointer: CVPixelBufferGetBaseAddress returns a mutable
        // raw pointer; assigning it (via assumingMemoryBound) to an
        // UnsafePointer was a type error this toolchain reports only as a
        // compiler crash ("failed to produce diagnostic"). Read-only use
        // below, so the wider type changes nothing behaviorally.
        var confidencePtr: UnsafeMutablePointer<UInt8>?
        var confidenceRowBytes = 0
        if let confidenceMap, CVPixelBufferGetPixelFormatType(confidenceMap) == kCVPixelFormatType_OneComponent8,
           CVPixelBufferLockBaseAddress(confidenceMap, .readOnly) == kCVReturnSuccess
        {
            defer { CVPixelBufferUnlockBaseAddress(confidenceMap, .readOnly) }
            confidencePtr = CVPixelBufferGetBaseAddress(confidenceMap)?.assumingMemoryBound(to: UInt8.self)
            confidenceRowBytes = CVPixelBufferGetBytesPerRow(confidenceMap)
        }
        guard let base = CVPixelBufferGetBaseAddress(depthMap) else { return [] }

        let rowFloats = CVPixelBufferGetBytesPerRow(depthMap) / MemoryLayout<Float>.size
        guard width > 0, height > 0, rowFloats >= width else { return [] }

        let basePtr = base.assumingMemoryBound(to: Float.self)

        // Pixel-center NDC needs at least a 2×2 buffer; a 1-pixel axis has
        // no well-defined `x / (width - 1)`.
        guard width > 1, height > 1 else { return [] }

        // Stride sampling — keep the per-frame point count bounded.
        // `stepX`/`stepY`, not `stride`: a local named `stride` shadows the
        // standard-library `stride(from:to:by:)` and the loops below then try
        // to *call* an Int.
        let (stepX, stepY) = Self.sampleStride(width: width, height: height)

        var worldPoints: [SIMD3<Float>] = []
        worldPoints.reserveCapacity((width / stepX) * (height / stepY))

        for y in Swift.stride(from: 0, to: height, by: stepY) {
            for x in Swift.stride(from: 0, to: width, by: stepX) {
                if let confidencePtr, x < confidenceRowBytes, confidencePtr[y * confidenceRowBytes + x] == 0 {
                    continue // low-confidence depth: a guess, not a measurement
                }
                let z = basePtr[y * rowFloats + x]
                guard z.isFinite, z > Self.minDepthMeters, z < Self.maxDepthMeters else { continue }

                // Normalized device coords (ARKit depth: [0,1] over the full frame).
                let nx = Float(x) / Float(width - 1)
                let ny = Float(y) / Float(height - 1)

                // Unproject the pixel's ray through the projection matrix,
                // then rescale it to the measured depth.
                //
                // The previous code built a clip vector of
                // `((2nx−1)·z, (1−2ny)·z, −z, −1)` and divided by w. That
                // only looks plausible under an identity projection matrix
                // (the only matrix the tests used) — with a real
                // perspective matrix it returned z ≈ 0.2 m for a 2 m depth
                // and flipped/scales x and y at the frame corners, so every
                // on-device cloud was scrambled before RANSAC ever saw it.
                // The correct route: unproject NDC (x, y) at any depth
                // (here the far plane, clip z = 1) to get a camera-space
                // point on the pixel's ray, then scale that point so its
                // forward distance (−z, ARKit camera space) equals the
                // measured depth. This is independent of near/far.
                let clip = SIMD4<Float>(2 * nx - 1, 1 - 2 * ny, 1, 1)
                let farPoint = inverseProjection * clip
                guard farPoint.x.isFinite, farPoint.y.isFinite,
                      farPoint.z.isFinite, farPoint.w.isFinite,
                      abs(farPoint.w) > 0.0001 else { continue }
                let farCamera = SIMD3<Float>(farPoint.x / farPoint.w,
                                             farPoint.y / farPoint.w,
                                             farPoint.z / farPoint.w)
                // Forward is −z in camera space (ARKit/OpenGL convention),
                // so the scale that puts the ray at forward distance `z`
                // is `z / -farCamera.z`. A zero forward component means
                // the projection maps the pixel to infinity — skip it.
                // (The identity matrix in the unit tests has +z forward;
                // the same formula still lands the point at −z, which is
                // why the distance-based identity tests are unaffected.)
                guard farCamera.x.isFinite, farCamera.y.isFinite,
                      farCamera.z.isFinite, abs(farCamera.z) > 0.0001 else { continue }
                let cameraSpace = farCamera * (z / -farCamera.z)

                // Transform to world space.
                let worldPoint = cameraTransform * SIMD4<Float>(cameraSpace, 1)
                let wp = SIMD3<Float>(worldPoint.x, worldPoint.y, worldPoint.z)
                guard wp.x.isFinite, wp.y.isFinite, wp.z.isFinite else { continue }

                worldPoints.append(wp)
            }
        }

        return worldPoints
    }
}

// MARK: - ARSession forwarder

/// Nonisolated forwarder for `ARSession` callbacks.
///
/// `@Observable` isolates `LiDARScanner` to the main actor; storing a closure
/// that touches it in a plain `let` would capture a non-Sendable value
/// across isolation. `@ObservationIgnored` excludes the property from
/// observation, and this `@unchecked Sendable` box — holding only a
/// `@Sendable` closure — lets the ARKit delegate queue reach the main actor
/// without tripping strict concurrency.
///
/// 2026-12-17 audit remediation:
/// - §A3: every callback is FORWARDED to `chainedDelegate` — the session
///   delegate that existed before capture took over (RealityKit's `ARView`
///   manages its own session delegate for rendering) — so the viewfinder
///   keeps working while we capture, instead of the two owners fighting over
///   the session. The scanner restores it on stop/cancel.
/// - §A4: `session(_:didFailWithError:)` is now implemented. It wasn't
///   before, so a denied camera permission or a dead session left the UI
///   stuck on "Scanning…" forever with zero points.
final class LiDARSessionForwarder: NSObject, ARSessionDelegate {
    private let onFrame: @Sendable (ARFrame) -> Void
    private let onFailure: (@Sendable (Error) -> Void)?

    /// The session delegate that existed before capture took over (audit
    /// §A3). Weak: it's owned by `ARView`/the session, not by us.
    weak var chainedDelegate: ARSessionDelegate?

    init(onFrame: @escaping @Sendable (ARFrame) -> Void,
         onFailure: (@Sendable (Error) -> Void)? = nil)
    {
        self.onFrame = onFrame
        self.onFailure = onFailure
        super.init()
    }

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        onFrame(frame)
        chainedDelegate?.session?(session, didUpdate: frame)
    }

    /// ARKit reports camera/tracking failures here (audit §A4).
    func session(_ session: ARSession, didFailWithError error: Error) {
        onFailure?(error)
        chainedDelegate?.session?(session, didFailWithError: error)
    }

    func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
        chainedDelegate?.session?(session, didAdd: anchors)
    }

    func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
        chainedDelegate?.session?(session, didUpdate: anchors)
    }

    func session(_ session: ARSession, didRemove anchors: [ARAnchor]) {
        chainedDelegate?.session?(session, didRemove: anchors)
    }

    func sessionWasInterrupted(_ session: ARSession) {
        chainedDelegate?.sessionWasInterrupted?(session)
    }

    func sessionInterruptionEnded(_ session: ARSession) {
        chainedDelegate?.sessionInterruptionEnded?(session)
    }
}
