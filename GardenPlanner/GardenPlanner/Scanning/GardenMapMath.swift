import CoreLocation
import Foundation
import simd

// MARK: - Map math (audit §9.4 split — "capture vs. map math")

//
// Everything between "a cloud of world-space points" and "a 2D garden map":
// RANSAC ground extraction, least-squares plane fit, top-down projection,
// convex-hull boundary, the height grid, and the one-shot pipeline that
// chains them (`GardenMapPipeline`). These are pure functions on value
// types — no ARKit session, no published state — so each step is
// unit-testable on any simulator (see `GardenMapMathTests`). `LiDARScanner`
// orchestrates a capture and publishes results; this file only computes.
//
// 2026-12-17 audit remediation (§A2/§C1/§C4/§E3):
// - ONE `GroundProjector` basis is shared by projection, boundary, and
//   heightmap. The heightmap used to bucket raw world (x, y) — y is
//   *elevation* — against a hull living in projected coordinates, so the
//   grid was scrambled (audit §A2).
// - `GardenMapBuilder` speaks `[SIMD2<Double>]` end to end (no per-point
//   heap-allocated arrays), and the hull sort compares with a cross product
//   instead of two `atan2` calls (audit §C1).
// - `GardenMap.bounds` / `approximateArea` are computed once at construction
//   instead of re-scanning the hull on every access (audit §C4).
// - RANSAC samples three *distinct* points; the hull anchor is a `guard
//   let`, not a force unwrap (audit §C4/§E3).

// MARK: - Value types

/// An oriented plane: unit normal + distance from the origin
/// (plane equation: dot(normal, p) + distance = 0).
struct Plane: Sendable {
    let normal: simd_float3
    let distance: Float
}

/// The processed output of a scan: 2D boundary + height grid + the ground
/// frame it was measured in.
struct GardenMap: Sendable {
    let boundary: [[Double]] // convex hull in 2D (projected ground coords)
    let heightmap: [Float] // grid of heights (row-major)
    let groundPlane: Plane
    /// Ground orientation in world/north coordinates (nil when unavailable).
    var orientation: GroundOrientation?
    let scanDuration: TimeInterval
    /// Heightmap resolution (mesh-detail feature 2026-12-17): the grid is no
    /// longer a fixed 64×64 — `gridCols × gridRows` cells of `cellSize`
    /// meters are chosen from the user's `ScanDetail` selection and clamped
    /// to `GardenMapBuilder.maxGridSamples`. Persisted with the scan so the
    /// mesh can be rebuilt anywhere.
    let gridCols: Int
    let gridRows: Int
    let cellSize: Double
    /// The 3D surface mesh built from the heightmap (nil when there was no
    /// usable data). Derived data — rebuilt on demand via `Scan.buildMesh()`.
    let mesh: ScanMesh?
    /// Axis-aligned bounds of the boundary — computed ONCE at construction
    /// (audit §C4; previously re-scanned the hull on every access).
    let bounds: GridBounds
    /// Shoelace area of the boundary polygon — computed ONCE at construction
    /// (audit §C4; read by the save path and a UI string).
    let approximateArea: Double

    init(
        boundary: [[Double]],
        heightmap: [Float],
        groundPlane: Plane,
        scanDuration: TimeInterval,
        gridCols: Int,
        gridRows: Int,
        cellSize: Double,
        mesh: ScanMesh? = nil,
        orientation: GroundOrientation? = nil
    ) {
        let validBoundary = Self.validBoundary(boundary)
        self.boundary = validBoundary
        self.heightmap = heightmap
        self.groundPlane = groundPlane
        self.scanDuration = scanDuration
        self.gridCols = gridCols
        self.gridRows = gridRows
        self.cellSize = cellSize
        self.mesh = mesh
        self.orientation = orientation
        self.bounds = GardenMap.computeBounds(validBoundary)
        self.approximateArea = GardenMap.computeArea(validBoundary)
    }

    private static func validBoundary(_ boundary: [[Double]]) -> [[Double]] {
        boundary.filter { $0.count >= 2 && $0[0].isFinite && $0[1].isFinite }
    }

    private static func computeBounds(_ boundary: [[Double]]) -> GridBounds {
        let boundary = Self.validBoundary(boundary)
        guard !boundary.isEmpty else { return (0, 0, 0, 0) }
        var minX: Double = .infinity, maxX: Double = -.infinity
        var minZ: Double = .infinity, maxZ: Double = -.infinity
        for p in boundary {
            minX = min(minX, p[0]); maxX = max(maxX, p[0])
            minZ = min(minZ, p[1]); maxZ = max(maxZ, p[1])
        }
        return (minX, maxX, minZ, maxZ)
    }

