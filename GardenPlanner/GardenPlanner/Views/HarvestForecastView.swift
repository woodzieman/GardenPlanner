import SwiftData
import SwiftUI

/// Harvest Forecast — "Eat It or Preserve It" (idea #3 from the 2026-12-16
/// brainstorm). Turns harvest windows into a countdown: what's ready now, what
/// lands this week, and what to do with a glut (preserve, freeze, share).
///
/// Pairs with the existing Harvest log: log what you pick, and this view tells
/// you what's coming.
struct HarvestForecastView: View {
    @Query(sort: \Garden.name) private var gardens: [Garden]
    @State private var selectedGardenID: UUID?

    /// Falls back to the shared garden selection (GUI #1) until the user
    /// explicitly picks one here.
    private var selectedGarden: Garden? {
        if let id = selectedGardenID {
            return gardens.first { $0.id == id }
        }
        return GardenSelection.load(in: gardens)
    }

    private struct ForecastItem: Identifiable {
        let id: UUID
        let name: String
        let quantity: Int
        let zoneName: String?
        let harvestDate: Date?
        let daysOut: Int? // nil = unknown planting date
        let preserving: String
    }

    private var readyNow: [ForecastItem] { bucket(.ready) }
    private var thisWeek: [ForecastItem] { bucket(.week) }
    private var twoWeeks: [ForecastItem] { bucket(.twoWeeks) }
    private var later: [ForecastItem] { bucket(.later) }

    private enum Bucket { case ready, week, twoWeeks, later }

    private func bucket(_ which: Bucket) -> [ForecastItem] {
        guard let garden = selectedGarden else { return [] }
        return allItems(garden).filter { item in
            switch (which, item.daysOut) {
            case let (.ready, d?): d <= 0
            case let (.week, d?): d > 0 && d <= 7
            case let (.twoWeeks, d?): d > 7 && d <= 14
            case let (.later, d?): d > 14
            case (.ready, nil), (.week, nil), (.twoWeeks, nil), (.later, nil): false
            }
        }
    }

    private func allItems(_ garden: Garden) -> [ForecastItem] {
        let db = PlantDatabaseService.shared.loadVarietiesSync()
        return (garden.plantInstances ?? [])
            .filter { $0.status != .dead && $0.status != .harvested }
            .map { plant in
                let variety = plant.variety ?? db.first { $0.name == plant.varietyName }
                let name = variety?.name ?? plant.varietyName
                let days: Int? = {
                    guard let harvestDate = plant.harvestDate else { return nil }
                    return Int(harvestDate.timeIntervalSinceNow / 86400)
                }()
                return ForecastItem(
                    id: plant.id,
                    name: name,
                    quantity: plant.quantity,
                    zoneName: plant.zone?.name,
                    harvestDate: plant.harvestDate,
                    daysOut: days,
                    preserving: Self.preservationSuggestion(for: name, category: variety?.category)
                )
            }
            .sorted { lhs, rhs in
                (lhs.daysOut ?? Int.max) < (rhs.daysOut ?? Int.max)
            }
    }

