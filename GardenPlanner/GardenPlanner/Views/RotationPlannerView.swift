import SwiftData
import SwiftUI

/// Rotation Planner (idea #6 from the 2026-12-16 brainstorm) — the UI for
/// `RotationPlannerService`. Shows what each bed grew this season and suggests
/// next season's group, with example varieties and repeat-crop warnings.
struct RotationPlannerView: View {
    @Query(sort: \Garden.name) private var gardens: [Garden]
    @State private var selectedGardenID: UUID?

    private var selectedGarden: Garden? {
        gardens.first { $0.id == selectedGardenID }
    }

    private var plans: [ZoneRotationPlan] {
        guard let garden = selectedGarden else { return [] }
        return RotationPlannerService.plan(for: garden, varieties: [])
    }

    var body: some View {
        NavigationStack {
            List {
                if gardens.isEmpty {
                    // G-17: plain Text empty state → the app-wide
                    // ContentUnavailableView pattern; points the user at where
                    // gardens actually get created.
                    ContentUnavailableView(
                        "No gardens yet",
                        systemImage: "leaf.fill",
                        description: Text("Create a garden on the Gardens tab, then come back to plan its rotation.")
                    )
                } else {
                    Picker("Garden", selection: $selectedGardenID) {
                        Text("Select…").tag(nil as UUID?)
                        ForEach(gardens) { garden in
                            Text(garden.name).tag(garden.id)
                        }
                    }

                    if selectedGarden != nil, selectedGardenID == nil {
                        Text("Pick a garden to plan its rotation.")
                            .foregroundStyle(.secondary)
                    } else if selectedGarden != nil {
                        rotationCycleSection

                        if plans.isEmpty {
                            Text("No planted beds yet — place some plants in the Layout editor first.")
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(plans) { plan in
                                zoneCard(plan)
                            }
                        }

                        if !plans.isEmpty {
                            Section {
                                Text(
                                    "The classic cycle: legumes fix nitrogen → heavy feeders (brassicas, greens) spend it → fruiting crops (tomato, corn, squash) are hungriest → roots & alliums clean up light. Repeat."
                                )
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Rotation Planner")
        }
    }

    // MARK: - Cycle explainer

    private var rotationCycleSection: some View {
        Section("Rotation cycle") {
            ForEach(RotationGroup.allCases.filter { $0 != .none }, id: \.self) { group in
                HStack(spacing: 10) {
                    Image(systemName: cycleIcon(group))
                        .foregroundStyle(Color.gardenPrimary)
                        // GUI #12: minWidth so large Dynamic Type icons aren't clipped.
                        .frame(minWidth: 24)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(group.rawValue)
                            .font(.subheadline)
                        Text(group.rationale)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func cycleIcon(_ group: RotationGroup) -> String {
        switch group {
        case .legumes: "leaf.circle.fill"
        case .heavyGreens: "fork.knife"
        case .fruiting: "carrot.fill"
        case .rootsAlliums: "circle.grid.2x1.fill"
        case .none: "tree.fill"
        }
    }

    // MARK: - Zone card

    @ViewBuilder
    private func zoneCard(_ plan: ZoneRotationPlan) -> some View {
        Section(plan.zoneName) {
            if !plan.currentGroups.isEmpty {
                HStack {
                    Text("This season:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(plan.currentGroups.map(\.rawValue).joined(separator: " + "))
                        .font(.caption)
                }
            }

            HStack(spacing: 8) {
                Image(systemName: "arrow.right.circle.fill")
                    .foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Next season: \(plan.suggestedGroup.rawValue)")
                        .font(.body)
                        .fontWeight(.medium)
                    if !plan.exampleVarieties.isEmpty {
                        Text("Try: " + plan.exampleVarieties.joined(separator: ", "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            ForEach(plan.repeatWarnings, id: \.self) { warning in
                Label(warning, systemImage: "arrow.triangle.2.circlepath")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            ForEach(plan.notes, id: \.self) { note in
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

#Preview {
    RotationPlannerView()
        .previewEnvironment()
}
