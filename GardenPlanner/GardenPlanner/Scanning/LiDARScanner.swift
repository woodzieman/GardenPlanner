import ARKit
import AVFoundation
import CoreLocation
import Foundation
import Observation
import simd

/// LiDAR / ARKit garden capture — session lifecycle + published state.
///
/// Builds a point cloud from the ARKit scene-depth buffer (LiDAR on Pro
/// devices, stereo elsewhere) while the user walks the garden, then hands
/// the cloud to `GardenMapPipeline` (GardenMapMath.swift) for 2D map
/// processing.
///
/// Capture pipeline (audit §3.2 + 2026-12-17 remediation): ARSession
/// delivers frames on its own delegate queue. `processFrame` — nonisolated —
/// unprojects each depth buffer right there with pure SIMD math
/// (`DepthUnprojection`) and stores the batch in a single-slot
/// `CoalescingFrameSlot`; one long-lived pump task drains that slot into
/// `PointCloudCollector`, a serial off-main accumulator with voxel
/// dedup (§A1/§F4). Only the collector's *throttled* progress snapshots hop
/// to the main actor, and the finished cloud is published once at stop.
/// The heavy one-shot processing runs in a detached task (§C1). The main
/// actor keeps session lifecycle and all published state; the per-frame
/// loop never runs on it.
///
/// Session ownership (§A3): capture takes over `ARSession`'s delegate but
/// CHAINS the previous delegate (RealityKit's `ARView` manages its own
/// session delegate for rendering) behind every callback, and restores it
/// on stop/cancel — the viewfinder keeps working while we capture.
///
/// Usage:
///   let scanner = LiDARScanner()
///   await scanner.startCapture()
///   // walk around the garden
///   await scanner.stopCapture()
///   let map = try await scanner.processToMap()
///
@MainActor
@Observable
final class LiDARScanner: NSObject {
    override init() {
        super.init()
    }

    // MARK: Published state

    var status: ScannerStatus = .idle
    /// Fill fraction of the point budget (0...1) — the ONLY meaning this
    /// carries (audit §A5: the old code overwrote it with elapsed/60 after
    /// capture, making the progress bar and the VoiceOver summary lie).
    var progress: Double = 0.0
    /// Published only once at the end of capture — avoids O(n) copy churn per frame.
    var pointCloud: [SIMD3<Float>] = []
    var heightmap: [Float] = []
    var groundPlane: Plane?
    /// Ground orientation (tilt + compass aspect) derived from the fitted
    /// plane during processing; nil until a scan is processed.
    var groundOrientation: GroundOrientation?
    var processedMap: GardenMap?
    /// Provisional mesh and distance information, updated from throttled
    /// collector snapshots while capture is running. The final processed map
    /// remains authoritative and is persisted separately.
    var liveMesh: ScanMesh?
    var livePointCount: Int = 0
    var currentCameraDistance: Float?

    /// For non-depth devices, store the manual map polygon instead.
    var manualMapPolygon: [[Double]] = []

    var hasLiDAR: Bool = false
    var isDepthAvailable: Bool = false

    /// True when capture was blocked because camera access is denied or
    /// restricted (audit §A4) — the UI offers an "Open Settings" recovery
    /// path instead of a silent dead end.
    var cameraPermissionDenied = false

    /// Battery saver: capture at a fixed low frame rate instead of the full
    /// sensor rate (the dominant battery cost). Point-cloud quality is
    /// unaffected — points accumulate over the walk and the depth buffer is
    /// already subsampled.
    var batterySaver = false

    /// User-selected mesh detail for scans (2026-12-17): the grid cell size
    /// the scan is bucketed at — 10 cm (fast) … 1 cm (maximum relief).
    /// Read at `startCapture` (voxel dedup resolution) and `processToMap`
    /// (grid resolution + mesh). Large areas auto-coarsen to fit the sync
    /// budget; the effective value comes back on `processedMap.cellSize`.
    var selectedDetail: ScanDetail = .cm5

    // MARK: Capture plumbing (not view state — @ObservationIgnored)

