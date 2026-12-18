import Foundation
import SwiftData

/// A plant variety with all planting metadata.
/// Curated from USDA/extension/seed-catalog sources.
/// Shipped as versioned in-app JSON — works offline, no server.
struct Variety: Identifiable, Codable, Hashable {
    let id: UUID
    let name: String
    let family: String
    let category: PlantCategory
    let spacing: Double       // cm (plant spacing)
    let depth: Double         // cm (planting depth)
    let daysToMature: Int     // days to harvest
    let sunReq: SunRequirement
    let moistureReq: MoistureRequirement
    let frostTolerance: FrostTolerance
    let waterNeed: WaterNeed  // liters per week
    let sowOffset: Int        // indoor starts: days BEFORE the anchor frost to sow inside
    /// Outdoor crops: signed days relative to the anchor frost — negative is
    /// before it (hardy cool-season crops), positive is after it (tender crops).
    /// nil falls back to the pre-2.1 heuristic (`hardy ? -sowOffset : 0`), which
    /// is what test and demo varieties still use.
    let directSowOffset: Int?
    /// Signed days relative to the anchor frost to set transplants out —
    /// negative before, positive after. Was 0 for every row until v2.1.0,
    /// which pinned every transplant reminder to the frost date itself.
    let transplantOffset: Int
    /// Which time of year this variety is planted (v2.2.0). Fall plantings —
    /// garlic, spring bulbs — measure their offsets from the FIRST fall frost;
    /// everything else measures from the last spring frost. Stores persisted
    /// before v2.2.0 decode as `.spring`.
    let plantingSeason: PlantingSeason
    let harvestWindow: Int    // days from transplant to harvest window
    let harvestWindowText: String?  // original display text from plants.json (e.g. "60-70 days")
    let companions: [String]
    let antagonists: [String]
    let sfgPerSquare: Int     // plants per square foot (SFG)
    let barcode: String?       // Scanned barcode for quick matching
    let matureHeight: Double  // cm
    let matureWidth: Double   // cm
    let sowStart: String?          // Human sowing guidance (e.g. "Start indoors 8-10 weeks before last frost")
    let plantingType: String?      // e.g. "Transplant", "Seed (direct sow)"
    
    init(
        id: UUID = UUID(),
        name: String,
        family: String,
        category: PlantCategory,
        spacing: Double,
        depth: Double,
        daysToMature: Int,
        sunReq: SunRequirement,
        moistureReq: MoistureRequirement,
        frostTolerance: FrostTolerance,
        waterNeed: WaterNeed,
        sowOffset: Int,
        directSowOffset: Int? = nil,
        transplantOffset: Int,
        plantingSeason: PlantingSeason = .spring,
        harvestWindow: Int,
        harvestWindowText: String? = nil,
        companions: [String] = [],
        antagonists: [String] = [],
        sfgPerSquare: Int,
        barcode: String? = nil,
        matureHeight: Double = 0,
        matureWidth: Double = 0,
        sowStart: String? = nil,
        plantingType: String? = nil
    ) {
        self.id = id
        self.name = name
        self.family = family
        self.category = category
        self.spacing = spacing
        self.depth = depth
        self.daysToMature = daysToMature
        self.sunReq = sunReq
        self.moistureReq = moistureReq
        self.frostTolerance = frostTolerance
        self.waterNeed = waterNeed
        self.sowOffset = sowOffset
        self.directSowOffset = directSowOffset
        self.transplantOffset = transplantOffset
        self.plantingSeason = plantingSeason
        self.harvestWindow = harvestWindow
        self.companions = companions
        self.antagonists = antagonists
        self.sfgPerSquare = sfgPerSquare
        self.barcode = barcode
        self.matureHeight = matureHeight
        self.matureWidth = matureWidth
        self.harvestWindowText = harvestWindowText
        self.sowStart = sowStart
        self.plantingType = plantingType
    }
    
