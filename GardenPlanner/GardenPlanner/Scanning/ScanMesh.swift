import Foundation
import simd
import SceneKit

// MARK: - Scan detail (mesh precision selection — 2026-12-17)
//
// "The scan should build a mesh; allow the user to select the finess of the
// detail, from 10 cm to 1 cm precision." This file adds the user-facing
// precision choice (`ScanDetail`), the resolution-carrying grid output
// (`HeightGrid`), and the 3D surface mesh itself (`ScanMesh`).

/// User-selectable mesh detail for a garden scan — the target grid cell size
/// ("precision") the scan's heightmap is bucketed at.
///
/// Finer detail resolves more relief but costs samples, triangles, and sync
/// bytes. `GardenMapBuilder.computeHeightmap` auto-coarsens the selection
/// when the scanned area would exceed `GardenMapBuilder.maxGridSamples`
/// (the CloudKit record budget), so the guarantee is "never finer than the
/// budget allows", surfaced back through `HeightGrid.cellSize`.
enum ScanDetail: String, Codable, CaseIterable, Identifiable, Sendable {
    case cm10 = "10"
    case cm5  = "5"
    case cm2  = "2"
    case cm1  = "1"

    var id: String { rawValue }

    /// Target cell size in meters (0.10 m coarsest ... 0.01 m finest).
    var cellSize: Double {
        switch self {
        case .cm10: return 0.10
        case .cm5:  return 0.05
        case .cm2:  return 0.02
        case .cm1:  return 0.01
        }
    }

    /// Short picker label ("10 cm").
    var label: String { "\(rawValue) cm" }

    /// One-line description for the hint text under the picker.
    var hint: String {
        switch self {
        case .cm10: return "Fastest, smallest files — gentle slopes only."
        case .cm5:  return "Balanced detail and size. Good default."
        case .cm2:  return "Fine relief — beds, mounds, and steps resolve."
        case .cm1:  return "Maximum detail — larger files; auto-coarsens on very large areas."
        }
    }

    /// A starting distance guide for the translucent capture film. These are
    /// practical ranges, not a hardware guarantee: actual LiDAR depth and
    /// resolution still depend on the device and the surface being scanned.
    var recommendedDistanceRange: (min: Double, max: Double) {
        switch self {
        case .cm10: return (0.5, 2.0)
        case .cm5:  return (0.3, 1.0)
        case .cm2:  return (0.2, 0.6)
        case .cm1:  return (0.1, 0.4)
        }
    }

    /// Short text for the capture film.
    var distanceGuide: String {
        let range = recommendedDistanceRange
        return String(format: "Recommended scan distance: %.1f–%.1f m", range.min, range.max)
    }
}

/// Axis-aligned bounds of a height grid in projected ground coordinates
/// (the same shape `GardenMap.bounds` carries).
typealias GridBounds = (minX: Double, maxX: Double, minZ: Double, maxZ: Double)

/// The height grid produced by `GardenMapBuilder.computeHeightmap`, carrying
/// the resolution metadata needed to rebuild a `ScanMesh` (or render the
/// grid) — previously only `[Float]` came back and consumers had to guess
/// the layout (a `squareRoot()` of the count).
struct HeightGrid: Sendable {
    /// Row-major `rows × cols` heights above the fitted ground plane
    /// (≤ 0 = no data in that cell).
    let heights: [Float]
    let cols: Int
    let rows: Int
    /// Effective cell size in meters — the requested precision, coarsened
    /// when the area exceeded `GardenMapBuilder.maxGridSamples`.
    let cellSize: Double
    let bounds: GridBounds

    var isEmpty: Bool { heights.isEmpty }
    var sampleCount: Int { heights.count }
}

// MARK: - ScanMesh

/// A 3D surface mesh of the scanned ground, built from the height grid.
///
/// Coordinates live in the scan's ground-local frame — x = projected right,
/// z = projected forward, y = height above the fitted ground plane — the
/// same frame `GroundProjector` uses, so the mesh aligns with the 2D
/// boundary/elevation overlays. Triangles are counter-clockwise viewed from
/// above (+y), so normals point up and SceneKit shades the relief correctly.
///
/// The mesh is DERIVED data: it is never synced. `Scan.buildMesh()` rebuilds
/// it on demand from the stored heightmap + grid metadata, which keeps the
/// CloudKit record small no matter how fine the detail selection is.
struct ScanMesh: Sendable {
    let vertices: [SIMD3<Float>]
    let normals: [SIMD3<Float>]
    /// Per-vertex RGBA colors on the shared elevation ramp (green → amber →
    /// red) — the same ramp `ScanGeometryPreview` paints the 2D heat grid
    /// with, so the two views read identically.
    let colors: [SIMD4<Float>]
    /// Triangle list (`indices.count / 3` triangles), CCW from above.
    let indices: [UInt32]
    /// Stable identity so SwiftUI previews can tell "a different mesh" from
    /// "the same mesh" without comparing vertex arrays.
    let identity = UUID()

