import Foundation
import SwiftData

// MARK: - Scan

@Model
class Scan: Identifiable {
    // CloudKit does not support unique constraints; UUIDs are already globally unique.
    var id: UUID = UUID()
    var capturedDate: Date = Date()

    // Geometry is stored as a single CloudKit-syncable Data blob so it does not
    // block NSPersistentCloudKitContainer (arbitrary-size arrays are problematic).
    // `heightmap`/`boundary` are exposed as decoded computed properties.
    var geometryData: Data?
    /// Ground orientation (tilt + compass aspect + normal) as a CloudKit-safe
    /// property-list blob. nil for scans captured before this feature.
    var orientationData: Data?
    var processed: Bool = false

    @Relationship(inverse: \Garden.scans) var garden: Garden?

    /// Throwing (audit §A7): an encode failure used to store empty `Data`
    /// that decoded as "this scan has no geometry" — indistinguishable from
    /// a scan without geometry, while the save still reported success.
    /// Callers surface the failure instead (see `ScanCaptureView.saveScan`).
    ///
    /// (`meshURL` was removed in the same pass — audit §E4: nothing ever
    /// wrote or read it; it was a dead attribute in every synced record.
    /// The 3D mesh is derived data again as of 2026-12-17, but rebuilt on
    /// demand via `buildMesh()` instead of stored — see the mesh docs.)
    ///
    /// - Parameters:
    ///   - gridCols/gridRows/cellSize: heightmap resolution from the scan's
    ///     `ScanDetail` selection (mesh-detail feature 2026-12-17). nil
    ///     derives a square grid from the sample count (legacy behavior).
    init(
        id: UUID = UUID(),
        capturedDate: Date = Date(),
        heightmapData: [Float]? = nil,
        boundary: [[Double]]? = nil,
        gridCols: Int? = nil,
        gridRows: Int? = nil,
        cellSize: Double? = nil,
        orientation: GroundOrientation? = nil,
        processed: Bool = false
    ) throws {
        self.id = id
        self.capturedDate = capturedDate
        self.processed = processed
        // Persist geometry (heightmap + boundary + grid resolution) as a
        // single Data blob.
        if let heightmapData, let boundary {
            self.geometryData = try CloudKitGeometry.encode(
                heightmap: heightmapData,
                boundary: boundary,
                cols: gridCols,
                rows: gridRows,
                cellSize: cellSize
            )
        }
        if let orientation {
            self.orientationData = try PropertyListEncoder().encode(orientation)
        }
    }

    /// Decoded heightmap (row-major grid of heights). Synced to CloudKit via `geometryData`.
    var heightmap: [Float]? {
        guard let geometryData else { return nil }
        return CloudKitGeometry.heightmap(from: geometryData)
    }

    /// Decoded convex-hull boundary polygon (2D). Synced to CloudKit via `geometryData`.
    var boundary: [[Double]]? {
        guard let geometryData else { return nil }
        return CloudKitGeometry.boundary(from: geometryData)
    }

    /// Decoded ground orientation (tilt/aspect/normal). nil for pre-feature
    /// scans. Synced to CloudKit via `orientationData`.
    var groundOrientation: GroundOrientation? {
        guard let orientationData else { return nil }
        return try? PropertyListDecoder().decode(GroundOrientation.self, from: orientationData)
    }

    // MARK: Mesh detail metadata (2026-12-17)

    private var geometry: CloudKitGeometry.Geometry? {
        guard let geometryData else { return nil }
        return CloudKitGeometry.decode(geometryData)
    }

    /// Grid columns of the stored heightmap; nil when unknown (legacy scans
    /// pre-detail-feature always stored a square grid — `buildMesh()`
    /// derives the edge from the sample count).
    var gridCols: Int? { geometry?.cols }

    /// Grid rows of the stored heightmap (see `gridCols`).
    var gridRows: Int? { geometry?.rows }

    /// Effective cell size in meters of the stored grid (the user's detail
    /// selection, possibly auto-coarsened for the area); nil when unknown.
    var gridCellSize: Double? { geometry?.cellSize }

    /// Rebuild the scan's 3D surface mesh from the stored heightmap + grid
    /// metadata. The mesh is DERIVED data and never synced — keeping it out
    /// of CloudKit is what makes 1 cm detail affordable (a synced mesh at
    /// that resolution would be many MB per scan). nil when the scan has no
    /// geometry or no cell above the ground plane.
    func buildMesh() -> ScanMesh? {
        guard let geo = geometry else { return nil }
        let heights = geo.heightmap
        guard !heights.isEmpty else { return nil }

        let cols: Int
        let rows: Int
        if geo.cols >= 2, geo.rows >= 2,
           heights.count % geo.cols == 0,
           heights.count / geo.cols == geo.rows
        {
            cols = geo.cols
            rows = geo.rows
        } else {
            // Legacy blob: fixed square grid — derive the edge.
            let edge = CloudKitGeometry.legacySquareEdge(heights.count)
            guard edge >= 2 else { return nil }
            cols = edge
            rows = edge
        }

        let boundary = geo.boundary
        guard boundary.count >= 2 else { return nil }
        var minX = Double.greatestFiniteMagnitude, maxX = -Double.greatestFiniteMagnitude
        var minZ = Double.greatestFiniteMagnitude, maxZ = -Double.greatestFiniteMagnitude
        for p in boundary where p.count >= 2 && p[0].isFinite && p[1].isFinite {
            minX = Swift.min(minX, p[0]); maxX = Swift.max(maxX, p[0])
            minZ = Swift.min(minZ, p[1]); maxZ = Swift.max(maxZ, p[1])
        }
        guard minX < maxX, minZ < maxZ else { return nil }

        return ScanMesh.build(
            heights: heights,
            cols: cols,
            rows: rows,
            bounds: (minX, maxX, minZ, maxZ),
            boundary: boundary
        )
    }
}

