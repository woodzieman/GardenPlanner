import Foundation

/// Companion planting analysis.
/// Checks plant pairings against the variety database for
//  good neighbors (companions) and bad neighbors (antagonists).

@MainActor
struct CompanionPlantService {
    
    private static func matches(_ a: String, _ b: String) -> Bool {
        a.caseInsensitiveCompare(b) == .orderedSame
    }

    /// Get all compatibility info for a plant name (case-insensitive).
    static func compatibility(for plantName: String) -> (companions: [String], antagonists: [String]) {
        let varieties = PlantDatabaseService.shared.loadVarietiesSync()
        guard let plant = varieties.first(where: { matches($0.name, plantName) }) else {
            return ([], [])
        }
        return (plant.companions, plant.antagonists)
    }

    /// Get all plants that are compatible with the given variety.
    static func compatiblePlants(named name: String) -> [Variety] {
        let (companions, antagonists) = compatibility(for: name)
        let allVarieties = PlantDatabaseService.shared.loadVarietiesSync()
        return allVarieties.filter { variety in
            !matches(variety.name, name)
                && !antagonists.contains(where: { matches($0, variety.name) })
                && companions.contains(where: { matches($0, variety.name) })
        }
    }

    /// Get all plants that conflict with the given variety (either direction:
    /// the pair conflicts if *either* lists the other as an antagonist).
    static func conflictingPlants(named name: String) -> [Variety] {
        let (_, antagonists) = compatibility(for: name)
        let allVarieties = PlantDatabaseService.shared.loadVarietiesSync()
        return allVarieties.filter { variety in
            !matches(variety.name, name)
                && (antagonists.contains(where: { matches($0, variety.name) })
                    || variety.antagonists.contains(where: { matches($0, name) }))
        }
    }

    /// Check if two plant names are compatible (either direction counts).
    static func isCompatible(_ plant1: String, with plant2: String) -> Bool {
        let (_, a1) = compatibility(for: plant1)
        let (_, a2) = compatibility(for: plant2)
        return !a1.contains(where: { matches($0, plant2) })
            && !a2.contains(where: { matches($0, plant1) })
    }
    
    /// Get all conflicts between a list of plant names.
    static func conflicts(among plantNames: [String]) -> [(String, String)] {
        var conflicts: [(String, String)] = []
        
        for i in 0..<plantNames.count {
            for j in (i+1)..<plantNames.count {
                if !isCompatible(plantNames[i], with: plantNames[j]) {
                    conflicts.append((plantNames[i], plantNames[j]))
                }
            }
        }
        
        return conflicts
    }
    
    /// Suggest plants to add next to a chosen plant (compatible, not conflicting with existing).
    static func suggestions(
        beside existingPlants: [String],
        excluding: [String] = []
    ) -> [Variety] {
        let allVarieties = PlantDatabaseService.shared.loadVarietiesSync()
        
        return allVarieties.filter { variety in
            let name = variety.name
            guard !existingPlants.contains(where: { matches($0, name) })
                    && !excluding.contains(where: { matches($0, name) }) else {
                return false
            }
            // Must be a companion of at least one existing plant, and
            // conflict with none of them (either direction).
            let isCompanion = existingPlants.contains { plantName in
                let (companions, _) = compatibility(for: plantName)
                return companions.contains(where: { matches($0, name) })
            }
            return isCompanion && existingPlants.allSatisfy { isCompatible(name, with: $0) }
        }
    }
}