    private static func computeArea(_ boundary: [[Double]]) -> Double {
        let boundary = Self.validBoundary(boundary)
        guard boundary.count >= 3 else { return 0 }
        var sum = 0.0
        for i in 0 ..< boundary.count {
            let j = (i + 1) % boundary.count
            sum += boundary[i][0] * boundary[j][1]
            sum -= boundary[j][0] * boundary[i][1]
        }
        return abs(sum) / 2.0
    }
}

enum ScanError: Error, LocalizedError {
    case noPointCloud
    case noGroundPlane
    case noBoundary

    var errorDescription: String? {
        switch self {
        case .noPointCloud: "No point cloud was captured. Walk around the garden and scan again."
        case .noGroundPlane: "No ground plane could be fitted — scan slower, closer to the ground, and cover more of the yard."
        case .noBoundary: "The scan did not enclose an area — walk a wider loop around the garden."
        }
    }
}

// MARK: - Ground-plane 2D frame

/// The top-down 2D coordinate frame on the fitted ground plane
/// (audit §A2/§C1).
///
/// `projectTo2D`, `computeBoundary`, and `computeHeightmap` must agree on
/// the same 2D coordinates. Before the audit fix the heightmap bucketed raw
/// world `(x, y)` — where `y` is *height above the ground* — against a
/// boundary hull that lived in projected coordinates, so every point landed
/// in a cell derived from its own elevation and the grid was scrambled.
/// One projector, used by every stage.
struct GroundProjector: Sendable {
    let right: SIMD3<Float>
    let forward: SIMD3<Float>
    let plane: Plane

    init(plane: Plane) {
        // Defensive: every consumer assumes a unit normal (heights, the
        // right/forward basis). A non-unit normal from a caller would
        // silently scale every projection, so normalize on the way in.
        let n = plane.normal
        let safeNormal = simd_length(n) > 1e-9 ? n / simd_length(n) : simd_float3(0, 1, 0)
        self.plane = Plane(normal: safeNormal, distance: plane.distance)
        let normal = safeNormal
        var r = simd_normalize(simd_cross(normal, simd_float3(1, 0, 0)))
        if simd_length(r) < 0.5 {
            // Degenerate: the normal is parallel to (1,0,0) — use (0,0,1).
            r = simd_normalize(simd_cross(normal, simd_float3(0, 0, 1)))
        }
        right = r
        forward = simd_cross(r, normal)
    }

    /// Height of a world point above the ground plane (meters; ≤ 0 = below).
    func height(of p: SIMD3<Float>) -> Double {
        Double(simd_dot(plane.normal, p) + plane.distance)
    }

    /// Top-down 2D coordinates of a world point on the plane.
    func project(_ p: SIMD3<Float>) -> SIMD2<Double> {
        // Project the point down onto the plane first.
        let proj = p + (-(simd_dot(plane.normal, p) + plane.distance) * plane.normal)
        return SIMD2<Double>(Double(simd_dot(right, proj)),
                             Double(simd_dot(forward, proj)))
    }
}

// MARK: - Builder

/// Pure map-construction pipeline, in the order `GardenMapPipeline.process`
/// runs it: ground → plane → projection → boundary → heightmap. Executed
/// off the main actor by `LiDARScanner.processToMap` (audit §C1).
enum GardenMapBuilder {
    // MARK: Ground plane (RANSAC)