// MARK: - CloudKit geometry encoding (helper)

enum CloudKitGeometry {
    /// Magic marker + version of the compact binary geometry format
    /// (mesh-detail feature, 2026-12-17). Layout — every multi-byte value
    /// little-endian, assembled byte-by-byte on read so endianness never
    /// depends on the device:
    ///
    ///   "GPSG" | UInt8 version (1)
    ///   | UInt32 cols | UInt32 rows | Double cellSize
    ///   | UInt32 heightCount | Float32 heights (row-major) …
    ///   | UInt32 boundaryCount | (Double x, Double z) per boundary vertex …
    ///
    /// Why not the property-list bundle this replaced: plists store each
    /// Float as an 8-byte real, so the 150 000-sample grids a 1 cm scan can
    /// produce would have blown CloudKit's ~1 MB record limit; packed
    /// Float32 halves that, and the header carries the grid resolution the
    /// old format could only guess at (a `squareRoot()` of the sample
    /// count — which broke the moment grids stopped being square).
    ///
    /// Scans saved before this feature used the property-list bundle and
    /// still decode through the legacy path (square grid derived from the
    /// count, `cellSize` nil).
    private static let magic: [UInt8] = Array("GPSG".utf8)
    private static let formatVersion: UInt8 = 1

    /// Decoded geometry payload.
    struct Geometry: Sendable {
        let heightmap: [Float]
        let boundary: [[Double]]
        let cols: Int
        let rows: Int
        /// Effective cell size in meters; nil for legacy (pre-detail) scans.
        let cellSize: Double?
    }

    enum GeometryError: Error, Equatable {
        /// `cols × rows` doesn't match the heightmap sample count and can't
        /// be derived either (the count isn't a perfect square).
        case gridSizeMismatch
        /// A boundary vertex is malformed or non-finite. Encoding it as
        /// `[0, 0]` would silently corrupt the saved polygon.
        case malformedBoundary
        /// A height sample is non-finite. Encoding it would persist a
        /// grid every mesh/preview builder then has to reject — fail at
        /// the boundary instead of saving a corrupt scan.
        case nonFiniteHeightmap
    }

    /// Encodes heightmap + boundary + grid resolution into a single
    /// CloudKit-safe Data blob.
    ///
    /// Throws on encode failure (audit §A7) — callers decide what a failure
    /// means; it never silently degrades to empty `Data` that decodes as
    /// "this scan has no geometry".
    ///
    /// - Parameters:
    ///   - cols/rows: grid resolution; nil derives a square edge from the
    ///     sample count (legacy behavior — throws when the count isn't a
    ///     perfect square, rather than guessing).
    ///   - cellSize: effective grid cell size in meters (nil = unknown,
    ///     stored as 0 and decoded back as nil).
    static func encode(
        heightmap: [Float],
        boundary: [[Double]],
        cols: Int? = nil,
        rows: Int? = nil,
        cellSize: Double? = nil
    ) throws -> Data {
        let resolvedCols = cols ?? legacySquareEdge(heightmap.count)
        let resolvedRows = rows ?? legacySquareEdge(heightmap.count)
        guard resolvedCols > 0, resolvedRows > 0,
              heightmap.count % resolvedCols == 0,
              heightmap.count / resolvedCols == resolvedRows
        else {
            throw GeometryError.gridSizeMismatch
        }
        let validBoundary = boundary.allSatisfy {
            $0.count >= 2 && $0[0].isFinite && $0[1].isFinite
        }
        guard validBoundary else {
            throw GeometryError.malformedBoundary
        }
        guard heightmap.allSatisfy(\.isFinite) else {
            throw GeometryError.nonFiniteHeightmap
        }

        var data = Data(magic)
        data.append(formatVersion)
        append(UInt32(resolvedCols), to: &data)
        append(UInt32(resolvedRows), to: &data)
        append(cellSize ?? 0, to: &data)
        append(UInt32(heightmap.count), to: &data)
        // Float32 samples, little-endian: ARM64 iOS is natively LE and the
        // reader assembles bytes explicitly, so a plain buffer copy is safe.
        heightmap.withUnsafeBytes { data.append(contentsOf: $0) }
        append(UInt32(boundary.count), to: &data)
        for p in boundary {
            append(p.count >= 2 ? p[0] : 0, to: &data)
            append(p.count >= 2 ? p[1] : 0, to: &data)
        }
        return data
    }