    var vertexCount: Int { vertices.count }
    var triangleCount: Int { indices.count / 3 }
    var isEmpty: Bool { indices.isEmpty || vertices.isEmpty }

    /// Axis-aligned bounds of the vertices (nil when empty).
    var aabb: (min: SIMD3<Float>, max: SIMD3<Float>)? {
        guard var mn = vertices.first else { return nil }
        var mx = mn
        for v in vertices.dropFirst() {
            mn = simd_min(mn, v)
            mx = simd_max(mx, v)
        }
        return (mn, mx)
    }

    // MARK: Building

    /// Triangulate a height grid into a surface mesh.
    ///
    /// - Parameters:
    ///   - heights: row-major `rows × cols` heights above the ground plane;
    ///     cells ≤ 0 are at/below the ground plane and build at height 0,
    ///     so the mesh covers the whole scanned surface instead of only
    ///     the raised cells (a flat garden previously produced no mesh at
    ///     all, or a mesh of isolated bumps).
    ///   - cols/rows: grid dimensions (must satisfy `heights.count == cols*rows`).
    ///   - bounds: world extent the grid spans (same bounds the grid was
    ///     bucketed against), in projected ground coordinates.
    ///   - boundary: optional convex-hull polygon (`[x, z]` pairs) used to
    ///     clip cells to the garden shape; nil or < 3 vertices disables
    ///     clipping.
    /// - Parameter allowFlat: allow a completely flat grid for the provisional
    ///   live preview. Final scans keep the default `false` behavior.
    /// - Returns: nil when there is no usable data (degenerate grid, no cell
    ///   above the plane unless `allowFlat` is true, or nothing inside the clip
    ///   polygon).
    static func build(
        heights: [Float],
        cols: Int,
        rows: Int,
        bounds: GridBounds,
        boundary: [[Double]]? = nil,
        allowFlat: Bool = false
    ) -> ScanMesh? {
        // Divide instead of multiplying cols * rows: the division form
        // cannot overflow on malformed dimensions.
        guard cols >= 2, rows >= 2,
              heights.count % cols == 0,
              heights.count / cols == rows else { return nil }
        guard heights.allSatisfy(\.isFinite) else { return nil } // one NaN would poison normals/colors for the whole mesh
        guard bounds.minX.isFinite, bounds.maxX.isFinite,
              bounds.minZ.isFinite, bounds.maxZ.isFinite else { return nil }
        let width = bounds.maxX - bounds.minX
        let depth = bounds.maxZ - bounds.minZ
        guard width.isFinite, depth.isFinite, width > 0, depth > 0 else { return nil }

        let maxH = heights.reduce(Float(0)) { Swift.max($0, $1) }
        guard maxH > 0 || allowFlat else { return nil } // nothing above the ground plane

        let dx = width / Double(cols - 1)
        let dz = depth / Double(rows - 1)
        guard dx.isFinite, dz.isFinite, dx > 0, dz > 0 else { return nil }

        // Clip polygon: only meaningful with ≥ 3 well-formed vertices.
        let clip: [[Double]]? = {
            let valid = (boundary ?? []).filter {
                $0.count >= 2 && $0[0].isFinite && $0[1].isFinite
            }
            return valid.count >= 3 ? valid : nil
        }()

        // Percentile color scale, computed once (per-vertex calls would
        // re-sort the whole grid for every node).
        let colorScale = Self.colorScale(for: heights)

        // Pass 1 — one vertex (with normal + color) per data-bearing node.
        // `vertexIndex` remaps grid nodes to vertex positions; -1 = empty.
        var vertexIndex = Array(repeating: -1, count: heights.count)
        var vertices: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var colors: [SIMD4<Float>] = []
        vertices.reserveCapacity(heights.count)

        func heightAt(_ gx: Int, _ gz: Int) -> Float? {
            guard (0..<cols).contains(gx), (0..<rows).contains(gz) else { return nil }
            return max(0, heights[gz * cols + gx])
        }

        for gz in 0..<rows {
            for gx in 0..<cols {
                // Every grid node becomes a vertex (ground cells at 0) so
                // quads span the whole surface; the maxH guard above rejects
                // a flat grid unless the provisional preview allows it.
                let h = max(0, heights[gz * cols + gx])
                vertexIndex[gz * cols + gx] = vertices.count
                vertices.append(SIMD3<Float>(
                    Float(bounds.minX + Double(gx) * dx),
                    h,
                    Float(bounds.minZ + Double(gz) * dz)
                ))

                // Normal from central differences of the neighboring heights
                // (missing neighbors fall back to the center height → flat).
                let hL = heightAt(gx - 1, gz) ?? h
                let hR = heightAt(gx + 1, gz) ?? h
                let hD = heightAt(gx, gz - 1) ?? h
                let hU = heightAt(gx, gz + 1) ?? h
                let dhdx = Double(hR - hL) / (2.0 * dx)
                let dhdz = Double(hU - hD) / (2.0 * dz)
                var n = SIMD3<Float>(-Float(dhdx), 1, -Float(dhdz))
                let len = simd_length(n)
                n = len > 0 ? n / len : SIMD3<Float>(0, 1, 0)
                normals.append(n)

                let t = min(1.0, Double(h) / Double(colorScale))
                let (r, g, b) = elevationRamp(t)
                colors.append(SIMD4<Float>(Float(r) / 255, Float(g) / 255, Float(b) / 255, 1))
            }
        }
        guard !vertices.isEmpty else { return nil }

        // Pass 2 — one quad per fully-valid cell whose center is inside the
        // clip polygon, split into two CCW-from-above triangles:
        //   A(gx,gz) — B(gx+1,gz) — C(gx+1,gz+1) — D(gx,gz+1)
        //   triangles (A, D, C) and (A, C, B)  [verified: both face +y]
        var indices: [UInt32] = []
        indices.reserveCapacity((cols - 1) * (rows - 1) * 6)
        for gz in 0..<(rows - 1) {
            for gx in 0..<(cols - 1) {
                let a = vertexIndex[gz * cols + gx]
                let b = vertexIndex[gz * cols + gx + 1]
                let c = vertexIndex[(gz + 1) * cols + gx + 1]
                let d = vertexIndex[(gz + 1) * cols + gx]
                guard a >= 0, b >= 0, c >= 0, d >= 0 else { continue }
                if let clip {
                    let cx = bounds.minX + (Double(gx) + 0.5) * dx
                    let cz = bounds.minZ + (Double(gz) + 0.5) * dz
                    guard pointInPolygon(cx, cz, clip) else { continue }
                }
                indices.append(contentsOf: [
                    UInt32(a), UInt32(d), UInt32(c),
                    UInt32(a), UInt32(c), UInt32(b),
                ])
            }
        }
        guard !indices.isEmpty else { return nil }

        return ScanMesh(vertices: vertices, normals: normals, colors: colors, indices: indices)
    }

