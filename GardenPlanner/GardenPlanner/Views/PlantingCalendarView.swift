import SwiftUI
import SwiftData

/// Planting calendar computed from profile + variety.
/// Shows sowing, transplanting, and harvest dates as a timeline.
/// Dates are never stored — always computed from the garden's profile
/// (custom frost dates, falling back to USDA-zone averages) + variety data.

struct PlantingCalendarView: View {
    @Query(sort: \Garden.name) private var gardens: [Garden]
    
    @State private var varieties: [Variety] = []
    @State private var isLoading = true
    
    var body: some View {
        NavigationStack {
            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .task {
                        varieties = await PlantDatabaseService.shared.loadVarieties()
                        isLoading = false
                    }
            } else if let garden = gardens.first {
                calendarList(garden)
            } else {
                ContentUnavailableView(
                    "No garden",
                    systemImage: "calendar",
                    description: Text("Create a garden to see planting dates.")
                )
            }
        }
        .navigationTitle("Planting Calendar")
    }
    
    private func calendarList(_ garden: Garden) -> some View {
        let profile = garden.profile
        
        return List {
            // Frost-date basis (custom values win; zone is the fallback)
            Section {
                Text("Last frost: \(profile?.lastFrostDate ?? "—") · First frost: \(profile?.firstFrostDate ?? "—") · USDA Zone \(profile?.usdaZone ?? "5")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            footer: {
                Text("Dates are computed from your frost dates. Change them in Settings → Edit Profile.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            
            Section("This Season") {
                ForEach(varieties) { variety in
                    plantingRow(variety, garden: garden)
                }
            }
            
            Section("My Planted Crops") {
                if (garden.plantInstances ?? []).isEmpty {
                    Text("Nothing planted yet. Add plants in the Layout tab to see their schedule here.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(garden.plantInstances ?? []) { plant in
                        plantedCropRow(plant)
                    }
                }
            }
            
            Section("Companion Quick Reference") {
                ForEach(Array(companionPairs.enumerated()), id: \.offset) { _, pair in
                    HStack {
                        Text(pair.0)
                        Spacer()
                        Text("+ \(pair.1)")
                            .foregroundStyle(.green)
                    }
                    .font(.caption)
                }
            }
        }
    }
    
    private func plantingRow(_ variety: Variety, garden: Garden) -> some View {
        let profile = garden.profile
        let window = FrostDateService.plantingWindow(
            for: variety,
            usdaZone: profile?.usdaZone ?? "5",
            lastFrost: profile?.lastFrostDate,
            firstFrost: profile?.firstFrostDate
        )
        let indoor = variety.sowMethod == .indoorStart

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(variety.name)
                    .font(.body)
                    .fontWeight(.medium)
                if variety.plantingSeason != .spring {
                    seasonChip(variety.plantingSeason)
                }
                Spacer(minLength: 0)
            }

            // Timeline bar: indoor-start shows Sow + Transplant + Harvest;
            // direct-sow shows Sow + Harvest only (no transplant step).
            HStack(spacing: 4) {
                // Segment widths are magnitudes; the sign of a direct-sow offset says
                // before/after the last frost, which the date row below states.
                timelineSegment(
                    label: window.sowStepLabel,
                    days: indoor ? variety.sowOffset : abs(variety.directSowBuffer),
                    totalDays: variety.daysToMature,
                    color: .blue
                )

                if indoor {
                    timelineSegment(
                        label: "Transplant",
                        days: max(1, abs(variety.transplantOffset)),
                        totalDays: variety.daysToMature,
                        color: .orange
                    )
                }

                timelineSegment(
                    label: "Harvest",
                    days: variety.daysToMature,
                    totalDays: variety.daysToMature,
                    color: .green
                )
            }
            .frame(minHeight: 20)

            if !variety.sowGuidance.isEmpty {
                Text(variety.sowGuidance)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            // Actual calendar dates
            HStack(spacing: 12) {
                Text("🌱 \(window.sowDateString)")
                    .font(.caption2)
                    .foregroundStyle(.blue)

                if indoor {
                    Text("🌿 \(window.transplantDateString)")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }

                Text("🥬 \(window.harvestDateString)")
                    .font(.caption2)
                    .foregroundStyle(.green)
            }
        }
        .padding(.vertical, 2)
    }

    /// Small capsule for the two non-spring seasons, so a fall planting never
    /// reads like a spring one at a glance.
    private func seasonChip(_ season: PlantingSeason) -> some View {
        let tint: Color = season == .fall ? .orange : .green
        return Text(season.label)
            .font(.caption2)
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(tint.opacity(0.15)))
    }

    private func plantedCropRow(_ plant: PlantInstance) -> some View {
        // A small status dot plus the plant's own planting schedule (computed
        // from its variety + the date it was actually planted), so the calendar
        // surfaces the user's real crops instead of the full catalog.
        let status: Color = {
            switch plant.status {
            case .planted, .germinating, .seedling: return .blue
            case .transplanted, .maturing: return .teal
            case .harvesting: return .orange
            case .harvested: return .brown
            case .dead: return .gray
            }
        }()
        let name = plant.variety?.name ?? plant.varietyName

        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Circle()
                    .fill(status)
                    .frame(width: 8, height: 8)
                Text(name)
                    .font(.body)
                    .fontWeight(.medium)
                Spacer()
                if let methodLabel = plant.variety?.sowMethod.label {
                    Text(methodLabel)
                        .font(.caption2)
                        .foregroundStyle(.purple)
                }
                Text(plant.status.rawValue.capitalized)
                    .font(.caption2)
                    .foregroundStyle(status)
            }
            if plant.variety != nil {
                HStack(spacing: 8) {
                    if let planted = plant.plantedDate {
                        Text("Planted \(planted.formatted(date: .numeric, time: .omitted))")
                    }
                    if let sow = plant.sowDate {
                        Text("· Sow \(sow.formatted(date: .numeric, time: .omitted))")
                    }
                    if let harvest = plant.harvestDate {
                        Text("· Harvest \(harvest.formatted(date: .numeric, time: .omitted))")
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityLabel("\(name) — \(plant.status.rawValue.capitalized)")
    }

    private func timelineSegment(label: String, days: Int, totalDays: Int, color: Color) -> some View {
        let fraction = totalDays > 0 ? min(1.0, Double(days) / Double(totalDays)) : 0.0
        let width = max(24.0, fraction * 110)
        
        return VStack(spacing: 2) {
            Capsule()
                .fill(color.opacity(0.7))
                .frame(width: width, height: 8)
                .accessibilityHidden(true)
            
            Text(label)
                .font(.caption2)
                .foregroundStyle(color)
        }
        .accessibilityLabel("\(label): \(days) days")
    }
    
    private var companionPairs: [(String, String)] {
        // Companion pairs derived from the plant database itself, so the quick
        // reference can't drift from the curated plants.json data.
        let varieties = PlantDatabaseService.shared.loadVarietiesSync()
        var pairs: [(String, String)] = []
        var seen = Set<String>()
        
        for variety in varieties {
            for companion in variety.companions where companion != variety.name {
                let key = "\(variety.name)|\(companion)"
                if !seen.contains(key) {
                    seen.insert(key)
                    pairs.append((variety.name, companion))
                }
            }
        }
        
        return pairs.sorted { $0.0 < $1.0 }
    }
}

// G-9 (GUI audit 2026-12-17): seeded preview — see PreviewData in DesignSystem.swift.
#Preview {
    PlantingCalendarView()
        .previewEnvironment()
}