    /// Decode either geometry format. nil for empty/corrupt/unknown blobs.
    static func decode(_ data: Data) -> Geometry? {
        guard !data.isEmpty else { return nil }
        if data.starts(with: Data(magic)) {
            return decodeCompact(data)
        }
        return decodeLegacy(data)
    }

    static func heightmap(from data: Data) -> [Float]? {
        decode(data)?.heightmap
    }

    static func boundary(from data: Data) -> [[Double]]? {
        decode(data)?.boundary
    }

    /// Grid resolution + cell size of a stored blob (nil when undecodable).
    static func gridInfo(from data: Data) -> (cols: Int, rows: Int, cellSize: Double?)? {
        guard let geo = decode(data) else { return nil }
        return (geo.cols, geo.rows, geo.cellSize)
    }

    /// Legacy grids were always square (`computeHeightmap` used a fixed
    /// 64×64); derive the edge from the sample count when a blob carries no
    /// explicit resolution. 0 = not a square grid (unknown).
    static func legacySquareEdge(_ sampleCount: Int) -> Int {
        guard sampleCount > 0 else { return 0 }
        let edge = Int(Double(sampleCount).squareRoot().rounded())
        return edge * edge == sampleCount ? edge : 0
    }

    // MARK: Compact format internals

    private static func decodeCompact(_ data: Data) -> Geometry? {
        let bytes = [UInt8](data)
        guard bytes.starts(with: magic) else { return nil }
        var off = magic.count

        func readUInt8() -> UInt8? {
            guard off < bytes.count else { return nil }
            defer { off += 1 }
            return bytes[off]
        }
        func readUInt32() -> UInt32? {
            guard off + 4 <= bytes.count else { return nil }
            var v: UInt32 = 0
            for i in 0 ..< 4 {
                v |= UInt32(bytes[off + i]) << (8 * i)
            }
            off += 4
            return v
        }
        func readDouble() -> Double? {
            guard off + 8 <= bytes.count else { return nil }
            var bits: UInt64 = 0
            for i in 0 ..< 8 {
                bits |= UInt64(bytes[off + i]) << (8 * i)
            }
            off += 8
            return Double(bitPattern: bits)
        }
        func readFloats(_ count: Int) -> [Float]? {
            guard count >= 0, count <= (bytes.count - off) / 4 else { return nil }
            var result: [Float] = []
            result.reserveCapacity(count)
            for _ in 0 ..< count {
                guard let bits = readUInt32() else { return nil }
                result.append(Float(bitPattern: bits))
            }
            return result
        }

        guard readUInt8() == formatVersion else { return nil }
        guard let cols = readUInt32(), let rows = readUInt32(), let cell = readDouble() else { return nil }
        guard cols > 0, rows > 0 else { return nil }
        guard let heightCount = readUInt32(), let heights = readFloats(Int(heightCount)) else { return nil }
        guard heights.count == Int(heightCount) else { return nil } // count overflow guard
        guard heights.allSatisfy(\.isFinite)
        else { return nil } // a corrupt blob must not decode into a mesh that rejects it later
        // The header's grid must match the sample count, or the heightmap
        // would silently decode with the wrong cols/rows (buildMesh and
        // the 2D preview would both misrender).
        guard Int(cols) * Int(rows) == Int(heightCount) else { return nil }
        guard let boundaryCount = readUInt32() else { return nil }
        // Each vertex needs 16 bytes; reject counts the remaining bytes
        // cannot possibly hold before reserving capacity for them.
        guard boundaryCount <= UInt32((bytes.count - off) / 16) else { return nil }
        var boundary: [[Double]] = []
        boundary.reserveCapacity(Int(boundaryCount))
        for _ in 0 ..< boundaryCount {
            guard let x = readDouble(), let z = readDouble() else { return nil }
            boundary.append([x, z])
        }
        return Geometry(
            heightmap: heights,
            boundary: boundary,
            cols: Int(cols),
            rows: Int(rows),
            cellSize: cell > 0 ? cell : nil
        )
    }

    private static func decodeLegacy(_ data: Data) -> Geometry? {
        guard let bundle = try? PropertyListDecoder().decode(LegacyBundle.self, from: data) else { return nil }
        let edge = legacySquareEdge(bundle.heightmap.count)
        return Geometry(
            heightmap: bundle.heightmap,
            boundary: bundle.boundary,
            cols: edge,
            rows: edge,
            cellSize: nil
        )
    }

    private static func append(_ v: UInt8, to data: inout Data) { data.append(v) }
    private static func append(_ v: UInt32, to data: inout Data) {
        for i in 0 ..< 4 {
            data.append(UInt8((v >> (8 * UInt32(i))) & 0xFF))
        }
    }

    private static func append(_ v: Double, to data: inout Data) {
        var bits = v.bitPattern.littleEndian
        withUnsafeBytes(of: &bits) { data.append(contentsOf: $0) }
    }

    /// Property-list bundle used by scans saved before the compact format.
    private struct LegacyBundle: Codable {
        let heightmap: [Float]
        let boundary: [[Double]]
    }
}
