import SwiftUI
import SwiftData

/// Planting Health — actionable feedback for a garden's plantings:
///
///  - **Placement mismatches**: plants whose sun or moisture requirement
///    doesn't match the zone they're actually sitting in.
///  - **Companion conflicts**: pairs of planted crops that shouldn't grow
///    next to each other.
///
/// Surfaced from the Track hub so gardeners get guidance, not just dates.
struct PlantingHealthView: View {
    @Query(sort: \Garden.name) private var gardens: [Garden]

    @State private var selectedGardenID: UUID?

    private var selectedGarden: Garden? {
        gardens.first { $0.id == selectedGardenID }
    }

    private var selectedNames: [String] {
        guard let garden = selectedGarden else { return [] }
        let names = garden.plantInstances
            .map { $0.variety?.name ?? $0.varietyName }
            .filter { !$0.isEmpty }
        return Array(Set(names))
    }

    private var conflicts: [(String, String)] {
        CompanionPlantService.conflicts(among: selectedNames)
    }

    private var hasIssues: Bool {
        guard let garden = selectedGarden else { return false }
        return !garden.flaggedPlants.isEmpty || !conflicts.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                if gardens.isEmpty {
                    Text("No gardens yet.")
                        .foregroundStyle(.secondary)
                } else {
                    Picker("Garden", selection: $selectedGardenID) {
                        Text("Select…").tag(nil as UUID?)
                        ForEach(gardens) { garden in
                            Text(garden.name).tag(garden.id)
                        }
                    }

                    if let garden = selectedGarden {
                        mismatchesSection(for: garden)
                        conflictsSection
                    }
                }
            }
            .navigationTitle("Planting Health")
        }
    }

    // MARK: - Placement mismatches

    @ViewBuilder
    private func mismatchesSection(for garden: Garden) -> some View {
        let flagged = garden.flaggedPlants.filter { $0.status != .dead }
        Section("Placement mismatches") {
            if flagged.isEmpty {
                Label("All plants match their zone.", systemImage: "checkmark.heart.fill")
                    .foregroundStyle(.green)
            } else {
                ForEach(flagged, id: \.id) { plant in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(plantDisplayName(plant))
                            .font(.body)
                        let bad = mismatches(for: plant)
                        if bad.isEmpty {
                            Text("Zone light/wetness unknown — check manually.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text(bad.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Companion conflicts

    private var conflictsSection: some View {
        Section("Companion conflicts") {
            if conflicts.isEmpty {
                Label("No known conflicts.", systemImage: "leaf.fill")
                    .foregroundStyle(.green)
            } else {
                ForEach(0..<conflicts.count, id: \.self) { index in
                    Text("\(conflicts[index].0) · \(conflicts[index].1)")
                }
            }
        }
    }

    // MARK: - Helpers

    private func plantDisplayName(_ plant: PlantInstance) -> String {
        plant.variety?.name ?? plant.varietyName
    }

    private func mismatches(for plant: PlantInstance) -> [String] {
        guard let zone = plant.zone, let variety = plant.variety else { return [] }
        var bad: [String] = []
        if !variety.sunReq.approximates(lightLevel: zone.lightLevel) {
            bad.append("Sun \(variety.sunReq.rawValue)")
        }
        if !variety.moistureReq.approximates(wetness: zone.wetness.rawValue) {
            bad.append("Wetness \(variety.moistureReq.rawValue)")
        }
        return bad
    }
}

#Preview {
    PlantingHealthView()
}