    /// Deterministic RNG for seeded RANSAC (SplitMix64). Production calls
    /// pass no seed and use the system generator; tests pin a seed so a
    /// flaky cloud can't make the suite intermittently red.
    struct SeededRandom: RandomNumberGenerator {
        private var state: UInt64
        init(seed: UInt64) { state = seed }
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    /// Find the dominant ground plane (normal ≈ up) via RANSAC. Pass `seed`
    /// for a reproducible run (tests); nil uses the system generator.
    static func extractGroundPlane(points: [SIMD3<Float>], seed: UInt64? = nil) throws -> [SIMD3<Float>] {
        var rng: any RandomNumberGenerator = seed.map(SeededRandom.init(seed:)) ?? SystemRandomNumberGenerator()
        guard points.count >= 3 else {
            throw ScanError.noGroundPlane
        }

        // 200 iterations: when ground is only ~30% of the cloud (walls,
        // fences, foliage), the chance that a random triple is all-ground
        // is ~3%, so 60 iterations found no clean triple often enough to
        // fall back to "lowest 20%" — an edge of the yard on tilted ground.
        // Early-exit once a plane owns over half the cloud: it is the
        // dominant surface and further sampling cannot change the fit much.
        let iterations = 200
        let inlierThreshold: Float = 0.05 // 5 cm tolerance
        let up = simd_float3(0, 1, 0)
        let count = points.count

        var bestInliers: [SIMD3<Float>] = []
        var bestScore = 0

        for _ in 0 ..< iterations {
            // Sample three DISTINCT points (audit §C4 — drawing with
            // replacement could pick duplicates and waste an iteration on a
            // degenerate triple).
            guard let (i1, i2, i3) = Self.distinctTriple(in: count, using: &rng) else { break }
            let s1 = points[i1], s2 = points[i2], s3 = points[i3]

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
            if score > bestScore, alignment > 0.5 {
                bestInliers = inliers
                bestScore = score
                if bestScore > count / 2 { break }
            }
        }

        // Any up-facing plane with at least a triple is usable — the
        // least-squares fit that follows refines it. Only when no aligned
        // triple existed at all do we fall back to the lowest points.
        guard bestScore >= 3 else {
            #if DEBUG
                print("⚠ No confident ground plane; using lowest 20% of points")
            #endif
            let sorted = points.sorted { $0.y < $1.y }
            return Array(sorted.prefix(max(1, count / 5)))
        }

        return bestInliers
    }

    /// Three distinct indices in `0..<count` by rejection sampling
    /// (the caller guarantees count ≥ 3; the loops terminate with
    /// probability 1).
    private static func distinctTriple(in count: Int, using rng: inout any RandomNumberGenerator) -> (Int, Int, Int)? {
        guard count >= 3 else { return nil }
        let i1 = Int.random(in: 0 ..< count, using: &rng)
        var i2 = i1
        while i2 == i1 {
            i2 = Int.random(in: 0 ..< count, using: &rng)
        }
        var i3 = i2
        while i3 == i1 || i3 == i2 {
            i3 = Int.random(in: 0 ..< count, using: &rng)
        }
        return (i1, i2, i3)
    }

    /// Fit the ground plane through the inlier points — a true least-squares
    /// (PCA) fit, so tilted ground yields a tilted normal.
    static func fitGroundPlane(points: [SIMD3<Float>]) -> Plane {
        GroundOrientationService.fitPlane(points: points)
    }

    // MARK: 2D projection

    /// Project 3D points onto the ground plane (top-down). Returns pairs in
    /// the shared `GroundProjector` basis as `[SIMD2<Double>]` — one
    /// allocation for the whole cloud instead of one per point (audit §C1).
    static func projectTo2D(points: [SIMD3<Float>], groundPlane: Plane) -> [SIMD2<Double>] {
        let projector = GroundProjector(plane: groundPlane)
        var projected: [SIMD2<Double>] = []
        projected.reserveCapacity(points.count)
        for p in points {
            guard p.x.isFinite, p.y.isFinite, p.z.isFinite else { continue }
            projected.append(projector.project(p))
        }
        return projected
    }

    /// Douglas–Peucker simplification of a closed hull. A noisy ground
    /// edge can leave hundreds of near-collinear vertices, which bloat the
    /// synced blob and make the boundary editor unwieldy. Vertices that
    /// deviate from a straight chord by less than `tolerance` meters are
    /// dropped; the polygon is guaranteed to keep at least its 3 anchor
    /// vertices. Pure and testable.
    static func simplifyBoundary(_ hull: [SIMD2<Double>], tolerance: Double) -> [SIMD2<Double>] {
        guard hull.count > 3, tolerance.isFinite, tolerance > 0 else { return hull }
        let finite = hull.filter { $0.x.isFinite && $0.y.isFinite }
        guard finite.count > 3 else { return hull }

        func perpendicularDistance(_ point: SIMD2<Double>, from a: SIMD2<Double>, to b: SIMD2<Double>) -> Double {
            let dx = b.x - a.x, dy = b.y - a.y
            let lengthSquared = dx * dx + dy * dy
            guard lengthSquared > 0 else { return hypot(point.x - a.x, point.y - a.y) }
            return abs(dy * point.x - dx * point.y + b.x * a.y - b.y * a.x) / sqrt(lengthSquared)
        }

        // Treat the ring as a closed chain by repeating the first vertex
        // at the end, so the closing edge is simplified like every other.
        let ring = finite + [finite[0]]
        var keep = [Bool](repeating: false, count: ring.count)
        keep[0] = true
        keep[ring.count - 1] = true
        func simplify(_ start: Int, _ end: Int) {
            guard end - start > 1 else { return }
            var maxDistance = 0.0
            var maxIndex = start
            for i in (start + 1) ..< end {
                let d = perpendicularDistance(ring[i], from: ring[start], to: ring[end])
                if d > maxDistance { maxDistance = d; maxIndex = i }
            }
            if maxDistance > tolerance {
                keep[maxIndex] = true
                simplify(start, maxIndex)
                simplify(maxIndex, end)
            }
        }
        simplify(0, ring.count - 1)
        var kept = ring.enumerated().compactMap { keep[$0.offset] ? $0.element : nil }
        if kept.count > 1, kept.last == kept.first { kept.removeLast() } // closing duplicate
        return kept.count >= 3 ? kept : hull
    }

