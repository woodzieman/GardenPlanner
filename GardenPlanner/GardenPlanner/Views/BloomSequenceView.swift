import SwiftUI
import SwiftData

/// Pollinators & Blooms (idea #7 from the 2026-12-16 brainstorm).
///
/// A bloom-sequence chart built from the curated `PollinatorService` table:
/// which months your garden (or the whole library) actually feeds bees and
/// butterflies, and where the gaps are. Custom bars — no chart dependency.
struct BloomSequenceView: View {
    @Query(sort: \Garden.name) private var gardens: [Garden]
    @State private var selectedGardenID: UUID?
    @State private var mode: Mode = .garden

    // G-2 (GUI audit): the chart's fixed 170 pt frame clipped labels at
    // accessibility text sizes. ScaledMetric grows the frame with the user's
    // text size; bar heights scale against it so proportions hold.
    @ScaledMetric(relativeTo: .caption) private var chartHeight: CGFloat = 170

    enum Mode: String, CaseIterable, Identifiable {
        case garden = "My Garden"
        case library = "Full Library"
        var id: String { rawValue }
    }

    private var selectedGarden: Garden? {
        gardens.first { $0.id == selectedGardenID }
    }

    /// Varieties in scope: planted (non-dead) in the selected garden, or the
    /// whole bundled database.
    private var varietiesInScope: [Variety] {
        switch mode {
        case .library:
            return PlantDatabaseService.shared.loadVarietiesSync()
        case .garden:
            guard let garden = selectedGarden else { return [] }
            let db = PlantDatabaseService.shared.loadVarietiesSync()
            let active = (garden.plantInstances ?? []).filter { $0.status != .dead && $0.status != .harvested }
            return active.compactMap { plant in plant.variety ?? db.first { $0.name == plant.varietyName } }
        }
    }

    private var chart: [Int: [Variety]] {
        PollinatorService.monthlyBloom(varietiesInScope)
    }

    private var maxCount: Int {
        max(1, chart.values.map(\.count).max() ?? 1)
    }

    private var bloomMonths: Set<Int> {
        Set(chart.filter { !$0.value.isEmpty }.keys)
    }

    private var gapMonths: [Int] {
        (1...12).filter { !bloomMonths.contains($0) }
    }

    private var friendlyCount: Int {
        PollinatorService.friendlyVarieties(varietiesInScope).count
    }

    private var hostPlants: [Variety] {
        varietiesInScope.filter { PollinatorService.info(for: $0.name)?.hostPlant == true }
    }

    var body: some View {
        NavigationStack {
            List {
                if mode == .garden && gardens.isEmpty {
                    // Old-list #17 (unified actionable empty states): the last
                    // whole-view plain-Text leftover; matches PlanLibrary /
                    // RotationPlanner treatments.
                    ContentUnavailableView(
                        "No gardens yet",
                        systemImage: "leaf.fill",
                        description: Text("Create a garden on the Gardens tab, then track its bloom sequence here.")
                    )
                } else {
                    Section {
                        Picker("Show blooms for", selection: $mode) {
                            ForEach(Mode.allCases) { m in
                                Text(m.rawValue).tag(m)
                            }
                        }
                        .pickerStyle(.segmented)

                        if mode == .garden {
                            Picker("Garden", selection: $selectedGardenID) {
                                Text("Select…").tag(nil as UUID?)
                                ForEach(gardens) { garden in
                                    Text(garden.name).tag(garden.id)
                                }
                            }
                        }
                    }

                    if selectedGarden != nil, mode == .garden, selectedGardenID == nil {
                        Text("Pick a garden to see its bloom calendar.")
                            .foregroundStyle(.secondary)
                    } else {
                        summarySection
                        chartSection
                        gapsSection
                        hostsSection
                    }
                }
            }
            .navigationTitle("Pollinators & Blooms")
        }
    }

    // MARK: - Summary

    private var summarySection: some View {
        Section("Summary") {
            HStack(spacing: 16) {
                stat(value: friendlyCount, label: "pollinator plants", icon: "flower")
                stat(value: hostPlants.count, label: "caterpillar hosts", icon: "ladybug.fill")
                stat(value: bloomMonths.count, label: "bloom months", icon: "calendar")
            }
            .padding(.vertical, 4)
        }
    }

