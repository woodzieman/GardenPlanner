import Foundation
import SwiftData

/// Garden Health Score — turns Planting Health's individual warnings into a
/// single 0–100 number plus a per-component breakdown (idea #5 from the
/// 2026-12-16 feature brainstorm).
///
/// The scoring core is pure logic over plain inputs, so it is unit-testable
/// without SwiftData; `report(for:)` adapts a `Garden` into those inputs.
@MainActor
struct GardenHealthService {

    // MARK: - Types

    struct Component: Identifiable {
        let id = UUID()
        let name: String
        let systemImage: String
        let detail: String
        let penalty: Int
        var isClean: Bool { penalty == 0 }
    }

    struct Report {
        let score: Int       // 0–100
        let grade: String    // "A+" … "F"
        let components: [Component]

        var summary: String {
            if score >= 85 { return "Your garden is in great shape." }
            if score >= 60 { return "A few things to tidy up — see below." }
            return "Some fixes would pay off this season."
        }
    }

    /// Plain-data inputs so the core can be tested without a model container.
    struct Inputs {
        /// (plant name, sun requirement satisfied?, moisture requirement satisfied?)
        var mismatches: [(name: String, problem: String)] = []
        var companionConflicts: [(a: String, b: String)] = []
        var crowdedZones: [(zone: String, detail: String)] = []
        var rotationRepeats: [(plant: String, zone: String)] = []
        var overdueHarvests: [(name: String, daysOver: Int)] = []
    }

    // MARK: - Pure scoring core

    static func score(_ inputs: Inputs) -> Report {
        var components: [Component] = []

        // 1. Sun/moisture match — the app's core promise.
        let mismatchPenalty = min(30, inputs.mismatches.count * 10)
        components.append(Component(
            name: "Placement match",
            systemImage: "sun.max",
            detail: inputs.mismatches.isEmpty
                ? "Every plant suits its zone's light and wetness."
                : "\(inputs.mismatches.count) plant(s) in the wrong zone: "
                    + inputs.mismatches.prefix(3).map { "\($0.name) (\($0.problem))" }.joined(separator: ", "),
            penalty: mismatchPenalty
        ))

        // 2. Companion conflicts.
        let conflictPenalty = min(20, inputs.companionConflicts.count * 5)
        components.append(Component(
            name: "Companion planting",
            systemImage: "leaf",
            detail: inputs.companionConflicts.isEmpty
                ? "No known bad neighbors."
                : "\(inputs.companionConflicts.count) conflicting pair(s): "
                    + inputs.companionConflicts.prefix(2).map { "\($0.a)·\($0.b)" }.joined(separator: ", "),
            penalty: conflictPenalty
        ))

        // 3. Density — plants crammed past their spacing.
        let crowdPenalty = min(24, inputs.crowdedZones.count * 8)
        components.append(Component(
            name: "Spacing & density",
            systemImage: "arrow.up.left.and.arrow.down.right",
            detail: inputs.crowdedZones.isEmpty
                ? "Beds are not overcrowded."
                : "\(inputs.crowdedZones.count) zone(s) over capacity: "
                    + inputs.crowdedZones.map(\.zone).joined(separator: ", "),
            penalty: crowdPenalty
        ))

        // 4. Rotation — plants restored into the same bed year after year.
        let rotationPenalty = min(18, inputs.rotationRepeats.count * 6)
        components.append(Component(
            name: "Crop rotation",
            systemImage: "arrow.triangle.2.circlepath",
            detail: inputs.rotationRepeats.isEmpty
                ? "No repeat-crop beds detected."
                : "\(inputs.rotationRepeats.count) plant(s) repeated last season's bed — see Rotation Planner.",
            penalty: rotationPenalty
        ))

        // 5. Overdue harvests — quality and plant health suffer.
        let overduePenalty = min(15, inputs.overdueHarvests.count * 3)
        components.append(Component(
            name: "Harvest timing",
            systemImage: "fork.knife",
            detail: inputs.overdueHarvests.isEmpty
                ? "Nothing left picking too long."
                : "\(inputs.overdueHarvests.count) crop(s) past their harvest window — see Harvest Forecast.",
            penalty: overduePenalty
        ))

        let score = max(0, 100 - components.reduce(0) { $0 + $1.penalty })
        return Report(score: score, grade: grade(for: score), components: components)
    }

    static func grade(for score: Int) -> String {
        switch score {
        case 95...: return "A+"
        case 85..<95: return "A"
        case 75..<85: return "B"
        case 60..<75: return "C"
        case 40..<60: return "D"
        default: return "F"
        }
    }

    // MARK: - Garden adapter

    /// Actionable follow-ups for a health report's inputs, one per problem
    /// class. Pure over `Inputs` (like `score`), so the Today dashboard and
    /// Planting Health can show the *next step*, not just the penalty.
    struct Recommendation: Identifiable {
        let id = UUID()
        let title: String
        let detail: String
        let systemImage: String
        /// True when the fix is urgent (harvests rotting / frost exposure),
        /// false when it's a tidy-up (rotation, spacing).
        let isUrgent: Bool
    }