    var session: ARSession?
    /// The session delegate that existed before capture took over (audit
    /// §A3) — restored on stop/cancel so RealityKit's ARView gets its
    /// session back. Weak: the view/session owns it.
    @ObservationIgnored
    private weak var previousSessionDelegate: ARSessionDelegate?
    /// Retained for the lifetime of the AR session; the session holds it weakly.
    @ObservationIgnored
    private lazy var sessionDelegate = LiDARSessionForwarder(
        onFrame: { [weak self] frame in
            // Per-frame work runs on ARSession's delegate queue (audit §3.2);
            // `processFrame` is nonisolated and never hops to the main actor.
            self?.processFrame(frame)
        },
        onFailure: { [weak self] error in
            // Audit §A4: the pre-fix forwarder didn't implement
            // `session(_:didFailWithError:)`, so a denied camera permission
            // or a dead session left the UI on "Scanning…" forever.
            let message = error.localizedDescription
            Task { @MainActor in
                guard let self else { return }
                self.captureGate.close()
                guard self.status == .capturing || self.status == .paused
                    || self.status == .pointCloudFull else { return }
                self.status = .error(message: "AR session failed: \(message)")
                #if DEBUG
                    print("❌ AR session failure: \(message)")
                #endif
            }
        }
    )
    /// Serial off-main point accumulator with voxel dedup (audit §3.2, §A1,
    /// §F4), gate-aware so nothing appends after the cloud is published
    /// (§C2). Lazy so the gate can be injected.
    @ObservationIgnored
    private lazy var collector = PointCloudCollector(
        voxelCellSize: PointCloudCollector.defaultVoxelCellSize,
        gate: captureGate
    )
    /// Capture on/off latch, readable from the delegate queue without a hop.
    @ObservationIgnored
    private let captureGate = CaptureGate()
    /// Per-frame unprojection throttle (30 Hz, 15 Hz in battery-saver mode),
    /// consulted on the delegate queue before any SIMD work happens.
    @ObservationIgnored
    private let frameThrottle = CaptureFrameThrottle()
    /// Bounded per-frame hand-off (audit §C2): the newest frame replaces the
    /// pending one instead of spawning an unbounded `Task` per frame.
    @ObservationIgnored
    private let frameSlot = CoalescingFrameSlot()
    /// The single long-lived pump draining `frameSlot` into the collector.
    @ObservationIgnored
    private var pumpTask: Task<Void, Never>?
    /// One detached live-mesh request at a time; the generation prevents a
    /// cancelled request from publishing into a newer scan.
    @ObservationIgnored
    private var livePreviewTask: Task<ScanMesh?, Never>?
    @ObservationIgnored
    private var livePreviewGeneration: UInt64 = 0
    @ObservationIgnored
    private var scanStartTime: Date? = nil
    @ObservationIgnored
    private var lastConfig: ARWorldTrackingConfiguration?
    /// Cached CLLocationManager (audit §C4 — was re-created on every
    /// `processToMap` call).
    @ObservationIgnored
    private lazy var locationManager = CLLocationManager()

    // MARK: - Public API