    /// Tolerant decoder: the bundled plants.json ships `harvestWindow` as a display
    /// string ("60-70 days", "Year 3+: April-June, 6-8 weeks"), so we accept either
    /// an Int or a String and parse a best-effort day count.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Unknown"
        self.family = try c.decodeIfPresent(String.self, forKey: .family) ?? ""
        self.category = try c.decodeIfPresent(PlantCategory.self, forKey: .category) ?? .vegetable
        self.spacing = try c.decodeIfPresent(Double.self, forKey: .spacing) ?? 10
        self.depth = try c.decodeIfPresent(Double.self, forKey: .depth) ?? 2
        self.daysToMature = try c.decodeIfPresent(Int.self, forKey: .daysToMature) ?? 60
        self.sunReq = try c.decodeIfPresent(SunRequirement.self, forKey: .sunReq) ?? .fullSun
        self.moistureReq = try c.decodeIfPresent(MoistureRequirement.self, forKey: .moistureReq) ?? .moderate
        self.frostTolerance = try c.decodeIfPresent(FrostTolerance.self, forKey: .frostTolerance) ?? .hardy
        self.waterNeed = try c.decodeIfPresent(WaterNeed.self, forKey: .waterNeed) ?? .moderate
        self.sowOffset = try c.decodeIfPresent(Int.self, forKey: .sowOffset) ?? 0
        self.directSowOffset = try c.decodeIfPresent(Int.self, forKey: .directSowOffset)
        self.transplantOffset = try c.decodeIfPresent(Int.self, forKey: .transplantOffset) ?? 0
        self.plantingSeason = try c.decodeIfPresent(PlantingSeason.self, forKey: .plantingSeason) ?? .spring
        self.companions = try c.decodeIfPresent([String].self, forKey: .companions) ?? []
        self.antagonists = try c.decodeIfPresent([String].self, forKey: .antagonists) ?? []
        self.sfgPerSquare = try c.decodeIfPresent(Int.self, forKey: .sfgPerSquare) ?? 1
        self.barcode = try c.decodeIfPresent(String.self, forKey: .barcode)
        self.matureHeight = try c.decodeIfPresent(Double.self, forKey: .matureHeight) ?? 0
        self.matureWidth = try c.decodeIfPresent(Double.self, forKey: .matureWidth) ?? 0
        self.sowStart = try c.decodeIfPresent(String.self, forKey: .sowStart)
        self.plantingType = try c.decodeIfPresent(String.self, forKey: .plantingType)
        
        // harvestWindow: Int, or a display string we parse into days.
        if let intValue = try? c.decodeIfPresent(Int.self, forKey: .harvestWindow) {
            self.harvestWindow = intValue
            self.harvestWindowText = nil
        } else {
            let text = try c.decodeIfPresent(String.self, forKey: .harvestWindow)
            self.harvestWindow = text.flatMap { Variety.parseHarvestWindowDays($0) } ?? 30
            self.harvestWindowText = text
        }
    }
    
    /// Best-effort day count from a harvest-window string.
    /// "60-70 days" → 60, "6-8 weeks" → 42, "Year 3+…" → 21
    private static func parseHarvestWindowDays(_ string: String) -> Int? {
        let lowered = string.lowercased()
        let numbers = lowered.components(separatedBy: CharacterSet.decimalDigits.inverted)
            .compactMap { Int($0) }
            .filter { $0 > 0 }
        guard let first = numbers.first else { return nil }
        return lowered.contains("week") ? first * 7 : first
    }
}

// MARK: - Plant Enums

enum PlantCategory: String, Codable, CaseIterable {
    case vegetable
    case herb
    case flower
    case fruit
    case root
    case legume
    case gourd
    case allium
    case brassica
    case nightshade
    case cucurbit
    case leafyGreen
    case other
}

enum SunRequirement: String, Codable {
    case fullShade
    case partialShade
    case partialSun
    case fullSun
    
    /// Check if this sun requirement is compatible with a light level.
    func approximates(lightLevel: Double) -> Bool {
        switch self {
        case .fullShade:
            return lightLevel <= 25
        case .partialShade:
            return lightLevel >= 15 && lightLevel <= 60
        case .partialSun:
            return lightLevel >= 30 && lightLevel <= 75
        case .fullSun:
            return lightLevel >= 60
        }
    }
}

