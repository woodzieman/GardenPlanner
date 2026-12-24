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
        self.spacing = max(0, try c.decodeIfPresent(Double.self, forKey: .spacing) ?? 10)
        self.depth = max(0, try c.decodeIfPresent(Double.self, forKey: .depth) ?? 2)
        self.daysToMature = max(0, try c.decodeIfPresent(Int.self, forKey: .daysToMature) ?? 60)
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
        // Physical measurements are lengths: a negative value in the data
        // is a data error, not a plant. Clamp instead of propagating it
        // into spacing/harvest maths downstream.
        self.matureHeight = max(0, try c.decodeIfPresent(Double.self, forKey: .matureHeight) ?? 0)
        self.matureWidth = max(0, try c.decodeIfPresent(Double.self, forKey: .matureWidth) ?? 0)
        self.sowStart = try c.decodeIfPresent(String.self, forKey: .sowStart)
        self.plantingType = try c.decodeIfPresent(String.self, forKey: .plantingType)
        
        // harvestWindow: Int, or a display string we parse into days.
        if let intValue = try? c.decodeIfPresent(Int.self, forKey: .harvestWindow) {
            self.harvestWindow = max(0, intValue)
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
        // A zone that parses to a real frost estimate, plus at least one
        // frost date — the old `usdaZone != "0"` accepted "abc" as valid.
        FrostDateService.parseZone(usdaZone) != nil
            && (lastFrostDate != nil || firstFrostDate != nil)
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