    var body: some View {
        NavigationStack {
            List {
                if gardens.isEmpty {
                    // GUI #17: standard empty state.
                    ContentUnavailableView(
                        "No gardens yet",
                        systemImage: "leaf.fill",
                        description: Text("Create a garden to see what's ready to harvest.")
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
                        let items = allItems(garden)
                        let count = items.count(where: { ($0.daysOut ?? 1) <= 7 })

                        Section {
                            Label(
                                count > 0
                                    ? "\(count) crop\(count == 1 ? "" : "s") ready or nearly ready"
                                    : "Nothing ready in the next 7 days",
                                systemImage: count > 0 ? "fork.knife" : "calendar"
                            )
                            .foregroundStyle(count > 0 ? .green : .secondary)
                        }

                        // G-4: status tints via design tokens, not raw palette.
                        forecastSection(
                            "Ready now — eat it!",
                            items: readyNow,
                            icon: "exclamationmark.arrow.circlepath",
                            tint: .gardenWarning
                        )
                        forecastSection(
                            "This week",
                            items: thisWeek,
                            icon: "calendar.day.timeline.left",
                            tint: .gardenSuccess
                        )
                        forecastSection("Next 2 weeks", items: twoWeeks, icon: "calendar", tint: .gardenInfo)
                        forecastSection("Later this season", items: later, icon: "clock", tint: .secondary)

                        Section {
                            Text(
                                "Big harvest? Preserve the surplus — freeze, can, dehydrate, or share it. Log what you pick in Harvest."
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Harvest Forecast")
            .onAppear {
                // GUI #1: default to the shared garden selection.
                if selectedGardenID == nil {
                    selectedGardenID = GardenSelection.load(in: gardens)?.id
                }
            }
            // G-5: pull-to-refresh reloads the variety database and recomputes
            // days-out from the current date, so the buckets can't go stale
            // while the app stays open across days.
            .refreshable {
                _ = await PlantDatabaseService.shared.loadVarieties()
            }
        }
    }

    @ViewBuilder
    private func forecastSection(_ title: String, items: [ForecastItem], icon: String, tint: Color) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items) { item in
                    HStack(spacing: 12) {
                        Image(systemName: icon)
                            .foregroundStyle(tint)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.quantity > 1 ? "\(item.name) ×\(item.quantity)" : item.name)
                                .font(.body)

                            if let date = item.harvestDate {
                                Text(date, style: .date)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }

                            Text(item.preserving)
                                .font(.caption)
                                .foregroundStyle(.green)
                        }

                        Spacer()

                        if let days = item.daysOut {
                            Text(days <= 0 ? "now" : "\(days)d")
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(days <= 0 ? Color.gardenWarning : Color.secondary)
                                // G-3/G-4: "now" vs "3d" plus a spoken label — the
                                // orange tint is no longer the only urgency cue.
                                .accessibilityLabel(days <= 0 ? "Ready now" : "\(days) days out")
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    // MARK: - Preservation suggestions

    /// Curated "what to do with a glut" suggestions keyed by database name,
    /// with a category fallback. Offline, no server.
    static func preservationSuggestion(for name: String, category: PlantCategory?) -> String {
        let keyed: [String: String] = [
            "Tomatoes": "Sauce, freeze whole, or make sun-dried tomatoes",
            "Summer Squash (Zucchini)": "Zucchini bread, or grate & freeze",
            "Cucumbers": "Pickles or refrigerator dill chips",
            "Green Beans (Bush)": "Blanch & freeze, or pressure-can",
            "Green Beans (Pole)": "Blanch & freeze, or pressure-can",
            "Peas (Green/Snap)": "Shell & freeze within a day of picking",
            "Sweet Corn": "Freeze cobs, or blanch & cream it",
            "Pumpkins": "Roast & freeze, or bake into bread",
            "Winter Squash (Butternut)": "Cure 2 weeks, then roast & freeze",
            "Melons (Cantaloupe/Honeydew)": "Freeze cubed for smoothies, or make sorbet",
            "Watermelons": "Freeze cubes, or make agua fresca",
            "Eggplant": "Roast & freeze for baba ganoush",
            "Peppers (Bell/Chili)": "Roast & peel, freeze, or make powder",
            "Kale": "Massage & freeze, or chip it in the oven",
            "Spinach": "Blanch & freeze for smoothies",
            "Swiss Chard": "Blanch & freeze, or braise with garlic",
            "Lettuce": "Spin it into pesto or soups — it bolts fast",
            "Bok Choy": "Pickle, stir-fry freeze, or chip it",
            "Beets": "Roast & freeze, or pickle slices",
            "Carrots": "Glaze & freeze, or store in sand",
            "Onions": "Caramelize & freeze, or pickle",
            "Garlic": "Roast into butter, or braid & cure",
            "Okra": "Freeze whole for gumbo, or fry",
            "Strawberry Vine (ornamental)": "Make jam — birds will beat you to it",
            "Borage": "Freeze flowers in ice cubes; leaves in salads",
            "Calendula": "Toss petals in salads; steep for orange tea",
            "Nasturtiums": "Petals & pods as 'capers' in salads",
        ]
        if let suggestion = keyed[name] { return suggestion }

        switch category {
        case .herb: return "Dry, freeze in oil, or infuse into vinegar"
        case .legume: return "Shell & freeze, or pressure-can"
        case .brassica: return "Blanch & freeze, pickle, or ferment into kraut"
        case .nightshade: return "Roast, grill, or preserve as sauce"
        case .gourd, .cucurbit: return "Roast & freeze, or preserve"
        case .root: return "Store in sand, or can & pickle"
        case .allium: return "Braid, pickle, or freeze chopped"
        case .leafyGreen: return "Blanch & freeze, or blend into soups"
        case .flower: return "Edible petals for salads, or dry for tea"
        case .fruit: return "Make jam, jelly, or freeze for baking"
        case .vegetable, .other, .none: return "Share, dehydrate, or preserve"
        }
    }
}

#Preview {
    HarvestForecastView()
        .previewEnvironment()
}