enum MoistureRequirement: String, Codable {
    case low
    case moderate
    case high
    
    func approximates(wetness: String) -> Bool {
        switch self {
        case .low:
            return wetness == "Dry" || wetness == "Moderate"
        case .moderate:
            return wetness == "Moderate"
        case .high:
            return wetness == "Saturated" || wetness == "Moderate"
        }
    }
}

enum FrostTolerance: String, Codable {
    case tender
    case lightFrost
    case moderateFrost
    case hardy
}

enum WaterNeed: String, Codable, CaseIterable {
    case low
    case moderate
    case high
    case veryHigh
    
    /// User-facing display (plants.json stores the case names, e.g. "moderate").
    var displayValue: String {
        switch self {
        case .low: return "< 2L/week"
        case .moderate: return "2-4L/week"
        case .high: return "4-6L/week"
        case .veryHigh: return "> 6L/week"
        }
    }
}

extension WaterNeed {
    /// Ordering used when several plants share a patch (thirstiest first).
    var urgencyRank: Int {
        switch self {
        case .low: return 0
        case .moderate: return 1
        case .high: return 2
        case .veryHigh: return 3
        }
    }
}

// MARK: - Sow Method

/// How a variety is sown. Derived at runtime from the bundled sowing notes so the
/// plants.json needs no schema change.
enum SowMethod: String, Codable, CaseIterable {
    case indoorStart  // started indoors, then transplanted outside
    case directSow    // sown directly in the garden
    /// Vegetative planting material — sets, crowns, slips, divisions, tubers,
    /// bulbs, bare-root stock. Planted rather than sown, but timed against the
    /// last frost exactly like a direct sow. Without this case, asparagus, garlic
    /// and the berry crowns all resolved to "indoor start" with a zero-day lead.
    case plantMaterial

    /// Human-readable label used by the planting calendar.
    var label: String {
        switch self {
        case .indoorStart: return "Start indoors"
        case .directSow: return "Sow outside"
        case .plantMaterial: return "Plant"
        }
    }

    /// True when the crop goes into the ground relative to the last frost
    /// rather than being started inside.
    var isOutdoor: Bool { self != .indoorStart }
}

/// When a variety goes into the ground. Timing offsets are measured from the
/// matching frost date: spring and evergreen from the LAST spring frost, fall
/// from the FIRST fall frost.
enum PlantingSeason: String, Codable, CaseIterable {
    /// Planted in spring; offsets run from the last spring frost. The default.
    case spring
    /// Planted in autumn — garlic, spring bulbs, overwintering everything.
    /// Offsets run from the first fall frost, so the app never nudges you to
    /// plant tulips in April.
    case fall
    /// Planted in spring OR fall; scheduled from spring, and the autumn option
    /// lives in the sowing note.
    case evergreen

    /// Human-readable label for badges and detail rows.
    var label: String {
        switch self {
        case .spring: return "Spring planting"
        case .fall: return "Fall planting"
        case .evergreen: return "Spring or fall"
        }
    }

    /// True when the variety's offsets are measured from the first fall frost
    /// rather than the last spring frost.
    var anchorsToFirstFrost: Bool { self == .fall }

    /// The frost this season is timed against, for copy like "…before first frost".
    var frostName: String { anchorsToFirstFrost ? "first frost" : "last frost" }
}

extension Variety {
    /// Markers that mean the crop is propagated vegetatively rather than from
    /// seed. Checked after the direct-sow hints, so "Transplant or direct sow"
    /// still resolves to .directSow.
    static let vegetativeMarkers = [
        "set", "crown", "division", "slip", "tuber", "cutting", "bare-root",
        "bare root", "bulb", "pip", "offset", "corm", "root", "planted"
    ]