    // MARK: Boundary (convex hull, Graham scan)

    static func computeBoundary(points2D: [SIMD2<Double>]) -> [SIMD2<Double>] {
        // Deduplicate first: repeated samples (voxel-dedup leftovers) create
        // zero-length segments that the angular sort then has to absorb.
        let finitePoints = points2D.filter { $0.x.isFinite && $0.y.isFinite }
        var seen = Set<SIMD2<Double>>()
        let points2D = finitePoints.filter { seen.insert($0).inserted }
        guard points2D.count >= 3 else { return points2D }

        // Anchor: lowest (then leftmost) point — the deterministic start of
        // the angular sweep. `guard let` instead of a force unwrap
        // (audit §E3; the count check above already guarantees a winner).
        guard let origin = points2D.min(by: { p1, p2 in
            p1.y < p2.y || (p1.y == p2.y && p1.x < p2.x)
        }) else { return points2D }

        // Polar-angle sort around the anchor WITHOUT trigonometry (audit
        // §C1): a half-plane test plus a cross product replaces two `atan2`
        // calls per comparison (~900k trig calls at 30k points → plain
        // multiplies).
        let sorted = points2D.sorted { p1, p2 in
            let r1 = p1 - origin
            let r2 = p2 - origin
            // All relative y are ≥ 0 (the anchor is the lowest point), so
            // angles span [0°, 180°]; the y == 0 && x < 0 ray (180°) sorts
            // after everything else.
            let h1 = (r1.y == 0 && r1.x < 0) ? 1 : 0
            let h2 = (r2.y == 0 && r2.x < 0) ? 1 : 0
            if h1 != h2 { return h1 < h2 }
            let cross = r1.x * r2.y - r1.y * r2.x
            if cross != 0 { return cross > 0 } // counterclockwise (ascending angle) first
            return simd_length_squared(r1) < simd_length_squared(r2)
        }

        var hull: [SIMD2<Double>] = []
        hull.reserveCapacity(sorted.count)
        for p in sorted {
            while hull.count > 1 {
                let a = hull[hull.count - 2]
                let b = hull[hull.count - 1]
                let cross = (b.x - a.x) * (p.y - b.y) - (b.y - a.y) * (p.x - b.x)
                if cross <= 0 { hull.removeLast() } else { break }
            }
            hull.append(p)
        }
        return hull
    }

    // MARK: Heightmap

    /// CloudKit record budget for the heightmap (mesh-detail feature
    /// 2026-12-17): a grid larger than this is uniformly coarsened so the
    /// synced `geometryData` blob stays comfortably under the ~1 MB record
    /// limit even at the finest 1 cm selection. 150 000 Float samples ≈
    /// 600 KB packed (see `CloudKitGeometry`), plus boundary + metadata.
    static let maxGridSamples = 150_000