    private func stat(value: Int, label: String, icon: String) -> some View {
        VStack(spacing: 2) {
            Image(systemName: icon)
                .foregroundStyle(.green)
            Text("\(value)")
                .font(.title3.bold())
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Chart

    private var chartSection: some View {
        Section("Bloom calendar") {
            let monthNames = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]
            let monthFullNames = ["January", "February", "March", "April", "May", "June",
                                  "July", "August", "September", "October", "November", "December"]
            let currentMonth = Calendar.current.component(.month, from: Date())

            HStack(alignment: .bottom, spacing: 6) {
                ForEach(1...12, id: \.self) { month in
                    let count = chart[month]?.count ?? 0
                    let height = max(4, CGFloat(count) / CGFloat(maxCount) * (chartHeight - 50))
                    VStack(spacing: 4) {
                        Text(count > 0 ? "\(count)" : "")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        RoundedRectangle(cornerRadius: 4)
                            .fill(barColor(count: count, month: month))
                            .frame(height: height)
                        Text(monthNames[month - 1])
                            .font(.caption2)
                            .fontWeight(month == currentMonth ? .bold : .regular)
                            .foregroundStyle(month == currentMonth ? Color.gardenSuccess : Color.secondary)
                        // G-4: the current-month cue was bold + green (weight and
                        // color only). The dot is a shape cue that survives
                        // color-blindness and high-contrast modes.
                        Circle()
                            .fill(month == currentMonth ? Color.gardenPrimary : Color.clear)
                            .frame(width: 4, height: 4)
                    }
                    .frame(maxWidth: .infinity)
                    // G-3: chart columns exposed nothing to VoiceOver.
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(monthFullNames[month - 1])")
                    .accessibilityValue(count > 0
                                        ? "\(count) variet\(count == 1 ? "y" : "ies") in bloom"
                                        : "no bloom data")
                    .accessibilityHint(month == currentMonth ? "Current month" : "")
                }
            }
            .frame(height: chartHeight)
            .padding(.vertical, 8)

            Text("Plants blooming per month (curated bloom data). Tap a month below for details.")
                .font(.caption2)
                .foregroundStyle(.secondary)

            ForEach(1...12, id: \.self) { month in
                if let blooming = chart[month], !blooming.isEmpty {
                    DisclosureGroup {
                        ForEach(blooming) { variety in
                            HStack {
                                Text(variety.name)
                                    .font(.caption)
                                Spacer()
                                if let info = PollinatorService.info(for: variety.name), let note = info.note {
                                    Text(note)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    } label: {
                        Text("\(monthName(month)) — \(blooming.count) blooming")
                            .font(.subheadline)
                    }
                }
            }
        }
    }

    private func barColor(count: Int, month: Int) -> Color {
        if count == 0 { return Color.gray.opacity(0.15) }
        if count >= maxCount { return .green }
        return .green.opacity(0.55)
    }

    private func monthName(_ month: Int) -> String {
        let symbols = Calendar.current.monthSymbols
        return symbols[max(0, min(11, month - 1))]
    }

    // MARK: - Gaps & hosts

    private var gapsSection: some View {
        Section {
            if gapMonths.isEmpty {
                Label("Continuous bloom — no gaps.", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(.green)
            } else {
                Label(
                    "Gap months: " + gapMonths.map { m in
                        String(Calendar.current.monthSymbols[m - 1].prefix(3))
                    }.joined(separator: ", "),
                    systemImage: "exclamationmark.triangle"
                )
                .foregroundStyle(.orange)
                .font(.caption)
                Text("Fill gaps with biennials (honesty: they bloom year 2), early bulbs, or late asters/goldenrod.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var hostsSection: some View {
        Section("Caterpillar host plants") {
            if hostPlants.isEmpty {
                Text("No known hosts planted. Milkweed (monarchs) and fennel (swallowtails) are the big wins.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(hostPlants) { variety in
                    HStack {
                        Image(systemName: "ladybug.fill")
                            .foregroundStyle(.orange)
                        VStack(alignment: .leading) {
                            Text(variety.name)
                                .font(.body)
                            if let note = PollinatorService.info(for: variety.name)?.note {
                                Text(note)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }
}

#Preview {
    BloomSequenceView()
        .previewEnvironment()
}