    /// Start a new ARKit capture session. Call this before walking the garden.
    /// - Parameter arSession: Injectable session (the camera-preview view owns one);
    ///   defaults to a fresh `ARSession` when not supplied.
    @MainActor
    func startCapture(with arSession: ARSession? = nil) async {
        // Re-entrant start (double-tap, or a status change racing the
        // button) used to run the session twice and orphan the first pump.
        guard status != .capturing, status != .paused, status != .processing else { return }
        cameraPermissionDenied = false

        // Camera permission FIRST (audit §A4): a denied camera used to
        // produce a session that silently delivered zero frames — the UI
        // sat on "Scanning…" forever. Denied/restricted now surfaces a
        // recovery path via `cameraPermissionDenied`.
        guard await ensureCameraAccess() else {
            cameraPermissionDenied = true
            status =
                .error(message: "Camera access is off — allow Camera for this app in Settings, then start a new scan.")
            return
        }

        await checkCapabilities()
        resetLivePreview()

        // Fresh collector per scan: points from a cancelled scan must not
        // leak into the next one (the pre-§3.2 buffer survived cancellation).
        // Voxel dedup must never be COARSER than the selected detail grid,
        // or fine detail (1–2 cm) is destroyed before bucketing — a fixed
        // 5 cm voxel would flatten everything the user asked to resolve.
        collector = PointCloudCollector(
            voxelCellSize: Swift.min(
                PointCloudCollector.defaultVoxelCellSize,
                Float(selectedDetail.cellSize)
            ),
            gate: captureGate
        )
        // Throttled progress snapshots are the only per-frame path to the
        // main actor (audit §3.2).
        await collector.setProgressHandler { [weak self] fill, isFull in
            Task { @MainActor in
                guard let self else { return }
                self.progress = min(1.0, fill)
                if isFull, self.status == .capturing {
                    // Point cloud full — notify user and transition to processing.
                    self.status = .pointCloudFull
                }
            }
        }
        await collector.setLivePreviewHandler { [weak self] snapshot in
            Task { @MainActor in
                guard let self, self.captureGate.isOpen else { return }
                guard self.status == .capturing || self.status == .paused
                    || self.status == .pointCloudFull else { return }
                self.currentCameraDistance = snapshot.cameraDistance
                self.livePointCount = snapshot.totalCount
                self.publishLiveMesh(snapshot.points, detail: self.selectedDetail)
            }
        }
        captureGate.open()
        frameThrottle.setInterval(batterySaver ? 1.0 / 15.0 : 1.0 / 30.0)
        startCollectorPump()

        let config = makeConfig()

        let newSession = arSession ?? ARSession()
        // Single-owner handoff (audit §A3): remember whoever owned the
        // session (RealityKit's ARView manages its own delegate for
        // rendering), chain it behind our forwarder so the viewfinder keeps
        // working, and restore it on stop/cancel.
        if newSession.delegate !== sessionDelegate {
            previousSessionDelegate = newSession.delegate
            sessionDelegate.chainedDelegate = previousSessionDelegate
            newSession.delegate = sessionDelegate
        }
        newSession.run(config, options: [.resetTracking, .removeExistingAnchors])
        self.session = newSession
        self.lastConfig = config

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
        frameThrottle.setInterval(enabled ? 1.0 / 15.0 : 1.0 / 30.0)
        guard captureGate.isOpen, let session else { return }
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
    /// would leave a running sensor session draining battery. (The collector
    /// is reset at the next `startCapture`, so discarded points can never
    /// leak into a later scan.)
    @MainActor
    func cancelCapture() {
        guard captureGate.isOpen || status == .paused else { return }
        captureGate.close()
        resetLivePreview()
        stopCollectorPump()
        session?.pause()
        restoreSessionOwnership()
        status = .idle
    }

    /// Stop the capture session and kick off map post-processing.
    /// When the current scan started — `ScanCaptureView.saveScan` stamps
    /// the persisted `Scan` with this instead of the save time, so a scan
    /// that took a few minutes doesn't record as “just now”.
    var scanStartDate: Date? { scanStartTime }

    @MainActor
    func stopCapture() async {
        // Re-entrant stop (double-tap racing the state change) used to
        // drain an already-published cloud and overwrite `.ready` with a
        // spurious “No points captured” error.
        guard status == .capturing || status == .paused || status == .pointCloudFull else { return }
        captureGate.close()
        resetLivePreview()
        // Publish the buffered point cloud once at the end of capture —
        // drained serially from the collector (audit §3.2). The gate is
        // closed first and re-checked INSIDE the collector, so a pump
        // iteration already in flight either lands before this drain (actor
        // serialization) or is dropped — nothing can appear in the collector
        // after the cloud is published (audit §C2).
        pointCloud = await collector.drain()
        stopCollectorPump()

        session?.pause()
        restoreSessionOwnership()
        // `progress` keeps its fill-fraction meaning here (audit §A5) — the
        // old code overwrote it with elapsed/60, jumping the bar from 100%
        // to a couple of percent and making the VoiceOver summary false.

        if pointCloud.count < 3 {
            status =
                .error(message: "Only \(pointCloud.count) point(s) captured. Walk around the garden and scan again.")
        } else if !pointCloud.isEmpty {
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
    /// The math itself lives in `GardenMapBuilder` / `GardenMapPipeline`
    /// (GardenMapMath.swift, audit §9.4); the heavy one-shot pipeline runs
    /// OFF the main actor (audit §C1) — RANSAC + hull sort + projection over
    /// a full cloud is far too much work to run inline while the UI is
    /// trying to redraw the "Processing…" state. This method orchestrates
    /// and publishes.
    func processToMap() async throws -> GardenMap {
        guard !pointCloud.isEmpty else {
            throw ScanError.noPointCloud
        }

        #if DEBUG
            print("🔍 Processing \(pointCloud.count) points...")
        #endif

        let cloud = pointCloud
        // Decided here, on the main actor: `.gravityAndHeading` only carries
        // compass information when Location Services is allowed.
        let hasNorthReference = lastConfig?.worldAlignment == .gravityAndHeading && headingAlignmentAvailable
        let duration = scanDuration
        // The detail selection is snapshotted here so a mid-processing change
        // can't mix resolutions inside one scan.
        let detail = selectedDetail

        let result: GardenMapPipeline.Result = try await Task.detached(priority: .userInitiated) {
            try GardenMapPipeline.process(points: cloud, hasNorthReference: hasNorthReference, detail: detail)
        }.value

        // Publish on the main actor.
        groundPlane = result.plane
        groundOrientation = result.orientation
        heightmap = result.grid.heights

        let map = GardenMap(
            boundary: result.boundary,
            heightmap: result.grid.heights,
            groundPlane: result.plane,
            scanDuration: duration,
            gridCols: result.grid.cols,
            gridRows: result.grid.rows,
            cellSize: result.grid.cellSize,
            mesh: result.mesh,
            orientation: result.orientation
        )
        processedMap = map
        return map
    }

    // MARK: - Per-frame capture path (nonisolated — audit §3.2)

    /// Runs on ARSession's delegate queue, never on the main actor:
    /// unproject the depth buffer here (pure SIMD), then hand the batch to
    /// the bounded slot. UI state updates arrive only through the
    /// collector's throttled progress handler.
    private nonisolated func processFrame(_ frame: ARFrame) {
        guard captureGate.isOpen,
              DepthUnprojection.isUsableTrackingState(frame.camera.trackingState),
              frameThrottle.shouldProcess(now: ProcessInfo.processInfo.systemUptime),
              let depth = frame.sceneDepth else { return }
        let camera = frame.camera
        let points = DepthUnprojection.worldPoints(
            depthMap: depth.depthMap,
            projectionMatrix: camera.projectionMatrix,
            cameraTransform: camera.transform,
            confidenceMap: depth.confidenceMap
        )
        guard !points.isEmpty else { return }
        let cameraDistance = DepthUnprojection.medianCameraDistance(
            points: points,
            cameraTransform: camera.transform
        )
        // Bounded hand-off (audit §C2): replace the pending frame instead of
        // spawning a Task per frame. If the collector is behind, the oldest
        // pending frame is dropped — frames are interchangeable for a point
        // cloud, so that costs coverage density, never correctness.
        frameSlot.replace(with: points, cameraDistance: cameraDistance)
    }

    // MARK: - Private helpers

    /// Cancel and clear provisional preview state without touching the final
    /// processed map or point cloud.
    private func resetLivePreview() {
        livePreviewTask?.cancel()
        livePreviewGeneration += 1
        liveMesh = nil
        livePointCount = 0
        currentCameraDistance = nil
    }

    /// Build the provisional mesh off the main actor. A newer snapshot cancels
    /// the previous request; the generation check prevents stale publication.
    private func publishLiveMesh(_ points: [SIMD3<Float>], detail: ScanDetail) {
        livePreviewTask?.cancel()
        livePreviewGeneration += 1
        let generation = livePreviewGeneration
        let request = Task.detached(priority: .userInitiated) { [points, detail] in
            LiveScanMeshBuilder.build(points: points, detail: detail)
        }
        livePreviewTask = request
        Task { @MainActor in
            let result = await request.value
            guard generation == self.livePreviewGeneration else { return }
            self.liveMesh = result
        }
    }

    /// Request (or re-check) camera access before touching the session
    /// (audit §A4). Denied/restricted surfaces a recovery path via
    /// `cameraPermissionDenied`; it never blocks or crashes.
    private func ensureCameraAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .video)
        case .denied, .restricted:
            return false
        @unknown default:
            return false
        }
    }