    static func recommendations(from inputs: Inputs) -> [Recommendation] {
        var out: [Recommendation] = []
        if !inputs.mismatches.isEmpty {
            let names = inputs.mismatches.prefix(3).map(\.name).joined(separator: ", ")
            out.append(Recommendation(
                title: "Move \(inputs.mismatches.count) plant(s) to a matching bed",
                detail: "\(names) \(inputs.mismatches.count == 1 ? "is" : "are") in a zone whose light or wetness doesn't match what it wants. Edit the zone's light/wetness, or move the plant.",
                systemImage: "sun.max",
                isUrgent: false
            ))
        }
        if !inputs.companionConflicts.isEmpty {
            let pairs = inputs.companionConflicts.prefix(3).map { "\($0.a) + \($0.b)" }.joined(separator: ", ")
            out.append(Recommendation(
                title: "Separate \(inputs.companionConflicts.count) conflicting pair(s)",
                detail: "\(pairs) don't grow well together. Space them into different beds next season, or swap one out.",
                systemImage: "leaf",
                isUrgent: false
            ))
        }
        if !inputs.crowdedZones.isEmpty {
            let zones = inputs.crowdedZones.map(\.zone).joined(separator: ", ")
            out.append(Recommendation(
                title: "Thin out \(inputs.crowdedZones.count) overcrowded bed(s)",
                detail: "\(zones) exceed their spacing budget — plants will shade and compete. Remove the weakest seedlings or split the row.",
                systemImage: "arrow.up.left.and.arrow.down.right",
                isUrgent: false
            ))
        }
        if !inputs.rotationRepeats.isEmpty {
            out.append(Recommendation(
                title: "Rotate \(inputs.rotationRepeats.count) repeated crop(s) next season",
                detail: "\(inputs.rotationRepeats.prefix(3).map(\.plant).joined(separator: ", ")) grew in the same bed last year. See the Rotation Planner for a different family for that bed.",
                systemImage: "arrow.triangle.2.circlepath",
                isUrgent: false
            ))
        }
        if !inputs.overdueHarvests.isEmpty {
            let longest = inputs.overdueHarvests.map(\.daysOver).max() ?? 0
            out.append(Recommendation(
                title: "Harvest \(inputs.overdueHarvests.count) overdue crop(s) now",
                detail: "The longest-waiting has been ready \(longest) day(s). Pick, preserve, or share — quality drops fast past the window.",
                systemImage: "fork.knife",
                isUrgent: true
            ))
        }
        return out
    }

    /// Build the health inputs for a garden. Uses the bundled variety
    /// database to fill gaps when an instance has no linked variety.
    static func inputs(for garden: Garden) -> Inputs {
        var inputs = Inputs()
        let active = (garden.plantInstances ?? []).filter { $0.status != .dead && $0.status != .harvested }
        let db = PlantDatabaseService.shared.loadVarietiesSync()

        func variety(for plant: PlantInstance) -> Variety? {
            plant.variety ?? db.first { $0.name == plant.varietyName }
        }

        // 1. Placement mismatches (zone known → compare requirements).
        for plant in active {
            guard let zone = plant.zone, let v = variety(for: plant) else { continue }
            var problems: [String] = []
            if !v.sunReq.approximates(lightLevel: zone.lightLevel) {
                problems.append("wants \(v.sunReq.rawValue)")
            }
            if !v.moistureReq.approximates(wetness: zone.wetness.rawValue) {
                problems.append("wants \(v.moistureReq.rawValue) moisture")
            }
            if !problems.isEmpty {
                inputs.mismatches.append((v.name, problems.joined(separator: ", ")))
            }
        }

        // 2. Companion conflicts across everything planted.
        let names = active.map { variety(for: $0)?.name ?? $0.varietyName }.filter { !$0.isEmpty }
        inputs.companionConflicts = CompanionPlantService.conflicts(among: names)

        // 3. Density: required footprint (quantity × spacing²) vs zone area.
        for zone in (garden.surfaceZones ?? []) where zone.isPlantable && zone.area > 0 {
            let plants = (zone.plantInstances ?? []).filter { $0.status != .dead && $0.status != .harvested }
            guard !plants.isEmpty else { continue }
            let requiredCM2 = plants.reduce(0.0) { sum, plant in
                let spacing = variety(for: plant)?.spacing ?? 15.0
                return sum + Double(plant.quantity) * spacing * spacing
            }
            let availableCM2 = zone.area * 10_000 // m² → cm²
            if requiredCM2 > availableCM2 {
                let over = Int((requiredCM2 / availableCM2 - 1) * 100)
                inputs.crowdedZones.append((
                    zone.name ?? "Unnamed bed",
                    "~\(over)% over the spacing budget"
                ))
            }
        }

        // 4. Rotation repeats: instances restored from a previous season keep
        //    their original id — they are sitting in the same bed as last year.
        let now = Date()
        for plant in active where plant.restoredFromGardenID != nil {
            inputs.rotationRepeats.append((
                variety(for: plant)?.name ?? plant.varietyName,
                plant.zone?.name ?? "this bed"
            ))
        }

        // 5. Overdue harvests.
        for plant in active {
            guard let harvestDate = plant.harvestDate, harvestDate < now else { continue }
            let days = max(1, Int(now.timeIntervalSince(harvestDate) / 86_400))
            inputs.overdueHarvests.append((
                variety(for: plant)?.name ?? plant.varietyName,
                days
            ))
        }

        return inputs
    }

    static func report(for garden: Garden) -> Report {
        score(inputs(for: garden))
    }

    static func recommendations(for garden: Garden) -> [Recommendation] {
        recommendations(from: inputs(for: garden))
    }
}
