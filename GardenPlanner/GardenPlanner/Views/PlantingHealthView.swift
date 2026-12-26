import SwiftData
import SwiftUI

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

    // G-2 (GUI audit): the 76 pt score ring and 22 pt icons were fixed, so
    // they stopped scaling at accessibility text sizes.
    @ScaledMetric(relativeTo: .title) private var ringSide: CGFloat = 76
    @ScaledMetric(relativeTo: .body) private var componentIconWidth: CGFloat = 22

    /// Falls back to the shared garden selection (GUI #1) until the user
    /// explicitly picks one here.
    private var selectedGarden: Garden? {
        if let id = selectedGardenID {
            return gardens.first { $0.id == id }
        }
        return GardenSelection.load(in: gardens)
    }

    private var selectedNames: [String] {
        guard let garden = selectedGarden else { return [] }
        let names = (garden.plantInstances ?? [])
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
                    // GUI #17: standard empty state.
                    ContentUnavailableView(
                        "No gardens yet",
                        systemImage: "leaf.fill",
                        description: Text("Create a garden to see its health score and conflicts.")
                    )
                } else {
                    Picker("Garden", selection: $selectedGardenID) {
                        Text("Select…").tag(nil as UUID?)
                        ForEach(gardens) { garden in
                            Text(garden.name).tag(garden.id)
                        }
                    }
                    .onChange(of: selectedGardenID) { _, newValue in
                        // GUI #1: keep the shared selection in sync.
                        GardenSelection.save(gardens.first { $0.id == newValue })
                    }

                    if let garden = selectedGarden {
                        healthScoreSection(for: garden)
                        recommendationsSection(for: garden)
                        mismatchesSection(for: garden)
                        conflictsSection
                    }
                }
            }
            .navigationTitle("Planting Health")
            .onAppear {
                // GUI #1: default to the shared garden selection.
                if selectedGardenID == nil {
                    selectedGardenID = GardenSelection.load(in: gardens)?.id
                }
            }
        }
    }

    // MARK: - Garden health score

    @ViewBuilder
    private func healthScoreSection(for garden: Garden) -> some View {
        let report = GardenHealthService.report(for: garden)
        Section("Garden health score") {
            HStack(spacing: 16) {
                ZStack {
                    Circle()
                        .stroke(Color.gray.opacity(0.2), lineWidth: 6)
                    Circle()
                        .trim(from: 0, to: CGFloat(report.score) / 100)
                        .stroke(scoreColor(report.score), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(report.score)")
                            .font(.title2.bold())
                        Text(report.grade)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: ringSide, height: ringSide)
                // GUI #11: the ring is color-only — give VoiceOver the score.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Garden health score \(report.score) out of 100, grade \(report.grade)")

                VStack(alignment: .leading, spacing: 4) {
                    Text(report.summary)
                        .font(.subheadline)
                    Text("Placement, companions, spacing, rotation, and harvest timing.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)

            ForEach(report.components) { component in
                HStack(spacing: 10) {
                    // G-4: the issue state used a per-component icon tinted
                    // orange — color was the only "something's wrong" cue.
                    // Now it's a checkmark vs. a warning triangle, and the
                    // status word is spoken by VoiceOver.
                    Image(systemName: component.isClean ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .accessibilityHidden(true)
                        .foregroundStyle(component.isClean ? Color.gardenSuccess : Color.gardenWarning)
                        .frame(minWidth: componentIconWidth)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(component.name)
                            .font(.subheadline)
                        Text(component.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(component
                    .isClean ? "\(component.name): OK" : "\(component.name): needs attention — \(component.detail)")
            }
        }
    }

    private func scoreColor(_ score: Int) -> Color {
        switch score {
        case 85...: .gardenSuccess
        case 60 ..< 85: .gardenCaution
        default: .gardenWarning
        }
    }

    // MARK: - Recommendations

    @ViewBuilder
    private func recommendationsSection(for garden: Garden) -> some View {
        let recs = GardenHealthService.recommendations(for: garden)
        if !recs.isEmpty {
            Section("Recommendations") {
                ForEach(recs) { rec in
                    HStack(spacing: 10) {
                        Image(systemName: rec.systemImage)
                            .foregroundStyle(rec.isUrgent ? Color.gardenWarning : Color.gardenInfo)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(rec.title)
                                .font(.subheadline)
                            Text(rec.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(rec.title)
                }
            }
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
                ForEach(0 ..< conflicts.count, id: \.self) { index in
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
        .previewEnvironment()
}