    /// Start the single collector pump (audit §C2). One long-lived task
    /// drains the coalescing slot into the serial collector — no per-frame
    /// Task allocations, no unbounded queue. The collector re-checks the
    /// capture gate inside `add`, so appends that outlive a stop are
    /// dropped by construction.
    private func startCollectorPump() {
        pumpTask?.cancel()
        let collector = self.collector // resolves the lazy on the main actor
        let slot = self.frameSlot
        pumpTask = Task.detached(priority: .userInitiated) { [collector, slot] in
            while !Task.isCancelled {
                if let batch = slot.takeWithDistance() {
                    await collector.add(batch.points, cameraDistance: batch.cameraDistance)
                } else {
                    // Idle poll — frames arrive at ≤ 60 Hz; a 2 ms tick keeps
                    // hand-off latency under one frame at negligible cost.
                    try? await Task.sleep(nanoseconds: 2_000_000)
                }
            }
        }
    }

    private func stopCollectorPump() {
        pumpTask?.cancel()
        pumpTask = nil
    }

    /// Restore session ownership (audit §A3): hand the delegate back to
    /// whoever owned it before capture (e.g. RealityKit's ARView).
    private func restoreSessionOwnership() {
        guard let session else { return }
        if session.delegate === sessionDelegate {
            session.delegate = previousSessionDelegate
        }
    }

    private func checkCapabilities() async {
        isDepthAvailable = ARWorldTrackingConfiguration.supportsFrameSemantics([.sceneDepth])
        hasLiDAR = ARWorldTrackingConfiguration.isSupported && isDepthAvailable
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

    /// `.gravityAndHeading` alignment needs Location Services; when location
    /// is off or denied, ARKit silently degrades to gravity-only and the
    /// world's axes carry no compass information.
    private var headingAlignmentAvailable: Bool {
        guard CLLocationManager.locationServicesEnabled() else { return false }
        // Instance property (iOS 14+); the class method is deprecated.
        // The manager is cached now (audit §C4).
        let status = locationManager.authorizationStatus
        return status != .denied && status != .restricted
    }
}

// MARK: - Supporting types

enum ScannerStatus: Equatable {
    case idle
    case capturing
    case paused
    case pointCloudFull // max points reached; finishing scan
    case processing
    case ready
    case error(message: String)
}