    /// Bucket points into a grid over the boundary's bounds at the requested
    /// `cellSize` precision, tracking the max height above the ground plane
    /// per cell. Returns a `HeightGrid` carrying the resolution metadata so
    /// the mesh builder and renderers never have to guess the layout.
    ///
    /// Points are projected through the SAME `GroundProjector` basis that
    /// produced `bounds` (audit §A2/§C1). The pre-audit code bucketed raw
    /// world `(x, y)` — the row index was *elevation* — against a hull in
    /// projected coordinates, so the grid was scrambled, not merely shifted.
    ///
    /// Resolution selection: the grid tries to honor `cellSize` exactly
    /// (`cols = ceil(width / cellSize) + 1` nodes). When that would exceed
    /// `maxGridSamples` cells — a large garden scanned at 1 cm — the cell
    /// size is scaled up until the budget fits, and the EFFECTIVE (coarser)
    /// cell size is reported back in `HeightGrid.cellSize`.
    static func computeHeightmap(
        points: [SIMD3<Float>],
        groundPlane: Plane,
        bounds: [SIMD2<Double>],
        cellSize: Double = ScanDetail.cm5.cellSize
    ) -> HeightGrid {
        func emptyGrid(_ requested: Double) -> HeightGrid {
            HeightGrid(heights: [], cols: 0, rows: 0, cellSize: requested, bounds: (0, 0, 0, 0))
        }
        guard cellSize.isFinite else { return emptyGrid(0) }
        let finiteBounds = bounds.filter { $0.x.isFinite && $0.y.isFinite }
        guard !finiteBounds.isEmpty else { return emptyGrid(cellSize) }

        var minX: Double = .infinity, maxX: Double = -.infinity
        var minZ: Double = .infinity, maxZ: Double = -.infinity
        for p in finiteBounds {
            minX = min(minX, p.x); maxX = max(maxX, p.x)
            minZ = min(minZ, p.y); maxZ = max(maxZ, p.y)
        }
        guard maxX > minX, maxZ > minZ else { return emptyGrid(cellSize) }

        let width = maxX - minX
        let depth = maxZ - minZ
        guard width.isFinite, depth.isFinite, width > 0, depth > 0 else {
            return emptyGrid(cellSize)
        }

        // Convert only after checking the floating-point node counts. This
        // avoids an Int trap on extreme bounds before the budget clamp runs.
        func dimensions(_ cell: Double) -> (Int, Int)? {
            let colNodes = ceil(width / cell) + 1
            let rowNodes = ceil(depth / cell) + 1
            guard colNodes.isFinite, rowNodes.isFinite,
                  colNodes < Double(Int.max), rowNodes < Double(Int.max) else { return nil }
            return (Int(colNodes), Int(rowNodes))
        }

        // Resolution selection with the CloudKit budget clamp.
        var effective = Swift.max(cellSize, 0.001) // floor: 1 mm cells are never useful
        guard let initial = dimensions(effective) else { return emptyGrid(effective) }
        var cols = initial.0
        var rows = initial.1
        let requestedSamples = Double(cols) * Double(rows)
        if requestedSamples > Double(maxGridSamples) {
            // Scale the cell size up by the area ratio, then nudge until the
            // ceil-rounding fits the budget (each +2% step shrinks the grid,
            // so this terminates quickly). Use Double for the product so an
            // extreme dimension cannot overflow Int.
            effective *= sqrt(requestedSamples / Double(maxGridSamples))
            repeat {
                guard let next = dimensions(effective) else { return emptyGrid(effective) }
                cols = next.0
                rows = next.1
                if Double(cols) * Double(rows) > Double(maxGridSamples) {
                    effective *= 1.02
                }
            } while Double(cols) * Double(rows) > Double(maxGridSamples)
        }
        cols = Swift.max(2, cols)
        rows = Swift.max(2, rows)
        guard effective.isFinite,
              Double(cols) * Double(rows) <= Double(maxGridSamples)
        else {
            return emptyGrid(effective)
        }
        let sampleCount = cols * rows

        let dx = width / Double(cols - 1)
        let dz = depth / Double(rows - 1)
        guard dx.isFinite, dz.isFinite, dx > 0, dz > 0 else {
            return emptyGrid(effective)
        }

        let projector = GroundProjector(plane: groundPlane)
        // Bucket points into grid cells, tracking the max height above the plane.
        var cells = Array(repeating: 0.0, count: sampleCount)
        for p in points {
            guard p.x.isFinite, p.y.isFinite, p.z.isFinite else { continue }
            let h = projector.height(of: p)
            guard h.isFinite, h > 0 else { continue }
            let q = projector.project(p)
            let gxValue = (q.x - minX) / dx
            let gzValue = (q.y - minZ) / dz
            // Check the floating-point indices before converting to Int;
            // malformed projections must not trap or index outside the grid.
            guard gxValue >= 0, gzValue >= 0,
                  gxValue < Double(cols), gzValue < Double(rows) else { continue }
            let gx = Int(gxValue)
            let gz = Int(gzValue)
            let idx = gz * cols + gx
            // `h` is already a Double (GroundProjector.height) — cells are
            // Doubles too; the Float conversion happens on the way out.
            cells[idx] = Swift.max(cells[idx], h)
        }

        return HeightGrid(
            heights: cells.map { Float($0) },
            cols: cols,
            rows: rows,
            cellSize: effective,
            bounds: (minX, maxX, minZ, maxZ)
        )
    }
}

// MARK: - One-shot pipeline (runs OFF the main actor — audit §C1)

/// The full point-cloud → map pipeline as a single Sendable call.
///
/// `LiDARScanner.processToMap` executes this in a detached task: RANSAC
/// (60 iterations × N distance computations), the hull sort, and the
/// projection over a full cloud (up to `PointCloudCollector.defaultMaxPoints`
/// = 300k points after the §A1 cap raise) is far too much work to run inline
/// on the main actor — the "Processing…" state only hides work if the UI can
/// actually redraw while it runs.
enum GardenMapPipeline {
    struct Result: Sendable {
        let plane: Plane
        let orientation: GroundOrientation
        /// Convex hull as `[x, z]` pairs — the persistence shape (see `Scan`).
        let boundary: [[Double]]
        /// Height grid + the resolution metadata (`cols`/`rows`/`cellSize`)
        /// needed to persist and rebuild it.
        let grid: HeightGrid
        /// The 3D surface mesh built from the grid (nil without usable data).
        let mesh: ScanMesh?
    }

