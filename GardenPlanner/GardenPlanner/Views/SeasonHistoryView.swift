import SwiftData
import SwiftUI

/// Season History — bucket gardens by year, see how each season grew (with
/// season-to-season deltas), and "restore last season" by past zones + plants
/// into the active garden.
struct SeasonHistoryView: View {
    @Environment(\.modelContext) private var modelContext

    @State private var targetGardenID: UUID?
    @State private var seasonToRestore: SeasonService.SeasonSnapshot?

    /// Re-fetched each render so a restore is reflected immediately.
    private func fetchGardens() -> [Garden] {
        let key = SortDescriptor(\Garden.name)
        return (try? modelContext.fetch(FetchDescriptor<Garden>(sortBy: [key]))) ?? []
    }

    private var gardens: [Garden] { fetchGardens() }
    private var targetGarden: Garden? {
        list.first { $0.id == targetGardenID } ?? list.first
    }

    private var list: [Garden] { gardens }
    private var seasons: [SeasonService.SeasonSnapshot] {
        SeasonService.seasons(from: gardens)
    }

    private var currentTargetName: String {
        (targetGarden?.name ?? "").isEmpty ? "a garden" : (targetGarden?.name ?? "a garden")
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            if gardens.isEmpty {
                ContentUnavailableView(
                    "No gardens yet",
                    systemImage: "calendar.badge.exclamationmark",
                    description: Text("Create a garden to track your seasons.")
                )
            } else {
                seasonList
            }
        }
        .navigationTitle("Season History")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Menu("Restore into: \(currentTargetName)") {
                    ForEach(gardens) { garden in
                        Button(garden.name.isEmpty ? "Untitled" : garden.name) {
                            targetGardenID = garden.id
                        }
                    }
                }
            }
        }
        .sheet(isPresented: Binding(
            get: { seasonToRestore != nil },
            set: { if !$0 { seasonToRestore = nil } }
        )) {
            if let season = seasonToRestore, let target = targetGarden {
                restoreConfirmation(season: season, target: target)
            }
        }
    }

    // MARK: - Season list

    private var seasonList: some View {
        List {
            ForEach(Array(seasons.enumerated()), id: \.element.year) { index, season in
                seasonRow(season, at: index)
            }
        }
        .listStyle(.plain)
        .listRowSeparator(.hidden)
    }

    private func seasonRow(_ season: SeasonService.SeasonSnapshot, at index: Int) -> some View {
        let previousIndex = index + 1
        let delta = previousIndex < seasons.count ? seasons[index].delta(from: seasons[previousIndex]) : nil

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("\(season.seasonTitle)")
                    .font(.title3.bold())
                Spacer()
                if let delta { deltaBadge(delta) }
            }

            if let latest = season.latestDate {
                Text("Last activity: \(latest.formatted(date: .abbreviated, time: .omitted))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            statsGrid(season)

            restoreButton(for: season)
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
    }

    // MARK: - Stats + controls

    private func statsGrid(_ season: SeasonService.SeasonSnapshot) -> some View {
        let units = season.gardens.first?.profile?.units ?? .metric
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            statCell("Scans", "\(season.scanCount)")
            statCell("Plants", "\(season.plantCount)")
            statCell("Plantable zones", "\(season.plantableZoneCount)")
            statCell("Area", areaString(season.totalArea, units: units))
        }
    }

    private func statCell(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.headline)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func areaString(_ area: Double, units: UnitSystem) -> String {
        let suffix = units == .imperial ? "ft\u{00B2}" : "m\u{00B2}"
        return String(format: "%.0f\(suffix)", area)
    }

    private func restoreButton(for season: SeasonService.SeasonSnapshot) -> some View {
        let target = (targetGarden ?? list.first) ?? Garden(name: "")
        let count = SeasonService.restoreCount(for: season, into: target)

        return Button {
            seasonToRestore = season
        } label: {
            Text(count == 0 ? "Already restored" : "Restore this season (\(count))")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .disabled(count == 0)
    }

    // MARK: - Restore confirmation sheet

    private func restoreConfirmation(season: SeasonService.SeasonSnapshot, target: Garden) -> some View {
        let count = SeasonService.restoreCount(for: season, into: target)

        return NavigationStack {
            VStack(spacing: 18) {
                Image(systemName: "arrow.2.squarepath")
                    .font(.largeTitle)
                    .foregroundStyle(.tint)

                Text("Restore \(season.seasonTitle)")
                    .font(.title2.bold())

                Text("Copy \(count) zone(s) + plant(s) from \(season.gardens.count) season garden(s) " +
                    "into “\(target.name.isEmpty ? "current garden" : target.name)”.")
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    SeasonService.restore(from: season, into: target, context: modelContext)
                    seasonToRestore = nil
                } label: {
                    Text("Restore now")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(count == 0)

                Button("Cancel", role: .cancel) { seasonToRestore = nil }
                    .buttonStyle(.bordered)
            }
            .padding()
        }
    }

    // MARK: - Delta badge

    private func deltaBadge(_ d: SeasonService.SeasonDelta) -> some View {
        let up = d.plantDelta > 0
        let down = d.plantDelta < 0
        let icon = up ? "arrow.up.right" : (down ? "arrow.down.right" : "equal")
        // G-4: semantic tokens instead of the raw palette (the audit flagged
        // these as green/red-only signals).
        let color: Color = up ? .gardenSuccess : (down ? .gardenError : .secondary)
        // G-3: the arrow glyph + signed number are visual-only; VoiceOver now
        // hears the direction and magnitude.
        let spoken: String = {
            if up { return "Up \(d.plantDelta) plants versus last season" }
            if down { return "Down \(-d.plantDelta) plants versus last season" }
            return "No change in plant count versus last season"
        }()

        return Label("\(d.plantDelta > 0 ? "+" : "")\(d.plantDelta) plants",
                     systemImage: icon)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
            .accessibilityLabel(spoken)
    }
}

// G-9: the private preview container + optional-attach extension moved to
// DesignSystem.swift as `PreviewData` / `.previewEnvironment()` so every view
// shares one seeded pattern (and the signature can't collide app-wide).

#Preview {
    SeasonHistoryView()
        .previewEnvironment()
}