    /// Color-ramp scale for vertex colors: the 95th percentile of positive
    /// heights, not the max. One fence or post spike (3 m over a lawn of
    /// 10 cm relief) used to compress every real bump to the green end.
    /// Falls back to 1 when there are no positive heights.
    static func colorScale(for heights: [Float]) -> Float {
        let positive = heights.filter { $0.isFinite && $0 > 0 }.sorted()
        guard let first = positive.first else { return 1 }
        let index = min(positive.count - 1, max(0, Int((Double(positive.count - 1) * 0.95).rounded())))
        return max(first, positive[index])
    }

    /// Ray-casting point-in-polygon test (winding-agnostic). Degenerate
    /// polygons (< 3 vertices) carry no shape information, so every point is
    /// "inside" — the caller passes nil in that case anyway. Malformed
    /// vertices are filtered first, so a bad vertex can't skip its edges
    /// and flip the inside/outside answer.
    static func pointInPolygon(_ x: Double, _ z: Double, _ polygon: [[Double]]) -> Bool {
        let polygon = polygon.filter { $0.count >= 2 && $0[0].isFinite && $0[1].isFinite }
        guard polygon.count >= 3 else { return true }
        var inside = false
        var j = polygon.count - 1
        for i in 0..<polygon.count {
            let xi = polygon[i][0], zi = polygon[i][1]
            let xj = polygon[j][0], zj = polygon[j][1]
            // (zi > z) != (zj > z) implies zi != zj, so the division is safe.
            if (zi > z) != (zj > z), x < (xj - xi) * (z - zi) / (zj - zi) + xi {
                inside.toggle()
            }
            j = i
        }
        return inside
    }
}

// MARK: - Provisional live mesh