    /// - Parameter detail: the user's mesh-detail selection (grid cell size,
    ///   10 cm … 1 cm). Auto-coarsened for areas that would exceed
    ///   `GardenMapBuilder.maxGridSamples`.
    static func process(points: [SIMD3<Float>],
                        hasNorthReference: Bool,
                        detail: ScanDetail = .cm5) throws -> Result
    {
        let groundPoints = try GardenMapBuilder.extractGroundPlane(points: points)
        #if DEBUG
            print("  ✓ Ground inliers: \(groundPoints.count) / \(points.count)")
        #endif

        let plane = GardenMapBuilder.fitGroundPlane(points: groundPoints)
        #if DEBUG
            print("  ✓ Ground plane normal \(plane.normal), offset \(plane.distance)")
        #endif

        // Orientation of the ground in true-north coordinates when the
        // session ran `.gravityAndHeading` (LiDAR path); tilt-only otherwise.
        let orientation = GroundOrientationService.orientation(plane: plane, hasNorthReference: hasNorthReference)
        #if DEBUG
            print(
                "  ✓ Ground orientation: tilt \(String(format: "%.1f", orientation.tiltDegrees))°, aspect \(orientation.aspectDegrees.map { String(format: "%.0f°", $0) } ?? "n/a") (north ref: \(hasNorthReference))"
            )
        #endif

        let projected = GardenMapBuilder.projectTo2D(points: groundPoints, groundPlane: plane)
        var boundary2D = GardenMapBuilder.computeBoundary(points2D: projected)
        guard boundary2D.count >= 3 else { throw ScanError.noBoundary }
        // Long noisy hulls (hundreds of near-collinear vertices) bloat the
        // synced blob and the boundary editor; simplify once the hull is
        // long, at half a cell so real corners survive.
        if boundary2D.count > 32 {
            boundary2D = GardenMapBuilder.simplifyBoundary(boundary2D, tolerance: max(0.05, detail.cellSize * 0.5))
        }
        let grid = GardenMapBuilder.computeHeightmap(
            points: points,
            groundPlane: plane,
            bounds: boundary2D,
            cellSize: detail.cellSize
        )
        let boundaryPairs = boundary2D.map { [$0.x, $0.y] }
        // Build the 3D mesh HERE, off the main actor, in the same detached
        // pass — triangulating up to 150k cells plus the hull clip test is
        // far too much work to run inline (audit §C1).
        let mesh = ScanMesh.build(
            heights: grid.heights,
            cols: grid.cols,
            rows: grid.rows,
            bounds: grid.bounds,
            boundary: boundaryPairs
        )
        #if DEBUG
            print("  ✓ Boundary: \(boundary2D.count) vertices · projected \(projected.count)")
            print(
                "  ✓ Heightmap \(grid.cols)×\(grid.rows) @ ~\(String(format: "%.1f", grid.cellSize * 100)) cm · \(grid.sampleCount) samples (requested \(detail.label))"
            )
            print("  ✓ Mesh: \(mesh?.triangleCount ?? 0) triangles / \(mesh?.vertexCount ?? 0) vertices")
        #endif

        return Result(
            plane: plane,
            orientation: orientation,
            boundary: boundaryPairs,
            grid: grid,
            mesh: mesh
        )
    }
}
