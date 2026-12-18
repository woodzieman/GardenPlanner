import Foundation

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
