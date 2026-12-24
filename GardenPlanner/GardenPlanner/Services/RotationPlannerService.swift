import Foundation
import SwiftData

/// Crop Rotation Autopilot (idea #6 from the 2026-12-16 brainstorm).
///
/// Reads what grew in each bed this season and suggests next season's planting
/// group using the classic four-group rotation:
///
///   Legumes → Heavy greens/brassicas → Fruiting crops → Roots & alliums → (repeat)
///
/// Legumes fix nitrogen for the heavy feeders that follow; fruiting crops are
/// the heaviest feeders; roots and alliums are light feeders and break pest and
/// disease cycles. The planning core is pure logic over plain inputs so it is
/// unit-testable without SwiftData.

enum RotationGroup: String, CaseIterable, Codable {
    case legumes = "Legumes (peas & beans)"
    case heavyGreens = "Brassicas & greens"
    case fruiting = "Fruiting crops (tomato, corn, squash)"
    case rootsAlliums = "Roots & alliums"
    case none = "Perennials & ornamentals"

    /// The next group in the rotation cycle.
    var next: RotationGroup {
        switch self {
        case .legumes: return .heavyGreens
        case .heavyGreens: return .fruiting
        case .fruiting: return .rootsAlliums
        case .rootsAlliums: return .legumes
        case .none: return .none
        }
    }

    /// Why this group belongs here after the previous group.
    var rationale: String {
        switch self {
        case .legumes: return "Peas and beans fix nitrogen — the bed eats well all year."
        case .heavyGreens: return "Brassicas and greens are heavy feeders; follow legumes to cash the nitrogen check."
        case .fruiting: return "Tomatoes, corn, and squash are the heaviest feeders — give them the most fertile bed."
        case .rootsAlliums: return "Light feeders that also break pest and disease cycles."
        case .none: return "Perennials stay put — no rotation needed."
        }
    }
}

struct ZoneRotationPlan: Identifiable {
    let id = UUID()
    let zoneName: String
    /// Groups present this season (deduplicated, in cycle order).
    let currentGroups: [RotationGroup]
    let suggestedGroup: RotationGroup
    /// Example varieties from the bundled database for next season.
    let exampleVarieties: [String]
    /// Plants restored from last season sitting in this same bed.
    let repeatWarnings: [String]
    let notes: [String]
}

enum RotationPlannerService {

    // MARK: - Pure core

    /// Map a variety to its rotation group. Category wins (it reflects how the
    /// plant feeds the soil); family is the fallback for unusual categories.
    static func group(for variety: Variety) -> RotationGroup {
        switch variety.category {
        case .legume:
            return .legumes
        case .brassica, .leafyGreen:
            return .heavyGreens
        case .nightshade, .gourd, .cucurbit:
            return .fruiting
        case .root, .allium:
            return .rootsAlliums
        case .vegetable, .herb, .flower, .fruit, .other:
            break
        }
        switch variety.family.lowercased() {
        case "fabaceae": return .legumes
        case "brassicaceae", "amaranthaceae": return .heavyGreens
        case "solanaceae", "cucurbitaceae", "poaceae": return .fruiting
        case "apiaceae": return .rootsAlliums
        case "amaryllidaceae": return .rootsAlliums // onion/garlic/leek; ornamental bulbs use category first
        default: return .none
        }
    }

    /// Example varieties for a group, from the bundled database.
    static func exampleVarieties(for targetGroup: RotationGroup, in varieties: [Variety], limit: Int = 6) -> [String] {
        varieties
            .filter { group(for: $0) == targetGroup }
            .map(\.name)
            .sorted()
            .prefix(limit)
            .map { $0 }
    }

    /// Decide the suggested group for a bed given the groups it carried this year.
    static func suggestNext(for groups: [RotationGroup]) -> RotationGroup {
        let meaningful = groups.filter { $0 != .none }
        guard !meaningful.isEmpty else {
            return .legumes // Perennial-only or empty bed: start the cycle with nitrogen fixers.
        }
        // Most frequent group; ties break by cycle order (legumes first),
        // not by `max`'s arbitrary pick, so the same bed always gets the
        // same suggestion.
        let counts = Dictionary(meaningful.map { ($0, 1) }, uniquingKeysWith: +)
        let cycleOrder: [RotationGroup] = [.legumes, .heavyGreens, .fruiting, .rootsAlliums]
        let dominant = cycleOrder.max(by: { (counts[$0] ?? 0) < (counts[$1] ?? 0) }) ?? .legumes
        return dominant.next
    }

    // MARK: - Garden adapter

    /// Build a per-bed rotation plan for a garden.
    @MainActor
    static func plan(for garden: Garden, varieties: [Variety]) -> [ZoneRotationPlan] {
        let db = varieties.isEmpty ? PlantDatabaseService.shared.loadVarietiesSync() : varieties

        func variety(for plant: PlantInstance) -> Variety? {
            plant.variety ?? db.first { $0.name == plant.varietyName }
        }

        return (garden.surfaceZones ?? [])
            .filter { $0.isPlantable && !($0.plantInstances ?? []).isEmpty }
            .sorted { ($0.name ?? "") < ($1.name ?? "") }
            .map { zone in
                let active = (zone.plantInstances ?? []).filter { $0.status != .dead && $0.status != .harvested }
                var groups: [RotationGroup] = []
                var repeats: [String] = []
                var notes: [String] = []

                for plant in active {
                    guard let v = variety(for: plant) else { continue }
                    let group = group(for: v)
                    if !groups.contains(group) { groups.append(group) }
                    if plant.restoredFromGardenID != nil {
                        repeats.append("\(v.name) grew here last season")
                    }
                }

                let suggested = suggestNext(for: groups)
                if groups.contains(.none) && groups.count == 1 {
                    notes.append("Perennial bed — leave as is, or edge with annuals for cut flowers.")
                }
                if groups.contains(.legumes) {
                    notes.append("This bed just fixed nitrogen — next year's planting will love it.")
                }
                if !repeats.isEmpty {
                    notes.append("Move repeat crops to a different bed to break pest and disease cycles.")
                }

                return ZoneRotationPlan(
                    zoneName: zone.name ?? "Unnamed bed",
                    currentGroups: groups,
                    suggestedGroup: suggested,
                    exampleVarieties: exampleVarieties(for: suggested, in: db),
                    repeatWarnings: repeats,
                    notes: notes
                )
            }
    }
}