/// Builds a lightweight mesh from the partial cloud while a scan is walking.
///
/// The final pipeline fits its ground plane from the whole cloud. During
/// capture there is no whole cloud yet, so this preview uses the lowest fifth
/// of the samples as a provisional ground reference. It deliberately leaves
/// the grid unclipped: a partial hull can hide most of the preview. The result
/// is useful for guidance, but is not persisted and is not the final scan mesh.
enum LiveScanMeshBuilder {
    static func build(points: [SIMD3<Float>], detail: ScanDetail) -> ScanMesh? {
        let finite = points.filter {
            $0.x.isFinite && $0.y.isFinite && $0.z.isFinite
        }
        guard finite.count >= 3 else { return nil }

        // Prefer the same RANSAC ground the final pipeline uses: the old
        // “lowest fifth by y” clustered at the downhill edge on sloped
        // ground and at wall bases on flat ground, tilting the preview
        // plane. Fall back to the lowest fifth only when RANSAC finds
        // nothing usable.
        let ground: [SIMD3<Float>]
        do {
            ground = try GardenMapBuilder.extractGroundPlane(points: finite)
        } catch {
            let groundCount = min(finite.count, max(3, finite.count / 5))
            ground = Array(finite.sorted { $0.y < $1.y }.prefix(groundCount))
        }
        let plane = GroundOrientationService.fitPlane(points: ground)
        let projector = GroundProjector(plane: plane)
        // Bounds from the ground inliers only, like the final pipeline:
        // tall objects (fences, foliage) otherwise stretch the grid and
        // waste most of it on sky.
        let projected = ground.map { projector.project($0) }
        let grid = GardenMapBuilder.computeHeightmap(
            points: finite,
            groundPlane: plane,
            bounds: projected,
            cellSize: detail.cellSize
        )
        guard grid.cols >= 2, grid.rows >= 2, !grid.heights.isEmpty else { return nil }

        return ScanMesh.build(
            heights: grid.heights,
            cols: grid.cols,
            rows: grid.rows,
            bounds: grid.bounds,
            allowFlat: true
        )
    }
}

// MARK: - SceneKit bridge

extension ScanMesh {
    /// SceneKit geometry for the 3D preview: positions, smooth normals, and
    /// elevation-ramp vertex colors on a double-sided Blinn material.
    func sceneKitGeometry() -> SCNGeometry? {
        guard !vertices.isEmpty, !indices.isEmpty, indices.count % 3 == 0 else { return nil }

        let positionSource = SCNGeometrySource(
            data: Self.rawBytes(vertices),
            semantic: .vertex,
            vectorCount: vertices.count,
            usesFloatComponents: true,
            componentsPerVector: 3,
            bytesPerComponent: MemoryLayout<Float>.size,
            dataOffset: 0,
            dataStride: MemoryLayout<SIMD3<Float>>.stride
        )
        let normalSource = SCNGeometrySource(
            data: Self.rawBytes(normals),
            semantic: .normal,
            vectorCount: normals.count,
            usesFloatComponents: true,
            componentsPerVector: 3,
            bytesPerComponent: MemoryLayout<Float>.size,
            dataOffset: 0,
            dataStride: MemoryLayout<SIMD3<Float>>.stride
        )
        let colorSource = SCNGeometrySource(
            data: Self.rawBytes(colors),
            semantic: .color,
            vectorCount: colors.count,
            usesFloatComponents: true,
            componentsPerVector: 4,
            bytesPerComponent: MemoryLayout<Float>.size,
            dataOffset: 0,
            dataStride: MemoryLayout<SIMD4<Float>>.stride
        )
        let element = SCNGeometryElement(
            data: Self.rawBytes(indices),
            primitiveType: .triangles,
            primitiveCount: indices.count / 3,
            bytesPerIndex: MemoryLayout<UInt32>.size
        )

        let geometry = SCNGeometry(sources: [positionSource, normalSource, colorSource], elements: [element])
        let material = SCNMaterial()
        material.lightingModel = .blinn
        material.diffuse.contents = UIColor(white: 1.0, alpha: 1.0) // vertex colors multiply in
        material.isDoubleSided = true
        geometry.materials = [material]
        return geometry
    }

    /// Contiguous little...native-endian copy of a SIMD/integer array.
    /// `withUnsafeBytes` preserves the array's element stride (16 bytes for
    /// `SIMD3<Float>`/`SIMD4<Float>`), which is exactly what SceneKit expects.
    private static func rawBytes<T>(_ array: [T]) -> Data {
        array.withUnsafeBytes { Data($0) }
    }
}

// MARK: - Shared elevation ramp

/// green (#2E7D32) → amber (#F9A825) → red (#C62828) two-segment lerp.
/// Shared by the 2D heat-grid preview (`ScanGeometryPreview`) and the 3D
/// mesh vertex colors so both views read identically.
func elevationRamp(_ t: Double) -> (UInt8, UInt8, UInt8) {
    if t < 0.5 {
        let u = t / 0.5
        return (UInt8(46 + Double(249 - 46) * u),
                UInt8(125 + Double(168 - 125) * u),
                UInt8(50 + Double(37 - 50) * u))
    }
    let u = (t - 0.5) / 0.5
    return (UInt8(249 + Double(198 - 249) * u),
            UInt8(168 + Double(40 - 168) * u),
            UInt8(37 + Double(40 - 37) * u))
}