    /// How this variety gets into the garden: started inside, sown directly, or
    /// planted as sets / crowns / divisions / tubers.
    var sowMethod: SowMethod {
        let hint = ((sowStart ?? "") + " " + (plantingType ?? "")).lowercased()
        if hint.contains("direct sow") || hint.contains("directly") {
            return .directSow
        }
        if Self.vegetativeMarkers.contains(where: { hint.contains($0) }) {
            return .plantMaterial
        }
        return .indoorStart
    }

    /// For direct-sow and plant-material crops: signed days relative to the
    /// anchor frost to put them in the ground (negative = before, positive =
    /// after). The anchor is the last spring frost, or the first fall frost
    /// for fall plantings. Ignored for indoor-start crops. The v2.1.0 database
    /// carries this explicitly; without it the old guess applies, which put
    /// hardy crops `sowOffset` days early and tender crops on the frost date.
    var directSowBuffer: Int {
        directSowOffset ?? (frostTolerance == .hardy ? -sowOffset : 0)
    }

    /// Plain-text sowing guidance, for display in the calendar.
    var sowGuidance: String {
        sowStart ?? plantingType ?? ""
    }
}

// MARK: - Planting Window

struct PlantingWindow: Identifiable {
    let id = UUID()
    let variety: Variety
    let usdaZone: String
    let lastFrostDate: String?
    let firstFrostDate: String?
    let lightLevel: Double
    let zoneType: SurfaceZoneType
}

// MARK: - Profile

@Model
final class Profile: Identifiable {
    // CloudKit does not support unique constraints; UUIDs are already globally unique.
    var id: UUID = UUID()


    var location: String?
    var usdaZone: String = "5"
    var lastFrostDate: String? = "Apr 15"
    var firstFrostDate: String? = "Oct 15"
    var householdSize: Int = 1
    var units: UnitSystem = UnitSystem.metric  // fully qualified: @Model macro rejects shorthand enum defaults
    var hasLiDAR: Bool = false

    /// Inverse of `Garden.profile` — CloudKit requires every relationship to
    /// have an inverse (audit re-run 2026-12-16: `Garden: profile` failed
    /// container validation without this) AND every relationship to be optional
    /// (to-many optionality fixed 2026-12-16 — HANDOFF top priority).
    @Relationship(inverse: \Garden.profile) var gardens: [Garden]? = []
    
    var isValid: Bool {
        usdaZone != "0" && (lastFrostDate != nil || firstFrostDate != nil)
    }
    
    init(
        id: UUID = UUID(),
        location: String? = nil,
        usdaZone: String = "5",
        lastFrostDate: String? = "Apr 15",
        firstFrostDate: String? = "Oct 15",
        householdSize: Int = 1,
        units: UnitSystem = .metric
    ) {
        self.id = id
        self.location = location
        self.usdaZone = usdaZone
        self.lastFrostDate = lastFrostDate
        self.firstFrostDate = firstFrostDate
        self.householdSize = householdSize
        self.units = units
    }
}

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
        if geo.cols >= 2, geo.rows >= 2, geo.cols * geo.rows == heights.count {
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
        for p in boundary where p.count >= 2 {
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

internal enum CloudKitGeometry {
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
              resolvedCols * resolvedRows == heightmap.count else {
            throw GeometryError.gridSizeMismatch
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
            for i in 0..<4 { v |= UInt32(bytes[off + i]) << (8 * i) }
            off += 4
            return v
        }
        func readDouble() -> Double? {
            guard off + 8 <= bytes.count else { return nil }
            var bits: UInt64 = 0
            for i in 0..<8 { bits |= UInt64(bytes[off + i]) << (8 * i) }
            off += 8
            return Double(bitPattern: bits)
        }
        func readFloats(_ count: Int) -> [Float]? {
            guard count >= 0, count <= (bytes.count - off) / 4 else { return nil }
            var result: [Float] = []
            result.reserveCapacity(count)
            for _ in 0..<count {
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
        guard let boundaryCount = readUInt32() else { return nil }
        var boundary: [[Double]] = []
        boundary.reserveCapacity(Int(boundaryCount))
        for _ in 0..<boundaryCount {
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
        for i in 0..<4 { data.append(UInt8((v >> (8 * UInt32(i))) & 0xFF)) }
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
